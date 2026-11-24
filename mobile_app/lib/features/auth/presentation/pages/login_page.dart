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

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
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
        const SnackBar(content: Text('Ingresa tu correo antes de usar Face ID.')),
      );
      return;
    }
    final descriptor = await FaceIdScannerSheet.show(
      context,
      correo: email,
      biometricService: widget.biometricService,
      title: 'Iniciar Sesión con Face ID',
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
                title: const Row(
                  children: [
                    Icon(Icons.devices_other_rounded, color: Colors.orange),
                    SizedBox(width: 10),
                    Expanded(child: Text('Sesión Activa Detectada')),
                  ],
                ),
                content: Text(
                  '${state.message}\n\nDispositivo activo: ${state.activeDevice}\n\n¿Deseas cerrar la sesión anterior y continuar aquí?',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Cancelar'),
                  ),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      context.read<AuthCubit>().login(
                            correo: state.correo,
                            password: state.password,
                            forceClosePreviousSession: true,
                            deviceInfo: 'Flutter Mobile App',
                          );
                    },
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Cerrar sesión anterior'),
                  ),
                ],
              ),
            );
          } else if (state is AuthError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.message), backgroundColor: Colors.red.shade700),
            );
          }
        },
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF0284C7)],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Card(
                    elevation: 16,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            BlocBuilder<AuthCubit, AuthState>(
                              builder: (context, state) {
                                if (state is AuthUnauthenticated && state.notice != null) {
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 16),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.red.shade50,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Colors.red.shade200),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(Icons.security_update_warning, color: Colors.red.shade700),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            state.notice!,
                                            style: TextStyle(color: Colors.red.shade900, fontSize: 13),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                return const SizedBox.shrink();
                              },
                            ),
                            const CircleAvatar(
                              radius: 30,
                              backgroundColor: Color(0xFFE0F2FE),
                              child: Icon(Icons.shield_rounded, size: 32, color: Color(0xFF0284C7)),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'GestoPago Digital',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Acceso seguro Keycloak RS256 + AES + 2FA',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                            ),
                            const SizedBox(height: 24),
                            TextFormField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                labelText: 'Correo electrónico',
                                prefixIcon: Icon(Icons.email_outlined),
                                border: OutlineInputBorder(),
                              ),
                              validator: (v) =>
                                  (v == null || !v.contains('@')) ? 'Ingresa un correo válido' : null,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _passCtrl,
                              obscureText: _obscure,
                              decoration: InputDecoration(
                                labelText: 'Contraseña',
                                prefixIcon: const Icon(Icons.lock_outline),
                                border: const OutlineInputBorder(),
                                suffixIcon: IconButton(
                                  icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                                  onPressed: () => setState(() => _obscure = !_obscure),
                                ),
                              ),
                              validator: (v) =>
                                  (v == null || v.length < 6) ? 'Contraseña requerida' : null,
                            ),
                            const SizedBox(height: 20),
                            BlocBuilder<AuthCubit, AuthState>(
                              builder: (context, state) {
                                final loading = state is AuthLoading;
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    FilledButton(
                                      onPressed: loading ? null : () => _submit(),
                                      style: FilledButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(vertical: 15),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                      ),
                                      child: loading
                                          ? const SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                            )
                                          : const Text('Continuar', style: TextStyle(fontSize: 16)),
                                    ),
                                    const SizedBox(height: 12),
                                    OutlinedButton.icon(
                                      onPressed: loading ? null : _loginWithFaceId,
                                      icon: const Icon(Icons.face_retouching_natural),
                                      label: const Text('Ingresar con Face ID'),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(vertical: 14),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        TextButton(
                                          onPressed: loading
                                              ? null
                                              : () => Navigator.of(context).push(
                                                    MaterialPageRoute(builder: (_) => const RegisterPage()),
                                                  ),
                                          child: const Text('Crear cuenta nueva'),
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
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
