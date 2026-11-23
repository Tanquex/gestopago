import '../entities/product.dart';

class PaginatedCatalog {
  final List<Product> items;
  final int page;
  final int totalPages;
  final int totalElements;

  const PaginatedCatalog({
    required this.items,
    required this.page,
    required this.totalPages,
    required this.totalElements,
  });
}

abstract class CatalogRepository {
  Future<PaginatedCatalog> getProducts({
    int page = 0,
    int size = 12,
    int? idCatTipoServicio,
    String? search,
    bool forceRefresh = false,
  });
}
