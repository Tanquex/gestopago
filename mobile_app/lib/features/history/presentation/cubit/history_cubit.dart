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
  final String? activeFilter;

  const HistoryLoaded({
    required this.purchases,
    required this.page,
    required this.totalPages,
    this.activeFilter,
  });

  @override
  List<Object?> get props => [purchases, page, totalPages, activeFilter];
}

class HistoryError extends HistoryState {
  final String message;
  const HistoryError(this.message);
  @override
  List<Object?> get props => [message];
}

class HistoryCubit extends Cubit<HistoryState> {
  final HistoryRepository _repo;
  String? _currentFilter;

  HistoryCubit({required HistoryRepository repository})
      : _repo = repository,
        super(HistoryInitial());

  String? get currentFilter => _currentFilter;

  Future<void> loadHistory({
    required String numCuenta,
    int page = 0,
    String? estatus,
    bool updateFilter = false,
  }) async {
    if (updateFilter) {
      _currentFilter = estatus;
    }
    final activeFilter = updateFilter ? estatus : _currentFilter;
    emit(HistoryLoading());
    try {
      final res = await _repo.getSuccessfulPurchases(
        numCuenta: numCuenta,
        page: page,
        estatus: activeFilter,
      );
      emit(HistoryLoaded(
        purchases: res.items,
        page: res.page,
        totalPages: res.totalPages,
        activeFilter: activeFilter,
      ));
    } on AppException catch (e) {
      emit(HistoryError(e.message));
    } catch (_) {
      emit(const HistoryError('No fue posible consultar el historial de operaciones.'));
    }
  }
}
