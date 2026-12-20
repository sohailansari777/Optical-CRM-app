import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:optical_shop/core/network/api_client.dart';
import 'package:optical_shop/data/models/user_model.dart';
import 'package:optical_shop/features/ai_assistant/ai_assistant_screen.dart';
import 'package:optical_shop/features/ai_assistant/ai_settings_card.dart';
import 'package:optical_shop/features/auth/presentation/auth_controller.dart';
import 'package:optical_shop/providers/app_state_provider.dart';

class _FakeAiApiClient extends ApiClient {
  bool configured;
  String source;
  String model;
  String maskedKey;
  Map<String, dynamic>? lastPutBody;
  Map<String, dynamic>? lastChatBody;

  _FakeAiApiClient({
    this.configured = false,
    this.source = 'none',
  })  : model = 'gemini-3.5-flash-lite',
        maskedKey = '',
        super(
          tokenProvider: () async => 'test_token',
          onUnauthorized: () async {},
        );

  Map<String, dynamic> _configData() => {
        'configured': configured,
        'source': source,
        'model': model,
        'maskedKey': maskedKey,
        'availableModels': [
          'gemini-3.5-flash-lite',
          'gemini-3.5-flash',
          'gemini-3.0-flash',
          'gemini-2.5-flash-lite',
        ],
      };

  @override
  Future<dynamic> get(String path, {Map<String, String>? headers, bool requiresAuth = true}) async {
    if (path == '/ai/config') {
      return {'success': true, 'data': _configData()};
    }
    return {'success': true, 'data': {}};
  }

  @override
  Future<dynamic> put(String path, {dynamic body, Map<String, String>? headers, bool requiresAuth = true}) async {
    if (path == '/ai/config') {
      lastPutBody = Map<String, dynamic>.from(body as Map);
      configured = true;
      source = 'shop';
      model = lastPutBody?['model']?.toString() ?? model;
      final key = lastPutBody?['apiKey']?.toString() ?? '';
      if (key.length > 8) {
        maskedKey = '${key.substring(0, 4)}...${key.substring(key.length - 4)}';
      }
      return {'success': true, 'data': _configData()};
    }
    return {'success': true, 'data': {}};
  }

  @override
  Future<dynamic> delete(String path, {Map<String, String>? headers, bool requiresAuth = true}) async {
    if (path == '/ai/config') {
      configured = false;
      source = 'none';
      maskedKey = '';
      return {'success': true, 'data': _configData()};
    }
    return {'success': true, 'data': {}};
  }

  @override
  Future<dynamic> post(String path, {dynamic body, Map<String, String>? headers, bool requiresAuth = true}) async {
    if (path == '/ai/chat') {
      lastChatBody = Map<String, dynamic>.from(body as Map);
      return {
        'success': true,
        'data': {
          'reply': 'Aaj ki sales ₹4,500 hai (2 orders).',
          'model': model,
          'source': source,
          'contextTags': ['summary', 'dues'],
          'usage': {'promptTokens': 120, 'outputTokens': 18, 'totalTokens': 138},
        },
      };
    }
    return {'success': true, 'data': {}};
  }
}

class _RoleNotifier extends AppStateNotifier {
  final UserModel user;
  _RoleNotifier(this.user);

  @override
  AppState build() => super.build().copyWith(currentUser: user);
}

void main() {
  testWidgets('AiAssistantScreen shows setup notice when unconfigured and sends low-token chat when configured', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final owner = UserModel(
      id: 'u_owner',
      shopId: 's_1',
      name: 'Owner',
      email: 'owner@shop.com',
      phone: '9999999999',
      role: UserRole.owner,
    );
    expect(owner.canAccess('ai_assistant'), isTrue);

    final fakeApi = _FakeAiApiClient(configured: false, source: 'none');
    String? navigatedTo;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(fakeApi),
          appStateProvider.overrideWith(() => _RoleNotifier(owner)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: AiAssistantScreen(onNavigate: (k) => navigatedTo = k),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Not Configured'), findsOneWidget);
    expect(find.text('Open Settings'), findsOneWidget);
    await tester.tap(find.text('Open Settings'));
    expect(navigatedTo, 'settings');

    // Now test quick prompt sending & token badge display
    await tester.tap(find.text('Aaj ki total sales aur collection kitni hai?'));
    await tester.pumpAndSettle();

    expect(fakeApi.lastChatBody?['message'], 'Aaj ki total sales aur collection kitni hai?');
    expect(find.text('Aaj ki sales ₹4,500 hai (2 orders).'), findsOneWidget);
    expect(find.text('138 tokens • summary, dues'), findsOneWidget);
  });

  testWidgets('AiSettingsCard allows Owner to save and remove custom Gemini API key', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final owner = UserModel(
      id: 'u_owner',
      shopId: 's_1',
      name: 'Owner',
      email: 'owner@shop.com',
      phone: '9999999999',
      role: UserRole.owner,
    );
    final fakeApi = _FakeAiApiClient(configured: false, source: 'none');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(fakeApi),
          appStateProvider.overrideWith(() => _RoleNotifier(owner)),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: AiSettingsCard()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('5. AI ASSISTANT (GEMINI API)'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'AIzaSyFakeTestKey123456');
    await tester.tap(find.text('Save AI Settings'));
    await tester.pumpAndSettle();

    expect(fakeApi.lastPutBody?['apiKey'], 'AIzaSyFakeTestKey123456');
    expect(find.textContaining('Custom Shop Key Active • AIza...3456'), findsOneWidget);
    expect(find.text('Remove Custom Key'), findsOneWidget);

    await tester.tap(find.text('Remove Custom Key'));
    await tester.pumpAndSettle();
    expect(find.text('Not Configured'), findsOneWidget);
  });
}
