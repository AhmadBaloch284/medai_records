import 'dart:async';
import 'dart:convert';
import '../models/report.dart';
import 'pii_redactor.dart';

/// Function signature for calling the optional online LLM backend.
/// Kept injectable so unit tests never make real network calls.
typedef LlmClassifyFn = Future<dynamic> Function(String redactedText);

/// Result returned by the weighted PDF report classifier (or optional Gemini AI).
class ClassificationResult {
  /// Best matching category (`Heart`, `Blood Pressure`, or `Sugar`), or `null`
  /// when no terms matched.
  final String? category;

  /// Confidence between `0.0` and `1.0`.
  final double confidence;

  /// Raw weighted score per category (helpful for debugging and viva demos).
  final Map<String, double> scores;

  /// Keywords/phrases that matched inside the extracted PDF text.
  final List<String> matchedTerms;

  /// One short sentence explaining the classification (returned by Gemini).
  final String? reason;

  /// Where this result came from: `'gemini'` or `'keywords'`.
  final String source;

  /// True when the classifier is unsure (low confidence or tie) and the user
  /// should confirm or pick the category manually.
  bool get needsUserChoice => category == null || confidence < 0.55;

  const ClassificationResult({
    required this.category,
    required this.confidence,
    required this.scores,
    required this.matchedTerms,
    this.reason,
    this.source = 'keywords',
  });
}

class _WeightedRule {
  final String label;
  final RegExp pattern;
  final double weight;
  const _WeightedRule(this.label, this.pattern, this.weight);
}

final Map<String, List<_WeightedRule>> _rules = {
  'Heart': [
    _WeightedRule('echocardiogram', RegExp(r'echocardiogra\w*'), 5),
    _WeightedRule('ejection fraction', RegExp(r'ejection\s+fraction|\blvef\b'), 5),
    _WeightedRule('lipid profile', RegExp(r'lipid\s+(profile|panel)'), 5),
    _WeightedRule('troponin', RegExp(r'troponin'), 5),
    _WeightedRule('sinus rhythm', RegExp(r'sinus\s+rhythm'), 4),
    _WeightedRule('ldl cholesterol', RegExp(r'ldl[\s\-]*cholesterol|\bldl\b'), 4),
    _WeightedRule('hdl cholesterol', RegExp(r'hdl[\s\-]*cholesterol|\bhdl\b'), 3),
    _WeightedRule('cholesterol', RegExp(r'cholesterol'), 3),
    _WeightedRule('triglycerides', RegExp(r'triglyceride\w*'), 3),
    _WeightedRule('ecg/ekg', RegExp(r'(?:^|[^a-z])(ecg|ekg)(?:$|[^a-z])'), 4),
    _WeightedRule('cardiology', RegExp(r'cardiolog\w*|cardiac'), 3),
    _WeightedRule('heart rate', RegExp(r'heart\s+rate|\bbpm\b|resting\s+hr'), 2.5),
    _WeightedRule('arrhythmia', RegExp(r'arrhythmia|tachycardia|bradycardia'), 3),
    _WeightedRule('heart', RegExp(r'(?:^|[^a-z])heart(?:$|[^a-z])'), 1.5),
  ],
  'Blood Pressure': [
    _WeightedRule(
      'systolic/diastolic',
      RegExp(r'systolic|diastolic'),
      5,
    ),
    _WeightedRule(
      'blood pressure',
      RegExp(r'blood[\s_]+pressure'),
      5,
    ),
    _WeightedRule(
      'ambulatory bp',
      RegExp(r'ambulatory\s+bp|\babpm\b'),
      5,
    ),
    _WeightedRule('hypertension', RegExp(r'hypertens\w*|hypotens\w*'), 4),
    _WeightedRule('mmhg', RegExp(r'\bmm\s*hg\b|mmhg'), 3.5),
    _WeightedRule('bp', RegExp(r'(?:^|[^a-z])bp(?:$|[^a-z])'), 3),
    _WeightedRule('bp reading', RegExp(r'\b\d{2,3}\s*/\s*\d{2,3}\b'), 2),
  ],
  'Sugar': [
    _WeightedRule('hba1c', RegExp(r'hba1c|a1c|glycated\s+hemoglobin|haemoglobin'), 5),
    _WeightedRule(
      'fasting glucose',
      RegExp(r'fasting\s+(blood\s+)?(glucose|sugar)|\bfbs\b|\bfbg\b'),
      5,
    ),
    _WeightedRule('glucose tolerance', RegExp(r'glucose\s+tolerance|\bogtt\b'), 5),
    _WeightedRule('diabetes', RegExp(r'diabet\w*'), 4),
    _WeightedRule('insulin', RegExp(r'insulin'), 3.5),
    _WeightedRule('glucose', RegExp(r'glucose'), 3),
    _WeightedRule('blood sugar', RegExp(r'blood\s+sugar|sugar\s+level'), 4),
    _WeightedRule('mg/dL', RegExp(r'mg\s*/\s*dl'), 2),
    _WeightedRule('sugar', RegExp(r'(?:^|[^a-z])sugar(?:$|[^a-z])'), 2),
    _WeightedRule('hyper/hypoglycemia', RegExp(r'(hyper|hypo)glyc\w*'), 3.5),
  ],
};

