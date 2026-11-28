import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../domain/entities/payment_result.dart';
import '../cubit/checkout_cubit.dart';

class DigitalReceiptDialog extends StatefulWidget {
  final PaymentResult tx;
  final bool showRemainingBalance;

  const DigitalReceiptDialog({
    super.key,
    required this.tx,
    this.showRemainingBalance = false,
  });

  static Future<void> show(
    BuildContext context,
    PaymentResult tx, {
    bool showRemainingBalance = false,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => DigitalReceiptDialog(
        tx: tx,
        showRemainingBalance: showRemainingBalance,
      ),
    );
  }

  @override
  State<DigitalReceiptDialog> createState() => _DigitalReceiptDialogState();
}

class _DigitalReceiptDialogState extends State<DigitalReceiptDialog> {
  bool _sendingEmail = false;
  bool? _emailOk;
  String? _emailMessage;
  bool _showTechDetail = false;

  String _friendlyRejectionSummary(String? raw) {
    final clean = (raw ?? '').trim();
    if (clean.isEmpty) {
      return 'La operación fue rechazada por el proveedor.';
    }
    final lower = clean.toLowerCase();
    if (lower.contains('validips') ||
        lower.contains('isvalid=false') ||
        lower.contains('validationcompleted=false')) {
      return 'Rechazada por el proveedor: validación de origen / IP no autorizada.';
    }
    if (clean.startsWith('{') || clean.length > 90) {
      return 'La operación fue rechazada por el proveedor (Autorización -1).';
    }
    return clean;
  }

  String _formatUpcChunks(String upc) {
    if (upc.length >= 6) {
      final mid = (upc.length / 2).ceil();
      return '${upc.substring(0, mid)}  ${upc.substring(mid)}';
    }
    return upc;
  }

