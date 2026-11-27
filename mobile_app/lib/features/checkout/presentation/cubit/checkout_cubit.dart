import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/error/exceptions.dart';
import '../../domain/entities/payment_result.dart';
import '../../domain/repositories/checkout_repository.dart';

abstract class CheckoutState extends Equatable {
  const CheckoutState();
  @override
  List<Object?> get props => [];
}

class CheckoutIdle extends CheckoutState {}

class CheckoutProcessing extends CheckoutState {
  final String randomString;
  const CheckoutProcessing(this.randomString);
  @override
  List<Object?> get props => [randomString];
}

class CheckoutSuccess extends CheckoutState {
  final PaymentResult result;
  const CheckoutSuccess(this.result);
  @override
  List<Object?> get props => [result];
}

class CheckoutRejected extends CheckoutState {
  final PaymentResult result;
  const CheckoutRejected(this.result);
  @override
  List<Object?> get props => [result];
}

class CheckoutUncertain extends CheckoutState {
  final String message;
  final int? idTransaccion;
  const CheckoutUncertain(this.message, {this.idTransaccion});
  @override
  List<Object?> get props => [message, idTransaccion];
}

class CheckoutFailure extends CheckoutState {
  final String message;
  const CheckoutFailure(this.message);
  @override
  List<Object?> get props => [message];
}

/// Administra compras con bloqueo estricto contra doble clic / concurrencia,
/// llave única de idempotencia y conciliación confirmTx ante timeouts.
class CheckoutCubit extends Cubit<CheckoutState> {
  final CheckoutRepository _repo;
  static const Uuid _uuid = Uuid();
  bool _isLocked = false;

  CheckoutCubit({required CheckoutRepository repository})
      : _repo = repository,
        super(CheckoutIdle());

  Future<void> executePurchase({
    required String numCuenta,
    required int idServicio,
    required int idProducto,
    required double precio,
    required String telefonoReferencia,
    required String bandera,
    String? pin,
    String? codigoOtp,
    String? faceIdProof,
  }) async {
    // Protección estricta anti-doble-clic y operaciones simultáneas
    if (_isLocked || state is CheckoutProcessing) {
      return;
    }
    _isLocked = true;
    final idempotencyKey = 'GP-${_uuid.v4().substring(0, 12).toUpperCase()}';
    emit(CheckoutProcessing(idempotencyKey));

    try {
      final result = await _repo.processPayment(
        numCuenta: numCuenta,
        idServicio: idServicio,
        idProducto: idProducto,
        precio: precio,
        telefonoReferencia: telefonoReferencia,
        bandera: bandera,
        randomString: idempotencyKey,
        pin: pin,
        codigoOtp: codigoOtp,
        faceIdProof: faceIdProof,
      );

      if (result.isSuccess) {
        emit(CheckoutSuccess(result));
      } else if (result.isUncertain) {
        emit(CheckoutUncertain(
          result.mensajeProveedor ?? 'Operación en revisión pendiente de confirmar.',
          idTransaccion: result.idTransaccion,
        ));
      } else {
        emit(CheckoutRejected(result));
      }
    } on UncertainTransactionException catch (e) {
      emit(CheckoutUncertain(e.message));
    } on AppException catch (e) {
      emit(CheckoutFailure(e.message));
    } catch (_) {
      emit(const CheckoutFailure('Error inesperado al procesar la compra.'));
    } finally {
      _isLocked = false;
    }
  }

  Future<void> verifyTimeoutTransaction(int idTransaccion) async {
    if (_isLocked) return;
    _isLocked = true;
    emit(CheckoutProcessing('CONFIRM-$idTransaccion'));
    try {
      final result = await _repo.confirmTransaction(idTransaccion);
      if (result.isSuccess) {
        emit(CheckoutSuccess(result));
      } else if (result.isUncertain) {
        emit(CheckoutUncertain(
          result.mensajeProveedor ?? 'Operación en revisión pendiente de confirmar.',
          idTransaccion: result.idTransaccion,
        ));
      } else {
        emit(CheckoutRejected(result));
      }
    } on AppException catch (e) {
      emit(CheckoutFailure(e.message));
    } finally {
      _isLocked = false;
    }
  }

  Future<Map<String, dynamic>> sendReceiptEmail(int idTransaccion) {
    return _repo.sendReceiptEmail(idTransaccion);
  }

  void reset() {
    _isLocked = false;
    emit(CheckoutIdle());
  }
}