/// Weighted keyword/phrase classifier that reads REAL extracted PDF text.
/// The [fileName] is used only as a **weak hint** (weight `1.0`), so misleading
/// filenames cannot override clinical evidence inside the report.
ClassificationResult classifyReportText({
  required String text,
  String fileName = '',
}) {
  final normalizedText = text.toLowerCase();
  final normalizedName = fileName.toLowerCase();

  final scores = <String, double>{for (final c in kCategories) c: 0.0};
  final matchedByCat = <String, List<String>>{for (final c in kCategories) c: []};
  var hasTextMatch = false;

  for (final cat in kCategories) {
    for (final rule in _rules[cat]!) {
      final hits = rule.pattern.allMatches(normalizedText).length;
      if (hits > 0) {
        hasTextMatch = true;
        // Diminishing returns for repeated terms (cap at 3x weight per term)
        // so one noisy footer cannot overpower the whole document.
        final multiplier = hits == 1 ? 1.0 : (hits == 2 ? 1.5 : 2.0);
        scores[cat] = scores[cat]! + rule.weight * multiplier;
        matchedByCat[cat]!.add(rule.label);
      }
    }
  }

  // Weak filename hint ONLY (weight 1.0 per category max).
  if (normalizedName.isNotEmpty) {
    if (RegExp(r'heart|ecg|ekg|cardi|lipid|echo|cholesterol')
        .hasMatch(normalizedName)) {
      scores['Heart'] = scores['Heart']! + 1.0;
    }
    if (RegExp(r'(?:^|[^a-z])bp(?:$|[^a-z])|pressure|hypertension')
        .hasMatch(normalizedName)) {
      scores['Blood Pressure'] = scores['Blood Pressure']! + 1.0;
    }
    if (RegExp(r'sugar|glucose|hba1c|diabet|insulin').hasMatch(normalizedName)) {
      scores['Sugar'] = scores['Sugar']! + 1.0;
    }
  }

  final total = scores.values.fold(0.0, (a, b) => a + b);
  if (total == 0) {
    return ClassificationResult(
      category: null,
      confidence: 0.0,
      scores: scores,
      matchedTerms: const [],
    );
  }

  final sorted = scores.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final top = sorted.first;
  final second = sorted.length > 1 ? sorted[1] : null;

  // Exact tie between top two categories -> low confidence, ask user.
  if (second != null && (top.value - second.value).abs() < 0.001) {
    return ClassificationResult(
      category: top.key,
      confidence: 0.40,
      scores: scores,
      matchedTerms: matchedByCat[top.key]!,
    );
  }

  final share = top.value / total;
  final strength = (top.value / 6.0).clamp(0.0, 1.0);
  var confidence = (share * 0.7 + strength * 0.3).clamp(0.0, 1.0);

  // If ONLY the filename matched (no text inside the PDF), cap confidence so
  // the app always asks the user to confirm the category.
  if (!hasTextMatch) {
    confidence = confidence.clamp(0.0, 0.45);
  }

  return ClassificationResult(
    category: top.key,
    confidence: double.parse(confidence.toStringAsFixed(2)),
    scores: scores,
    matchedTerms: matchedByCat[top.key]!,
  );
}

