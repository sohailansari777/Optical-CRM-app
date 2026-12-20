import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import 'api_exceptions.dart';

typedef TokenProvider = Future<String?> Function();
typedef TokenRefresher = Future<bool> Function();
typedef OnUnauthorizedCallback = Future<void> Function();

/// Centralized API client for all backend REST communications.
/// 
/// Handles base URL routing, JSON serialization, bearer token injection,
/// request timeouts, synchronized token refreshes, and structured error mapping.
class ApiClient {
  final http.Client _httpClient;
  final String _baseUrl;
  final TokenProvider? tokenProvider;
  TokenRefresher? tokenRefresher;
  final OnUnauthorizedCallback? onUnauthorized;

  // Concurrency guard to prevent parallel/race condition refresh attempts
  Completer<bool>? _activeRefreshCompleter;

  ApiClient({
    http.Client? httpClient,
    String? baseUrl,
    this.tokenProvider,
    this.tokenRefresher,
    this.onUnauthorized,
  })  : _httpClient = httpClient ?? http.Client(),
        _baseUrl = baseUrl ?? AppConfig.apiBaseUrl;

  String get baseUrl => _baseUrl;

  void setTokenRefresher(TokenRefresher refresher) {
    tokenRefresher = refresher;
  }

  /// Performs an HTTP GET request
  Future<dynamic> get(
    String path, {
    Map<String, String>? headers,
    bool requiresAuth = true,
  }) async {
    return _sendWithRetry(
      () => _getInternal(path, headers: headers, requiresAuth: requiresAuth),
      path: path,
      requiresAuth: requiresAuth,
    );
  }

  /// Performs an HTTP POST request
  Future<dynamic> post(
    String path, {
    dynamic body,
    Map<String, String>? headers,
    bool requiresAuth = true,
  }) async {
    return _sendWithRetry(
      () => _postInternal(path, body: body, headers: headers, requiresAuth: requiresAuth),
      path: path,
      requiresAuth: requiresAuth,
    );
  }

  /// Performs an HTTP PUT request
  Future<dynamic> put(
    String path, {
    dynamic body,
    Map<String, String>? headers,
    bool requiresAuth = true,
  }) async {
    return _sendWithRetry(
      () => _putInternal(path, body: body, headers: headers, requiresAuth: requiresAuth),
      path: path,
      requiresAuth: requiresAuth,
    );
  }

  /// Performs an HTTP PATCH request
  Future<dynamic> patch(
    String path, {
    dynamic body,
    Map<String, String>? headers,
    bool requiresAuth = true,
  }) async {
    return _sendWithRetry(
      () => _patchInternal(path, body: body, headers: headers, requiresAuth: requiresAuth),
      path: path,
      requiresAuth: requiresAuth,
    );
  }

  /// Performs an HTTP DELETE request
  Future<dynamic> delete(
    String path, {
    Map<String, String>? headers,
    bool requiresAuth = true,
  }) async {
    return _sendWithRetry(
      () => _deleteInternal(path, headers: headers, requiresAuth: requiresAuth),
      path: path,
      requiresAuth: requiresAuth,
    );
  }

  // --- Internal HTTP dispatchers with timeout ---

  Future<http.Response> _getInternal(
    String path, {
    Map<String, String>? headers,
    bool requiresAuth = true,
  }) async {
    final uri = _buildUri(path);
    final finalHeaders = await _buildHeaders(headers, requiresAuth);
    return _httpClient.get(uri, headers: finalHeaders).timeout(AppConfig.receiveTimeout);
  }

  Future<http.Response> _postInternal(
    String path, {
    dynamic body,
    Map<String, String>? headers,
    bool requiresAuth = true,
  }) async {
    final uri = _buildUri(path);
    final finalHeaders = await _buildHeaders(headers, requiresAuth);
    final encodedBody = body != null ? jsonEncode(body) : null;
    return _httpClient
        .post(uri, headers: finalHeaders, body: encodedBody)
        .timeout(AppConfig.receiveTimeout);
  }

  Future<http.Response> _putInternal(
    String path, {
    dynamic body,
    Map<String, String>? headers,
    bool requiresAuth = true,
  }) async {
    final uri = _buildUri(path);
    final finalHeaders = await _buildHeaders(headers, requiresAuth);
    final encodedBody = body != null ? jsonEncode(body) : null;
    return _httpClient
        .put(uri, headers: finalHeaders, body: encodedBody)
        .timeout(AppConfig.receiveTimeout);
  }

