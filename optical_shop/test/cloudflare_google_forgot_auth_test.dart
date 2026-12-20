import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:optical_shop/core/network/api_client.dart';
import 'package:optical_shop/core/services/firebase_auth_service.dart';
import 'package:optical_shop/core/services/google_auth_service.dart';
import 'package:optical_shop/core/storage/secure_storage_service.dart';
import 'package:optical_shop/features/auth/data/auth_api_service.dart';
import 'package:optical_shop/features/auth/data/auth_repository.dart';
import 'package:optical_shop/features/auth/domain/auth_session.dart';
import 'package:optical_shop/features/auth/presentation/auth_controller.dart';
import 'package:optical_shop/features/auth/presentation/forgot_password_screen.dart';

class _UnavailableFirebaseService implements IFirebaseAuthService {
  @override
  bool get isFirebaseAvailable => false;

  @override
  String? get currentFirebaseUid => null;

  @override
  String? get currentEmail => null;

  @override
  Future<void> initialize() async {}

  @override
  Future<String?> signInWithGoogle() async => null;

  @override
  Future<Map<String, String>?> registerWithEmailAndPassword({
    required String email,
    required String password,
  }) async =>
      null;

  @override
  Future<void> signOut() async {}
}

class _MockDirectGoogleAuthService implements IGoogleAuthService {
  bool cancelled = false;
  bool signedOut = false;

  @override
  Future<GoogleOAuthCredential?> signIn() async {
    if (cancelled) return null;
    return const GoogleOAuthCredential(
      idToken: 'direct_google_id_token',
      accessToken: 'direct_google_access_token',
    );
  }

  @override
  Future<void> signOut() async {
    signedOut = true;
  }
}

class _InMemoryStorage implements ISecureStorageService {
  String? _access;
  String? _refresh;
  Map<String, dynamic>? _user;

  @override
  Future<void> saveTokens({required String accessToken, required String refreshToken}) async {
    _access = accessToken;
    _refresh = refreshToken;
  }

  @override
  Future<String?> getAccessToken() async => _access;

  @override
  Future<String?> getRefreshToken() async => _refresh;

  @override
  Future<void> saveAccessToken(String accessToken) async => _access = accessToken;

  @override
  Future<void> clearTokens() async {
    _access = null;
    _refresh = null;
  }

  @override
  Future<void> saveUserData(Map<String, dynamic> userData) async => _user = userData;

  @override
  Future<Map<String, dynamic>?> getUserData() async => _user;

  @override
  Future<void> clearAll() async {
    _access = null;
    _refresh = null;
    _user = null;
  }
}

class _FakeAuthApiService extends AuthApiService {
  AuthSession? sessionToReturn;
  bool directGoogleCalled = false;
  bool forgotPasswordCalled = false;
  bool resetPasswordCalled = false;
  String? lastTurnstileToken;

  _FakeAuthApiService() : super(client: ApiClient());

  @override
  Future<AuthSession> loginWithGoogle({
    String? idToken,
    String? accessToken,
    String? cfTurnstileToken,
  }) async {
    directGoogleCalled = true;
    lastTurnstileToken = cfTurnstileToken;
    return sessionToReturn!;
  }

  @override
  Future<String> requestPasswordReset({
    required String email,
    String? cfTurnstileToken,
  }) async {
    forgotPasswordCalled = true;
    lastTurnstileToken = cfTurnstileToken;
    return 'If an account with that email exists, a 6-digit password reset code has been sent.';
  }

  @override
  Future<String> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
    String? cfTurnstileToken,
  }) async {
    resetPasswordCalled = true;
    lastTurnstileToken = cfTurnstileToken;
    return 'Password has been reset successfully.';
  }
}

class _MissingClientIdGoogleSignIn extends GoogleSignIn {
  _MissingClientIdGoogleSignIn() : super();

  @override
  Future<GoogleSignInAccount?> signIn() async {
    throw PlatformException(
      code: 'channel-error',
      message: 'ClientID not set. Either set clientId or google-signin-client_id meta tag.',
    );
  }
}

void main() {
  late _InMemoryStorage storage;
  late _MockDirectGoogleAuthService directGoogle;
  late _FakeAuthApiService fakeApi;
  late AuthRepository repository;

  const sampleSession = AuthSession(
    tokens: AuthTokens(
      accessToken: 'direct_jwt_access',
      refreshToken: 'direct_jwt_refresh',
      expiresIn: 900,
    ),
    user: AuthUser(
      id: 'user_direct_1',
      name: 'Sohail',
      email: 'sohail@eyecon.in',
      role: 'owner',
    ),
    shop: AuthShop(
      id: 'shop_direct_1',
      name: 'EYE CON',
      currency: 'INR',
    ),
  );

  setUp(() {
    storage = _InMemoryStorage();
    directGoogle = _MockDirectGoogleAuthService();
    fakeApi = _FakeAuthApiService()..sessionToReturn = sampleSession;
    repository = AuthRepository(
      apiService: fakeApi,
      storageService: storage,
      firebaseAuthService: _UnavailableFirebaseService(),
      googleAuthService: directGoogle,
    );
  });

  test('Direct Google Sign-In works without Firebase and persists tokens', () async {
    final container = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    final ok = await container
        .read(authControllerProvider.notifier)
        .signInWithGoogle(cfTurnstileToken: 'cf_token_123');

    expect(ok, isTrue);
    expect(fakeApi.directGoogleCalled, isTrue);
    expect(fakeApi.lastTurnstileToken, 'cf_token_123');
    expect(container.read(authControllerProvider).isAuthenticated, isTrue);
    expect(await storage.getAccessToken(), 'direct_jwt_access');
  });

  test('Direct Google Sign-In cancellation leaves user unauthenticated without error', () async {
    directGoogle.cancelled = true;
    final container = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    final ok = await container.read(authControllerProvider.notifier).signInWithGoogle();

    expect(ok, isFalse);
    expect(fakeApi.directGoogleCalled, isFalse);
    expect(container.read(authControllerProvider).errorMessage, isNull);
  });

  testWidgets('ForgotPasswordScreen sends OTP and resets password', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(
          home: ForgotPasswordScreen(initialEmail: 'sohail@eyecon.in'),
        ),
      ),
    );

    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.text('Send Reset Code'), findsOneWidget);

    await tester.tap(find.text('Send Reset Code'));
    await tester.pumpAndSettle();

    expect(fakeApi.forgotPasswordCalled, isTrue);
    expect(find.text('Reset Your Password'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, '6-Digit Verification Code'), '123456');
    await tester.enterText(find.widgetWithText(TextFormField, 'New Password'), 'NewPass@123');
    await tester.enterText(find.widgetWithText(TextFormField, 'Confirm New Password'), 'NewPass@123');

    await tester.ensureVisible(find.text('Reset Password'));
    await tester.tap(find.text('Reset Password'));
    await tester.pumpAndSettle();

    expect(fakeApi.resetPasswordCalled, isTrue);
  });

  test('DirectGoogleAuthService converts missing ClientID error into GoogleAuthConfigException', () async {
    final service = DirectGoogleAuthService(googleSignIn: _MissingClientIdGoogleSignIn());
    await expectLater(
      service.signIn(),
      throwsA(isA<GoogleAuthConfigException>()),
    );
  });
}
