import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:optical_shop/app/router.dart';
import 'package:optical_shop/core/network/api_client.dart';
import 'package:optical_shop/core/network/api_exceptions.dart';
import 'package:optical_shop/core/services/firebase_auth_service.dart';

import 'package:optical_shop/core/storage/secure_storage_service.dart';
import 'package:optical_shop/features/auth/data/auth_api_service.dart';
import 'package:optical_shop/features/auth/data/auth_repository.dart';
import 'package:optical_shop/features/auth/domain/auth_session.dart';
import 'package:optical_shop/features/auth/presentation/access_denied_screen.dart';
import 'package:optical_shop/features/auth/presentation/auth_controller.dart';
import 'package:optical_shop/features/auth/presentation/login_screen.dart';

// Test doubles / Mocks

class MockFirebaseAuthService implements IFirebaseAuthService {
  String? mockIdToken = 'mock_firebase_id_token_123';
  bool userCancelled = false;
  bool shouldThrow = false;
  bool throwConfigError = false;
  bool signedOutCalled = false;


  @override
  bool isFirebaseAvailable = true;

  @override
  String? currentFirebaseUid = 'mock_uid_123';

  @override
  String? currentEmail = 'user@example.com';

  @override
  Future<void> initialize() async {}

  @override
  Future<String?> signInWithGoogle() async {
    if (throwConfigError) {
      throw const FirebaseConfigException('Firebase configuration is missing or incomplete for optical-shop-57487.');
    }
    if (shouldThrow) {
      throw Exception('Simulated Google Sign-In failure');
    }
    if (userCancelled) {
      return null;
    }
    return mockIdToken;
  }

  @override
  Future<Map<String, String>?> registerWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    if (shouldThrow) {
      throw Exception('Simulated Firebase registration failure');
    }
    return {'uid': currentFirebaseUid ?? 'mock_uid_123', 'idToken': mockIdToken ?? 'mock_token'};
  }

  @override
  Future<void> signOut() async {
    signedOutCalled = true;
  }
}

class FakeAuthApiService extends AuthApiService {
  AuthSession? mockSessionToReturn;
  ApiException? exceptionToThrow;

  FakeAuthApiService() : super(client: ApiClient());

  @override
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
    if (exceptionToThrow != null) {
      throw exceptionToThrow!;
    }
    return mockSessionToReturn!;
  }

  @override
  Future<AuthSession> loginWithFirebase({required String idToken}) async {
    if (exceptionToThrow != null) {
      throw exceptionToThrow!;
    }
    return mockSessionToReturn!;
  }

  @override
  Future<void> logout({String? refreshToken}) async {}
}

