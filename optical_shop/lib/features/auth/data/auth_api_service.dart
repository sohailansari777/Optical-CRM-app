import '../../../core/network/api_client.dart';
import '../domain/auth_session.dart';

/// Low-level API service for authentication endpoints.
class AuthApiService {
  final ApiClient client;

  AuthApiService({required this.client});

  /// Authenticate with email and password via POST /auth/login
  Future<AuthSession> login({
    required String email,
    required String password,
    String? cfTurnstileToken,
  }) async {
    final response = await client.post(
      '/auth/login',
      body: {
        'email': email.trim().toLowerCase(),
        'password': password,
        if (cfTurnstileToken != null && cfTurnstileToken.isNotEmpty)
          'cfTurnstileToken': cfTurnstileToken,
      },
      requiresAuth: false,
    );

    return AuthSession.fromJson(response as Map<String, dynamic>);
  }

  /// Register a new shop and owner via POST /auth/register
  Future<AuthSession> register({
    required String fullName,
    required String shopName,
    required String email,
    required String password,
    String? mobile,
    String? idToken,
    String? firebaseUid,
    String? cfTurnstileToken,
  }) async {
    final response = await client.post(
      '/auth/register',
      body: {
        'fullName': fullName.trim(),
        'shopName': shopName.trim(),
        'email': email.trim().toLowerCase(),
        'password': password,
        if (mobile != null && mobile.isNotEmpty) 'mobile': mobile.trim(),
        if (idToken != null && idToken.isNotEmpty) 'idToken': idToken,
        if (firebaseUid != null && firebaseUid.isNotEmpty) 'firebaseUid': firebaseUid,
        if (cfTurnstileToken != null && cfTurnstileToken.isNotEmpty)
          'cfTurnstileToken': cfTurnstileToken,
      },
      requiresAuth: false,
    );

    return AuthSession.fromJson(response as Map<String, dynamic>);
  }

  /// Authenticate directly via Google OAuth 2.0 (free, no Firebase required) via POST /auth/google
  Future<AuthSession> loginWithGoogle({
    String? idToken,
    String? accessToken,
    String? cfTurnstileToken,
  }) async {
    final response = await client.post(
      '/auth/google',
      body: {
        if (idToken != null && idToken.isNotEmpty) 'idToken': idToken,
        if (accessToken != null && accessToken.isNotEmpty) 'accessToken': accessToken,
        if (cfTurnstileToken != null && cfTurnstileToken.isNotEmpty)
          'cfTurnstileToken': cfTurnstileToken,
      },
      requiresAuth: false,
    );

    return AuthSession.fromJson(response as Map<String, dynamic>);
  }

  /// Authenticate with Firebase ID token (Google Sign-In) via POST /auth/firebase
  Future<AuthSession> loginWithFirebase({
    required String idToken,
  }) async {
    final response = await client.post(
      '/auth/firebase',
      body: {
        'idToken': idToken,
      },
      requiresAuth: false,
    );

    return AuthSession.fromJson(response as Map<String, dynamic>);
  }

  /// Request a 6-digit password reset code via POST /auth/forgot-password
  Future<String> requestPasswordReset({
    required String email,
    String? cfTurnstileToken,
  }) async {
    final response = await client.post(
      '/auth/forgot-password',
      body: {
        'email': email.trim().toLowerCase(),
        if (cfTurnstileToken != null && cfTurnstileToken.isNotEmpty)
          'cfTurnstileToken': cfTurnstileToken,
      },
      requiresAuth: false,
    );

    if (response is Map<String, dynamic>) {
      return response['message'] as String? ??
          'If an account with that email exists, a reset code has been sent.';
    }
    return 'If an account with that email exists, a reset code has been sent.';
  }

  /// Verify a 6-digit password reset OTP via POST /auth/verify-reset-otp
  Future<bool> verifyResetOtp({
    required String email,
    required String otp,
  }) async {
    final response = await client.post(
      '/auth/verify-reset-otp',
      body: {
        'email': email.trim().toLowerCase(),
        'otp': otp.trim(),
      },
      requiresAuth: false,
    );

    if (response is Map<String, dynamic>) {
      return response['valid'] == true;
    }
    return true;
  }

  /// Reset password using verified 6-digit OTP via POST /auth/reset-password
  Future<String> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
    String? cfTurnstileToken,
  }) async {
    final response = await client.post(
      '/auth/reset-password',
      body: {
        'email': email.trim().toLowerCase(),
        'otp': otp.trim(),
        'newPassword': newPassword,
        if (cfTurnstileToken != null && cfTurnstileToken.isNotEmpty)
          'cfTurnstileToken': cfTurnstileToken,
      },
      requiresAuth: false,
    );

    if (response is Map<String, dynamic>) {
      return response['message'] as String? ??
          'Password has been reset successfully.';
    }
    return 'Password has been reset successfully.';
  }

  /// Refresh JWT tokens via POST /auth/refresh
  Future<AuthTokens> refresh({
    required String refreshToken,
  }) async {
    final response = await client.post(
      '/auth/refresh',
      body: {
        'refreshToken': refreshToken,
      },
      requiresAuth: false,
    );

    return AuthTokens.fromJson(response as Map<String, dynamic>);
  }

  /// Revoke the current refresh token via POST /auth/logout
  Future<void> logout({String? refreshToken}) async {
    try {
      await client.post(
        '/auth/logout',
        body: {
          if (refreshToken != null && refreshToken.isNotEmpty)
            'refreshToken': refreshToken,
        },
        requiresAuth: false,
      );
    } catch (_) {
      // Best-effort remote revocation; client still clears local session
    }
  }

  /// Revoke all active sessions via POST /auth/logout-all
  Future<void> logoutAll() async {
    try {
      await client.post(
        '/auth/logout-all',
        requiresAuth: true,
      );
    } catch (_) {
      // Best-effort remote revocation
    }
  }

  /// Fetch authenticated user and shop profile via GET /auth/me
  Future<Map<String, dynamic>> getCurrentUser() async {
    final response = await client.get(
      '/auth/me',
      requiresAuth: true,
    );
    return response as Map<String, dynamic>;
  }

  /// Check server health via GET /health
  Future<bool> checkHealth() async {
    try {
      final response = await client.get(
        '/health',
        requiresAuth: false,
      );
      if (response is Map<String, dynamic>) {
        return response['status'] == 'UP';
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Check system readiness via GET /ready
  Future<bool> checkReadiness() async {
    try {
      final response = await client.get(
        '/ready',
        requiresAuth: false,
      );
      if (response is Map<String, dynamic>) {
        return response['status'] == 'READY';
      }
      return false;
    } catch (_) {
      return false;
    }
  }
}
