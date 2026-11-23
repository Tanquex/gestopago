import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/error/exceptions.dart';
import '../../../checkout/domain/entities/payment_result.dart';
import '../../domain/repositories/history_repository.dart';

abstract class HistoryState extends Equatable {
  const HistoryState();
  @override
  List<Object?> get props => [];
}

class HistoryInitial extends HistoryState {}

class HistoryLoading extends HistoryState {}

class HistoryLoaded extends HistoryState {
  final List<PaymentResult> purchases;
  final int page;
  final int totalPages;

  const HistoryLoaded({
    required this.purchases,
    required this.page,
    required this.totalPages,
  });

  @override
  List<Object?> get props => [purchases, page, totalPages];
}

class HistoryError extends HistoryState {
  final String message;
  const HistoryError(this.message);
  @override
  List<Object?> get props => [message];
}

class HistoryCubit extends Cubit<HistoryState> {
  final HistoryRepository _repo;

  HistoryCubit({required HistoryRepository repository})
      : _repo = repository,
        super(HistoryInitial());

  Future<void> loadHistory({required String numCuenta, int page = 0}) async {
    emit(HistoryLoading());
    try {
      final res = await _repo.getSuccessfulPurchases(numCuenta: numCuenta, page: page);
      emit(HistoryLoaded(purchases: res.items, page: res.page, totalPages: res.totalPages));
    } on AppException catch (e) {
      emit(HistoryError(e.message));
    } catch (_) {
      emit(const HistoryError('No fue posible consultar el historial de compras.'));
    }
  }
}
