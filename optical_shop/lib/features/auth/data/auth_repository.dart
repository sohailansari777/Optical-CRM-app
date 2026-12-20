import '../../../core/network/api_exceptions.dart';
import '../../../core/services/firebase_auth_service.dart';
import '../../../core/services/google_auth_service.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../domain/auth_session.dart';
import 'auth_api_service.dart';

/// High-level authentication repository coordinating secure storage, Google OAuth, Firebase, and backend API calls.
class AuthRepository {
  final AuthApiService apiService;
  final ISecureStorageService storageService;
  final IFirebaseAuthService firebaseAuthService;
  final IGoogleAuthService googleAuthService;

  AuthRepository({
    required this.apiService,
    required this.storageService,
    IFirebaseAuthService? firebaseAuthService,
    IGoogleAuthService? googleAuthService,
  })  : firebaseAuthService = firebaseAuthService ?? FirebaseAuthService(),
        googleAuthService = googleAuthService ?? DirectGoogleAuthService() {
    // Wire up refresh callback into apiService's client cleanly without circular Riverpod provider dependency
    apiService.client.setTokenRefresher(() async {
      final refreshToken = await storageService.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) return false;
      try {
        final freshTokens = await apiService.refresh(refreshToken: refreshToken);
        await storageService.saveTokens(
          accessToken: freshTokens.accessToken,
          refreshToken: freshTokens.refreshToken,
        );
        return true;
      } catch (_) {
        await storageService.clearAll();
        return false;
      }
    });
  }

  Future<void> _persistSession(AuthSession session) async {
    await storageService.saveTokens(
      accessToken: session.tokens.accessToken,
      refreshToken: session.tokens.refreshToken,
    );
    await storageService.saveUserData(session.toJson());
  }

  /// Log in with credentials and securely persist tokens
  Future<AuthSession> login({
    required String email,
    required String password,
    String? cfTurnstileToken,
  }) async {
    final session = await apiService.login(
      email: email,
      password: password,
      cfTurnstileToken: cfTurnstileToken,
    );
    await _persistSession(session);
    return session;
  }

  /// Register a new shop and owner account
  Future<AuthSession> register({
    required String fullName,
    required String shopName,
    required String email,
    required String password,
    String? mobile,
    String? cfTurnstileToken,
  }) async {
    String? idToken;
    String? firebaseUid;

    // Attempt optional Firebase registration only when Firebase is available
    if (firebaseAuthService.isFirebaseAvailable) {
      try {
        final firebaseResult = await firebaseAuthService.registerWithEmailAndPassword(
          email: email,
          password: password,
        );
        if (firebaseResult != null) {
          idToken = firebaseResult['idToken'];
          firebaseUid = firebaseResult['uid'];
        }
      } catch (e) {
        if (e is ApiException) rethrow;
      }
    }

    final session = await apiService.register(
      fullName: fullName,
      shopName: shopName,
      email: email,
      password: password,
      mobile: mobile,
      idToken: idToken,
      firebaseUid: firebaseUid,
      cfTurnstileToken: cfTurnstileToken,
    );

    await _persistSession(session);
    return session;
  }

  /// Authenticate with Google.
  /// - Uses Firebase Google Sign-In when Firebase is configured/available.
  /// - Otherwise uses free Direct Google OAuth 2.0 via POST /auth/google (no Firebase needed).
  Future<AuthSession?> signInWithGoogle({String? cfTurnstileToken}) async {
    if (firebaseAuthService.isFirebaseAvailable) {
      final idToken = await firebaseAuthService.signInWithGoogle();
      if (idToken == null || idToken.isEmpty) {
        return null;
      }
      final session = await apiService.loginWithFirebase(idToken: idToken);
      await _persistSession(session);
      return session;
    }

    final credential = await googleAuthService.signIn();
    if (credential == null || !credential.hasAnyToken) {
      return null;
    }

    final session = await apiService.loginWithGoogle(
      idToken: credential.idToken,
      accessToken: credential.accessToken,
      cfTurnstileToken: cfTurnstileToken,
    );
    await _persistSession(session);
    return session;
  }

  /// Request a password reset OTP email
  Future<String> requestPasswordReset({
    required String email,
    String? cfTurnstileToken,
  }) {
    return apiService.requestPasswordReset(
      email: email,
      cfTurnstileToken: cfTurnstileToken,
    );
  }

  /// Verify a 6-digit password reset OTP
  Future<bool> verifyResetOtp({
    required String email,
    required String otp,
  }) {
    return apiService.verifyResetOtp(email: email, otp: otp);
  }

  /// Reset password with verified OTP
  Future<String> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
    String? cfTurnstileToken,
  }) {
    return apiService.resetPassword(
      email: email,
      otp: otp,
      newPassword: newPassword,
      cfTurnstileToken: cfTurnstileToken,
    );
  }

  /// Validates existing session on app launch or attempts token refresh
  Future<AuthSession?> restoreOrRefreshSession() async {
    final refreshToken = await storageService.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      return null;
    }

    try {
      final freshTokens = await apiService.refresh(refreshToken: refreshToken);
      await storageService.saveTokens(
        accessToken: freshTokens.accessToken,
        refreshToken: freshTokens.refreshToken,
      );

      final userProfileData = await apiService.getCurrentUser();
      final userData = userProfileData['user'] as Map<String, dynamic>? ?? {};
      final shopData = userProfileData['shop'] as Map<String, dynamic>? ?? {};

      final session = AuthSession(
        tokens: freshTokens,
        user: AuthUser.fromJson(userData),
        shop: AuthShop.fromJson(shopData),
      );

      await storageService.saveUserData(session.toJson());
      return session;
    } on ApiException catch (e) {
      if (e.isNetworkError || e.statusCode == 408 || e.statusCode >= 500) {
        rethrow;
      }

      await storageService.clearAll();
      return null;
    } catch (_) {
      await storageService.clearAll();
      return null;
    }
  }

  /// Perform clean user logout and revoke session on backend, Google, and Firebase
  Future<void> logout() async {
    try {
      final refreshToken = await storageService.getRefreshToken();
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await apiService.logout(refreshToken: refreshToken);
      }
    } catch (_) {
      // Ignore network errors during logout
    } finally {
      try {
        await firebaseAuthService.signOut();
      } catch (_) {}
      try {
        await googleAuthService.signOut();
      } catch (_) {}
      await storageService.clearAll();
    }
  }

  /// Test connectivity to backend
  Future<bool> checkBackendConnection() async {
    return apiService.checkHealth();
  }
}
