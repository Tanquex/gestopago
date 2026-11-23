import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../../core/security/biometric_auth_service.dart';
import '../../../auth/domain/entities/user_session.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';
import '../../../checkout/presentation/cubit/checkout_cubit.dart';
import '../../../checkout/presentation/pages/checkout_sheet.dart';
import '../../domain/entities/product.dart';
import '../cubit/catalog_cubit.dart';

class CatalogPage extends StatefulWidget {
  final UserSession session;
  final BiometricAuthService biometricService;
  final VoidCallback onPurchaseCompleted;

  const CatalogPage({
    super.key,
    required this.session,
    required this.biometricService,
    required this.onPurchaseCompleted,
  });

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  final _searchCtrl = TextEditingController();
  final _currency = NumberFormat.currency(locale: 'es_MX', symbol: '\$');

  static const _categories = <Map<String, dynamic>>[
    {'id': -1, 'label': 'Todos'},
    {'id': 2, 'label': 'Telcel'},
    {'id': 1, 'label': 'Movistar'},
    {'id': 3, 'label': 'AT&T'},
    {'id': 5, 'label': 'Servicios'},
    {'id': 10, 'label': 'Prepago'},
    {'id': 11, 'label': 'Entretenimiento'},
  ];

  @override
  void initState() {
    super.initState();
    context.read<CatalogCubit>().loadProducts();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openProductCheckout(Product product) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: context.read<CheckoutCubit>()),
          BlocProvider.value(value: context.read<AuthCubit>()),
        ],
        child: CheckoutSheet(
          product: product,
          session: widget.session,
          biometricService: widget.biometricService,
          onSuccess: widget.onPurchaseCompleted,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: 'Buscar servicio o producto (Telcel, CFE, Netflix...)',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _searchCtrl.clear();
                  context.read<CatalogCubit>().loadProducts(page: 0, search: '');
                },
              ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              filled: true,
              fillColor: Colors.grey.shade50,
            ),
            onSubmitted: (value) => context.read<CatalogCubit>().loadProducts(page: 0, search: value),
          ),
        ),
        // Desplazamiento horizontal obligatorio para categorías
        SizedBox(
          height: 46,
          child: BlocBuilder<CatalogCubit, CatalogState>(
            builder: (context, state) {
              final selectedId = state is CatalogLoaded ? (state.selectedCategoryId ?? -1) : -1;
              return ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final cat = _categories[index];
                  final isSelected = selectedId == cat['id'];
                  return ChoiceChip(
                    label: Text(cat['label'] as String),
                    selected: isSelected,
                    onSelected: (_) {
                      context.read<CatalogCubit>().loadProducts(
                            page: 0,
                            categoryId: cat['id'] as int,
                          );
                    },
                  );
                },
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: BlocBuilder<CatalogCubit, CatalogState>(
            builder: (context, state) {
              if (state is CatalogLoading) {
                return const Center(child: CircularProgressIndicator());
              }
              if (state is CatalogError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_rounded, size: 48, color: Colors.redAccent),
                        const SizedBox(height: 12),
                        Text(state.message, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => context.read<CatalogCubit>().loadProducts(forceRefresh: true),
                          child: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  ),
                );
              }
              if (state is CatalogLoaded) {
                if (state.products.isEmpty) {
                  return const Center(child: Text('No se encontraron productos disponibles.'));
                }
                return Column(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final crossAxisCount = constraints.maxWidth > 720
                              ? 3
                              : (constraints.maxWidth > 460 ? 2 : 1);
                          return RefreshIndicator(
                            onRefresh: () => context.read<CatalogCubit>().loadProducts(forceRefresh: true),
                            child: GridView.builder(
                              padding: const EdgeInsets.all(16),
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                childAspectRatio: crossAxisCount == 1 ? 2.6 : 1.35,
                              ),
                              itemCount: state.products.length,
                              itemBuilder: (context, index) {
                                final item = state.products[index];
                                return _ProductCard(
                                  product: item,
                                  priceFormatted: item.precio > 0 ? _currency.format(item.precio) : 'Variable',
                                  onTap: () => _openProductCheckout(item),
                                );
                              },
                            ),
                          );
                        },
                      ),
                    ),
                    if (state.totalPages > 1)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              onPressed: state.page > 0
                                  ? () => context.read<CatalogCubit>().loadProducts(page: state.page - 1)
                                  : null,
                              icon: const Icon(Icons.chevron_left),
                            ),
                            Text('Página ${state.page + 1} de ${state.totalPages}'),
                            IconButton(
                              onPressed: state.page + 1 < state.totalPages
                                  ? () => context.read<CatalogCubit>().loadProducts(page: state.page + 1)
                                  : null,
                              icon: const Icon(Icons.chevron_right),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ),
      ],
    );
  }
}

class _ProductCard extends StatelessWidget {
  final Product product;
  final String priceFormatted;
  final VoidCallback onTap;

  const _ProductCard({
    required this.product,
    required this.priceFormatted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 56,
                  height: 56,
                  color: const Color(0xFFF1F5F9),
                  child: product.logoUrl != null
                      ? Image.network(
                          product.logoUrl!,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(Icons.shopping_bag_outlined, color: Color(0xFF0284C7)),
                        )
                      : const Icon(Icons.shopping_bag_outlined, color: Color(0xFF0284C7)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      product.producto,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${product.servicio} • ${product.categoria}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      priceFormatted,
                      style: const TextStyle(
                        color: Color(0xFF0284C7),
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}
