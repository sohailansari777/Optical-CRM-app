import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:optical_shop/app/app_shell.dart';
import 'package:optical_shop/app/router.dart';
import 'package:optical_shop/core/network/api_client.dart';
import 'package:optical_shop/core/network/api_exceptions.dart';
import 'package:optical_shop/data/models/user_model.dart';
import 'package:optical_shop/features/auth/presentation/auth_controller.dart';
import 'package:optical_shop/features/auth/presentation/login_screen.dart';
import 'package:optical_shop/features/staff/staff_screen.dart';
import 'package:optical_shop/providers/app_state_provider.dart';

class _FakeStaffApiClient extends ApiClient {
  _FakeStaffApiClient()
      : super(
          tokenProvider: () async => 'test_access_token',
          onUnauthorized: () async {},
        );

  final List<Map<String, dynamic>> users = [
    {
      'id': 'u_owner_1',
      'name': 'Sohail',
      'email': 'sohail7277559@gmail.com',
      'mobile': '9876543210',
      'role': 'owner',
      'isActive': true,
      'emailVerified': true,
    },
  ];

  Map<String, dynamic>? lastPostBody;
  Map<String, dynamic>? lastPatchBody;
  String? lastPatchPath;
  final Map<String, String> _issuedTokens = {};

  @override
  Future<dynamic> get(
    String path, {
    Map<String, String>? headers,
    bool requiresAuth = true,
  }) async {
    if (path == '/users') {
      return {'success': true, 'data': users};
    }
    if (path == '/shops/public-branding') {
      return {'success': true, 'data': {'shopName': 'OptiManager'}};
    }
    return {'success': true, 'data': {}};
  }

  @override
  Future<dynamic> post(
    String path, {
    dynamic body,
    Map<String, String>? headers,
    bool requiresAuth = true,
  }) async {
    final map = Map<String, dynamic>.from(body as Map);
    if (path == '/users/send-email-otp') {
      final email = (map['email'] ?? '').toString().toLowerCase();
      if (email.endsWith('.invalid')) {
        throw ApiException(
          message: 'Email domain cannot receive emails.',
          statusCode: 400,
          code: 'INVALID_EMAIL_DOMAIN',
        );
      }
      return {
        'success': true,
        'data': {
          'email': email,
          'delivered': true,
          'mode': 'smtp',
          'expiresInMinutes': 10,
        },
      };
    }
    if (path == '/users/verify-email-otp') {
      final email = (map['email'] ?? '').toString().toLowerCase();
      final otp = (map['otp'] ?? '').toString();
      if (otp != '654321') {
        throw ApiException(
          message: 'Invalid verification code.',
          statusCode: 400,
          code: 'INVALID_EMAIL_OTP',
        );
      }
      final token = 'tok_$email';
      _issuedTokens[email] = token;
      return {
        'success': true,
        'data': {
          'verified': true,
          'email': email,
          'verificationToken': token,
        },
      };
    }
    if (path == '/users') {
      lastPostBody = map;
      final email = (map['email'] ?? '').toString().toLowerCase();
      final expectedToken = _issuedTokens[email];
      final verified = map['emailVerificationToken'] == expectedToken && expectedToken != null;
      final created = {
        'id': 'u_new_${users.length + 1}',
        'name': map['name'],
        'email': email,
        'mobile': map['mobile'] ?? '',
        'role': map['role'],
        'isActive': true,
        'emailVerified': verified,
      };
      users.insert(0, created);
      return {'success': true, 'data': created};
    }
    return {'success': true, 'data': {}};
  }

  @override
  Future<dynamic> patch(
    String path, {
    dynamic body,
    Map<String, String>? headers,
    bool requiresAuth = true,
  }) async {
    lastPatchPath = path;
    lastPatchBody = Map<String, dynamic>.from(body as Map);
    final id = path.split('/')[2];
    for (final u in users) {
      if (u['id'] == id) {
        u['isActive'] = lastPatchBody!['isActive'];
        return {'success': true, 'data': u};
      }
    }
    return {'success': true, 'data': {}};
  }
}

class _RoleAppStateNotifier extends AppStateNotifier {
  final UserModel user;

  _RoleAppStateNotifier(this.user);

  @override
  AppState build() {
    final base = super.build();
    return base.copyWith(currentUser: user);
  }
}

