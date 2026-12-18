/// Base application exception with machine-readable code and user-friendly message.
class AppException implements Exception {
  const AppException({
    required this.code,
    required this.message,
    this.cause,
  });

  final String code;
  final String message;
  final Object? cause;

  @override
  String toString() => 'AppException($code): $message';
}

class AuthException extends AppException {
  const AuthException({
    required super.code,
    required super.message,
    super.cause,
  });
}

class NetworkException extends AppException {
  const NetworkException({
    super.code = 'network-error',
    super.message =
        'No internet connection or service unavailable. Please check your network and try again.',
    super.cause,
  });
}

class LocationException extends AppException {
  const LocationException({
    required super.code,
    required super.message,
    super.cause,
  });
}

class ValidationException extends AppException {
  const ValidationException({
    super.code = 'validation-error',
    required super.message,
  });
}

class PermissionDeniedException extends AppException {
  const PermissionDeniedException({
    super.code = 'permission-denied',
    super.message = 'You do not have permission to perform this action.',
  });
}
