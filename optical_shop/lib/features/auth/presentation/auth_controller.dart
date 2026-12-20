import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/services/firebase_auth_service.dart';
import '../../../core/services/google_auth_service.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../../../providers/app_state_provider.dart';
import '../data/auth_api_service.dart';
import '../data/auth_repository.dart';
import '../domain/auth_session.dart';

enum AuthStatus {
  initial,
  authenticating,
  authenticated,
  unauthenticated,
  unauthorizedAccount,
  networkError,
}

class AuthState {
  final AuthStatus status;
  final AuthSession? session;
  final String? errorMessage;
  final bool isRetrying;

  const AuthState({
    required this.status,
    this.session,
    this.errorMessage,
    this.isRetrying = false,
  });

  bool get isAuthenticated => status == AuthStatus.authenticated && session != null;
  bool get isAuthenticating => status == AuthStatus.authenticating;
  bool get isUnauthorizedAccount => status == AuthStatus.unauthorizedAccount;
  bool get hasNetworkError => status == AuthStatus.networkError;

  AuthState copyWith({
    AuthStatus? status,
    AuthSession? session,
    String? errorMessage,
    bool? isRetrying,
    bool clearError = false,
    bool clearSession = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      session: clearSession ? null : (session ?? this.session),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isRetrying: isRetrying ?? this.isRetrying,
    );
  }
}

// Global Dependency Providers (Linear dependency graph: Storage -> ApiClient -> ApiService -> Repository)
final secureStorageProvider = Provider<ISecureStorageService>((ref) {
  return SecureStorageService();
});

final firebaseAuthServiceProvider = Provider<IFirebaseAuthService>((ref) {
  return FirebaseAuthService();
});

final googleAuthServiceProvider = Provider<IGoogleAuthService>((ref) {
  return DirectGoogleAuthService();
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(secureStorageProvider);
  return ApiClient(
    tokenProvider: () => storage.getAccessToken(),
    onUnauthorized: () async {
      await ref.read(authControllerProvider.notifier).logout();
    },
  );
});

final authApiClientProvider = Provider<ApiClient>((ref) {
  if (AppConfig.authBaseUrl == AppConfig.apiBaseUrl) {
    return ref.watch(apiClientProvider);
  }
  final storage = ref.watch(secureStorageProvider);
  return ApiClient(
    baseUrl: AppConfig.authBaseUrl,
    tokenProvider: () => storage.getAccessToken(),
    onUnauthorized: () async {
      await ref.read(authControllerProvider.notifier).logout();
    },
  );
});

