import '../../../checkout/domain/entities/payment_result.dart';

class PaginatedHistory {
  final List<PaymentResult> items;
  final int page;
  final int totalPages;
  final int totalElements;

  const PaginatedHistory({
    required this.items,
    required this.page,
    required this.totalPages,
    required this.totalElements,
  });
}

abstract class HistoryRepository {
  Future<PaginatedHistory> getSuccessfulPurchases({
    required String numCuenta,
    int page = 0,
    int size = 10,
    String? estatus,
  });
}
