import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Centralized secure storage service interface for auth tokens and session state.
/// 
/// Uses platform-specific hardware-backed secure storage (Android Keystore, iOS Keychain).
/// Plain `SharedPreferences` is explicitly avoided for sensitive tokens.
/// User passwords must NEVER be saved or persisted.
abstract class ISecureStorageService {
  Future<void> saveTokens({required String accessToken, required String refreshToken});
  Future<String?> getAccessToken();
  Future<String?> getRefreshToken();
  Future<void> saveAccessToken(String accessToken);
  Future<void> clearTokens();
  Future<void> saveUserData(Map<String, dynamic> userData);
  Future<Map<String, dynamic>?> getUserData();
  Future<void> clearAll();
}

class SecureStorageService implements ISecureStorageService {
  final FlutterSecureStorage _storage;

  static const String _keyAccessToken = 'opti_access_token';
  static const String _keyRefreshToken = 'opti_refresh_token';
  static const String _keyUserData = 'opti_user_data';

  // In-memory cache for fast, non-blocking token reads during active sessions
  String? _inMemoryAccessToken;

  SecureStorageService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
              iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
            );

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    _inMemoryAccessToken = accessToken;
    await Future.wait([
      _storage.write(key: _keyAccessToken, value: accessToken),
      _storage.write(key: _keyRefreshToken, value: refreshToken),
    ]);
  }

  @override
  Future<String?> getAccessToken() async {
    if (_inMemoryAccessToken != null && _inMemoryAccessToken!.isNotEmpty) {
      return _inMemoryAccessToken;
    }
    _inMemoryAccessToken = await _storage.read(key: _keyAccessToken);
    return _inMemoryAccessToken;
  }

  @override
  Future<String?> getRefreshToken() async {
    return _storage.read(key: _keyRefreshToken);
  }

  @override
  Future<void> saveAccessToken(String accessToken) async {
    _inMemoryAccessToken = accessToken;
    await _storage.write(key: _keyAccessToken, value: accessToken);
  }

  @override
  Future<void> clearTokens() async {
    _inMemoryAccessToken = null;
    await Future.wait([
      _storage.delete(key: _keyAccessToken),
      _storage.delete(key: _keyRefreshToken),
    ]);
  }

  @override
  Future<void> saveUserData(Map<String, dynamic> userData) async {
    final encoded = jsonEncode(userData);
    await _storage.write(key: _keyUserData, value: encoded);
  }

  @override
  Future<Map<String, dynamic>?> getUserData() async {
    final raw = await _storage.read(key: _keyUserData);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clearAll() async {
    _inMemoryAccessToken = null;
    await _storage.deleteAll();
  }
}

/// In-memory implementation of [ISecureStorageService] for fast unit and widget testing.
class InMemorySecureStorageService implements ISecureStorageService {
  final Map<String, String> _data = {};
  String? _inMemoryAccessToken;

  @override
  Future<void> saveTokens({required String accessToken, required String refreshToken}) async {
    _inMemoryAccessToken = accessToken;
    _data['opti_access_token'] = accessToken;
    _data['opti_refresh_token'] = refreshToken;
  }

  @override
  Future<String?> getAccessToken() async {
    return _inMemoryAccessToken ?? _data['opti_access_token'];
  }

  @override
  Future<String?> getRefreshToken() async {
    return _data['opti_refresh_token'];
  }

  @override
  Future<void> saveAccessToken(String accessToken) async {
    _inMemoryAccessToken = accessToken;
    _data['opti_access_token'] = accessToken;
  }

  @override
  Future<void> clearTokens() async {
    _inMemoryAccessToken = null;
    _data.remove('opti_access_token');
    _data.remove('opti_refresh_token');
  }

  @override
  Future<void> saveUserData(Map<String, dynamic> userData) async {
    _data['opti_user_data'] = jsonEncode(userData);
  }

  @override
  Future<Map<String, dynamic>?> getUserData() async {
    final raw = _data['opti_user_data'];
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clearAll() async {
    _inMemoryAccessToken = null;
    _data.clear();
  }
}
