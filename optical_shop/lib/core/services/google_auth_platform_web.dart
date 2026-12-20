import 'dart:js_interop';

@JS('window.optiGetGoogleClientId')
external String _optiGetGoogleClientId();

@JS('window.optiGoogleSignIn')
external JSPromise<JSString> _optiGoogleSignIn(String clientId);

bool get isWebGisSupported => true;

/// Prompts Google Identity Services OAuth2 token popup on Web without requiring Google People API.
/// Returns the Google OAuth access token, or null if the user cancelled/closed the popup.
Future<String?> signInWithWebGis(String configuredClientId) async {
  var clientId = configuredClientId.trim();
  if (clientId.isEmpty) {
    clientId = _optiGetGoogleClientId().trim();
  }

  if (clientId.isEmpty) {
    throw StateError('Missing google-signin-client_id');
  }

  final jsToken = await _optiGoogleSignIn(clientId).toDart;
  final token = jsToken.toDart.trim();
  return token.isEmpty ? null : token;
}