  Future<http.Response> _patchInternal(
    String path, {
    dynamic body,
    Map<String, String>? headers,
    bool requiresAuth = true,
  }) async {
    final uri = _buildUri(path);
    final finalHeaders = await _buildHeaders(headers, requiresAuth);
    final encodedBody = body != null ? jsonEncode(body) : null;
    return _httpClient
        .patch(uri, headers: finalHeaders, body: encodedBody)
        .timeout(AppConfig.receiveTimeout);
  }

  Future<http.Response> _deleteInternal(
    String path, {
    Map<String, String>? headers,
    bool requiresAuth = true,
  }) async {
    final uri = _buildUri(path);
    final finalHeaders = await _buildHeaders(headers, requiresAuth);
    return _httpClient.delete(uri, headers: finalHeaders).timeout(AppConfig.receiveTimeout);
  }

  // --- Retry and 401 Token Refresh Interceptor ---

  Future<dynamic> _sendWithRetry(
    Future<http.Response> Function() requestFn, {
    required String path,
    required bool requiresAuth,
  }) async {
    http.Response response;
    try {
      response = await requestFn();
    } on TimeoutException catch (_) {
      throw ApiException.timeout();
    } on http.ClientException catch (e) {
      throw ApiException.networkError(e.message);
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException.networkError('Network error: $e');
    }

    // Handle 401 Unauthorized for authenticated endpoints
    final isAuthEndpoint = path.contains('/auth/login') || path.contains('/auth/refresh');
    if (response.statusCode == 401 && requiresAuth && !isAuthEndpoint && tokenRefresher != null) {
      final refreshed = await _synchronizedTokenRefresh();
      if (refreshed) {
        // Retry the original request with the fresh token
        try {
          response = await requestFn();
        } on TimeoutException catch (_) {
          throw ApiException.timeout();
        } on http.ClientException catch (e) {
          throw ApiException.networkError(e.message);
        } catch (e) {
          if (e is ApiException) rethrow;
          throw ApiException.networkError('Network error: $e');
        }
      } else {
        final unauthorizedCallback = onUnauthorized;
        if (unauthorizedCallback != null) {
          await unauthorizedCallback();
        }
        throw _parseErrorResponse(response);
      }
    }

    return _parseResponse(response);
  }

  /// Thread-safe / asynchronous mutex ensuring multiple 401 responses trigger only 1 refresh
  Future<bool> _synchronizedTokenRefresh() async {
    if (_activeRefreshCompleter != null) {
      return _activeRefreshCompleter!.future;
    }

    final completer = Completer<bool>();
    _activeRefreshCompleter = completer;

    try {
      final refresher = tokenRefresher;
      final success = refresher != null ? await refresher() : false;
      completer.complete(success);
      return success;
    } catch (_) {
      completer.complete(false);
      return false;
    } finally {
      _activeRefreshCompleter = null;
    }
  }

  Uri _buildUri(String path) {
    var cleanPath = path.startsWith('/') ? path : '/$path';
    if (_baseUrl.endsWith('/api/v1') && cleanPath.startsWith('/api/v1/')) {
      cleanPath = cleanPath.substring('/api/v1'.length);
    }
    return Uri.parse('$_baseUrl$cleanPath');
  }

  Future<Map<String, String>> _buildHeaders(
    Map<String, String>? customHeaders,
    bool requiresAuth,
  ) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    final provider = tokenProvider;
    if (requiresAuth && provider != null) {
      final token = await provider();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }

    if (customHeaders != null) {
      headers.addAll(customHeaders);
    }
    return headers;
  }

  dynamic _parseResponse(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isEmpty) return null;
      try {
        final decoded = jsonDecode(response.body);
        return decoded;
      } catch (_) {
        return response.body;
      }
    }

    throw _parseErrorResponse(response);
  }

  ApiException _parseErrorResponse(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final errorObj = decoded['error'];
        if (errorObj is Map<String, dynamic>) {
          return ApiException(
            statusCode: response.statusCode,
            code: errorObj['code']?.toString() ?? 'ERROR',
            message: errorObj['message']?.toString() ?? 'An unexpected error occurred.',
            details: errorObj['details'],
          );
        }
        final message = decoded['message']?.toString() ?? 'Request failed.';
        return ApiException(
          statusCode: response.statusCode,
          code: 'ERROR_${response.statusCode}',
          message: message,
        );
      }
    } catch (_) {
      // Body not JSON
    }

    return ApiException(
      statusCode: response.statusCode,
      code: 'HTTP_${response.statusCode}',
      message: 'Server error with status ${response.statusCode}.',
    );
  }
}
