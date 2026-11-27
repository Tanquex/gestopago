import 'package:dio/dio.dart';
import '../../../../core/network/dio_client.dart';
import '../../../checkout/data/models/payment_result_model.dart';
import '../../domain/repositories/history_repository.dart';

class HistoryRepositoryImpl implements HistoryRepository {
  final DioClient _client;

  HistoryRepositoryImpl({required DioClient client}) : _client = client;

  @override
  Future<PaginatedHistory> getSuccessfulPurchases({
    required String numCuenta,
    int page = 0,
    int size = 10,
    String? estatus,
  }) async {
    try {
      final response = await _client.dio.post('/pagos/consultar', data: {
        'numCuenta': numCuenta,
        if (estatus != null && estatus.isNotEmpty) 'estatus': estatus,
        'pagina': page,
        'tamanoPagina': size,
        'ordenarPor': 'fechaCreacion',
        'direccionOrden': 'DESC',
      });

      final data = Map<String, dynamic>.from(response.data as Map);
      final rawList = (data['content'] as List?) ?? const [];
      final items = rawList
          .map((item) => PaymentResultModel.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();

      return PaginatedHistory(
        items: items,
        page: (data['number'] as num?)?.toInt() ?? page,
        totalPages: (data['totalPages'] as num?)?.toInt() ?? 1,
        totalElements: (data['totalElements'] as num?)?.toInt() ?? items.length,
      );
    } on DioException catch (e) {
      throw _client.mapDioError(e);
    }
  }
}
