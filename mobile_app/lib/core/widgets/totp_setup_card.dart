import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class TotpSetupCard extends StatelessWidget {
  final String correo;
  final String totpSecret;
  final String? otpauthUri;

  const TotpSetupCard({
    super.key,
    required this.correo,
    required this.totpSecret,
    this.otpauthUri,
  });

  String get _effectiveUri {
    final raw = otpauthUri?.trim() ?? '';
    if (raw.startsWith('otpauth://')) return raw;
    final encodedLabel = Uri.encodeComponent('GestoPago:$correo');
    return 'otpauth://totp/$encodedLabel?secret=$totpSecret&issuer=GestoPago';
  }

  Future<void> _openAuthenticatorApp(BuildContext context) async {
    final uri = Uri.parse(_effectiveUri);
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se detectó Google Authenticator o Authy instalado; escanea el QR o copia la clave Base32.',
            ),
          ),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Copia la clave Base32 manualmente en tu app de autenticación.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final uriStr = _effectiveUri;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F7FB),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          const Text(
            'Escanea con Google Authenticator o Authy',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF0F172A)),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: QrImageView(
              data: uriStr,
              version: QrVersions.auto,
              size: 168,
              backgroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => _openAuthenticatorApp(context),
              icon: const Icon(Icons.open_in_new_rounded, size: 17),
              label: const Text('Vincular automáticamente en App 2FA'),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'O copia tu clave Base32 manual:',
            style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 4),
          SelectableText(
            totpSecret,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 14,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.8,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: totpSecret));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Clave TOTP copiada')),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 15),
                label: const Text('Copiar clave'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: uriStr));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Enlace otpauth:// copiado')),
                  );
                },
                icon: const Icon(Icons.link_rounded, size: 15),
                label: const Text('Copiar link'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
