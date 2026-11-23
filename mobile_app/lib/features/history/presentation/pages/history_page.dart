import 'package:flutter/material.dart';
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
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(tx.nombreProducto),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Servicio: ${tx.nombreServicio}'),
            Text('Importe: ${_currency.format(tx.precio)}'),
            Text('Referencia: ${tx.telefonoReferencia}'),
            Text('Folio proveedor: ${tx.folioProveedor ?? "N/A"}'),
            Text('Autorización: ${tx.autorizacionProveedor ?? "N/A"}'),
            Text('Llave idempotencia: ${tx.randomString}'),
            if (tx.fechaTransaccion != null)
              Text('Fecha: ${_dateFmt.format(tx.fechaTransaccion!)}'),
          ],
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar')),
        ],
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(state.message),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => context.read<HistoryCubit>().loadHistory(numCuenta: widget.numCuenta),
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          );
        }
        if (state is HistoryLoaded) {
          if (state.purchases.isEmpty) {
            return const Center(child: Text('Aún no tienes compras exitosas registradas.'));
          }
          return Column(
            children: [
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => context.read<HistoryCubit>().loadHistory(numCuenta: widget.numCuenta),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: state.purchases.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final tx = state.purchases[index];
                      return Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        child: ListTile(
                          onTap: () => _showDetail(tx),
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFFDCFCE7),
                            child: Icon(Icons.check_circle, color: Color(0xFF16A34A)),
                          ),
                          title: Text(tx.nombreProducto, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(
                            'Ref: ${tx.folioProveedor ?? tx.randomString}\n${tx.fechaTransaccion != null ? _dateFmt.format(tx.fechaTransaccion!) : ""}',
                          ),
                          isThreeLine: true,
                          trailing: Text(
                            _currency.format(tx.precio),
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                        ),
                      );
                    },
                  ),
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
                            ? () => context.read<HistoryCubit>().loadHistory(numCuenta: widget.numCuenta, page: state.page - 1)
                            : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Text('Página ${state.page + 1} de ${state.totalPages}'),
                      IconButton(
                        onPressed: state.page + 1 < state.totalPages
                            ? () => context.read<HistoryCubit>().loadHistory(numCuenta: widget.numCuenta, page: state.page + 1)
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
    );
  }
}
