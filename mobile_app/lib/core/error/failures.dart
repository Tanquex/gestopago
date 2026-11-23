import 'package:equatable/equatable.dart';

abstract class Failure extends Equatable {
  final String message;
  final String? errorCode;

  const Failure(this.message, {this.errorCode});

  @override
  List<Object?> get props => [message, errorCode];
}

class ServerFailure extends Failure {
  const ServerFailure(super.message, {super.errorCode});
}

class NetworkFailure extends Failure {
  const NetworkFailure(super.message, {super.errorCode});
}

class SessionRevokedFailure extends Failure {
  const SessionRevokedFailure(super.message) : super(errorCode: 'SESSION_REVOKED');
}
