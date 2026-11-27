import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/security/biometric_auth_service.dart';
import '../../../../core/widgets/face_id_scanner_sheet.dart';
import '../cubit/auth_cubit.dart';
import 'recover_access_page.dart';
import 'register_page.dart';

class LoginPage extends StatefulWidget {
  final BiometricAuthService biometricService;

  const LoginPage({super.key, required this.biometricService});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _hasLocalBiometric = false;
  bool _useBiometricMode = false;
  Timer? _emailDebounce;

  @override
  void dispose() {
    _emailDebounce?.cancel();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _onEmailChanged(String value) {
    _emailDebounce?.cancel();
    final email = value.trim().toLowerCase();
    if (email.isEmpty || !email.contains('@')) {
      if (_hasLocalBiometric || _useBiometricMode) {
        setState(() {
          _hasLocalBiometric = false;
          _useBiometricMode = false;
        });
      }
      return;
    }
    final authCubit = context.read<AuthCubit>();
    _emailDebounce = Timer(const Duration(milliseconds: 220), () async {
      var hasBio = await widget.biometricService.hasLocalEnrolledKey(email);
      if (hasBio) {
        try {
          final avail = await authCubit.checkAvailability(correo: email);
          if (avail.containsKey('mobileBiometricEnabled')) {
            hasBio = avail['mobileBiometricEnabled'] == true;
          }
        } catch (_) {
          // Conserva estado local si no hay conectividad en este instante
        }
      }
      if (!mounted || _emailCtrl.text.trim().toLowerCase() != email) return;
      setState(() {
        _hasLocalBiometric = hasBio;
        if (!hasBio) _useBiometricMode = false;
      });
    });
  }

  void _submit({bool forceClose = false}) {
    if (!_formKey.currentState!.validate()) return;
    context.read<AuthCubit>().login(
          correo: _emailCtrl.text.trim(),
          password: _passCtrl.text,
          forceClosePreviousSession: forceClose,
          deviceInfo: 'Flutter Mobile App',
        );
  }

  Future<void> _loginWithFaceId() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa tu correo electrónico antes de validar con biometría.')),
      );
      return;
    }
    final descriptor = await FaceIdScannerSheet.show(
      context,
      correo: email,
      biometricService: widget.biometricService,
      title: 'Iniciar Sesión Biométrica',
    );
    if (descriptor != null && mounted) {
      context.read<AuthCubit>().loginWithFaceId(
            correo: email,
            faceIdTemplate: descriptor,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BlocListener<AuthCubit, AuthState>(
        listener: (context, state) {
          if (state is AuthSessionConflict) {
            showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (ctx) => AlertDialog(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                title: const Text('Sesión Activa Detectada', style: TextStyle(fontWeight: FontWeight.w800)),
                content: Text(
                  '${state.message}\n\nDispositivo activo: ${state.activeDevice}\n\n¿Deseas cerrar la sesión anterior y continuar aquí?',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Cancelar'),
                  ),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      if (state.faceIdTemplate != null && state.faceIdTemplate!.isNotEmpty) {
                        context.read<AuthCubit>().loginWithFaceId(
                              correo: state.correo,
                              faceIdTemplate: state.faceIdTemplate!,
                              forceClosePreviousSession: true,
                              deviceInfo: 'Flutter Face ID',
                            );
                      } else {
                        context.read<AuthCubit>().login(
                              correo: state.correo,
                              password: state.password,
                              forceClosePreviousSession: true,
                              deviceInfo: 'Flutter Mobile App',
                            );
                      }
                    },
                    child: const Text('Cerrar anterior y entrar'),
                  ),
                ],
              ),
            );
          } else if (state is AuthError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.message), backgroundColor: const Color(0xFFDC2626)),
            );
          }
        },
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.shield_rounded, color: Color(0xFF34D399), size: 22),
                        ),
                        const SizedBox(width: 12),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('GestoPago', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                            Text('Banca y Servicios Digitales', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              BlocBuilder<AuthCubit, AuthState>(
                                builder: (context, state) {
                                  if (state is AuthUnauthenticated && state.notice != null) {
                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 16),
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF2F2),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: const Color(0xFFFECACA)),
                                      ),
                                      child: Text(
                                        state.notice!,
                                        style: const TextStyle(color: Color(0xFF991B1B), fontSize: 12),
                                      ),
                                    );
                                  }
                                  return const SizedBox.shrink();
                                },
                              ),
                              const Text(
                                'Bienvenido de nuevo',
                                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Inicia sesión con tu cuenta única web/móvil.',
                                style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                              ),
                              const SizedBox(height: 22),
                              TextFormField(
                                controller: _emailCtrl,
                                autovalidateMode: AutovalidateMode.onUserInteraction,
                                keyboardType: TextInputType.emailAddress,
                                onChanged: _onEmailChanged,
                                decoration: const InputDecoration(
                                  labelText: 'Correo electrónico',
                                  prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
                                ),
                                validator: (v) =>
                                    (v == null || !v.contains('@')) ? 'Ingresa un correo válido' : null,
                              ),
                              if (_hasLocalBiometric) ...[
                                const SizedBox(height: 14),
                                SegmentedButton<bool>(
                                  segments: const [
                                    ButtonSegment<bool>(
                                      value: false,
                                      icon: Icon(Icons.lock_outline_rounded, size: 16),
                                      label: Text('Contraseña'),
                                    ),
                                    ButtonSegment<bool>(
                                      value: true,
                                      icon: Icon(Icons.fingerprint_rounded, size: 16),
                                      label: Text('Biometría / Face ID'),
                                    ),
                                  ],
                                  selected: {_useBiometricMode},
                                  onSelectionChanged: (sel) {
                                    setState(() => _useBiometricMode = sel.first);
                                  },
                                ),
                              ],
                              if (!_useBiometricMode) ...[
                                const SizedBox(height: 14),
                                TextFormField(
                                  controller: _passCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  obscureText: _obscure,
                                  decoration: InputDecoration(
                                    labelText: 'Contraseña',
                                    prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                                    suffixIcon: IconButton(
                                      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20),
                                      onPressed: () => setState(() => _obscure = !_obscure),
                                    ),
                                  ),
                                  validator: (v) =>
                                      (v == null || v.length < 6) ? 'Contraseña requerida' : null,
                                ),
                              ],
                              const SizedBox(height: 20),
                              BlocBuilder<AuthCubit, AuthState>(
                                builder: (context, state) {
                                  final loading = state is AuthLoading;
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      if (!_useBiometricMode)
                                        FilledButton(
                                          onPressed: loading ? null : () => _submit(),
                                          child: loading
                                              ? const SizedBox(
                                                  width: 20,
                                                  height: 20,
                                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                                )
                                              : const Text('Continuar'),
                                        )
                                      else
                                        FilledButton.icon(
                                          onPressed: loading ? null : _loginWithFaceId,
                                          icon: const Icon(Icons.fingerprint_rounded, size: 20),
                                          label: const Text('Entrar con Biometría / Face ID'),
                                        ),
                                      const SizedBox(height: 14),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          TextButton(
                                            onPressed: loading
                                                ? null
                                                : () => Navigator.of(context).push(
                                                      MaterialPageRoute(builder: (_) => const RegisterPage()),
                                                    ),
                                            child: const Text('Crear cuenta', style: TextStyle(fontWeight: FontWeight.w700)),
                                          ),
                                          TextButton(
                                            onPressed: loading
                                                ? null
                                                : () => Navigator.of(context).push(
                                                      MaterialPageRoute(builder: (_) => const RecoverAccessPage()),
                                                    ),
                                            child: const Text('Recuperar acceso'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
