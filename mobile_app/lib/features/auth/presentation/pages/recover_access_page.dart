import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../cubit/auth_cubit.dart';

class RecoverAccessPage extends StatefulWidget {
  const RecoverAccessPage({super.key});

  @override
  State<RecoverAccessPage> createState() => _RecoverAccessPageState();
}

class _RecoverAccessPageState extends State<RecoverAccessPage> {
  final _formKey = GlobalKey<FormState>();
  final _correoCtrl = TextEditingController();
  final _curpCtrl = TextEditingController();
  final _rfcCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  @override
  void dispose() {
    _correoCtrl.dispose();
    _curpCtrl.dispose();
    _rfcCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    context.read<AuthCubit>().recoverAccess(
      correo: _correoCtrl.text.trim(),
      curp: _curpCtrl.text.trim(),
      rfc: _rfcCtrl.text.trim(),
      newPassword: _passCtrl.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recuperar Acceso y 2FA')),
      body: BlocConsumer<AuthCubit, AuthState>(
        listener: (context, state) {
          if (state is AuthError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.message), backgroundColor: Colors.red.shade700),
            );
          }
        },
        builder: (context, state) {
          if (state is AuthRegistrationSuccess) {
            final res = state.result;
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.verified_user_rounded, size: 54, color: Color(0xFF10B981)),
                        const SizedBox(height: 12),
                        const Text('Acceso y 2FA Actualizados', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        const Text('Nueva llave TOTP para Google Authenticator:', textAlign: TextAlign.center),
                        const SizedBox(height: 8),
                        SelectableText(
                          res.totpSecret,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 2),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () => Clipboard.setData(ClipboardData(text: res.totpSecret)),
                          icon: const Icon(Icons.copy, size: 16),
                          label: const Text('Copiar nueva clave Base32'),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () {
                            context.read<AuthCubit>().backToLogin();
                            Navigator.of(context).pop();
                          },
                          child: const Text('Volver al Login'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          final loading = state is AuthLoading;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Valida tu identidad con Correo, CURP y RFC para restablecer tu contraseña y generar una nueva clave 2FA.',
                    style: TextStyle(fontSize: 13, color: Colors.black54),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _correoCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Correo electrónico', border: OutlineInputBorder()),
                    validator: (v) => (v == null || !v.contains('@')) ? 'Correo inválido' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _curpCtrl,
                    maxLength: 18,
                    decoration: const InputDecoration(labelText: 'CURP', border: OutlineInputBorder()),
                    validator: (v) => (v == null || v.trim().length != 18) ? 'CURP de 18 caracteres' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _rfcCtrl,
                    maxLength: 13,
                    decoration: const InputDecoration(labelText: 'RFC', border: OutlineInputBorder()),
                    validator: (v) => (v == null || v.trim().length < 12) ? 'RFC inválido' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Nueva contraseña (Min 8, Aa1@)', border: OutlineInputBorder()),
                    validator: (v) => (v == null || v.length < 8) ? 'Mínimo 8 caracteres' : null,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: loading ? null : _submit,
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 15)),
                    child: loading ? const CircularProgressIndicator(color: Colors.white) : const Text('Restablecer Acceso y 2FA'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
