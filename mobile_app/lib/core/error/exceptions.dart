class AppException implements Exception {
  final String message;
  final int? statusCode;
  final String? errorCode;
  final Map<String, dynamic>? details;

  const AppException({
    required this.message,
    this.statusCode,
    this.errorCode,
    this.details,
  });

  @override
  String toString() => message;
}

class SessionConflictException extends AppException {
  final String activeDevice;
  final String? activeSince;

  const SessionConflictException({
    required super.message,
    required this.activeDevice,
    this.activeSince,
  }) : super(statusCode: 409, errorCode: 'SESSION_ALREADY_ACTIVE');
}

class SessionRevokedException extends AppException {
  const SessionRevokedException({
    super.message = 'Tu sesión fue cerrada porque iniciaste sesión en otro dispositivo.',
  }) : super(statusCode: 401, errorCode: 'SESSION_REVOKED');
}

class UncertainTransactionException extends AppException {
  const UncertainTransactionException({
    required super.message,
  }) : super(statusCode: 504, errorCode: 'TRANSACTION_UNCERTAIN');
}
