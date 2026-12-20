/// Structured exception model representing API error responses or network faults.
class ApiException implements Exception {
  final int statusCode;
  final String code;
  final String message;
  final dynamic details;

  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    this.details,
  });

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isRateLimited => statusCode == 429;
  bool get isServerError => statusCode >= 500;
  bool get isNetworkError => statusCode == 0;

  @override
  String toString() => 'ApiException [$code] ($statusCode): $message';

  factory ApiException.networkError([String? customMessage]) {
    return ApiException(
      statusCode: 0,
      code: 'NETWORK_ERROR',
      message: customMessage ?? 'Unable to connect to OptiManager server. Please verify your connection.',
    );
  }

  factory ApiException.timeout() {
    return const ApiException(
      statusCode: 408,
      code: 'REQUEST_TIMEOUT',
      message: 'Connection timed out. The server took too long to respond.',
    );
  }

  factory ApiException.unauthorized([String? customMessage]) {
    return ApiException(
      statusCode: 401,
      code: 'UNAUTHORIZED',
      message: customMessage ?? 'Session expired or invalid credentials.',
    );
  }
}