  Future<void> _sendEmail() async {
    setState(() {
      _sendingEmail = true;
      _emailMessage = null;
    });
    try {
      final res = await context.read<CheckoutCubit>().sendReceiptEmail(widget.tx.idTransaccion);
      if (!mounted) return;
      setState(() {
        _emailOk = res['enviado'] == true;
        _emailMessage = res['mensaje']?.toString() ?? 'Respuesta recibida del servidor.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _emailOk = false;
        _emailMessage = 'No se pudo enviar el correo en este momento.';
      });
    } finally {
      if (mounted) {
        setState(() => _sendingEmail = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tx = widget.tx;
    final showRemainingBalance = widget.showRemainingBalance;
    final currency = NumberFormat.currency(locale: 'es_MX', symbol: '\$');
    final dateFmt = DateFormat('dd/MM/yyyy HH:mm');
    final upc = (tx.upc ?? '').trim();
    final leyenda = (tx.leyendaCanje ?? '').trim();
    final folio = tx.folioProveedor ?? tx.randomString;
    final fechaTxt = dateFmt.format(tx.fechaTransaccion ?? DateTime.now());
    final isRejected = tx.isRejected;
    final isUncertain = tx.isUncertain;
    final statusBadgeColor = isRejected
        ? const Color(0xFFEF4444).withValues(alpha: 0.22)
        : isUncertain
            ? const Color(0xFFF59E0B).withValues(alpha: 0.22)
            : const Color(0xFF10B981).withValues(alpha: 0.2);
    final statusTextColor = isRejected
        ? const Color(0xFFFCA5A5)
        : isUncertain
            ? const Color(0xFFFDE68A)
            : const Color(0xFF6EE7B7);
    final statusIcon = isRejected
        ? Icons.cancel_rounded
        : isUncertain
            ? Icons.schedule_rounded
            : Icons.check_circle_rounded;
    final statusLabel = isRejected
        ? (showRemainingBalance ? 'Pago rechazado' : 'Operación rechazada')
        : isUncertain
            ? 'En revisión'
            : (showRemainingBalance ? 'Pago confirmado' : 'Operación exitosa');

    return Dialog(
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 410),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Cabecera estilo bancario
              Container(
                color: const Color(0xFF0B1120),
                padding: const EdgeInsets.fromLTRB(22, 18, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.verified_user_rounded, size: 16, color: Color(0xFF34D399)),
                            SizedBox(width: 6),
                            Text(
                              'GestoPago • Comprobante Digital',
                              style: TextStyle(
                                color: Color(0xFFCBD5E1),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded, color: Color(0xFF94A3B8), size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusBadgeColor,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusIcon, size: 13, color: statusTextColor),
                          const SizedBox(width: 5),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: statusTextColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      currency.format(tx.precio),
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${tx.nombreServicio} • ${tx.nombreProducto}',
                      style: const TextStyle(fontSize: 12, color: Color(0xFFCBD5E1)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      fechaTxt,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                    ),
                  ],
                ),
              ),

              // Cuerpo del ticket
              Container(
                color: const Color(0xFFF8FAFC),
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        children: [
                          _ReceiptRow(label: 'Fecha y hora', value: fechaTxt),
                          const SizedBox(height: 8),
                          _ReceiptRow(label: 'Servicio', value: tx.nombreServicio),
                          const SizedBox(height: 8),
                          _ReceiptRow(label: 'Producto', value: tx.nombreProducto),
                          const SizedBox(height: 8),
                          _ReceiptRow(label: 'Cuenta origen', value: tx.numCuenta, mono: true),
                          const SizedBox(height: 8),
                          _ReceiptRow(label: 'Número / Ref.', value: tx.telefonoReferencia, mono: true),
                          const SizedBox(height: 8),
                          _CopyableReceiptRow(
                            label: 'Folio proveedor',
                            value: folio,
                            onCopy: () {
                              Clipboard.setData(ClipboardData(text: folio));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Folio copiado')),
                              );
                            },
                          ),
                          const SizedBox(height: 8),
                          _ReceiptRow(
                            label: 'No. Autorización',
                            value: tx.autorizacionProveedor ?? 'N/A',
                            mono: true,
                          ),
                          if (upc.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: _CopyableReceiptRow(
                                label: 'UPC',
                                value: upc,
                                highlight: true,
                                onCopy: () {
                                  Clipboard.setData(ClipboardData(text: upc));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('UPC copiado')),
                                  );
                                },
                              ),
                            ),
                          ],
                          if (tx.pinDigital != null && tx.pinDigital!.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFA7F3D0)),
                              ),
                              child: _ReceiptRow(
                                label: 'PIN digital',
                                value: tx.pinDigital!,
                                mono: true,
                                valueColor: const Color(0xFF047857),
                              ),
                            ),
                          ],
                          if (leyenda.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'INFORMACIÓN DEL SERVICIO',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.8,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    leyenda,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      height: 1.4,
                                      color: Color(0xFF334155),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (isRejected) ...[
                            const SizedBox(height: 10),
                            Builder(
                              builder: (context) {
                                final rawMsg = (tx.mensajeProveedor ?? '').trim();
                                final friendlyMsg = _friendlyRejectionSummary(rawMsg);
                                final hasExtraDetail = rawMsg.isNotEmpty && rawMsg != friendlyMsg;
                                return Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(11),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF2F2),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFFECACA)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Flexible(
                                            child: Text(
                                              'No se descontó saldo de tu cuenta',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: Color(0xFF991B1B),
                                              ),
                                            ),
                                          ),
                                          if (tx.codigoProveedor != null && tx.codigoProveedor!.isNotEmpty)
                                            Text(
                                              'Cód. ${tx.codigoProveedor}',
                                              style: const TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: Color(0xFFB91C1C),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        friendlyMsg,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                          color: Color(0xFF991B1B),
                                        ),
                                      ),
                                      if (hasExtraDetail) ...[
                                        const SizedBox(height: 4),
                                        InkWell(
                                          onTap: () => setState(() => _showTechDetail = !_showTechDetail),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(vertical: 2),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  _showTechDetail
                                                      ? 'Ocultar detalle técnico'
                                                      : 'Ver detalle técnico',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: Color(0xFFB91C1C),
                                                    decoration: TextDecoration.underline,
                                                  ),
                                                ),
                                                const SizedBox(width: 2),
                                                Icon(
                                                  _showTechDetail
                                                      ? Icons.expand_less_rounded
                                                      : Icons.expand_more_rounded,
                                                  size: 16,
                                                  color: const Color(0xFFB91C1C),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (_showTechDetail) ...[
                                          const SizedBox(height: 4),
                                          Container(
                                            width: double.infinity,
                                            constraints: const BoxConstraints(maxHeight: 110),
                                            padding: const EdgeInsets.all(8),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(alpha: 0.85),
                                              borderRadius: BorderRadius.circular(8),
                                              border: Border.all(color: const Color(0xFFFECACA)),
                                            ),
                                            child: SingleChildScrollView(
                                              child: SelectableText(
                                                rawMsg,
                                                style: const TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 10,
                                                  color: Color(0xFF7F1D1D),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                          if (showRemainingBalance) ...[
                            const Divider(height: 18, color: Color(0xFFE2E8F0)),
                            _ReceiptRow(
                              label: isRejected ? 'Saldo sin cambios' : 'Saldo restante',
                              value: currency.format(tx.saldoRestante),
                              valueColor: isRejected ? const Color(0xFF334155) : const Color(0xFF059669),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (upc.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      // Código de barras UPC (solo si GestoPago devolvió UPC real)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          children: [
                            const Text(
                              'CÓDIGO UNIVERSAL DE PRODUCTO • UPC',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.1,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 44,
                              width: 220,
                              child: CustomPaint(
                                painter: _UpcBarcodePainter(upc),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _formatUpcChunks(upc),
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 2.5,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (_emailMessage != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _emailOk == true ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _emailOk == true ? const Color(0xFFA7F3D0) : const Color(0xFFFDE68A),
                          ),
                        ),
                        child: Text(
                          _emailMessage!,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: _emailOk == true ? const Color(0xFF065F46) : const Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),

                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _sendingEmail ? null : _sendEmail,
                            icon: _sendingEmail
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.mail_outline_rounded, size: 16),
                            label: Text(_sendingEmail ? '...' : 'Correo'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              final resumen = [
                                'COMPROBANTE DIGITAL GESTOPAGO',
                                'Estado: ${tx.estatus}',
                                'Fecha: $fechaTxt',
                                'Servicio: ${tx.nombreServicio} - ${tx.nombreProducto}',
                                'Importe: ${currency.format(tx.precio)}',
                                'Referencia: ${tx.telefonoReferencia}',
                                'Folio: $folio',
                                'Autorización: ${tx.autorizacionProveedor ?? "N/A"}',
                                if (isRejected && tx.codigoProveedor != null) 'Código proveedor: ${tx.codigoProveedor}',
                                if (isRejected && tx.mensajeProveedor != null) 'Motivo: ${tx.mensajeProveedor}',
                                if (upc.isNotEmpty) 'UPC: $upc',
                                if (tx.pinDigital != null) 'PIN Digital: ${tx.pinDigital}',
                                if (leyenda.isNotEmpty) 'Información del servicio: $leyenda',
                              ].join('\n');
                              Clipboard.setData(ClipboardData(text: resumen));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Comprobante copiado al portapapeles')),
                              );
                            },
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: const Text('Copiar'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Listo'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  final String label;
  final String value;
  final bool mono;
  final Color? valueColor;

  const _ReceiptRow({
    required this.label,
    required this.value,
    this.mono = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontFamily: mono ? 'monospace' : null,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: valueColor ?? const Color(0xFF0F172A),
            ),
          ),
        ),
      ],
    );
  }
}

class _CopyableReceiptRow extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;
  final VoidCallback onCopy;

  const _CopyableReceiptRow({
    required this.label,
    required this.value,
    this.highlight = false,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
            color: highlight ? const Color(0xFF334155) : const Color(0xFF64748B),
          ),
        ),
        const SizedBox(width: 8),
        InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onCopy,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: highlight ? 13 : 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: highlight ? 1.1 : 0,
                  color: const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(width: 5),
              const Icon(Icons.copy_rounded, size: 14, color: Color(0xFF64748B)),
            ],
          ),
        ),
      ],
    );
  }
}

