import 'package:flutter/material.dart';
import '../security/biometric_auth_service.dart';

/// Hoja modal de verificación biométrica estricta.
/// Exige sensor biométrico real (`local_auth` con `biometricOnly: true`) y llave aleatoria en KeyStore/Keychain.
class FaceIdScannerSheet extends StatefulWidget {
  final String correo;
  final String title;
  final bool isEnrollment;
  final BiometricAuthService biometricService;

  const FaceIdScannerSheet({
    super.key,
    required this.correo,
    required this.biometricService,
    this.isEnrollment = false,
    this.title = 'Verificación Biométrica Face ID',
  });

  static Future<String?> show(
    BuildContext context, {
    required String correo,
    required BiometricAuthService biometricService,
    bool isEnrollment = false,
    String title = 'Verificación Biométrica Face ID',
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FaceIdScannerSheet(
        correo: correo,
        biometricService: biometricService,
        isEnrollment: isEnrollment,
        title: title,
      ),
    );
  }

  @override
  State<FaceIdScannerSheet> createState() => _FaceIdScannerSheetState();
}

class _FaceIdScannerSheetState extends State<FaceIdScannerSheet> {
  String _status = 'Solicitando autenticación biométrica del dispositivo...';
  String? _error;
  bool _verified = false;

  @override
  void initState() {
    super.initState();
    _runStrictBiometricFlow();
  }

  Future<void> _runStrictBiometricFlow() async {
    setState(() {
      _error = null;
      _verified = false;
      _status = 'Solicitando autenticación biométrica del dispositivo...';
    });

    final supported = await widget.biometricService.isDeviceSupported();
    if (!mounted) return;
    if (!supported) {
      setState(() {
        _error =
            'Este dispositivo o emulador no tiene sensor biométrico configurado. Registra un rostro/huella en Ajustes del dispositivo o usa tu contraseña / código TOTP.';
      });
      return;
    }

    final key = widget.isEnrollment
        ? await widget.biometricService.authenticateAndEnroll(widget.correo)
        : await widget.biometricService.authenticateAndReadKey(widget.correo);

    if (!mounted) return;
    if (key == null) {
      setState(() {
        _error = widget.isEnrollment
            ? 'Autenticación biométrica cancelada o rechazada por el sistema.'
            : 'No se pudo verificar Face ID: llave biométrica no registrada en este dispositivo o verificación rechazada.';
      });
      return;
    }

    setState(() {
      _verified = true;
      _status = 'Identidad biométrica confirmada';
    });
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) Navigator.of(context).pop(key);
    });
  }

  @override
  Widget build(BuildContext context) {
    final color = _error != null
        ? const Color(0xFFEF4444)
        : _verified
            ? const Color(0xFF10B981)
            : const Color(0xFF38BDF8);

    return Container(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
      decoration: const BoxDecoration(
        color: Color(0xFF0F172A),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            widget.title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 20),
          Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: color, width: 3),
              color: color.withValues(alpha: 0.12),
            ),
            child: Icon(
              _error != null
                  ? Icons.gpp_bad_rounded
                  : _verified
                      ? Icons.verified_user_rounded
                      : Icons.face_retouching_natural,
              size: 56,
              color: color,
            ),
          ),
          const SizedBox(height: 18),
          if (_error != null) ...[
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 13),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(null),
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.white70),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _runStrictBiometricFlow,
                    child: const Text('Reintentar'),
                  ),
                ),
              ],
            ),
          ] else
            Text(
              _status,
              textAlign: TextAlign.center,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
        ],
      ),
    );
  }
}
