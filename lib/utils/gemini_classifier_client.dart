import 'package:supabase_flutter/supabase_flutter.dart';

/// Invokes our Supabase Edge Function `classify-report`.
///
/// The Gemini API key stays on the server in Supabase Secrets (`GEMINI_API_KEY`)
/// and is NEVER included in the Flutter app.
Future<dynamic> invokeGeminiClassifierEdgeFunction(String redactedText) async {
  final response = await Supabase.instance.client.functions.invoke(
    'classify-report',
    body: {'text': redactedText},
  );
  if (response.status != 200) {
    throw Exception('Edge function returned HTTP ${response.status}');
  }
  return response.data;
}
