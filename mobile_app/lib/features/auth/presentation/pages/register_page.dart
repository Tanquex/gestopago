import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/widgets/totp_setup_card.dart';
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
  final _segundoNombreCtrl = TextEditingController();
  final _paternoCtrl = TextEditingController();
  final _maternoCtrl = TextEditingController();
  final _fechaNacCtrl = TextEditingController(text: '1995-05-15');
  final _curpCtrl = TextEditingController();
  final _rfcCtrl = TextEditingController();
  final _correoCtrl = TextEditingController();
  final _telCtrl = TextEditingController();

  final _cpCtrl = TextEditingController();
  final _calleCtrl = TextEditingController();
  final _numExtCtrl = TextEditingController();
  final _coloniaCustomCtrl = TextEditingController();
  final _ocupacionCtrl = TextEditingController();
  final _empresaCtrl = TextEditingController();
  final _ingresoCtrl = TextEditingController(text: '25000');
  final _saldoCtrl = TextEditingController(text: '5000');
  final _passCtrl = TextEditingController();

  String _sexo = 'MASCULINO';
  String _estadoCivil = 'SOLTERO';
  bool _obscure = true;
  bool _checkingRemote = false;
  String? _availabilityError;

  String _emailAvail = 'idle';
  String _phoneAvail = 'idle';
  String _curpAvail = 'idle';
  String _rfcAvail = 'idle';
  Timer? _emailTimer;
  Timer? _phoneTimer;
  Timer? _curpTimer;
  Timer? _rfcTimer;

  // Catálogos reales INEGI / Zippopotam / ESCO / Clearbit
  List<Map<String, String>> _estados = [];
  String? _cveEstado;
  String _estadoNombre = '';
  List<Map<String, String>> _municipios = [];
  String? _cveMunicipio;
  String _municipioNombre = '';
  List<String> _colonias = [];
  String _selectedColonia = '';
  bool _customColonia = false;
  String? _cpInfo;

  static final _xssPattern = RegExp(
    r'<\s*/?\s*(script|iframe|svg|img|object|embed)|javascript:|vbscript:|data:text/html|\bon[a-z]{2,}\s*=|[<>]',
    caseSensitive: false,
  );
  static final _nameRegex = RegExp(r'^[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s]+$');
  static final _emailRegex = RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');
  static final _curpRegex = RegExp(r'^[A-Z]{4}\d{6}[HM][A-Z]{5}[A-Z0-9]\d$');
  static final _rfcRegex = RegExp(r'^[A-ZÑ&]{3,4}\d{6}[A-Z0-9]{3}$');

  @override
  void initState() {
    super.initState();
    _loadEstados();
  }

  Future<void> _loadEstados() async {
    try {
      final list = await context.read<AuthCubit>().fetchEstados();
      if (mounted) setState(() => _estados = list);
    } catch (_) {}
  }

  Future<void> _onCpChanged(String val) async {
    final clean = val.trim();
    if (!RegExp(r'^\d{5}$').hasMatch(clean)) {
      if (_cpInfo != null) setState(() => _cpInfo = null);
      return;
    }
    try {
      final data = await context.read<AuthCubit>().lookupPostalCode(clean);
      if (!mounted) return;
      if (data['encontrado'] == true) {
        final cols = List<String>.from((data['colonias'] as List?) ?? []);
        final muns = List<Map<String, String>>.from(
          ((data['municipios'] as List?) ?? []).map((e) => Map<String, String>.from(e as Map)),
        );
        final cveEstado = data['cveEstado']?.toString() ?? '';
        final rawCveMun = data['cveMunicipio']?.toString() ?? '';
        final munNombre = data['municipio']?.toString() ?? '';
        final hasMun = rawCveMun.isNotEmpty && muns.any((m) => m['clave'] == rawCveMun);
        setState(() {
          _estadoNombre = data['estado']?.toString() ?? '';
          _cveEstado = cveEstado.isNotEmpty ? cveEstado : null;
          _municipios = muns;
          _cveMunicipio = hasMun ? rawCveMun : null;
          _municipioNombre = munNombre;
          _colonias = cols;
          _selectedColonia = cols.isNotEmpty ? cols.first : '';
          _customColonia = false;
          _cpInfo = munNombre.isNotEmpty
              ? '✓ $munNombre, $_estadoNombre (${cols.length} colonias)'
              : '✓ $_estadoNombre (${cols.length} colonias)';
        });
      }
    } catch (_) {}
  }

  Future<void> _onEstadoSelected(String? cve) async {
    if (cve == null) return;
    final found = _estados.firstWhere((e) => e['clave'] == cve, orElse: () => {});
    setState(() {
      _cveEstado = cve;
      _estadoNombre = found['nombre'] ?? '';
      _municipios = [];
      _cveMunicipio = null;
      _municipioNombre = '';
    });
    try {
      final muns = await context.read<AuthCubit>().fetchMunicipios(cve);
      if (mounted) setState(() => _municipios = muns);
    } catch (_) {}
  }

  Future<void> _onMunicipioSelected(String? cveMun) async {
    if (cveMun == null || _cveEstado == null) return;
    final found = _municipios.firstWhere((m) => m['clave'] == cveMun, orElse: () => {});
    setState(() {
      _cveMunicipio = cveMun;
      _municipioNombre = found['nombre'] ?? '';
    });
    try {
      final cols = await context.read<AuthCubit>().fetchColonias(_cveEstado!, cveMun);
      final merged = <String>{..._colonias, ...cols.map((c) => c['nombre'] ?? '').where((s) => s.isNotEmpty)}.toList();
      if (mounted) {
        setState(() {
          _colonias = merged;
          if (_selectedColonia.isEmpty && merged.isNotEmpty) {
            _selectedColonia = merged.first;
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _openApiPicker({
    required String title,
    required TextEditingController targetCtrl,
    required Future<List<Map<String, String>>> Function(String) loader,
    bool allowAddCustom = false,
    Future<void> Function(String)? onAddCustom,
  }) async {
    final searchCtrl = TextEditingController(text: targetCtrl.text);
    List<Map<String, String>> items = [];
    bool loading = true;
    bool adding = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            if (loading && items.isEmpty) {
              loader(searchCtrl.text.trim()).then((res) {
                if (ctx.mounted) {
                  setModalState(() {
                    items = res;
                    loading = false;
                  });
                }
              }).catchError((_) {
                if (ctx.mounted) setModalState(() => loading = false);
              });
            }

            final queryText = searchCtrl.text.trim();
            final hasExactMatch = items.any(
              (item) => (item['nombre'] ?? '').trim().toLowerCase() == queryText.toLowerCase(),
            );
            final showAddButton = allowAddCustom && onAddCustom != null && queryText.length >= 2 && !hasExactMatch;

            return Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
              child: SizedBox(
                height: 440,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: searchCtrl,
                      decoration: InputDecoration(
                        hintText: allowAddCustom ? 'Buscar o escribir nueva empresa...' : 'Buscar en catálogo oficial...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.check_rounded),
                          onPressed: () {
                            targetCtrl.text = searchCtrl.text.trim();
                            Navigator.of(ctx).pop();
                          },
                        ),
                      ),
                      onChanged: (q) async {
                        setModalState(() => loading = true);
                        try {
                          final res = await loader(q.trim());
                          if (ctx.mounted) {
                            setModalState(() {
                              items = res;
                              loading = false;
                            });
                          }
                        } catch (_) {
                          if (ctx.mounted) setModalState(() => loading = false);
                        }
                      },
                    ),
                    if (showAddButton) ...[
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: adding
                            ? null
                            : () async {
                                setModalState(() => adding = true);
                                try {
                                  await onAddCustom(queryText);
                                  targetCtrl.text = queryText;
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                } catch (e) {
                                  if (ctx.mounted) {
                                    setModalState(() => adding = false);
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(content: Text('No se pudo agregar: $e')),
                                    );
                                  }
                                }
                              },
                        icon: adding
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.add_circle_outline_rounded, size: 18),
                        label: Text('Agregar "$queryText" a la lista'),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Expanded(
                      child: loading
                          ? const Center(child: CircularProgressIndicator())
                          : ListView.builder(
                              itemCount: items.length,
                              itemBuilder: (_, i) {
                                final item = items[i];
                                final name = item['nombre'] ?? '';
                                final domain = item['dominio'] ?? '';
                                return ListTile(
                                  title: Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                                  subtitle: domain.isNotEmpty ? Text(domain, style: const TextStyle(fontSize: 11)) : null,
                                  onTap: () {
                                    targetCtrl.text = name;
                                    Navigator.of(ctx).pop();
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _emailTimer?.cancel();
    _phoneTimer?.cancel();
    _curpTimer?.cancel();
    _rfcTimer?.cancel();
    for (final c in [
      _nombreCtrl, _segundoNombreCtrl, _paternoCtrl, _maternoCtrl, _fechaNacCtrl, _curpCtrl,
      _rfcCtrl, _correoCtrl, _telCtrl, _cpCtrl, _calleCtrl, _numExtCtrl,
      _coloniaCustomCtrl, _ocupacionCtrl, _empresaCtrl, _ingresoCtrl, _saldoCtrl, _passCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _setAvailState(String field, String status) {
    setState(() {
      switch (field) {
        case 'correo':
          _emailAvail = status;
          break;
        case 'telefonoMovil':
          _phoneAvail = status;
          break;
        case 'curp':
          _curpAvail = status;
          break;
        case 'rfc':
          _rfcAvail = status;
          break;
      }
    });
  }

  String _currentFieldValue(String field) {
    switch (field) {
      case 'correo':
        return _correoCtrl.text.trim().toLowerCase();
      case 'telefonoMovil':
        return _telCtrl.text.trim();
      case 'curp':
        return _curpCtrl.text.trim().toUpperCase();
      case 'rfc':
        return _rfcCtrl.text.trim().toUpperCase();
      default:
        return '';
    }
  }

  void _scheduleAvailabilityCheck({
    required String field,
    required String value,
    required bool isValid,
  }) {
    Timer? getTimer() {
      switch (field) {
        case 'correo':
          return _emailTimer;
        case 'telefonoMovil':
          return _phoneTimer;
        case 'curp':
          return _curpTimer;
        case 'rfc':
          return _rfcTimer;
        default:
          return null;
      }
    }

    void setTimer(Timer? t) {
      switch (field) {
        case 'correo':
          _emailTimer = t;
          break;
        case 'telefonoMovil':
          _phoneTimer = t;
          break;
        case 'curp':
          _curpTimer = t;
          break;
        case 'rfc':
          _rfcTimer = t;
          break;
      }
    }

    getTimer()?.cancel();
    if (!isValid) {
      _setAvailState(field, 'idle');
      return;
    }

    _setAvailState(field, 'checking');
    final cubit = context.read<AuthCubit>();
    setTimer(Timer(const Duration(milliseconds: 280), () async {
      try {
        final res = await cubit.checkAvailability(
          correo: field == 'correo' ? value : null,
          telefonoMovil: field == 'telefonoMovil' ? value : null,
          curp: field == 'curp' ? value : null,
          rfc: field == 'rfc' ? value : null,
        );
        if (!mounted || _currentFieldValue(field) != value) return;
        final key = field == 'correo'
            ? 'correoDisponible'
            : field == 'telefonoMovil'
                ? 'telefonoDisponible'
                : field == 'curp'
                    ? 'curpDisponible'
                    : 'rfcDisponible';
        final flag = res[key];
        _setAvailState(field, flag == false ? 'taken' : (flag == true ? 'available' : 'idle'));
      } catch (_) {
        if (mounted && _currentFieldValue(field) == value) {
          _setAvailState(field, 'idle');
        }
      }
    }));
  }

  InputDecoration _availabilityDecoration(
    String label,
    String status,
    String takenMsg, {
    bool hideCounter = false,
  }) {
    Widget? suffix;
    String? helper;
    TextStyle? helperStyle;
    String? err;

    if (status == 'checking') {
      suffix = const Padding(
        padding: EdgeInsets.all(12),
        child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
      );
      helper = 'Verificando disponibilidad...';
      helperStyle = const TextStyle(color: Color(0xFF64748B), fontSize: 11);
    } else if (status == 'available') {
      suffix = const Icon(Icons.check_circle_rounded, color: Color(0xFF059669), size: 20);
      helper = 'Disponible';
      helperStyle = const TextStyle(color: Color(0xFF059669), fontSize: 11, fontWeight: FontWeight.w600);
    } else if (status == 'taken') {
      suffix = const Icon(Icons.error_rounded, color: Color(0xFFDC2626), size: 20);
      err = takenMsg;
    }

    return InputDecoration(
      labelText: label,
      counterText: hideCounter ? '' : null,
      suffixIcon: suffix,
      helperText: helper,
      helperStyle: helperStyle,
      errorText: err,
    );
  }

  String? _validateName(String? v, String label, {bool requiredField = true}) {
    final val = v?.trim() ?? '';
    if (_xssPattern.hasMatch(v ?? '')) return 'Caracteres XSS no permitidos en $label';
    if (val.isEmpty) {
      return requiredField ? '$label es obligatorio' : null;
    }
    if (val.length < 2 || val.length > 52) return '$label debe tener entre 2 y 52 caracteres';
    if (!_nameRegex.hasMatch(val)) return 'Solo letras, acentos y espacios';
    return null;
  }

  String? _validateText(String? v, String label, int min, int max, {bool required = true}) {
    final val = v?.trim() ?? '';
    if (_xssPattern.hasMatch(v ?? '')) return 'Caracteres XSS no permitidos en $label';
    if (val.isEmpty) {
      return required ? '$label es obligatorio' : null;
    }
    if (val.length < min || val.length > max) return '$label debe tener entre $min y $max caracteres';
    return null;
  }

  String? _validateBirthDate(String? v) {
    final val = v?.trim() ?? '';
    final parsed = DateTime.tryParse(val);
    if (parsed == null) return 'Formato requerido: AAAA-MM-DD';
    final now = DateTime.now();
    int age = now.year - parsed.year;
    if (now.month < parsed.month || (now.month == parsed.month && now.day < parsed.day)) {
      age--;
    }
    if (age < 18 || age > 100) return 'Edad permitida: 18 a 100 años';
    return null;
  }

  Future<void> _nextOrSubmit() async {
    setState(() => _availabilityError = null);
    if (!_formKey.currentState!.validate()) return;

    if (_step == 0) {
      if (_emailAvail == 'checking' ||
          _phoneAvail == 'checking' ||
          _curpAvail == 'checking' ||
          _rfcAvail == 'checking') {
        setState(() {
          _availabilityError = 'Espera un momento mientras verificamos disponibilidad en tiempo real.';
        });
        return;
      }
      if (_emailAvail == 'taken') {
        setState(() => _availabilityError = 'Este correo electrónico ya se encuentra registrado.');
        return;
      }
      if (_phoneAvail == 'taken') {
        setState(() => _availabilityError = 'Este número de teléfono móvil ya está registrado en otra cuenta.');
        return;
      }
      if (_curpAvail == 'taken' || _rfcAvail == 'taken') {
        setState(() => _availabilityError = 'La CURP o el RFC ingresados ya están registrados.');
        return;
      }

      if (_emailAvail == 'idle' || _phoneAvail == 'idle' || _curpAvail == 'idle' || _rfcAvail == 'idle') {
        setState(() => _checkingRemote = true);
        try {
          final res = await context.read<AuthCubit>().checkAvailability(
                correo: _correoCtrl.text.trim().toLowerCase(),
                curp: _curpCtrl.text.trim().toUpperCase(),
                rfc: _rfcCtrl.text.trim().toUpperCase(),
                telefonoMovil: _telCtrl.text.trim(),
              );
          if (!mounted) return;
          if (res['disponible'] != true) {
            setState(() {
              if (res['correoDisponible'] == false) _emailAvail = 'taken';
              if (res['telefonoDisponible'] == false) _phoneAvail = 'taken';
              if (res['curpDisponible'] == false) _curpAvail = 'taken';
              if (res['rfcDisponible'] == false) _rfcAvail = 'taken';
              _availabilityError = res['mensaje']?.toString() ??
                  'El correo, teléfono móvil, CURP o RFC ya están registrados.';
            });
            return;
          }
        } catch (_) {
        } finally {
          if (mounted) setState(() => _checkingRemote = false);
        }
      }
    }

    if (_step == 1) {
      final colVal = _customColonia ? _coloniaCustomCtrl.text.trim() : _selectedColonia.trim();
      if (_estadoNombre.isEmpty || _municipioNombre.isEmpty || colVal.length < 2) {
        setState(() => _availabilityError = 'Selecciona Estado, Municipio y Colonia del catálogo.');
        return;
      }
    }

    if (_step < 2) {
      setState(() => _step += 1);
      return;
    }

    if (!mounted) return;
    final coloniaFinal = _customColonia ? _coloniaCustomCtrl.text.trim() : _selectedColonia.trim();
    context.read<AuthCubit>().register({
      'nombre': _nombreCtrl.text.trim(),
      if (_segundoNombreCtrl.text.trim().isNotEmpty)
        'segundoNombre': _segundoNombreCtrl.text.trim(),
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
        if (_numExtCtrl.text.trim().isNotEmpty)
          'numeroExterior': _numExtCtrl.text.trim(),
        'colonia': coloniaFinal,
        'municipio': _municipioNombre,
        'estado': _estadoNombre,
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
                            color: const Color(0xFFF6F7FB),
                            borderRadius: BorderRadius.circular(14),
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
                        TotpSetupCard(
                          correo: res.correo,
                          totpSecret: res.totpSecret,
                          otpauthUri: res.otpauthUri,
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

          final loading = state is AuthLoading || _checkingRemote;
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
                          ? 'Paso 1 de 3 • Identidad y correo'
                          : _step == 1
                              ? 'Paso 2 de 3 • Domicilio y empleo (APIs reales)'
                              : 'Paso 3 de 3 • Contraseña segura',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
                    ),
                    if (_availabilityError != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          _availabilityError!,
                          style: const TextStyle(color: Color(0xFF991B1B), fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Form(
                          key: _formKey,
                          autovalidateMode: AutovalidateMode.disabled,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_step == 0) ...[
                                TextFormField(
                                  controller: _nombreCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  maxLength: 52,
                                  textCapitalization: TextCapitalization.words,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s]')),
                                  ],
                                  decoration: const InputDecoration(labelText: 'Nombre * (2–52)', counterText: ''),
                                  validator: (v) => _validateName(v, 'Nombre'),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _segundoNombreCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  maxLength: 52,
                                  textCapitalization: TextCapitalization.words,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s]')),
                                  ],
                                  decoration: const InputDecoration(labelText: 'Segundo nombre (opcional)', counterText: ''),
                                  validator: (v) => _validateName(v, 'Segundo nombre', requiredField: false),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _paternoCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  maxLength: 52,
                                  textCapitalization: TextCapitalization.words,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s]')),
                                  ],
                                  decoration: const InputDecoration(labelText: 'Apellido paterno * (2–52)', counterText: ''),
                                  validator: (v) => _validateName(v, 'Apellido paterno'),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _maternoCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  maxLength: 52,
                                  textCapitalization: TextCapitalization.words,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s]')),
                                  ],
                                  decoration: const InputDecoration(labelText: 'Apellido materno * (2–52)', counterText: ''),
                                  validator: (v) => _validateName(v, 'Apellido materno'),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _correoCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  keyboardType: TextInputType.emailAddress,
                                  decoration: _availabilityDecoration(
                                    'Correo electrónico *',
                                    _emailAvail,
                                    'Este correo ya está registrado. Usa uno distinto.',
                                  ),
                                  onChanged: (v) {
                                    final clean = v.trim().toLowerCase();
                                    final valid = !_xssPattern.hasMatch(v) && _emailRegex.hasMatch(clean);
                                    _scheduleAvailabilityCheck(field: 'correo', value: clean, isValid: valid);
                                  },
                                  validator: (v) {
                                    final val = v?.trim() ?? '';
                                    if (_xssPattern.hasMatch(val)) return 'Caracteres XSS no permitidos';
                                    if (!_emailRegex.hasMatch(val)) return 'Correo inválido';
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _fechaNacCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  decoration: const InputDecoration(labelText: 'Fecha nacimiento (AAAA-MM-DD) *'),
                                  validator: _validateBirthDate,
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _curpCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  maxLength: 18,
                                  textCapitalization: TextCapitalization.characters,
                                  decoration: _availabilityDecoration(
                                    'CURP (18 chars) *',
                                    _curpAvail,
                                    'Esta CURP ya pertenece a otro cliente.',
                                    hideCounter: true,
                                  ),
                                  onChanged: (v) {
                                    final clean = v.trim().toUpperCase();
                                    _scheduleAvailabilityCheck(
                                      field: 'curp',
                                      value: clean,
                                      isValid: _curpRegex.hasMatch(clean),
                                    );
                                  },
                                  validator: (v) => !_curpRegex.hasMatch((v ?? '').trim().toUpperCase()) ? 'CURP inválida' : null,
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _rfcCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  maxLength: 13,
                                  textCapitalization: TextCapitalization.characters,
                                  decoration: _availabilityDecoration(
                                    'RFC (12-13 chars) *',
                                    _rfcAvail,
                                    'Este RFC ya se encuentra registrado.',
                                    hideCounter: true,
                                  ),
                                  onChanged: (v) {
                                    final clean = v.trim().toUpperCase();
                                    _scheduleAvailabilityCheck(
                                      field: 'rfc',
                                      value: clean,
                                      isValid: _rfcRegex.hasMatch(clean),
                                    );
                                  },
                                  validator: (v) => !_rfcRegex.hasMatch((v ?? '').trim().toUpperCase()) ? 'RFC inválido' : null,
                                ),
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
                                TextFormField(
                                  controller: _telCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  maxLength: 10,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  decoration: _availabilityDecoration(
                                    'Teléfono móvil (10 dígitos) *',
                                    _phoneAvail,
                                    'Este número de teléfono móvil ya está registrado en otra cuenta.',
                                    hideCounter: true,
                                  ),
                                  onChanged: (v) {
                                    final clean = v.trim();
                                    final valid = RegExp(r'^\d{10}$').hasMatch(clean);
                                    _scheduleAvailabilityCheck(
                                      field: 'telefonoMovil',
                                      value: clean,
                                      isValid: valid,
                                    );
                                  },
                                  validator: (v) {
                                    final clean = (v ?? '').trim();
                                    if (!RegExp(r'^\d{10}$').hasMatch(clean)) return '10 dígitos exactos';
                                    return null;
                                  },
                                ),
                              ],
                              if (_step == 1) ...[
                                TextFormField(
                                  controller: _cpCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  maxLength: 5,
                                  keyboardType: TextInputType.number,
                                  onChanged: _onCpChanged,
                                  decoration: const InputDecoration(
                                    labelText: 'Código Postal (5 dígitos) *',
                                    hintText: 'Ej. 06600',
                                    counterText: '',
                                  ),
                                  validator: (v) {
                                    final clean = (v ?? '').trim();
                                    final n = int.tryParse(clean);
                                    if (!RegExp(r'^\d{5}$').hasMatch(clean) || n == null || n < 1000) {
                                      return 'CP válido (01000–99999)';
                                    }
                                    return null;
                                  },
                                ),
                                if (_cpInfo != null) ...[
                                  const SizedBox(height: 4),
                                  Text(_cpInfo!, style: const TextStyle(fontSize: 11, color: Color(0xFF059669), fontWeight: FontWeight.w600)),
                                ],
                                const SizedBox(height: 12),
                                DropdownButtonFormField<String>(
                                  initialValue: _cveEstado,
                                  isExpanded: true,
                                  decoration: const InputDecoration(labelText: 'Estado (INEGI) *'),
                                  items: _estados
                                      .map((e) => DropdownMenuItem(value: e['clave'], child: Text(e['nombre'] ?? '')))
                                      .toList(),
                                  onChanged: _onEstadoSelected,
                                ),
                                const SizedBox(height: 12),
                                DropdownButtonFormField<String>(
                                  initialValue: _cveMunicipio,
                                  isExpanded: true,
                                  decoration: const InputDecoration(labelText: 'Municipio / Alcaldía (INEGI) *'),
                                  items: _municipios
                                      .map((m) => DropdownMenuItem(value: m['clave'], child: Text(m['nombre'] ?? '')))
                                      .toList(),
                                  onChanged: _onMunicipioSelected,
                                ),
                                const SizedBox(height: 12),
                                if (_colonias.isNotEmpty && !_customColonia)
                                  DropdownButtonFormField<String>(
                                    initialValue: _colonias.contains(_selectedColonia) ? _selectedColonia : null,
                                    isExpanded: true,
                                    decoration: const InputDecoration(labelText: 'Colonia *'),
                                    items: [
                                      ..._colonias.map((c) => DropdownMenuItem(value: c, child: Text(c))),
                                      const DropdownMenuItem(value: '__OTHER__', child: Text('Otra colonia...')),
                                    ],
                                    onChanged: (v) {
                                      if (v == '__OTHER__') {
                                        setState(() => _customColonia = true);
                                      } else if (v != null) {
                                        setState(() => _selectedColonia = v);
                                      }
                                    },
                                  )
                                else
                                  TextFormField(
                                    controller: _coloniaCustomCtrl,
                                    autovalidateMode: AutovalidateMode.onUserInteraction,
                                    maxLength: 100,
                                    decoration: const InputDecoration(labelText: 'Colonia *', counterText: ''),
                                    validator: (v) => _validateText(v, 'Colonia', 2, 100),
                                  ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _calleCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  maxLength: 150,
                                  decoration: const InputDecoration(labelText: 'Calle *', counterText: ''),
                                  validator: (v) => _validateText(v, 'Calle', 2, 150),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _numExtCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  maxLength: 20,
                                  decoration: const InputDecoration(
                                    labelText: 'Número exterior (opcional)',
                                    hintText: 'Déjalo vacío si es S/N',
                                    counterText: '',
                                  ),
                                  validator: (v) => _validateText(v, 'Número exterior', 1, 20, required: false),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _ocupacionCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  readOnly: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Ocupación (API ESCO) *',
                                    suffixIcon: Icon(Icons.arrow_drop_down_rounded),
                                  ),
                                  validator: (v) => _validateText(v, 'Ocupación', 2, 100),
                                  onTap: () => _openApiPicker(
                                    title: 'Seleccionar Ocupación (ESCO)',
                                    targetCtrl: _ocupacionCtrl,
                                    loader: context.read<AuthCubit>().searchOcupaciones,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _empresaCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  readOnly: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Empresa (API + Lista comunitaria) *',
                                    suffixIcon: Icon(Icons.arrow_drop_down_rounded),
                                  ),
                                  validator: (v) => _validateText(v, 'Empresa', 2, 100),
                                  onTap: () => _openApiPicker(
                                    title: 'Seleccionar o Agregar Empresa',
                                    targetCtrl: _empresaCtrl,
                                    loader: context.read<AuthCubit>().searchEmpresas,
                                    allowAddCustom: true,
                                    onAddCustom: (name) async {
                                      await context.read<AuthCubit>().addCustomEmpresa(name);
                                    },
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _ingresoCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'Ingreso mensual (MXN) *'),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _saldoCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'Saldo apertura cuenta (MXN)'),
                                ),
                              ],
                              if (_step == 2) ...[
                                TextFormField(
                                  controller: _passCtrl,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  obscureText: _obscure,
                                  decoration: InputDecoration(
                                    labelText: 'Contraseña (Min 8 chars, Aa1@) *',
                                    suffixIcon: IconButton(
                                      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                      onPressed: () => setState(() => _obscure = !_obscure),
                                    ),
                                  ),
                                  validator: (v) {
                                    final val = v ?? '';
                                    if (_xssPattern.hasMatch(val)) return 'Caracteres no permitidos';
                                    if (!RegExp(r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[@$!%*?&._#\-])[A-Za-z\d@$!%*?&._#\-]{8,64}$').hasMatch(val)) {
                                      return 'Incluye mayúscula, minúscula, número y símbolo';
                                    }
                                    return null;
                                  },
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
