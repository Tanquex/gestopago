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
  int _step = 0;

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
  bool _obscure = true;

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

  void _nextOrSubmit() {
    if (!_formKey.currentState!.validate()) return;
    if (_step < 2) {
      setState(() => _step += 1);
      return;
    }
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
      appBar: AppBar(
        title: const Text('Crear cuenta', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
      ),
      body: BlocConsumer<AuthCubit, AuthState>(
        listener: (context, state) {
          if (state is AuthError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.message), backgroundColor: const Color(0xFFDC2626)),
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
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.check_circle_rounded, size: 54, color: Color(0xFF059669)),
                        const SizedBox(height: 12),
                        const Text('Cuenta Creada Exitosamente', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(res.nombreCompleto, style: const TextStyle(color: Color(0xFF64748B))),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Correo: ${res.correo}', style: const TextStyle(fontSize: 13)),
                              const SizedBox(height: 4),
                              Text('Cuenta: ${res.numCuenta}', style: const TextStyle(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              Text('Saldo inicial: \$${res.saldoDisponible.toStringAsFixed(2)} MXN', style: const TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            children: [
                              const Text('Clave Base32 para Google Authenticator:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                              const SizedBox(height: 8),
                              SelectableText(res.totpSecret, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 2)),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: res.totpSecret));
                                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Clave TOTP copiada')));
                                },
                                icon: const Icon(Icons.copy, size: 16),
                                label: const Text('Copiar clave'),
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
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        for (int i = 0; i < 3; i++)
                          Expanded(
                            child: Container(
                              margin: EdgeInsets.only(right: i < 2 ? 8 : 0),
                              height: 5,
                              decoration: BoxDecoration(
                                color: i <= _step ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _step == 0
                          ? 'Paso 1 de 3 • Identidad personal'
                          : _step == 1
                              ? 'Paso 2 de 3 • Domicilio y actividad'
                              : 'Paso 3 de 3 • Credenciales de acceso',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_step == 0) ...[
                                TextFormField(controller: _nombreCtrl, decoration: const InputDecoration(labelText: 'Nombre *'), validator: (v) => (v == null || v.trim().length < 2) ? 'Requerido' : null),
                                const SizedBox(height: 12),
                                TextFormField(controller: _paternoCtrl, decoration: const InputDecoration(labelText: 'Apellido paterno *'), validator: (v) => (v == null || v.trim().length < 2) ? 'Requerido' : null),
                                const SizedBox(height: 12),
                                TextFormField(controller: _maternoCtrl, decoration: const InputDecoration(labelText: 'Apellido materno *'), validator: (v) => (v == null || v.trim().length < 2) ? 'Requerido' : null),
                                const SizedBox(height: 12),
                                TextFormField(controller: _fechaNacCtrl, decoration: const InputDecoration(labelText: 'Fecha nacimiento (AAAA-MM-DD) *')),
                                const SizedBox(height: 12),
                                TextFormField(controller: _curpCtrl, maxLength: 18, decoration: const InputDecoration(labelText: 'CURP (18 caracteres) *', counterText: ''), validator: (v) => (v == null || v.trim().length != 18) ? 'CURP de 18 caracteres' : null),
                                const SizedBox(height: 12),
                                TextFormField(controller: _rfcCtrl, maxLength: 13, decoration: const InputDecoration(labelText: 'RFC (12-13 caracteres) *', counterText: ''), validator: (v) => (v == null || v.trim().length < 12) ? 'RFC válido requerido' : null),
                                const SizedBox(height: 12),
                                DropdownButtonFormField<String>(
                                  initialValue: _sexo,
                                  decoration: const InputDecoration(labelText: 'Sexo'),
                                  items: const [DropdownMenuItem(value: 'MASCULINO', child: Text('MASCULINO')), DropdownMenuItem(value: 'FEMENINO', child: Text('FEMENINO'))],
                                  onChanged: (v) => setState(() => _sexo = v ?? 'MASCULINO'),
                                ),
                                const SizedBox(height: 12),
                                DropdownButtonFormField<String>(
                                  initialValue: _estadoCivil,
                                  decoration: const InputDecoration(labelText: 'Estado civil'),
                                  items: const [DropdownMenuItem(value: 'SOLTERO', child: Text('SOLTERO')), DropdownMenuItem(value: 'CASADO', child: Text('CASADO'))],
                                  onChanged: (v) => setState(() => _estadoCivil = v ?? 'SOLTERO'),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(controller: _telCtrl, maxLength: 10, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Teléfono móvil (10 dígitos) *', counterText: ''), validator: (v) => (v == null || v.trim().length != 10) ? '10 dígitos exactos' : null),
                              ],
                              if (_step == 1) ...[
                                TextFormField(controller: _calleCtrl, decoration: const InputDecoration(labelText: 'Calle *'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null),
                                const SizedBox(height: 12),
                                TextFormField(controller: _numExtCtrl, decoration: const InputDecoration(labelText: 'Número exterior *'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null),
                                const SizedBox(height: 12),
                                TextFormField(controller: _coloniaCtrl, decoration: const InputDecoration(labelText: 'Colonia *'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null),
                                const SizedBox(height: 12),
                                TextFormField(controller: _municipioCtrl, decoration: const InputDecoration(labelText: 'Municipio / Alcaldía *'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null),
                                const SizedBox(height: 12),
                                TextFormField(controller: _estadoCtrl, decoration: const InputDecoration(labelText: 'Estado *'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null),
                                const SizedBox(height: 12),
                                TextFormField(controller: _cpCtrl, maxLength: 5, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Código Postal (5 dígitos) *', counterText: ''), validator: (v) => (v == null || v.trim().length != 5) ? '5 dígitos' : null),
                                const SizedBox(height: 12),
                                TextFormField(controller: _ocupacionCtrl, decoration: const InputDecoration(labelText: 'Ocupación *'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null),
                                const SizedBox(height: 12),
                                TextFormField(controller: _empresaCtrl, decoration: const InputDecoration(labelText: 'Empresa *'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null),
                                const SizedBox(height: 12),
                                TextFormField(controller: _ingresoCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Ingreso mensual (MXN) *')),
                                const SizedBox(height: 12),
                                TextFormField(controller: _saldoCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Saldo apertura cuenta (MXN)')),
                              ],
                              if (_step == 2) ...[
                                TextFormField(controller: _correoCtrl, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Correo electrónico *'), validator: (v) => (v == null || !v.contains('@')) ? 'Correo inválido' : null),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _passCtrl,
                                  obscureText: _obscure,
                                  decoration: InputDecoration(
                                    labelText: 'Contraseña (Min 8 chars, Aa1@) *',
                                    suffixIcon: IconButton(
                                      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                      onPressed: () => setState(() => _obscure = !_obscure),
                                    ),
                                  ),
                                  validator: (v) => (v == null || v.length < 8) ? 'Mínimo 8 caracteres' : null,
                                ),
                              ],
                              const SizedBox(height: 20),
                              Row(
                                children: [
                                  if (_step > 0) ...[
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: loading ? null : () => setState(() => _step -= 1),
                                        child: const Text('Anterior'),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                  ],
                                  Expanded(
                                    child: FilledButton(
                                      onPressed: loading ? null : _nextOrSubmit,
                                      child: loading
                                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                          : Text(_step < 2 ? 'Siguiente' : 'Crear Cuenta'),
                                    ),
                                  ),
                                ],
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
          );
        },
      ),
    );
  }
}
