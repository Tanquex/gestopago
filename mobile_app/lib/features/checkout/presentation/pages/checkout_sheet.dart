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
  final _amountCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _currency = NumberFormat.currency(locale: 'es_MX', symbol: '\$');
  bool _obscurePin = true;

  bool get _isVariableAmount => widget.product.isServicePayment || widget.product.precio <= 0;

  @override
  void initState() {
    super.initState();
    context.read<CheckoutCubit>().reset();
    if (widget.product.isGiftPin) {
      _refCtrl.text = '5512345678';
    }
    _amountCtrl.text = _isVariableAmount ? '100.00' : widget.product.precio.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _refCtrl.dispose();
    _amountCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  void _confirmPurchase({String? faceIdProof}) {
    final parsedAmount = _isVariableAmount
        ? (double.tryParse(_amountCtrl.text.trim()) ?? 0.0)
        : widget.product.precio;
    if (parsedAmount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa un monto mayor a \$0.00 MXN.')),
      );
      return;
    }
    if (_refCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa el teléfono o referencia de servicio.')),
      );
      return;
    }
    if (faceIdProof == null && _pinCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa tu contraseña o autoriza con Face ID.')),
      );
      return;
    }

    final bandera = widget.product.isServicePayment ? 'CON_REFERENCIA' : 'SIN_REFERENCIA';
    context.read<CheckoutCubit>().executePurchase(
          numCuenta: widget.session.numCuenta,
          idServicio: widget.product.idServicio,
          idProducto: widget.product.idProducto,
          precio: parsedAmount,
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
      padding: EdgeInsets.fromLTRB(24, 16, 24, 24 + bottomInset),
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
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  widget.product.servicio.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF64748B),
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.product.producto,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                ),
                if (widget.product.legend != null && widget.product.legend!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Text(widget.product.legend!, style: const TextStyle(color: Color(0xFF475569), fontSize: 12)),
                  ),
                ],
                const SizedBox(height: 16),
                if (state is CheckoutSuccess) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Operación Exitosa', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(0xFF059669))),
                        const SizedBox(height: 8),
                        Text('Folio: ${state.result.folioProveedor ?? state.result.randomString}'),
                        Text('Autorización: ${state.result.autorizacionProveedor ?? "N/A"}'),
                        Text('Saldo restante: ${_currency.format(state.result.saldoRestante)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        if (state.result.pinDigital != null)
                          Text('PIN Digital: ${state.result.pinDigital}', style: const TextStyle(fontWeight: FontWeight.w800)),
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
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Timeout / En Revisión', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFB45309))),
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
                      label: const Text('Verificar Estado Real (confirmTx)'),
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
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Text(state.message, style: const TextStyle(color: Color(0xFF991B1B), fontSize: 12)),
                    ),
                  TextField(
                    controller: _refCtrl,
                    enabled: !isProcessing,
                    keyboardType: widget.product.isServicePayment ? TextInputType.text : TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: widget.product.isServicePayment
                          ? 'Referencia / número de recibo'
                          : 'Teléfono celular (10 dígitos)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_isVariableAmount) ...[
                    TextField(
                      controller: _amountCtrl,
                      enabled: !isProcessing,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Monto a pagar (MXN)',
                      ),
                    ),
                    const SizedBox(height: 12),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Total a pagar', style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
                          Text(
                            _currency.format(widget.product.precio),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _pinCtrl,
                    enabled: !isProcessing,
                    obscureText: _obscurePin,
                    decoration: InputDecoration(
                      labelText: 'Contraseña de autorización',
                      suffixIcon: IconButton(
                        icon: Icon(_obscurePin ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => _obscurePin = !_obscurePin),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: isProcessing ? null : () => _confirmPurchase(),
                    child: isProcessing
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Confirmar y Pagar'),
                  ),
                  if (widget.session.faceIdEnabled) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: isProcessing ? null : _payWithFaceId,
                      icon: const Icon(Icons.face_retouching_natural, size: 20),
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
