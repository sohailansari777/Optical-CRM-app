import 'package:flutter/foundation.dart';

/// Centralized application configuration.
/// 
/// Runtime values can be injected at build time using Flutter `--dart-define`:
/// ```bash
/// flutter run --dart-define=API_BASE_URL=http://localhost:5000/api/v1 \
///   --dart-define=GOOGLE_CLIENT_ID=your-client-id.apps.googleusercontent.com \
///   --dart-define=CLOUDFLARE_TURNSTILE_SITE_KEY=your-turnstile-site-key
/// ```
/// 
/// IMPORTANT SECURITY GUARANTEE:
/// Ordinary shop owners must NEVER configure database URIs or JWT secrets in the app.
/// This configuration contains zero database credentials, signing keys, or server secrets.
class AppConfig {
  AppConfig._();

  /// Default development URLs:
  /// - Android Emulator: 10.0.2.2 points to host PC
  /// - Web / Desktop / iOS Simulator: localhost / 127.0.0.1
  static String get _defaultDevUrl {
    if (kIsWeb) return 'http://localhost:5000/api/v1';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'http://10.0.2.2:5000/api/v1';
      default:
        return 'http://localhost:5000/api/v1';
    }
  }

  /// The active base URL for backend REST API communications.
  static String get apiBaseUrl {
    const definedUrl = String.fromEnvironment('API_BASE_URL');
    if (definedUrl.isNotEmpty) {
      return _normalizeUrl(definedUrl);
    }
    return _defaultDevUrl;
  }

  /// Optional dedicated auth URL (for example, a Cloudflare Auth Worker URL).
  /// Defaults to [apiBaseUrl] when not overridden.
  static String get authBaseUrl {
    const definedAuthUrl = String.fromEnvironment('AUTH_BASE_URL');
    if (definedAuthUrl.isNotEmpty) {
      return _normalizeUrl(definedAuthUrl);
    }
    return apiBaseUrl;
  }

  /// Free Google OAuth 2.0 Client ID (from Google Cloud Console) for direct Google Sign-In
  /// without requiring Firebase.
  static String get googleClientId {
    return const String.fromEnvironment('GOOGLE_CLIENT_ID').trim();
  }

  /// Cloudflare Turnstile public site key for edge bot protection on auth forms.
  /// Leave empty in local development to skip the Turnstile challenge widget.
  static String get turnstileSiteKey {
    return const String.fromEnvironment('CLOUDFLARE_TURNSTILE_SITE_KEY').trim();
  }

  /// Timeout duration for connecting to the backend server.
  static const Duration connectTimeout = Duration(seconds: 20);

  /// Timeout duration for receiving a response from the backend.
  /// Set to 60s so free-tier Render cold starts (30-50s) don't fail prematurely.
  static const Duration receiveTimeout = Duration(seconds: 60);

  /// Application branding name.
  static const String appName = 'Opti CRM';

  /// Application version tag.
  static const String appVersion = '1.0.0';

  static String _normalizeUrl(String url) {
    var trimmed = url.trim();
    if (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }
}
