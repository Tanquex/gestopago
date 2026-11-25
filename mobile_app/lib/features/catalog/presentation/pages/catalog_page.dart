import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../../core/security/biometric_auth_service.dart';
import '../../../auth/domain/entities/user_session.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';
import '../../../checkout/domain/entities/payment_result.dart';
import '../../../checkout/presentation/cubit/checkout_cubit.dart';
import '../../../checkout/presentation/pages/checkout_sheet.dart';
import '../../../checkout/presentation/widgets/digital_receipt_dialog.dart';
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

  Future<void> _openProductCheckout(Product product) async {
    final result = await showModalBottomSheet<PaymentResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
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

    if (result != null && mounted) {
      await DigitalReceiptDialog.show(context, result, showRemainingBalance: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Buscar Telcel, CFE, Telmex, Netflix...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Color(0xFF64748B)),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xFF94A3B8)),
                  onPressed: () {
                    _searchCtrl.clear();
                    context.read<CatalogCubit>().loadProducts(page: 0, search: '');
                  },
                ),
                fillColor: Colors.white,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: const BorderSide(color: Color(0xFF0F172A), width: 1.2),
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 38,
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
                  return GestureDetector(
                    onTap: () {
                      context.read<CatalogCubit>().loadProducts(
                            page: 0,
                            categoryId: cat['id'] as int,
                          );
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFF0F172A) : Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: isSelected
                            ? []
                            : [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.03),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        cat['label'] as String,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isSelected ? Colors.white : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        const SizedBox(height: 10),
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
                        const SizedBox(height: 14),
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
                  return const Center(
                    child: Text(
                      'No se encontraron productos para esta búsqueda.',
                      style: TextStyle(color: Color(0xFF64748B)),
                    ),
                  );
                }
                return Column(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          if (constraints.maxWidth < 580) {
                            return RefreshIndicator(
                              onRefresh: () => context.read<CatalogCubit>().loadProducts(forceRefresh: true),
                              child: ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                                itemCount: state.products.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 10),
                                itemBuilder: (context, index) {
                                  final item = state.products[index];
                                  return _ProductCard(
                                    product: item,
                                    priceFormatted: item.isServicePayment
                                        ? 'Pago de recibo'
                                        : (item.precio > 0 ? _currency.format(item.precio) : 'Importe variable'),
                                    onTap: () => _openProductCheckout(item),
                                  );
                                },
                              ),
                            );
                          }

                          final crossAxisCount = constraints.maxWidth > 900 ? 3 : 2;
                          return RefreshIndicator(
                            onRefresh: () => context.read<CatalogCubit>().loadProducts(forceRefresh: true),
                            child: GridView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                childAspectRatio: 2.5,
                              ),
                              itemCount: state.products.length,
                              itemBuilder: (context, index) {
                                final item = state.products[index];
                                return _ProductCard(
                                  product: item,
                                  priceFormatted: item.isServicePayment
                                      ? 'Pago de recibo'
                                      : (item.precio > 0 ? _currency.format(item.precio) : 'Importe variable'),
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
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              onPressed: state.page > 0
                                  ? () => context.read<CatalogCubit>().loadProducts(page: state.page - 1)
                                  : null,
                              icon: const Icon(Icons.chevron_left_rounded),
                            ),
                            Text(
                              'Página ${state.page + 1} de ${state.totalPages}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                            ),
                            IconButton(
                              onPressed: state.page + 1 < state.totalPages
                                  ? () => context.read<CatalogCubit>().loadProducts(page: state.page + 1)
                                  : null,
                              icon: const Icon(Icons.chevron_right_rounded),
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
    final cleanServ = product.servicio.trim();
    final monogram = cleanServ.isNotEmpty
        ? cleanServ.substring(0, cleanServ.length >= 2 ? 2 : 1).toUpperCase()
        : 'GP';
    final bgTint = product.isServicePayment
        ? const Color(0xFFEFF6FF)
        : (product.isGiftPin ? const Color(0xFFF5F3FF) : const Color(0xFFECFDF5));
    final fgTint = product.isServicePayment
        ? const Color(0xFF1D4ED8)
        : (product.isGiftPin ? const Color(0xFF6D28D9) : const Color(0xFF047857));

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: bgTint,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: product.logoUrl != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(
                            product.logoUrl!,
                            width: 34,
                            height: 34,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Text(
                              monogram,
                              style: TextStyle(fontWeight: FontWeight.w800, color: fgTint, fontSize: 13),
                            ),
                          ),
                        )
                      : Text(
                          monogram,
                          style: TextStyle(fontWeight: FontWeight.w800, color: fgTint, fontSize: 13),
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
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        priceFormatted,
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
