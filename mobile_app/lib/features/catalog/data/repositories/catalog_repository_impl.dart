import 'package:dio/dio.dart';
import '../../../../core/network/dio_client.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../models/product_model.dart';

class CatalogRepositoryImpl implements CatalogRepository {
  final DioClient _client;
  final Map<String, PaginatedCatalog> _cache = {};

  CatalogRepositoryImpl({required DioClient client}) : _client = client;

  @override
  Future<PaginatedCatalog> getProducts({
    int page = 0,
    int size = 12,
    int? idCatTipoServicio,
    String? search,
    bool forceRefresh = false,
  }) async {
    final cacheKey = '$page|$size|${idCatTipoServicio ?? "ALL"}|${search?.trim() ?? ""}';
    if (!forceRefresh && _cache.containsKey(cacheKey)) {
      return _cache[cacheKey]!;
    }
    if (forceRefresh) {
      _cache.clear();
    }

    try {
      final response = await _client.dio.post('/api/v1/catalogo/productos/paginado', data: {
        if (idCatTipoServicio != null) 'idCatTipoServicio': idCatTipoServicio,
        if (search != null && search.trim().isNotEmpty) 'buscar': search.trim(),
        'pagina': page,
        'tamanoPagina': size,
      });

      final data = Map<String, dynamic>.from(response.data as Map);
      final rawList = (data['content'] as List?) ?? const [];
      final items = rawList
          .map((item) => ProductModel.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();

      final result = PaginatedCatalog(
        items: items,
        page: (data['number'] as num?)?.toInt() ?? page,
        totalPages: (data['totalPages'] as num?)?.toInt() ?? 1,
        totalElements: (data['totalElements'] as num?)?.toInt() ?? items.length,
      );
      _cache[cacheKey] = result;
      return result;
    } on DioException catch (e) {
      throw _client.mapDioError(e);
    }
  }
}
