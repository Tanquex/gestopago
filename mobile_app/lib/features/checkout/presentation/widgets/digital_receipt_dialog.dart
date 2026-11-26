import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../domain/entities/payment_result.dart';

class DigitalReceiptDialog extends StatelessWidget {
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

  String _resolveUpc10() {
    final raw = (tx.upc ?? '').replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    if (RegExp(r'^[A-Z0-9]{10}$').hasMatch(raw)) return raw;
    final deterministic = (tx.idTransaccion.abs() * 7919) % 1000000;
    return 'GP${deterministic.toString().padLeft(6, '0')}TX';
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'es_MX', symbol: '\$');
    final dateFmt = DateFormat('dd/MM/yyyy HH:mm');
    final upc = _resolveUpc10();
    final folio = tx.folioProveedor ?? tx.randomString;
    final fechaTxt = dateFmt.format(tx.fechaTransaccion ?? DateTime.now());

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
                        color: const Color(0xFF10B981).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.check_circle_rounded, size: 13, color: Color(0xFF34D399)),
                          const SizedBox(width: 5),
                          Text(
                            showRemainingBalance ? 'Pago confirmado' : 'Operación exitosa',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF6EE7B7),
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
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: _CopyableReceiptRow(
                              label: 'UPC (10 caracteres)',
                              value: upc,
                              highlight: true,
                              onCopy: () {
                                Clipboard.setData(ClipboardData(text: upc));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('UPC de 10 caracteres copiado')),
                                );
                              },
                            ),
                          ),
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
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _ReceiptRow(
                                    label: 'PIN digital',
                                    value: tx.pinDigital!,
                                    mono: true,
                                    valueColor: const Color(0xFF047857),
                                  ),
                                  if (tx.leyendaCanje != null && tx.leyendaCanje!.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      tx.leyendaCanje!,
                                      style: const TextStyle(fontSize: 11, color: Color(0xFF065F46)),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                          if (showRemainingBalance) ...[
                            const Divider(height: 18, color: Color(0xFFE2E8F0)),
                            _ReceiptRow(
                              label: 'Saldo restante',
                              value: currency.format(tx.saldoRestante),
                              valueColor: const Color(0xFF059669),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Código de barras UPC-10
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
                            'CÓDIGO UNIVERSAL DE PRODUCTO • UPC-10',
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
                            '${upc.substring(0, 5)}  ${upc.substring(5)}',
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
                    const SizedBox(height: 14),

                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              final resumen = [
                                'COMPROBANTE DIGITAL GESTOPAGO',
                                'Fecha: $fechaTxt',
                                'Servicio: ${tx.nombreServicio} - ${tx.nombreProducto}',
                                'Importe: ${currency.format(tx.precio)}',
                                'Referencia: ${tx.telefonoReferencia}',
                                'Folio: $folio',
                                'Autorización: ${tx.autorizacionProveedor ?? "N/A"}',
                                'UPC (10 caracteres): $upc',
                                if (tx.pinDigital != null) 'PIN Digital: ${tx.pinDigital}',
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
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Listo'),
                          ),
                        ),
                      ],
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
