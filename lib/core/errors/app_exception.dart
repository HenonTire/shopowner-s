enum RecoveryAction {
  retry,
  editInput,
  checkConnection,
  signInAgain,
  waitAndRetry,
  none,
}

String safeUserMessage(Object error) {
  if (error is AppException) return error.userMessage;
  return 'Something went wrong. Please try again.';
}

bool isUnknownMutationOutcome(Object error) =>
    error is AppException &&
    (error.code == 'NO_CONNECTION' || error.code == 'TIMEOUT');

abstract class AppException implements Exception {
  const AppException({
    required this.userMessage,
    this.recovery = RecoveryAction.retry,
    this.code,
    this.statusCode,
    this.retryAfter,
    this.fieldErrors = const <String, String>{},
  });

  final String userMessage;
  final RecoveryAction recovery;
  final String? code;
  final int? statusCode;
  final Duration? retryAfter;
  final Map<String, String> fieldErrors;

  @override
  String toString() => userMessage;
}

class NoConnectionException extends AppException {
  const NoConnectionException()
    : super(
        userMessage:
            'Unable to reach the server. Check your connection and try again.',
        recovery: RecoveryAction.checkConnection,
        code: 'NO_CONNECTION',
      );
}

class TimeoutException extends AppException {
  const TimeoutException()
    : super(
        userMessage: 'The server is taking too long. Try again.',
        recovery: RecoveryAction.retry,
        code: 'TIMEOUT',
      );
}

class UnauthorizedException extends AppException {
  const UnauthorizedException()
    : super(
        userMessage: 'Your session expired. Please log in again.',
        recovery: RecoveryAction.signInAgain,
        code: 'UNAUTHORIZED',
        statusCode: 401,
      );
}

class ForbiddenException extends AppException {
  const ForbiddenException()
    : super(
        userMessage: 'Your account cannot perform this action.',
        recovery: RecoveryAction.none,
        code: 'FORBIDDEN',
        statusCode: 403,
      );
}

class NotFoundException extends AppException {
  const NotFoundException()
    : super(
        userMessage: 'This information could not be found.',
        recovery: RecoveryAction.retry,
        code: 'NOT_FOUND',
        statusCode: 404,
      );
}

class ValidationException extends AppException {
  const ValidationException({
    String message = 'Some information needs to be corrected.',
    super.fieldErrors = const <String, String>{},
    int statusCode = 422,
  }) : super(
         userMessage: message,
         recovery: RecoveryAction.editInput,
         code: 'VALIDATION',
         statusCode: statusCode,
       );
}

class ConflictException extends AppException {
  const ConflictException()
    : super(
        userMessage:
            'That conflicts with an existing record. Review and try again.',
        recovery: RecoveryAction.editInput,
        code: 'CONFLICT',
        statusCode: 409,
      );
}

class RateLimitException extends AppException {
  const RateLimitException({super.retryAfter})
    : super(
        userMessage: 'Too many requests. Wait before trying again.',
        recovery: RecoveryAction.waitAndRetry,
        code: 'RATE_LIMITED',
        statusCode: 429,
      );
}

class ServerException extends AppException {
  const ServerException({super.statusCode, super.retryAfter})
    : super(
        userMessage: 'The server could not complete the request. Try again.',
        recovery: RecoveryAction.retry,
        code: 'SERVER_ERROR',
      );
}

class ConfigurationException extends AppException {
  const ConfigurationException()
    : super(
        userMessage:
            'This app is not configured to connect yet. Please try again later.',
        recovery: RecoveryAction.waitAndRetry,
        code: 'CONFIGURATION',
      );
}

class UnexpectedResponseException extends AppException {
  const UnexpectedResponseException()
    : super(
        userMessage: 'The server returned an unexpected response. Try again.',
        recovery: RecoveryAction.retry,
        code: 'UNEXPECTED_RESPONSE',
      );
}

class CancelledException extends AppException {
  const CancelledException()
    : super(
        userMessage: 'The request was cancelled. Try again.',
        recovery: RecoveryAction.retry,
        code: 'CANCELLED',
      );
}

class UnknownException extends AppException {
  const UnknownException({
    String message = 'Something went wrong. Please try again.',
  }) : super(
         userMessage: message,
         recovery: RecoveryAction.retry,
         code: 'UNKNOWN',
       );
}
