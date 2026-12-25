import 'dart:async';
import 'dart:io';

/// Returns `true` if [error] looks like a network / offline connectivity failure.
bool isOfflineError(Object error) {
  if (error is SocketException ||
      error is HandshakeException ||
      error is TimeoutException) {
    return true;
  }
  final msg = error.toString().toLowerCase();
  return msg.contains('socketexception') ||
      msg.contains('failed host lookup') ||
      msg.contains('network is unreachable') ||
      msg.contains('connection refused') ||
      msg.contains('connection reset') ||
      msg.contains('clientexception') ||
      msg.contains('timed out');
}

/// Converts low-level network exceptions into a plain-English message.
String friendlyErrorMessage(Object error, {String fallback = 'Something went wrong. Please try again.'}) {
  if (isOfflineError(error)) {
    return 'No internet connection. Please check your network and try again.';
  }
  return fallback;
}
