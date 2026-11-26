import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'core/network/dio_client.dart';
import 'core/security/biometric_auth_service.dart';
import 'core/storage/secure_storage_service.dart';
import 'core/widgets/face_id_scanner_sheet.dart';
import 'features/auth/data/repositories/auth_repository_impl.dart';
import 'features/auth/domain/entities/user_session.dart';
import 'features/auth/presentation/cubit/auth_cubit.dart';
import 'features/auth/presentation/pages/login_page.dart';
import 'features/auth/presentation/pages/two_factor_page.dart';
import 'features/catalog/data/repositories/catalog_repository_impl.dart';
import 'features/catalog/presentation/cubit/catalog_cubit.dart';
import 'features/catalog/presentation/pages/catalog_page.dart';
import 'features/checkout/data/repositories/checkout_repository_impl.dart';
import 'features/checkout/presentation/cubit/checkout_cubit.dart';
import 'features/history/data/repositories/history_repository_impl.dart';
import 'features/history/presentation/cubit/history_cubit.dart';
import 'features/history/presentation/pages/history_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GestoPagoApp());
}

class GestoPagoApp extends StatefulWidget {
  const GestoPagoApp({super.key});

  @override
  State<GestoPagoApp> createState() => _GestoPagoAppState();
}

class _GestoPagoAppState extends State<GestoPagoApp> {
  late final SecureStorageService _storage;
  late final BiometricAuthService _biometricService;
  late final DioClient _dioClient;
  late final AuthCubit _authCubit;

  @override
  void initState() {
    super.initState();
    _storage = SecureStorageService();
    _biometricService = BiometricAuthService(storage: _storage);
    _dioClient = DioClient(
      storage: _storage,
      onSessionRevoked: () => _authCubit.handleRemoteSessionRevoked(),
    );
    _authCubit = AuthCubit(
      repository: AuthRepositoryImpl(client: _dioClient, storage: _storage),
    )..checkExistingSession();
  }

  @override
  Widget build(BuildContext context) {
    const obsidian = Color(0xFF0F172A);
    const bgCanvas = Color(0xFFF6F7FB);
    const softFill = Color(0xFFF1F5F9);

    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _authCubit),
        BlocProvider(create: (_) => CatalogCubit(repository: CatalogRepositoryImpl(client: _dioClient))),
        BlocProvider(create: (_) => CheckoutCubit(repository: CheckoutRepositoryImpl(client: _dioClient))),
        BlocProvider(create: (_) => HistoryCubit(repository: HistoryRepositoryImpl(client: _dioClient))),
      ],
      child: MaterialApp(
        title: 'GestoPago',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: bgCanvas,
          colorScheme: ColorScheme.fromSeed(
            seedColor: obsidian,
            primary: obsidian,
            surface: Colors.white,
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: bgCanvas,
            foregroundColor: obsidian,
            elevation: 0,
            scrolledUnderElevation: 0,
            centerTitle: false,
          ),
          cardTheme: CardThemeData(
            color: Colors.white,
            elevation: 0,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: softFill,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            labelStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
            hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: obsidian, width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Color(0xFFEF4444), width: 1.2),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Color(0xFFEF4444), width: 1.5),
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: obsidian,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(52),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: obsidian,
              backgroundColor: Colors.white,
              minimumSize: const Size.fromHeight(50),
              side: const BorderSide(color: Color(0xFFE2E8F0)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
          ),
        ),
        home: BlocBuilder<AuthCubit, AuthState>(
          builder: (context, state) {
            if (state is AuthInitial) {
              return const Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            if (state is AuthRequires2fa) {
              return TwoFactorPage(
                challenge: state.challenge,
                biometricService: _biometricService,
              );
            }
            if (state is AuthAuthenticated) {
              return _AuthenticatedShell(
                session: state.session,
                biometricService: _biometricService,
              );
            }
            return LoginPage(biometricService: _biometricService);
          },
        ),
      ),
    );
  }
}

