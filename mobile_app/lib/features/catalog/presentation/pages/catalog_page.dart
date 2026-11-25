import 'dart:async';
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
  Timer? _debounce;

  static const _categories = <Map<String, dynamic>>[
    {'id': -1, 'label': 'Todos'},
    {'id': 2, 'label': 'Telcel'},
    {'id': 1, 'label': 'Movistar'},
    {'id': 3, 'label': 'AT&T'},
    {'id': 4, 'label': 'Unefon'},
    {'id': 12, 'label': 'Virgin'},
    {'id': 5, 'label': 'Servicios'},
    {'id': 15, 'label': 'Agua'},
    {'id': 11, 'label': 'Entretenimiento'},
    {'id': 10, 'label': 'Prepago'},
    {'id': 19, 'label': 'Internet'},
    {'id': 18, 'label': 'Autopistas'},
    {'id': 8, 'label': 'Financieros'},
    {'id': 7, 'label': 'Gobierno'},
  ];

  @override
  void initState() {
    super.initState();
    context.read<CatalogCubit>().loadProducts();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        context.read<CatalogCubit>().loadProducts(page: 0, search: value);
      }
    });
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
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: TextField(
            controller: _searchCtrl,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Buscar Telcel, CFE, Telmex, Netflix...',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: IconButton(
                icon: const Icon(Icons.clear, size: 18),
                onPressed: () {
                  _searchCtrl.clear();
                  context.read<CatalogCubit>().loadProducts(page: 0, search: '');
                },
              ),
              fillColor: Colors.white,
            ),
          ),
        ),
        SizedBox(
          height: 44,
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
                    selectedColor: const Color(0xFF0F172A),
                    backgroundColor: Colors.white,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? Colors.white : const Color(0xFF475569),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: isSelected ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
                      ),
                    ),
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
        const SizedBox(height: 6),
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
                        const Icon(Icons.cloud_off_rounded, size: 44, color: Color(0xFFEF4444)),
                        const SizedBox(height: 10),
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
                          final crossAxisCount = constraints.maxWidth > 760
                              ? 3
                              : (constraints.maxWidth > 480 ? 2 : 1);
                          return RefreshIndicator(
                            onRefresh: () => context.read<CatalogCubit>().loadProducts(forceRefresh: true),
                            child: GridView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                mainAxisSpacing: 10,
                                crossAxisSpacing: 10,
                                childAspectRatio: crossAxisCount == 1 ? 3.2 : 1.7,
                              ),
                              itemCount: state.products.length,
                              itemBuilder: (context, index) {
                                final item = state.products[index];
                                final priceText = item.isServicePayment
                                    ? 'Pago de recibo'
                                    : (item.precio > 0 ? _currency.format(item.precio) : 'Importe variable');
                                return _ProductCard(
                                  product: item,
                                  priceFormatted: priceText,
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
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              onPressed: state.page > 0
                                  ? () => context.read<CatalogCubit>().loadProducts(page: state.page - 1)
                                  : null,
                              icon: const Icon(Icons.chevron_left),
                            ),
                            Text(
                              'Página ${state.page + 1} de ${state.totalPages}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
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
    final monogram = product.servicio.trim().isNotEmpty
        ? product.servicio.trim().substring(0, product.servicio.trim().length >= 2 ? 2 : 1).toUpperCase()
        : 'GP';

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: product.logoUrl != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(
                          product.logoUrl!,
                          width: 38,
                          height: 38,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => Text(
                            monogram,
                            style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                          ),
                        ),
                      )
                    : Text(
                        monogram,
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${product.servicio} • ${product.categoria}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      priceFormatted,
                      style: const TextStyle(
                        color: Color(0xFF059669),
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFF94A3B8)),
            ],
          ),
        ),
      ),
    );
  }
}