final authApiServiceProvider = Provider<AuthApiService>((ref) {
  final client = ref.watch(authApiClientProvider);
  return AuthApiService(client: client);
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final apiService = ref.watch(authApiServiceProvider);
  final storage = ref.watch(secureStorageProvider);
  final firebaseAuth = ref.watch(firebaseAuthServiceProvider);
  final googleAuth = ref.watch(googleAuthServiceProvider);
  return AuthRepository(
    apiService: apiService,
    storageService: storage,
    firebaseAuthService: firebaseAuth,
    googleAuthService: googleAuth,
  );
});

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    return const AuthState(status: AuthStatus.initial);
  }

  AuthRepository get _repository => ref.read(authRepositoryProvider);

  /// Check whether an existing session exists in secure storage
  Future<void> checkInitialSession() async {
    state = state.copyWith(status: AuthStatus.authenticating, clearError: true);

    try {
      final session = await _repository.restoreOrRefreshSession();
      if (session != null) {
        _syncAppStateWithSession(session);
        state = state.copyWith(
          status: AuthStatus.authenticated,
          session: session,
          clearError: true,
        );
      } else {
        state = state.copyWith(
          status: AuthStatus.unauthenticated,
          clearSession: true,
          clearError: true,
        );
      }
    } on ApiException catch (e) {
      if (e.isNetworkError || e.statusCode == 408 || e.statusCode >= 500) {
        state = state.copyWith(
          status: AuthStatus.networkError,
          errorMessage: e.message,
        );
      } else {
        state = state.copyWith(
          status: AuthStatus.unauthenticated,
          clearSession: true,
        );
      }
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        clearSession: true,
      );
    }
  }

  /// Perform login submission with email and password
  Future<bool> login({
    required String email,
    required String password,
    String? cfTurnstileToken,
  }) async {
    state = state.copyWith(
      status: AuthStatus.authenticating,
      clearError: true,
    );

    try {
      final session = await _repository.login(
        email: email,
        password: password,
        cfTurnstileToken: cfTurnstileToken,
      );

      _syncAppStateWithSession(session);

      state = state.copyWith(
        status: AuthStatus.authenticated,
        session: session,
        clearError: true,
      );
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        errorMessage: e.message,
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        errorMessage: 'An unexpected error occurred: $e',
      );
      return false;
    }
  }

  /// Perform account registration submission with email, password, and shop details
  Future<bool> register({
    required String fullName,
    required String shopName,
    required String email,
    required String password,
    String? mobile,
    String? cfTurnstileToken,
  }) async {
    state = state.copyWith(
      status: AuthStatus.authenticating,
      clearError: true,
    );

    try {
      final session = await _repository.register(
        fullName: fullName,
        shopName: shopName,
        email: email,
        password: password,
        mobile: mobile,
        cfTurnstileToken: cfTurnstileToken,
      );

      _syncAppStateWithSession(session);

      state = state.copyWith(
        status: AuthStatus.authenticated,
        session: session,
        clearError: true,
      );
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        errorMessage: e.message,
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        errorMessage: 'An unexpected error occurred during registration: $e',
      );
      return false;
    }
  }

  /// Perform Google Sign-In (Direct free Google OAuth 2.0 or Firebase when configured)
  Future<bool> signInWithGoogle({String? cfTurnstileToken}) async {
    if (state.isAuthenticating) {
      return false;
    }

    state = state.copyWith(
      status: AuthStatus.authenticating,
      clearError: true,
    );

    try {
      final session = await _repository.signInWithGoogle(
        cfTurnstileToken: cfTurnstileToken,
      );

      if (session == null) {
        state = state.copyWith(
          status: AuthStatus.unauthenticated,
          clearError: true,
        );
        return false;
      }

      _syncAppStateWithSession(session);

      state = state.copyWith(
        status: AuthStatus.authenticated,
        session: session,
        clearError: true,
      );
      return true;
    } on ApiException catch (e) {
      if (e.code == 'ACCOUNT_NOT_PROVISIONED' || e.statusCode == 403) {
        state = state.copyWith(
          status: AuthStatus.unauthorizedAccount,
          errorMessage: e.message,
        );
      } else if (e.isNetworkError || e.statusCode == 408 || e.statusCode >= 500) {
        state = state.copyWith(
          status: AuthStatus.networkError,
          errorMessage: e.message,
        );
      } else {
        state = state.copyWith(
          status: AuthStatus.unauthenticated,
          errorMessage: e.message,
        );
      }
      return false;
    } on FirebaseConfigException catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        errorMessage: e.message,
      );
      return false;
    } on GoogleAuthConfigException catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        errorMessage: e.message,
      );
      return false;
    } catch (e) {
      final message = e.toString().replaceFirst('Exception: ', '');
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        errorMessage: message,
      );
      return false;
    }
  }

  /// Request a 6-digit password reset code sent via Gmail SMTP
  Future<String?> requestPasswordReset({
    required String email,
    String? cfTurnstileToken,
  }) async {
    state = state.copyWith(clearError: true);
    try {
      return await _repository.requestPasswordReset(
        email: email,
        cfTurnstileToken: cfTurnstileToken,
      );
    } on ApiException catch (e) {
      state = state.copyWith(errorMessage: e.message);
      return null;
    } catch (e) {
      state = state.copyWith(errorMessage: 'Unable to send reset code: $e');
      return null;
    }
  }

  /// Complete password reset using 6-digit OTP
  Future<String?> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
    String? cfTurnstileToken,
  }) async {
    state = state.copyWith(clearError: true);
    try {
      return await _repository.resetPassword(
        email: email,
        otp: otp,
        newPassword: newPassword,
        cfTurnstileToken: cfTurnstileToken,
      );
    } on ApiException catch (e) {
      state = state.copyWith(errorMessage: e.message);
      return null;
    } catch (e) {
      state = state.copyWith(errorMessage: 'Unable to reset password: $e');
      return null;
    }
  }

  /// Revoke session and log out
  Future<void> logout() async {
    state = state.copyWith(status: AuthStatus.authenticating);
    try {
      await _repository.logout();
    } finally {
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  /// Retry session check when server was unreachable
  Future<void> retrySessionCheck() async {
    state = state.copyWith(isRetrying: true);
    await checkInitialSession();
    state = state.copyWith(isRetrying: false);
  }

  /// Synchronize appStateProvider with logged-in user and shop
  void _syncAppStateWithSession(AuthSession session) {
    try {
      final appNotifier = ref.read(appStateProvider.notifier);
      final user = session.user.toUserModel(session.shop.id);
      final shop = session.shop.toShopProfileModel(ownerName: session.user.name);

      appNotifier.clearDataForNewSession();
      appNotifier.updateShopProfile(shop);
      appNotifier.setCurrentUser(user);

      final client = ref.read(apiClientProvider);
      appNotifier.loadShopDataFromBackend(client);
    } catch (_) {
      // App state sync fallback
    }
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);
