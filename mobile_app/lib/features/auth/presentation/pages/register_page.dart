import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../cubit/auth_cubit.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _nombreCtrl = TextEditingController();
  final _paternoCtrl = TextEditingController();
  final _maternoCtrl = TextEditingController();
  final _fechaNacCtrl = TextEditingController(text: '1995-05-15');
  final _curpCtrl = TextEditingController();
  final _rfcCtrl = TextEditingController();
  final _correoCtrl = TextEditingController();
  final _telCtrl = TextEditingController();
  final _calleCtrl = TextEditingController();
  final _numExtCtrl = TextEditingController();
  final _coloniaCtrl = TextEditingController();
  final _municipioCtrl = TextEditingController();
  final _estadoCtrl = TextEditingController(text: 'Ciudad de México');
  final _cpCtrl = TextEditingController();
  final _ocupacionCtrl = TextEditingController();
  final _empresaCtrl = TextEditingController();
  final _ingresoCtrl = TextEditingController(text: '25000');
  final _saldoCtrl = TextEditingController(text: '5000');
  final _passCtrl = TextEditingController();
  String _sexo = 'MASCULINO';
  String _estadoCivil = 'SOLTERO';

  @override
  void dispose() {
    for (final c in [
      _nombreCtrl, _paternoCtrl, _maternoCtrl, _fechaNacCtrl, _curpCtrl,
      _rfcCtrl, _correoCtrl, _telCtrl, _calleCtrl, _numExtCtrl, _coloniaCtrl,
      _municipioCtrl, _estadoCtrl, _cpCtrl, _ocupacionCtrl, _empresaCtrl,
      _ingresoCtrl, _saldoCtrl, _passCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    context.read<AuthCubit>().register({
      'nombre': _nombreCtrl.text.trim(),
      'apellidoPaterno': _paternoCtrl.text.trim(),
      'apellidoMaterno': _maternoCtrl.text.trim(),
      'fechaNacimiento': _fechaNacCtrl.text.trim(),
      'curp': _curpCtrl.text.trim().toUpperCase(),
      'rfc': _rfcCtrl.text.trim().toUpperCase(),
      'sexo': _sexo,
      'nacionalidad': 'Mexicana',
      'estadoCivil': _estadoCivil,
      'correo': _correoCtrl.text.trim().toLowerCase(),
      'telefonoMovil': _telCtrl.text.trim(),
      'domicilio': {
        'calle': _calleCtrl.text.trim(),
        'numeroExterior': _numExtCtrl.text.trim(),
        'colonia': _coloniaCtrl.text.trim(),
        'municipio': _municipioCtrl.text.trim(),
        'estado': _estadoCtrl.text.trim(),
        'codigoPostal': _cpCtrl.text.trim(),
        'pais': 'México',
      },
      'ocupacion': _ocupacionCtrl.text.trim(),
      'empresa': _empresaCtrl.text.trim(),
      'ingresoMensual': double.tryParse(_ingresoCtrl.text.trim()) ?? 25000,
      'saldoInicial': double.tryParse(_saldoCtrl.text.trim()) ?? 0,
      'password': _passCtrl.text,
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Crear Cuenta Nueva')),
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
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.check_circle_rounded, size: 56, color: Color(0xFF10B981)),
                        const SizedBox(height: 12),
                        const Text('Cuenta Creada Exitosamente', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        Text(res.nombreCompleto, style: const TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(14)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Correo: ${res.correo}'),
                              Text('Cuenta: ${res.numCuenta}', style: const TextStyle(fontWeight: FontWeight.bold)),
                              Text('Saldo inicial: \$${res.saldoDisponible.toStringAsFixed(2)} MXN'),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: const Color(0xFFE0F2FE), borderRadius: BorderRadius.circular(14)),
                          child: Column(
                            children: [
                              const Text(
                                'Vincula esta llave en Google Authenticator:',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              const SizedBox(height: 8),
                              SelectableText(
                                res.totpSecret,
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 2),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: res.totpSecret));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Clave TOTP copiada al portapapeles')),
                                  );
                                },
                                icon: const Icon(Icons.copy, size: 16),
                                label: const Text('Copiar clave Base32'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: () {
                            context.read<AuthCubit>().backToLogin();
                            Navigator.of(context).pop();
                          },
                          child: const Text('Ir a Iniciar Sesión'),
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
                  TextFormField(controller: _nombreCtrl, decoration: const InputDecoration(labelText: 'Nombre *', border: OutlineInputBorder()), validator: (v) => (v == null || v.trim().length < 2) ? 'Requerido' : null),
                  const SizedBox(height: 12),
                  TextFormField(controller: _paternoCtrl, decoration: const InputDecoration(labelText: 'Apellido paterno *', border: OutlineInputBorder()), validator: (v) => (v == null || v.trim().length < 2) ? 'Requerido' : null),
                  const SizedBox(height: 12),
                  TextFormField(controller: _maternoCtrl, decoration: const InputDecoration(labelText: 'Apellido materno *', border: OutlineInputBorder()), validator: (v) => (v == null || v.trim().length < 2) ? 'Requerido' : null),
                  const SizedBox(height: 12),
                  TextFormField(controller: _fechaNacCtrl, decoration: const InputDecoration(labelText: 'Fecha nacimiento (AAAA-MM-DD) *', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: _curpCtrl, maxLength: 18, decoration: const InputDecoration(labelText: 'CURP (18 chars) *', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: _rfcCtrl, maxLength: 13, decoration: const InputDecoration(labelText: 'RFC (12-13 chars) *', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _sexo,
                    decoration: const InputDecoration(labelText: 'Sexo', border: OutlineInputBorder()),
                    items: const [DropdownMenuItem(value: 'MASCULINO', child: Text('MASCULINO')), DropdownMenuItem(value: 'FEMENINO', child: Text('FEMENINO'))],
                    onChanged: (v) => setState(() => _sexo = v ?? 'MASCULINO'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _estadoCivil,
                    decoration: const InputDecoration(labelText: 'Estado civil', border: OutlineInputBorder()),
                    items: const [DropdownMenuItem(value: 'SOLTERO', child: Text('SOLTERO')), DropdownMenuItem(value: 'CASADO', child: Text('CASADO'))],
                    onChanged: (v) => setState(() => _estadoCivil = v ?? 'SOLTERO'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(controller: _telCtrl, maxLength: 10, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Teléfono móvil (10 dígitos) *', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: _calleCtrl, decoration: const InputDecoration(labelText: 'Calle *', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: _numExtCtrl, decoration: const InputDecoration(labelText: 'Número exterior *', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: _coloniaCtrl, decoration: const InputDecoration(labelText: 'Colonia *', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: _municipioCtrl, decoration: const InputDecoration(labelText: 'Municipio / Alcaldía *', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: _estadoCtrl, decoration: const InputDecoration(labelText: 'Estado *', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: _cpCtrl, maxLength: 5, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Código Postal (5 dígitos) *', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: _ocupacionCtrl, decoration: const InputDecoration(labelText: 'Ocupación *', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: _empresaCtrl, decoration: const InputDecoration(labelText: 'Empresa *', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: _ingresoCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Ingreso mensual (MXN) *', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: _saldoCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Saldo apertura cuenta (MXN)', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: _correoCtrl, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Correo electrónico *', border: OutlineInputBorder()), validator: (v) => (v == null || !v.contains('@')) ? 'Correo inválido' : null),
                  const SizedBox(height: 12),
                  TextFormField(controller: _passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Contraseña (Min 8 chars, Aa1@) *', border: OutlineInputBorder()), validator: (v) => (v == null || v.length < 8) ? 'Mínimo 8 caracteres' : null),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: loading ? null : _submit,
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 15)),
                    child: loading ? const CircularProgressIndicator(color: Colors.white) : const Text('Crear Cuenta y Clave 2FA'),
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