class _UpcBarcodePainter extends CustomPainter {
  final String upc;

  _UpcBarcodePainter(this.upc);

  static const _patterns = <List<int>>[
    [3, 1, 2, 1],
    [2, 2, 1, 2],
    [1, 3, 2, 1],
    [2, 1, 3, 1],
    [1, 2, 1, 3],
    [3, 2, 1, 1],
    [1, 1, 3, 2],
    [2, 3, 1, 1],
    [1, 2, 3, 1],
    [3, 1, 1, 2],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF0F172A);
    final modules = <double>[];

    // Calculamos anchos relativos y luego escalamos al ancho disponible
    final rects = <List<double>>[]; // [start, width]
    double cursor = 0;

    void addBar(double w) {
      rects.add([cursor, w]);
      cursor += w;
    }

    void addSpace(double w) {
      cursor += w;
    }

    addBar(2);
    addSpace(2);
    addBar(2);
    addSpace(3);

    for (int i = 0; i < upc.length; i++) {
      final code = upc.codeUnitAt(i);
      final pat = _patterns[code % _patterns.length];
      for (int j = 0; j < pat.length; j++) {
        final w = pat[j] * 1.5;
        if (j.isEven) {
          addBar(w);
        } else {
          addSpace(w);
        }
        addSpace(1.0);
      }
      if (i == 4) {
        addSpace(1.0);
        addBar(1.8);
        addSpace(1.8);
        addBar(1.8);
        addSpace(2.5);
      }
    }

    addBar(2);
    addSpace(2);
    addBar(2);

    if (cursor <= 0) return;
    modules.add(cursor);
    final scale = size.width / cursor;
    for (final r in rects) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(r[0] * scale, 0, r[1] * scale, size.height),
          const Radius.circular(0.8),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _UpcBarcodePainter oldDelegate) => oldDelegate.upc != upc;
}
