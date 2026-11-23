import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/security/biometric_auth_service.dart';
import '../../../../core/widgets/face_id_scanner_sheet.dart';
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
      title: 'Confirmar 2FA con Face ID',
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Verificación 2FA'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.read<AuthCubit>().logout(),
        ),
      ),
      body: BlocListener<AuthCubit, AuthState>(
        listener: (context, state) {
          if (state is AuthError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.message), backgroundColor: Colors.red.shade700),
            );
          }
        },
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.phonelink_lock_rounded, size: 54, color: Color(0xFF0284C7)),
                      const SizedBox(height: 12),
                      const Text(
                        'Autenticación Multifactor (TOTP)',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Ingresa el código temporal de 6 dígitos de Google Authenticator para ${widget.challenge.correo}. La validación se realiza exclusivamente en el servidor.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                      ),
                      if (widget.challenge.demoCurrentOtpHint != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              Text(
                                'Código TOTP activo (Demo): ${widget.challenge.demoCurrentOtpHint}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0369A1),
                                ),
                              ),
                              if (widget.challenge.totpSecret != null)
                                Text(
                                  'Llave Base32: ${widget.challenge.totpSecret}',
                                  style: const TextStyle(fontSize: 11, color: Color(0xFF0C4A6E)),
                                ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      TextField(
                        controller: _otpCtrl,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 24, letterSpacing: 8, fontWeight: FontWeight.bold),
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(
                          labelText: 'Código OTP (6 dígitos)',
                          border: OutlineInputBorder(),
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
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 15),
                                ),
                                child: loading
                                    ? const CircularProgressIndicator(color: Colors.white)
                                    : const Text('Verificar en Servidor'),
                              ),
                              if (widget.challenge.faceIdEnabled) ...[
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: loading ? null : _verifyWithFaceId,
                                  icon: const Icon(Icons.face_retouching_natural),
                                  label: const Text('Validar con Face ID'),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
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
