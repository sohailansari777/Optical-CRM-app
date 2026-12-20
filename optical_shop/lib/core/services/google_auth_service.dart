import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../config/app_config.dart';
import 'google_auth_platform_stub.dart'
    if (dart.library.js_interop) 'google_auth_platform_web.dart' as web_gis;

/// Exception thrown when direct Google OAuth is missing client configuration.
class GoogleAuthConfigException implements Exception {
  final String message;
  const GoogleAuthConfigException(this.message);

  @override
  String toString() => message;
}

/// Credentials returned by Google Sign-In without Firebase.
class GoogleOAuthCredential {
  final String? idToken;
  final String? accessToken;

  const GoogleOAuthCredential({this.idToken, this.accessToken});

  bool get hasAnyToken =>
      (idToken != null && idToken!.isNotEmpty) ||
      (accessToken != null && accessToken!.isNotEmpty);
}

/// Contract for direct Google Sign-In operations (free, no Firebase required).
abstract class IGoogleAuthService {
  Future<GoogleOAuthCredential?> signIn();
  Future<void> signOut();
}

/// Direct Google OAuth 2.0 Sign-In service.
/// - On Web: uses Google Identity Services TokenClient directly (zero Google People API requirement).
/// - On Mobile/Desktop: uses `google_sign_in`.
class DirectGoogleAuthService implements IGoogleAuthService {
  final GoogleSignIn? _injectedGoogleSignIn;

  DirectGoogleAuthService({GoogleSignIn? googleSignIn})
      : _injectedGoogleSignIn = googleSignIn;

  GoogleSignIn _createClient() {
    if (_injectedGoogleSignIn != null) return _injectedGoogleSignIn;
    final clientId = AppConfig.googleClientId;
    return GoogleSignIn(
      clientId: clientId.isNotEmpty ? clientId : null,
      scopes: const ['email', 'profile'],
    );
  }

  static const String _missingClientMessage =
      'Google Sign-In requires a free Google OAuth Web Client ID. '
      'Paste it into <meta name="google-signin-client_id" content="..."> in optical_shop/web/index.html '
      'or pass --dart-define=GOOGLE_CLIENT_ID=<your-web-client-id>.';

  bool _isMissingClientIdError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('clientid') ||
        msg.contains('client_id') ||
        msg.contains('google-signin-client_id') ||
        msg.contains('app_id') ||
        msg.contains('invalid_client');
  }

  bool _isPeopleApiDisabledError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('people.googleapis.com') || msg.contains('people api has not been used');
  }

  @override
  Future<GoogleOAuthCredential?> signIn() async {
    try {
      // On Web (when not using an injected test mock), use Google Identity Services directly
      // so users don't hit Google People API 403 SERVICE_DISABLED errors.
      if (_injectedGoogleSignIn == null && web_gis.isWebGisSupported) {
        final accessToken = await web_gis.signInWithWebGis(AppConfig.googleClientId);
        if (accessToken == null || accessToken.isEmpty) {
          return null;
        }
        return GoogleOAuthCredential(accessToken: accessToken);
      }

      final client = _createClient();
      final account = await client.signIn();
      if (account == null) {
        return null;
      }

      final auth = await account.authentication;
      final cred = GoogleOAuthCredential(
        idToken: auth.idToken,
        accessToken: auth.accessToken,
      );

      if (!cred.hasAnyToken) {
        throw Exception('Google Sign-In succeeded but returned no access or ID token.');
      }
      return cred;
    } on PlatformException catch (e) {
      if (e.code == 'sign_in_canceled' || e.code == 'canceled') {
        return null;
      }
      if (_isMissingClientIdError(e)) {
        throw const GoogleAuthConfigException(_missingClientMessage);
      }
      if (_isPeopleApiDisabledError(e)) {
        throw const GoogleAuthConfigException(
          'Google People API is disabled in your Google Cloud project. Enable People API or refresh the app.',
        );
      }
      throw Exception(e.message ?? 'Google Sign-In failed (${e.code}).');
    } on AssertionError catch (e) {
      if (_isMissingClientIdError(e)) {
        throw const GoogleAuthConfigException(_missingClientMessage);
      }
      rethrow;
    } on StateError catch (e) {
      if (_isMissingClientIdError(e)) {
        throw const GoogleAuthConfigException(_missingClientMessage);
      }
      rethrow;
    } catch (e) {
      if (_isMissingClientIdError(e)) {
        throw const GoogleAuthConfigException(_missingClientMessage);
      }
      if (_isPeopleApiDisabledError(e)) {
        throw const GoogleAuthConfigException(
          'Google People API is disabled in your Google Cloud project. Enable People API or refresh the app.',
        );
      }
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    try {
      if (!web_gis.isWebGisSupported) {
        await _createClient().signOut();
      }
    } catch (_) {
      // Ignore sign-out errors
    }
  }
}