class _AuthenticatedShell extends StatefulWidget {
  final UserSession session;
  final BiometricAuthService biometricService;

  const _AuthenticatedShell({
    required this.session,
    required this.biometricService,
  });

  @override
  State<_AuthenticatedShell> createState() => _AuthenticatedShellState();
}

class _AuthenticatedShellState extends State<_AuthenticatedShell> {
  int _tabIndex = 0;
  bool _hideBalance = false;
  bool _hasLocalBiometricKey = false;
  String? _promptedSessionId;
  final _currency = NumberFormat.currency(locale: 'es_MX', symbol: '\$');

  @override
  void initState() {
    super.initState();
    _checkMobileBiometricAndPrompt();
  }

  @override
  void didUpdateWidget(covariant _AuthenticatedShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session.sessionId != widget.session.sessionId ||
        oldWidget.session.mobileBiometricEnabled != widget.session.mobileBiometricEnabled) {
      _checkMobileBiometricAndPrompt();
    }
  }

  Future<void> _checkMobileBiometricAndPrompt() async {
    final supported = await widget.biometricService.isDeviceSupported();
    final hasLocal = await widget.biometricService.hasLocalEnrolledKey(widget.session.correo);
    if (!mounted) return;
    setState(() => _hasLocalBiometricKey = hasLocal);

    final isReadyOnThisPhone = widget.session.mobileBiometricEnabled && hasLocal;
    if (supported && !isReadyOnThisPhone && _promptedSessionId != widget.session.sessionId) {
      _promptedSessionId = widget.session.sessionId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.fingerprint_rounded, color: Color(0xFF0F172A)),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '¿Activar Huella / Face ID?',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            content: const Text(
              'Activa la biometría de este celular para iniciar sesión y confirmar pagos al instante, sin afectar tu Face ID en la web.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Ahora no'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _enrollFaceId();
                },
                child: const Text('Activar ahora'),
              ),
            ],
          ),
        );
      });
    }
  }

  Future<void> _enrollFaceId() async {
    final descriptor = await FaceIdScannerSheet.show(
      context,
      correo: widget.session.correo,
      biometricService: widget.biometricService,
      isEnrollment: true,
      title: 'Vincular Huella / Face ID',
    );
    if (descriptor != null && mounted) {
      await context.read<AuthCubit>().registerFaceId(descriptor);
      if (mounted) {
        setState(() => _hasLocalBiometricKey = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Biometría móvil vinculada correctamente.')),
        );
      }
    }
  }

  Widget _buildWalletCard() {
    final mobileBioActive = widget.session.mobileBiometricEnabled && _hasLocalBiometricKey;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.16),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -30,
            top: -30,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Saldo disponible',
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12, fontWeight: FontWeight.w500),
                  ),
                  GestureDetector(
                    onTap: () => setState(() => _hideBalance = !_hideBalance),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        _hideBalance ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                        color: Colors.white70,
                        size: 16,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _hideBalance ? '\$••••••' : _currency.format(widget.session.saldoDisponible),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: widget.session.numCuenta));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Número de cuenta copiado')),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.credit_card_rounded, color: Colors.white70, size: 14),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                widget.session.numCuenta,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Icon(Icons.copy_rounded, color: Colors.white54, size: 12),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: mobileBioActive ? null : _enrollFaceId,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: mobileBioActive
                            ? const Color(0xFF10B981).withValues(alpha: 0.18)
                            : Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.fingerprint_rounded,
                            size: 13,
                            color: mobileBioActive ? const Color(0xFF6EE7B7) : Colors.white60,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            mobileBioActive ? 'Biometría activa' : 'Activar huella',
                            style: TextStyle(
                              color: mobileBioActive ? const Color(0xFF6EE7B7) : Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityTab() {
    final mobileBioActive = widget.session.mobileBiometricEnabled && _hasLocalBiometricKey;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildWalletCard(),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 12, offset: const Offset(0, 4)),
            ],
          ),
          child: Column(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFF1F5F9),
                  child: Icon(Icons.face_retouching_natural, color: Color(0xFF0F172A)),
                ),
                title: const Text('Biometría Hardware (Móvil)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: Text(
                  mobileBioActive
                      ? 'Activa en este dispositivo'
                      : widget.session.mobileBiometricEnabled
                          ? 'Registrada en otro celular; vincúlala aquí'
                          : 'Pendiente de vinculación',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                trailing: TextButton(
                  onPressed: _enrollFaceId,
                  child: Text(mobileBioActive ? 'Actualizar' : 'Activar'),
                ),
              ),
              const Divider(height: 1, indent: 18, endIndent: 18, color: Color(0xFFF1F5F9)),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFECFDF5),
                  child: Icon(Icons.verified_user_outlined, color: Color(0xFF059669)),
                ),
                title: const Text('Sesión Única RS256', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: Text(
                  'ID: ${widget.session.sessionId}',
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: () => context.read<AuthCubit>().logout(),
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Cerrar sesión de forma segura'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 820;

    final bodyContent = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: _tabIndex == 0
          ? Column(
              key: const ValueKey('tab_cat'),
              children: [
                _buildWalletCard(),
                Expanded(
                  child: CatalogPage(
                    session: widget.session,
                    biometricService: widget.biometricService,
                    onPurchaseCompleted: () {
                      context.read<HistoryCubit>().loadHistory(numCuenta: widget.session.numCuenta);
                    },
                  ),
                ),
              ],
            )
          : _tabIndex == 1
              ? HistoryPage(key: const ValueKey('tab_hist'), numCuenta: widget.session.numCuenta)
              : KeyedSubtree(key: const ValueKey('tab_sec'), child: _buildSecurityTab()),
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: const Color(0xFF0F172A),
              child: Text(
                widget.session.nombreCliente.trim().isNotEmpty
                    ? widget.session.nombreCliente.trim()[0].toUpperCase()
                    : 'G',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hola, ${widget.session.nombreCliente.split(' ').first}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    widget.session.correo,
                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout_rounded, size: 20),
            onPressed: () => context.read<AuthCubit>().logout(),
          ),
        ],
      ),
      body: isWide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _tabIndex,
                  backgroundColor: Colors.white,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: (idx) {
                    setState(() => _tabIndex = idx);
                    if (idx == 1) {
                      context.read<HistoryCubit>().loadHistory(numCuenta: widget.session.numCuenta);
                    }
                  },
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.grid_view_outlined),
                      selectedIcon: Icon(Icons.grid_view_rounded),
                      label: Text('Catálogo'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.receipt_long_outlined),
                      selectedIcon: Icon(Icons.receipt_long_rounded),
                      label: Text('Historial'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.shield_outlined),
                      selectedIcon: Icon(Icons.shield_rounded),
                      label: Text('Seguridad'),
                    ),
                  ],
                ),
                const VerticalDivider(width: 1, color: Color(0xFFE2E8F0)),
                Expanded(child: bodyContent),
              ],
            )
          : bodyContent,
      bottomNavigationBar: isWide
          ? null
          : Container(
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 16,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: NavigationBar(
                selectedIndex: _tabIndex,
                backgroundColor: Colors.white,
                indicatorColor: const Color(0xFFE2E8F0),
                elevation: 0,
                height: 66,
                onDestinationSelected: (idx) {
                  setState(() => _tabIndex = idx);
                  if (idx == 1) {
                    context.read<HistoryCubit>().loadHistory(numCuenta: widget.session.numCuenta);
                  }
                },
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.grid_view_outlined),
                    selectedIcon: Icon(Icons.grid_view_rounded),
                    label: 'Catálogo',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.receipt_long_outlined),
                    selectedIcon: Icon(Icons.receipt_long_rounded),
                    label: 'Historial',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.shield_outlined),
                    selectedIcon: Icon(Icons.shield_rounded),
                    label: 'Seguridad',
                  ),
                ],
              ),
            ),
    );
  }
}
