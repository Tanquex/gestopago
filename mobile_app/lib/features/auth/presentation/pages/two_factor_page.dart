import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/security/biometric_auth_service.dart';
import '../../../../core/widgets/face_id_scanner_sheet.dart';
import '../../../../core/widgets/totp_setup_card.dart';
import '../../domain/entities/user_session.dart';
import '../cubit/auth_cubit.dart';

class TwoFactorPage extends StatefulWidget {
  final PreAuthChallenge challenge;
  final BiometricAuthService biometricService;

  const TwoFactorPage({
    super.key,
    required this.challenge,
    required this.biometricService,
  });

  @override
  State<TwoFactorPage> createState() => _TwoFactorPageState();
}

class _TwoFactorPageState extends State<TwoFactorPage> {
  final _otpCtrl = TextEditingController();
  bool _showKey = false;
  bool _hasLocalBiometric = false;

  @override
  void initState() {
    super.initState();
    _checkLocalBio();
  }

  Future<void> _checkLocalBio() async {
    final hasLocal = await widget.biometricService.hasLocalEnrolledKey(widget.challenge.correo);
    if (mounted) {
      setState(() => _hasLocalBiometric = hasLocal);
    }
  }

  @override
  void dispose() {
    _otpCtrl.dispose();
    super.dispose();
  }

  void _verifyOtp() {
    final code = _otpCtrl.text.trim();
    if (code.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa el código TOTP de 6 dígitos.')),
      );
      return;
    }
    context.read<AuthCubit>().verify2fa(
          preAuthToken: widget.challenge.preAuthToken,
          codigoOtp: code,
          deviceInfo: 'Flutter Mobile App',
        );
  }

  Future<void> _verifyWithFaceId() async {
    final descriptor = await FaceIdScannerSheet.show(
      context,
      correo: widget.challenge.correo,
      biometricService: widget.biometricService,
      title: 'Confirmar 2FA Biométrico',
    );
    if (descriptor != null && mounted) {
      context.read<AuthCubit>().verify2fa(
            preAuthToken: widget.challenge.preAuthToken,
            useFaceId: true,
            faceIdProof: descriptor,
            deviceInfo: 'Flutter Mobile App (Face ID)',
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final showBioButton = widget.challenge.mobileBiometricEnabled && _hasLocalBiometric;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Verificación 2FA', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.read<AuthCubit>().logout(),
        ),
      ),
      body: BlocListener<AuthCubit, AuthState>(
        listener: (context, state) {
          if (state is AuthError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.message), backgroundColor: const Color(0xFFDC2626)),
            );
          }
        },
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.phonelink_lock_rounded, size: 46, color: Color(0xFF0F172A)),
                      const SizedBox(height: 12),
                      const Text(
                        'Autenticación en 2 pasos',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Ingresa el código temporal de 6 dígitos de Google Authenticator para ${widget.challenge.correo}.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _otpCtrl,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 24, letterSpacing: 8, fontWeight: FontWeight.w800),
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(
                          labelText: 'Código de 6 dígitos',
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 16),
                      BlocBuilder<AuthCubit, AuthState>(
                        builder: (context, state) {
                          final loading = state is AuthLoading;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              FilledButton(
                                onPressed: loading ? null : _verifyOtp,
                                child: loading
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Text('Validar y Entrar'),
                              ),
                              if (showBioButton) ...[
                                const SizedBox(height: 10),
                                OutlinedButton.icon(
                                  onPressed: loading ? null : _verifyWithFaceId,
                                  icon: const Icon(Icons.fingerprint_rounded, size: 20),
                                  label: const Text('Confirmar con Biometría / Face ID'),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                      if (widget.challenge.totpSecret != null) ...[
                        const SizedBox(height: 14),
                        TextButton(
                          onPressed: () => setState(() => _showKey = !_showKey),
                          child: Text(
                            _showKey ? 'Ocultar QR y configuración' : '¿Primera vez? Ver QR y vincular App 2FA',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (_showKey) ...[
                          const SizedBox(height: 6),
                          TotpSetupCard(
                            correo: widget.challenge.correo,
                            totpSecret: widget.challenge.totpSecret!,
                            otpauthUri: widget.challenge.otpauthUri,
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
