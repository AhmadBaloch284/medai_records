/// Strips obvious personal identifiers before sending extracted PDF text to
/// the optional online Gemini classifier.
///
/// NOTE: Regex redaction reduces privacy exposure significantly, though it
/// cannot guarantee 100% removal of every unusual identifier format in free
/// text. That is why the online AI toggle exists and offline fallback works
/// completely without sending anything off the phone.
String redactPersonalIdentifiers(
  String text, {
  String? knownName,
  int maxChars = 4000,
}) {
  var result = text;

  // 1. Pakistani CNIC formats: 12345-1234567-1 or 13 contiguous digits.
  result = result.replaceAll(
    RegExp(r'\b\d{5}-\d{7}-\d\b'),
    '[REDACTED_ID]',
  );
  result = result.replaceAll(
    RegExp(r'\b\d{13}\b'),
    '[REDACTED_ID]',
  );

  // 2. Email addresses.
  result = result.replaceAll(
    RegExp(r'[\w\.\-]+@[\w\-]+\.[\w\.\-]+'),
    '[REDACTED_EMAIL]',
  );

  // 3. Phone numbers (local Pakistani 03xx, +92, and common international forms).
  result = result.replaceAll(
    RegExp(r'(?:\+?\d{1,3}[\s\-]?)?(?:\(?\d{2,4}\)?[\s\-]?)?\d{3,4}[\s\-]\d{4,7}'),
    '[REDACTED_PHONE]',
  );
  result = result.replaceAll(
    RegExp(r'\b03\d{9}\b'),
    '[REDACTED_PHONE]',
  );

  // 4. Labeled patient name lines (e.g. "Patient Name: Ali Khan").
  result = result.replaceAll(
    RegExp(
      r'\b(?:patient\s*name|pt\.?\s*name|mr\.?/mrs\.?|name)\s*[:\-]\s*[^\r\n]{2,60}',
      caseSensitive: false,
    ),
    'Patient Name: [REDACTED_NAME]',
  );

  // 5. Known logged-in user name (if provided and at least 3 characters).
  final trimmedName = knownName?.trim() ?? '';
  if (trimmedName.length >= 3) {
    result = result.replaceAll(
      RegExp(RegExp.escape(trimmedName), caseSensitive: false),
      '[REDACTED_NAME]',
    );
  }

  // Keep only the trimmed portion needed for classification.
  result = result.trim();
  if (result.length > maxChars) {
    result = result.substring(0, maxChars);
  }
  return result;
}
