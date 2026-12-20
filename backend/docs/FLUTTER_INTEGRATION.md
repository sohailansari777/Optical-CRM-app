# OptiManager Flutter Integration Guide

This guide describes how to connect the Flutter client (`optical_shop`) to the OptiManager Node.js backend.

---

## 1. Environment Base URL Configuration

Different environments require different host addresses when connecting from Flutter:

| Environment | Host URL | Description |
|---|---|---|
| **Android Emulator** | `http://10.0.2.2:5000/api/v1` | Android emulators map `10.0.2.2` to host computer localhost. |
| **iOS Simulator** | `http://127.0.0.1:5000/api/v1` | Direct localhost access. |
| **Physical Phone (Wi-Fi)** | `http://192.168.1.X:5000/api/v1` | Your local development machine's LAN IP address. |
| **Production Cloud** | `https://api.shopname.optimanager.com/api/v1` | Production HTTPS endpoint with valid SSL. |

### Dart Configuration Class:
```dart
class AppConfig {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:5000/api/v1', // Android emulator default
  );
}
```

---

## 2. Secure Token Storage

Never store JWT access tokens or refresh tokens in plain `SharedPreferences`. Use `flutter_secure_storage` to take advantage of Android Keystore and iOS Keychain.

### Dependencies (`pubspec.yaml`):
```yaml
dependencies:
  flutter_secure_storage: ^9.2.2
  http: ^1.2.2
  flutter_riverpod: ^3.4.3
```

### Storage Wrapper:
```dart
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStorage {
  static const _storage = FlutterSecureStorage();
  static const _accessTokenKey = 'access_token';
  static const _refreshTokenKey = 'refresh_token';

  static Future<void> saveTokens({required String accessToken, required String refreshToken}) async {
    await _storage.write(key: _accessTokenKey, value: accessToken);
    await _storage.write(key: _refreshTokenKey, value: refreshToken);
  }

  static Future<String?> getAccessToken() => _storage.read(key: _accessTokenKey);
  static Future<String?> getRefreshToken() => _storage.read(key: _refreshTokenKey);

  static Future<void> clearTokens() async {
    await _storage.delete(key: _accessTokenKey);
    await _storage.delete(key: _refreshTokenKey);
  }
}
```

---

## 3. Login Implementation Example

Here is how the Flutter `_handleLogin()` method connects to `POST /api/v1/auth/login`:

```dart
import 'dart:convert';
import 'package:http/http.dart' as http;

Future<void> loginUser(String email, String password) async {
  final url = Uri.parse('${AppConfig.baseUrl}/auth/login');

  final response = await http.post(
    url,
    headers: {'Content-Type': 'application/json'},
    body: jsonEncode({
      'email': email.trim().toLowerCase(),
      'password': password,
    }),
  );

  final data = jsonDecode(response.body);

  if (response.statusCode == 200 && data['success'] == true) {
    final tokens = data['data'];
    await TokenStorage.saveTokens(
      accessToken: tokens['accessToken'],
      refreshToken: tokens['refreshToken'],
    );
    // Navigate to dashboard
  } else {
    // Handle error (e.g. invalid credentials or deactivated account)
    final errorMessage = data['error']?['message'] ?? 'Login failed';
    throw Exception(errorMessage);
  }
}
```

---

## 4. Automatic Token Refresh Interceptor

When an API request returns HTTP `401 TOKEN_EXPIRED`, your HTTP client should automatically attempt to call `/api/v1/auth/refresh` and retry the original request:

```dart
Future<http.Response> authenticatedGet(String endpoint) async {
  String? accessToken = await TokenStorage.getAccessToken();

  var response = await http.get(
    Uri.parse('${AppConfig.baseUrl}$endpoint'),
    headers: {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $accessToken',
    },
  );

  // If token expired, refresh and retry once
  if (response.statusCode == 401) {
    final refreshToken = await TokenStorage.getRefreshToken();
    if (refreshToken == null) {
      await TokenStorage.clearTokens();
      // Redirect to login screen
      return response;
    }

    final refreshRes = await http.post(
      Uri.parse('${AppConfig.baseUrl}/auth/refresh'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'refreshToken': refreshToken}),
    );

    if (refreshRes.statusCode == 200) {
      final refreshData = jsonDecode(refreshRes.body)['data'];
      await TokenStorage.saveTokens(
        accessToken: refreshData['accessToken'],
        refreshToken: refreshData['refreshToken'],
      );

      // Retry original request with fresh access token
      response = await http.get(
        Uri.parse('${AppConfig.baseUrl}$endpoint'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${refreshData['accessToken']}',
        },
      );
    } else {
      // Refresh token also expired or revoked: Log out user cleanly
      await TokenStorage.clearTokens();
    }
  }

  return response;
}
```

---

## 5. Security Rules for Flutter Developers
1. **Never hardcode database URIs or signing secrets** inside the Flutter source code.
2. **Never store or embed Firebase Admin service account keys** in Flutter (`lib/`, `assets/`, `android/`, etc.). Admin keys belong strictly on the backend.
3. **Never log plaintext passwords, ID tokens, or JWT tokens** to `print()` or `debugPrint()`.
4. In production, always require **HTTPS** and enable certificate pinning if high security is desired.

---

## 6. Firebase Google Sign-In Setup

To run Google Sign-In on mobile devices:
1. **Firebase Console**:
   - Project: `optical-shop-57487`
   - Enable **Google** under **Build > Authentication > Sign-in method**.
   - Add Android App with package name `com.example.optical_shop`.
2. **Android Keystore SHA-1**:
   - Run: `cd optical_shop/android && ./gradlew signingReport` (or `gradlew.bat signingReport` on Windows).
   - Copy the SHA-1 debug fingerprint to the Firebase Android app configuration in Firebase Console.
3. **google-services.json**:
   - Download `google-services.json` from Firebase Console.
   - Place into `optical_shop/android/app/google-services.json`.
   - The app's Gradle build is configured to automatically detect and apply the Google Services Gradle plugin when this file is present.
4. **Backend Verification**:
   - Client signs in with Google, retrieves `idToken = await user.getIdToken()`, and calls `POST /api/v1/auth/firebase`.
   - If user email is provisioned in the shop database, access is granted. Otherwise, `AccessDeniedScreen` is displayed.
