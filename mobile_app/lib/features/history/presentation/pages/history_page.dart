import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../checkout/domain/entities/payment_result.dart';
import '../../../checkout/presentation/widgets/digital_receipt_dialog.dart';
import '../cubit/history_cubit.dart';

class HistoryPage extends StatefulWidget {
  final String numCuenta;

  const HistoryPage({super.key, required this.numCuenta});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final _currency = NumberFormat.currency(locale: 'es_MX', symbol: '\$');
  final _dateFmt = DateFormat('dd/MM/yyyy HH:mm');

  @override
  void initState() {
    super.initState();
    context.read<HistoryCubit>().loadHistory(numCuenta: widget.numCuenta);
  }

  void _showDetail(PaymentResult tx) {
    DigitalReceiptDialog.show(context, tx);
  }

  Widget _buildFilterBar(String? activeFilter) {
    const filters = <Map<String, String?>>[
      {'label': 'Todos', 'value': null},
      {'label': 'Aceptados', 'value': 'EXITOSA'},
      {'label': 'Rechazados', 'value': 'RECHAZADA'},
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          for (int i = 0; i < filters.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: ChoiceChip(
                label: Center(
                  child: Text(
                    filters[i]['label']!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: activeFilter == filters[i]['value'] ? Colors.white : const Color(0xFF475569),
                    ),
                  ),
                ),
                selected: activeFilter == filters[i]['value'],
                selectedColor: const Color(0xFF0F172A),
                backgroundColor: Colors.white,
                showCheckmark: false,
                side: BorderSide(
                  color: activeFilter == filters[i]['value'] ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                onSelected: (_) {
                  context.read<HistoryCubit>().loadHistory(
                        numCuenta: widget.numCuenta,
                        page: 0,
                        estatus: filters[i]['value'],
                        updateFilter: true,
                      );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HistoryCubit, HistoryState>(
      builder: (context, state) {
        final activeFilter = state is HistoryLoaded
            ? state.activeFilter
            : context.read<HistoryCubit>().currentFilter;

        return Column(
          children: [
            _buildFilterBar(activeFilter),
            Expanded(
              child: Builder(
                builder: (context) {
                  if (state is HistoryLoading) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (state is HistoryError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(state.message, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () => context.read<HistoryCubit>().loadHistory(numCuenta: widget.numCuenta),
                              child: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  if (state is HistoryLoaded) {
                    if (state.purchases.isEmpty) {
                      return const Center(
                        child: Text(
                          'No hay operaciones registradas para este filtro.',
                          style: TextStyle(color: Color(0xFF64748B)),
                        ),
                      );
                    }
                    return Column(
                      children: [
                        Expanded(
                          child: RefreshIndicator(
                            onRefresh: () => context.read<HistoryCubit>().loadHistory(numCuenta: widget.numCuenta),
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: state.purchases.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final tx = state.purchases[index];
                                final isRej = tx.isRejected;
                                final isRev = tx.isUncertain;
                                final iconBg = isRej
                                    ? const Color(0xFFFEF2F2)
                                    : isRev
                                        ? const Color(0xFFFFFBEB)
                                        : const Color(0xFFECFDF5);
                                final accentColor = isRej
                                    ? const Color(0xFFDC2626)
                                    : isRev
                                        ? const Color(0xFFD97706)
                                        : const Color(0xFF059669);
                                final badgeBg = isRej
                                    ? const Color(0xFFFEE2E2)
                                    : isRev
                                        ? const Color(0xFFFEF3C7)
                                        : const Color(0xFFD1FAE5);
                                final statusText = isRej ? 'Rechazado' : (isRev ? 'En revisión' : 'Aceptado');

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
                                  child: ListTile(
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                                    onTap: () => _showDetail(tx),
                                    leading: Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: iconBg,
                                        borderRadius: BorderRadius.circular(13),
                                      ),
                                      child: Icon(
                                        isRej
                                            ? Icons.cancel_rounded
                                            : isRev
                                                ? Icons.schedule_rounded
                                                : Icons.check_circle_rounded,
                                        color: accentColor,
                                        size: 22,
                                      ),
                                    ),
                                    title: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            tx.nombreProducto,
                                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: badgeBg,
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            statusText,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              color: accentColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    subtitle: Text(
                                      'Folio: ${tx.folioProveedor ?? tx.randomString}'
                                      '${tx.autorizacionProveedor != null ? " • Auth: ${tx.autorizacionProveedor}" : ""}'
                                      '${tx.fechaTransaccion != null ? " • ${_dateFmt.format(tx.fechaTransaccion!)}" : ""}',
                                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: Text(
                                      _currency.format(tx.precio),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                        color: accentColor,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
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
                                      ? () => context.read<HistoryCubit>().loadHistory(
                                            numCuenta: widget.numCuenta,
                                            page: state.page - 1,
                                          )
                                      : null,
                                  icon: const Icon(Icons.chevron_left_rounded),
                                ),
                                Text(
                                  'Página ${state.page + 1} de ${state.totalPages}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                                IconButton(
                                  onPressed: state.page + 1 < state.totalPages
                                      ? () => context.read<HistoryCubit>().loadHistory(
                                            numCuenta: widget.numCuenta,
                                            page: state.page + 1,
                                          )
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
      },
    );
  }
}