/// Parses strict JSON (string or already-decoded map) returned by the Gemini
/// Edge Function. Returns `null` if the structure or values are invalid.
ClassificationResult? parseLlmClassificationResponse(
  dynamic rawResponse, {
  Map<String, double>? fallbackScores,
  List<String>? fallbackMatchedTerms,
}) {
  try {
    final dynamic decoded =
        rawResponse is String ? jsonDecode(rawResponse) : rawResponse;
    if (decoded is! Map) return null;

    final category = decoded['category'];
    final confidenceRaw = decoded['confidence'];
    final reasonRaw = decoded['reason'];

    if (category is! String || !kCategories.contains(category)) {
      return null;
    }
    if (confidenceRaw is! num || !confidenceRaw.isFinite) {
      return null;
    }
    if (reasonRaw is! String || reasonRaw.trim().isEmpty) {
      return null;
    }

    final confidence = double.parse(
      confidenceRaw.toDouble().clamp(0.0, 1.0).toStringAsFixed(2),
    );
    final reason = reasonRaw.trim();
    return ClassificationResult(
      category: category,
      confidence: confidence,
      scores: fallbackScores ?? {for (final c in kCategories) c: 0.0},
      matchedTerms: fallbackMatchedTerms ?? const [],
      reason: reason.length > 200 ? reason.substring(0, 200) : reason,
      source: 'gemini',
    );
  } catch (_) {
    return null;
  }
}

/// Hybrid classifier:
///   1. Always computes the offline weighted-keyword fallback.
///   2. If [onlineEnabled] is `true` and text has enough content, strips
///      obvious personal identifiers and calls [callLlm] with a short timeout.
///   3. On ANY failure (offline, timeout, rate limit, invalid JSON), silently
///      returns the offline keyword fallback.
Future<ClassificationResult> classifyReportHybrid({
  required String text,
  String fileName = '',
  String? patientName,
  required bool onlineEnabled,
  required LlmClassifyFn callLlm,
  Duration timeout = const Duration(seconds: 6),
}) async {
  final fallback = classifyReportText(text: text, fileName: fileName);
  final meaningfulChars = text.replaceAll(RegExp(r'\s+'), '').length;
  if (!onlineEnabled || meaningfulChars < 15) {
    return fallback;
  }

  final redacted = redactPersonalIdentifiers(text, knownName: patientName);
  if (redacted.replaceAll(RegExp(r'\s+'), '').length < 15) {
    return fallback;
  }

  try {
    final response = await callLlm(redacted).timeout(timeout);
    final parsed = parseLlmClassificationResponse(
      response,
      fallbackScores: fallback.scores,
      fallbackMatchedTerms: fallback.matchedTerms,
    );
    return parsed ?? fallback;
  } catch (_) {
    // Offline, timeout, rate limit, or bad JSON -> silent offline fallback.
    return fallback;
  }
}

/// Legacy filename-only classifier (kept for backward compatibility & tests).
String classifyByFileName(String fileName, {int fallbackIndex = 0}) {
  final n = fileName.toLowerCase();
  if (RegExp(r'heart|ecg|ekg|cardi|lipid|echo|cholesterol').hasMatch(n)) {
    return 'Heart';
  }
  if (RegExp(r'\bbp\b|pressure|hypertension|blood_p').hasMatch(n)) {
    return 'Blood Pressure';
  }
  if (RegExp(r'sugar|glucose|hba1c|diabet|insulin').hasMatch(n)) {
    return 'Sugar';
  }
  return kCategories[fallbackIndex.abs() % kCategories.length];
}