void main() {
  late InMemorySecureStorageService mockStorage;
  late MockFirebaseAuthService mockFirebase;
  late FakeAuthApiService fakeApiService;
  late AuthRepository repository;
  late AuthSession dummySession;

  setUp(() {
    mockStorage = InMemorySecureStorageService();
    mockFirebase = MockFirebaseAuthService();
    fakeApiService = FakeAuthApiService();

    repository = AuthRepository(
      apiService: fakeApiService,
      storageService: mockStorage,
      firebaseAuthService: mockFirebase,
    );

    dummySession = const AuthSession(
      tokens: AuthTokens(
        accessToken: 'mock_jwt_access',
        refreshToken: 'mock_jwt_refresh',
        expiresIn: 900,
      ),
      user: AuthUser(
        id: 'user_1',
        name: 'Jane Doe',
        email: 'jane@opticshop.com',
        role: 'owner',
      ),
      shop: AuthShop(
        id: 'shop_1',
        name: 'Optic Craft',
        currency: 'USD',
      ),
    );
  });


  group('AuthController Firebase Google Sign-In Flows', () {
    test('Successful Google Sign-In authenticates user and saves tokens', () async {
      fakeApiService.mockSessionToReturn = dummySession;

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);

      final result = await controller.signInWithGoogle();

      expect(result, isTrue);
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.isAuthenticated, isTrue);
      expect(state.session?.user.email, 'jane@opticshop.com');
      expect(await mockStorage.getAccessToken(), 'mock_jwt_access');
    });


    test('User cancellation restores unauthenticated state gracefully', () async {
      mockFirebase.userCancelled = true;

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);

      final result = await controller.signInWithGoogle();

      expect(result, isFalse);
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.isAuthenticated, isFalse);
      expect(state.errorMessage, isNull);
    });

    test('Unauthorized Google account transitions to unauthorizedAccount status', () async {
      fakeApiService.exceptionToThrow = ApiException(
        statusCode: 403,
        code: 'ACCOUNT_NOT_PROVISIONED',
        message: 'Your Google account is not authorized for this shop.',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);

      final result = await controller.signInWithGoogle();

      expect(result, isFalse);
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthorizedAccount);
      expect(state.isUnauthorizedAccount, isTrue);
      expect(state.errorMessage, contains('not authorized'));
    });

    test('Deactivated account is rejected with error message', () async {
      fakeApiService.exceptionToThrow = ApiException(
        statusCode: 403,
        code: 'ACCOUNT_DEACTIVATED',
        message: 'Your account has been deactivated.',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);

      final result = await controller.signInWithGoogle();

      expect(result, isFalse);
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthorizedAccount);
      expect(state.errorMessage, contains('deactivated'));
    });

    test('Network failure sets networkError status', () async {
      fakeApiService.exceptionToThrow = ApiException.networkError('Connection refused');

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);

      final result = await controller.signInWithGoogle();

      expect(result, isFalse);
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.networkError);
      expect(state.hasNetworkError, isTrue);
    });

    test('Firebase configuration failure gracefully updates state with error message without crashing provider', () async {
      mockFirebase.throwConfigError = true;

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);
      final result = await controller.signInWithGoogle();

      expect(result, isFalse);
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.errorMessage, contains('Firebase configuration is missing'));
    });

    test('Concurrent Google sign-in attempts are ignored when already authenticating', () async {
      fakeApiService.mockSessionToReturn = dummySession;
      mockFirebase.throwConfigError = false;

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);
      final future1 = controller.signInWithGoogle();
      final result2 = await controller.signInWithGoogle();

      expect(result2, isFalse);
      final result1 = await future1;
      expect(result1, isTrue);
    });

    test('Logout clears local session and invokes Firebase signOut', () async {
      await mockStorage.saveTokens(accessToken: 'token', refreshToken: 'refresh');

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);
      await controller.logout();

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(await mockStorage.getAccessToken(), isNull);
      expect(mockFirebase.signedOutCalled, isTrue);
    });
  });

  group('AuthController Registration Flows', () {
    test('Successful registration creates account, authenticates user, and saves tokens', () async {
      fakeApiService.mockSessionToReturn = dummySession;

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);
      final success = await controller.register(
        fullName: 'Jane Doe',
        shopName: 'Optic Craft',
        email: 'jane@opticshop.com',
        password: 'Password123!',
        mobile: '+15551234567',
      );

      expect(success, isTrue);
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.session, equals(dummySession));
      expect(await mockStorage.getAccessToken(), 'mock_jwt_access');
    });

    test('Registration failure with duplicate email updates state with error message', () async {
      fakeApiService.exceptionToThrow = const ApiException(
        message: 'An account with this email address already exists. Please sign in instead.',
        statusCode: 409,
        code: 'EMAIL_EXISTS',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);
      final success = await controller.register(
        fullName: 'Jane Doe',
        shopName: 'Optic Craft',
        email: 'jane@opticshop.com',
        password: 'Password123!',
      );

      expect(success, isFalse);
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.errorMessage, contains('already exists'));
    });
  });

  group('AuthGuard Navigation Routing', () {
    testWidgets('Signed-out user displays LoginScreen', (tester) async {
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _FakeStateNotifier(
              const AuthState(status: AuthStatus.unauthenticated),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            onGenerateRoute: AppRouter.onGenerateRoute,
            home: AuthGuard(child: Text('Protected Dashboard')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Protected Dashboard'), findsNothing);
    });


    testWidgets('Unauthorized Google account displays AccessDeniedScreen', (tester) async {
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _FakeStateNotifier(
              const AuthState(
                status: AuthStatus.unauthorizedAccount,
                errorMessage: 'Your Google account is not authorized.',
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: AuthGuard(child: Text('Protected Dashboard')),
          ),
        ),
      );

      expect(find.byType(AccessDeniedScreen), findsOneWidget);
      expect(find.text('Access Denied'), findsOneWidget);
      expect(find.text('Protected Dashboard'), findsNothing);
    });

    testWidgets('Authenticated user displays protected child view', (tester) async {
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _FakeStateNotifier(
              AuthState(
                status: AuthStatus.authenticated,
                session: dummySession,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: AuthGuard(child: Text('Protected Dashboard')),
          ),
        ),
      );

      expect(find.text('Protected Dashboard'), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
    });
  });
}

class _FakeStateNotifier extends AuthController {
  final AuthState _initial;
  _FakeStateNotifier(this._initial);

  @override
  AuthState build() => _initial;
}