void main() {
  group('Owner Google / Staff & Manager Email Auth & Team Management Tests', () {
    testWidgets('1. LoginScreen removes public registration link and renders Google + Staff/Manager email login', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeApi = _FakeStaffApiClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(fakeApi),
          ],
          child: const MaterialApp(
            home: LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Staff & Manager email login'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text('Forgot Password?'), findsOneWidget);

      // Register option must not exist anywhere on LoginScreen
      expect(find.text('Register Now'), findsNothing);
      expect(find.text("Don't have an account?"), findsNothing);
    });

    testWidgets('2. AppRoutes.register resolves cleanly to LoginScreen instead of RegisterScreen', (tester) async {
      final fakeApi = _FakeStaffApiClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(fakeApi),
          ],
          child: MaterialApp(
            initialRoute: AppRoutes.register,
            onGenerateInitialRoutes: (initialRoute) => [
              AppRouter.onGenerateRoute(RouteSettings(name: initialRoute)),
            ],
            onGenerateRoute: AppRouter.onGenerateRoute,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Register Now'), findsNothing);
    });

    testWidgets('3. Owner can create Staff and Manager accounts and deactivate Staff in StaffScreen', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeApi = _FakeStaffApiClient();
      final ownerUser = UserModel(
        id: 'u_owner_1',
        shopId: 'shop_1',
        name: 'Sohail',
        email: 'sohail7277559@gmail.com',
        phone: '9876543210',
        role: UserRole.owner,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(fakeApi),
            appStateProvider.overrideWith(() => _RoleAppStateNotifier(ownerUser)),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: StaffScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Staff & Manager Access'), findsOneWidget);
      expect(find.text('Sohail'), findsOneWidget);

      // 1. Add Manager (with Email OTP Verification)
      await tester.tap(find.text('Add Staff / Manager'));
      await tester.pumpAndSettle();

      // Create Account must remain disabled before email is OTP-verified
      var createBtn = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Create Account'),
      );
      expect(createBtn.onPressed, isNull);

      await tester.enterText(find.widgetWithText(TextFormField, 'Full Name *'), 'Asha Manager');
      await tester.enterText(find.widgetWithText(TextFormField, 'Login Email *'), 'asha.mgr@shop.com');
      await tester.tap(find.widgetWithText(OutlinedButton, 'Send OTP'));
      await tester.pumpAndSettle();

      expect(find.textContaining('6-digit verification OTP sent to asha.mgr@shop.com'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, '6-Digit Email OTP *'), '654321');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Verify OTP'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Email verified (asha.mgr@shop.com)'), findsOneWidget);
      createBtn = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Create Account'),
      );
      expect(createBtn.onPressed, isNotNull);

      await tester.enterText(find.widgetWithText(TextFormField, 'Mobile Number (Optional)'), '9811122233');

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Manager — Operations').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'Login Password *'), 'Manager123!');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
      await tester.pumpAndSettle();

      expect(fakeApi.lastPostBody?['role'], 'manager');
      expect(fakeApi.lastPostBody?['email'], 'asha.mgr@shop.com');
      expect(fakeApi.lastPostBody?['emailVerificationToken'], 'tok_asha.mgr@shop.com');
      expect(find.text('Asha Manager'), findsOneWidget);

      // 2. Add Staff (with Email OTP Verification + email edit resets verification)
      await tester.tap(find.text('Add Staff / Manager'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'Full Name *'), 'Vikram Staff');
      await tester.enterText(find.widgetWithText(TextFormField, 'Login Email *'), 'vikram.staff@shop.com');
      await tester.tap(find.widgetWithText(OutlinedButton, 'Send OTP'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, '6-Digit Email OTP *'), '654321');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Verify OTP'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'Login Password *'), 'Staff123!');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
      await tester.pumpAndSettle();

      expect(fakeApi.lastPostBody?['role'], 'staff');
      expect(fakeApi.lastPostBody?['emailVerificationToken'], 'tok_vikram.staff@shop.com');
      expect(find.text('Vikram Staff'), findsOneWidget);
      expect(find.text('VERIFIED'), findsWidgets);

      // 3. Owner toggles Vikram Staff active Switch -> PATCH /users/.../status
      final switches = find.byType(Switch);
      expect(switches, findsNWidgets(2)); // Asha & Vikram (not self Owner)
      await tester.tap(switches.first);
      await tester.pumpAndSettle();

      expect(fakeApi.lastPatchPath, '/users/u_new_3/status');
      expect(fakeApi.lastPatchBody?['isActive'], false);
      expect(find.text('DISABLED'), findsOneWidget);
    });

    testWidgets('4. Staff user lands on Customers tab with read-only Staff badge and restricted sections locked', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final staffUser = UserModel(
        id: 'u_staff_1',
        shopId: 'shop_1',
        name: 'Vikram Staff',
        email: 'vikram.staff@shop.com',
        phone: '9876540000',
        role: UserRole.staff,
      );

      expect(staffUser.canAccess('customers'), isTrue);
      expect(staffUser.canAccess('sales'), isTrue);
      expect(staffUser.canAccess('frames'), isTrue);
      expect(staffUser.canAccess('lenses'), isTrue);
      expect(staffUser.canAccess('invoices'), isTrue);
      expect(staffUser.canAccess('dashboard'), isFalse);
      expect(staffUser.canAccess('staff'), isFalse);
      expect(staffUser.canAccess('settings'), isFalse);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStateProvider.overrideWith(() => _RoleAppStateNotifier(staffUser)),
          ],
          child: const MaterialApp(
            home: AppShell(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Staff lands on Customers (not Dashboard) and cannot switch role in TopHeader
      expect(find.text('Customer profiles, prescriptions, and order history'), findsOneWidget);
      expect(find.byType(DropdownButton<UserRole>), findsNothing);
      expect(find.text('Staff'), findsOneWidget);
    });
  });
}
