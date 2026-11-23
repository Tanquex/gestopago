import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/error/exceptions.dart';
import '../../domain/entities/product.dart';
import '../../domain/repositories/catalog_repository.dart';

abstract class CatalogState extends Equatable {
  const CatalogState();
  @override
  List<Object?> get props => [];
}

class CatalogInitial extends CatalogState {}

class CatalogLoading extends CatalogState {}

class CatalogLoaded extends CatalogState {
  final List<Product> products;
  final int page;
  final int totalPages;
  final int? selectedCategoryId;
  final String searchQuery;

  const CatalogLoaded({
    required this.products,
    required this.page,
    required this.totalPages,
    this.selectedCategoryId,
    this.searchQuery = '',
  });

  @override
  List<Object?> get props => [products, page, totalPages, selectedCategoryId, searchQuery];
}

class CatalogError extends CatalogState {
  final String message;
  const CatalogError(this.message);
  @override
  List<Object?> get props => [message];
}

class CatalogCubit extends Cubit<CatalogState> {
  final CatalogRepository _repo;
  int? _categoryId;
  String _search = '';

  CatalogCubit({required CatalogRepository repository})
      : _repo = repository,
        super(CatalogInitial());

  Future<void> loadProducts({
    int page = 0,
    int? categoryId,
    String? search,
    bool forceRefresh = false,
  }) async {
    if (categoryId != null || search != null) {
      _categoryId = categoryId == -1 ? null : (categoryId ?? _categoryId);
      if (search != null) _search = search;
    }
    emit(CatalogLoading());
    try {
      final result = await _repo.getProducts(
        page: page,
        size: 12,
        idCatTipoServicio: _categoryId,
        search: _search,
        forceRefresh: forceRefresh,
      );
      emit(CatalogLoaded(
        products: result.items,
        page: result.page,
        totalPages: result.totalPages,
        selectedCategoryId: _categoryId,
        searchQuery: _search,
      ));
    } on AppException catch (e) {
      emit(CatalogError(e.message));
    } catch (_) {
      emit(const CatalogError('No fue posible cargar el catálogo de productos.'));
    }
  }
}
