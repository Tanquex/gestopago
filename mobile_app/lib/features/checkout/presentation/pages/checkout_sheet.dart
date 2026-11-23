import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../../core/security/biometric_auth_service.dart';
import '../../../../core/widgets/face_id_scanner_sheet.dart';
import '../../../auth/domain/entities/user_session.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';
import '../../../catalog/domain/entities/product.dart';
import '../cubit/checkout_cubit.dart';

class CheckoutSheet extends StatefulWidget {
  final Product product;
  final UserSession session;
  final BiometricAuthService biometricService;
  final VoidCallback onSuccess;

  const CheckoutSheet({
    super.key,
    required this.product,
    required this.session,
    required this.biometricService,
    required this.onSuccess,
  });

  @override
  State<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<CheckoutSheet> {
  final _refCtrl = TextEditingController();
  final _pinCtrl = TextEditingController(text: 'Password123*');
  final _currency = NumberFormat.currency(locale: 'es_MX', symbol: '\$');

  @override
  void initState() {
    super.initState();
    context.read<CheckoutCubit>().reset();
    if (widget.product.isGiftPin) {
      _refCtrl.text = '5512345678';
    }
  }

  @override
  void dispose() {
    _refCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  void _confirmPurchase({String? faceIdProof}) {
    final bandera = widget.product.isServicePayment ? 'CON_REFERENCIA' : 'SIN_REFERENCIA';
    context.read<CheckoutCubit>().executePurchase(
          numCuenta: widget.session.numCuenta,
          idServicio: widget.product.idServicio,
          idProducto: widget.product.idProducto,
          precio: widget.product.precio > 0 ? widget.product.precio : 100.0,
          telefonoReferencia: _refCtrl.text.trim(),
          bandera: bandera,
          pin: faceIdProof == null ? _pinCtrl.text.trim() : null,
          faceIdProof: faceIdProof,
        );
  }

  Future<void> _payWithFaceId() async {
    final descriptor = await FaceIdScannerSheet.show(
      context,
      correo: widget.session.correo,
      biometricService: widget.biometricService,
      title: 'Autorizar Compra con Face ID',
    );
    if (descriptor != null && mounted) {
      _confirmPurchase(faceIdProof: descriptor);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 20, 24, 24 + bottomInset),
      child: SingleChildScrollView(
        child: BlocConsumer<CheckoutCubit, CheckoutState>(
          listener: (context, state) {
            if (state is CheckoutSuccess) {
              context.read<AuthCubit>().updateSaldo(state.result.saldoRestante);
              widget.onSuccess();
            }
          },
          builder: (context, state) {
            final isProcessing = state is CheckoutProcessing;

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.product.producto,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  '${widget.product.servicio} • Precio: ${_currency.format(widget.product.precio)}',
                  style: const TextStyle(color: Color(0xFF0284C7), fontWeight: FontWeight.w700),
                ),
                if (widget.product.legend != null && widget.product.legend!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(widget.product.legend!, style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
                ],
                const SizedBox(height: 16),
                if (state is CheckoutSuccess) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.green.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Compra Exitosa', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.green)),
                        const SizedBox(height: 6),
                        Text('Folio: ${state.result.folioProveedor ?? state.result.randomString}'),
                        Text('Autorización: ${state.result.autorizacionProveedor ?? "N/A"}'),
                        Text('Nuevo saldo: ${_currency.format(state.result.saldoRestante)}'),
                        if (state.result.pinDigital != null)
                          Text('PIN Digital: ${state.result.pinDigital}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Listo'),
                  ),
                ] else if (state is CheckoutUncertain) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.orange.shade300),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Timeout / En Revisión', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange)),
                        const SizedBox(height: 6),
                        Text(state.message),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (state.idTransaccion != null)
                    FilledButton.icon(
                      onPressed: isProcessing
                          ? null
                          : () => context.read<CheckoutCubit>().verifyTimeoutTransaction(state.idTransaccion!),
                      icon: const Icon(Icons.sync_rounded),
                      label: const Text('Verificar Estado Real (confirmTx.do)'),
                    ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cerrar'),
                  ),
                ] else ...[
                  if (state is CheckoutFailure)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(state.message, style: TextStyle(color: Colors.red.shade900)),
                    ),
                  TextField(
                    controller: _refCtrl,
                    enabled: !isProcessing,
                    keyboardType: widget.product.isServicePayment ? TextInputType.text : TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: widget.product.isServicePayment
                          ? 'Referencia del recibo'
                          : 'Teléfono celular (10 dígitos)',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _pinCtrl,
                    enabled: !isProcessing,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'PIN / Contraseña de autorización',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    // Botón bloqueado estrictamente mientras isProcessing == true (anti-doble-clic)
                    onPressed: isProcessing ? null : () => _confirmPurchase(),
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 15)),
                    child: isProcessing
                        ? const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                              SizedBox(width: 10),
                              Text('Procesando operación única...'),
                            ],
                          )
                        : const Text('Confirmar Compra'),
                  ),
                  if (widget.session.faceIdEnabled) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: isProcessing ? null : _payWithFaceId,
                      icon: const Icon(Icons.face_retouching_natural),
                      label: const Text('Autorizar con Face ID'),
                    ),
                  ],
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
