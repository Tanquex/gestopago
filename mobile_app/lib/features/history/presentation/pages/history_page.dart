import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../checkout/domain/entities/payment_result.dart';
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
    final folio = tx.folioProveedor ?? tx.randomString;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.check_circle_rounded, color: Color(0xFF059669)),
                ),
                const SizedBox(width: 12),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Comprobante Digital', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    Text('Operación Exitosa', style: TextStyle(fontSize: 12, color: Color(0xFF059669), fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF6F7FB),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${tx.nombreServicio} • ${tx.nombreProducto}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  const SizedBox(height: 6),
                  Text(_currency.format(tx.precio), style: const TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.w800, fontSize: 22)),
                  const Divider(height: 20, color: Color(0xFFE2E8F0)),
                  Text('Referencia: ${tx.telefonoReferencia}', style: const TextStyle(fontSize: 13)),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Folio: $folio', style: const TextStyle(fontSize: 13)),
                      GestureDetector(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: folio));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Folio copiado')),
                          );
                        },
                        child: const Icon(Icons.copy_rounded, size: 15, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('Autorización: ${tx.autorizacionProveedor ?? "N/A"}', style: const TextStyle(fontSize: 13)),
                  if (tx.fechaTransaccion != null) ...[
                    const SizedBox(height: 4),
                    Text('Fecha: ${_dateFmt.format(tx.fechaTransaccion!)}', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Listo')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HistoryCubit, HistoryState>(
      builder: (context, state) {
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
                'Aún no tienes compras exitosas registradas.',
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
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: const Icon(Icons.check_circle_rounded, color: Color(0xFF059669), size: 22),
                          ),
                          title: Text(tx.nombreProducto, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                          subtitle: Text(
                            'Folio: ${tx.folioProveedor ?? tx.randomString} • ${tx.fechaTransaccion != null ? _dateFmt.format(tx.fechaTransaccion!) : ""}',
                            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                          ),
                          trailing: Text(
                            _currency.format(tx.precio),
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF059669)),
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
                            ? () => context.read<HistoryCubit>().loadHistory(numCuenta: widget.numCuenta, page: state.page - 1)
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Text('Página ${state.page + 1} de ${state.totalPages}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      IconButton(
                        onPressed: state.page + 1 < state.totalPages
                            ? () => context.read<HistoryCubit>().loadHistory(numCuenta: widget.numCuenta, page: state.page + 1)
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
    );
  }
}
