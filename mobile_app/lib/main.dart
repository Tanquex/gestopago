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
    const slate900 = Color(0xFF0F172A);
    const slate200 = Color(0xFFE2E8F0);
    const bgCanvas = Color(0xFFF8FAFC);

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
            seedColor: slate900,
            primary: slate900,
            surface: Colors.white,
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Colors.white,
            foregroundColor: slate900,
            elevation: 0,
            scrolledUnderElevation: 0.5,
          ),
          cardTheme: CardThemeData(
            color: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: slate200),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: bgCanvas,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: slate200),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: slate200),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: slate900, width: 1.5),
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: slate900,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: slate900,
              minimumSize: const Size.fromHeight(48),
              side: const BorderSide(color: slate200),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              textStyle: const TextWeightW600().style,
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

class TextWeightW600 {
  const TextWeightW600();
  TextStyle get style => const TextStyle(fontWeight: FontWeight.w600, fontSize: 14);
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
  final _currency = NumberFormat.currency(locale: 'es_MX', symbol: '\$');

  Future<void> _enrollFaceId() async {
    final descriptor = await FaceIdScannerSheet.show(
      context,
      correo: widget.session.correo,
      biometricService: widget.biometricService,
      isEnrollment: true,
      title: 'Registrar Face ID en tu cuenta',
    );
    if (descriptor != null && mounted) {
      await context.read<AuthCubit>().registerFaceId(descriptor);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Biometría vinculada correctamente.')),
        );
      }
    }
  }

  Widget _buildWalletCard() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Saldo disponible',
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12, fontWeight: FontWeight.w500),
              ),
              InkWell(
                onTap: () => setState(() => _hideBalance = !_hideBalance),
                child: Icon(
                  _hideBalance ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: const Color(0xFF94A3B8),
                  size: 18,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _hideBalance ? '\$••••••' : _currency.format(widget.session.saldoDisponible),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: widget.session.numCuenta));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Número de cuenta copiado')),
                    );
                  },
                  child: Text(
                    'Cuenta: ${widget.session.numCuenta}',
                    style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: widget.session.faceIdEnabled
                      ? const Color(0xFF10B981).withValues(alpha: 0.18)
                      : Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  widget.session.faceIdEnabled ? 'Biometría activa' : 'Sin Face ID',
                  style: TextStyle(
                    color: widget.session.faceIdEnabled ? const Color(0xFF6EE7B7) : Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildWalletCard(),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.face_retouching_natural, color: Color(0xFF0F172A)),
            title: const Text('Autenticación Biométrica (Face ID)', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(widget.session.faceIdEnabled ? 'Vinculada a este dispositivo' : 'Pendiente de registro'),
            trailing: TextButton(
              onPressed: _enrollFaceId,
              child: Text(widget.session.faceIdEnabled ? 'Actualizar' : 'Activar'),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const Icon(Icons.verified_user_outlined, color: Color(0xFF059669)),
            title: const Text('Sesión Única RS256', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('ID: ${widget.session.sessionId}'),
          ),
        ),
        const SizedBox(height: 16),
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

    final bodyContent = IndexedStack(
      index: _tabIndex,
      children: [
        Column(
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
        ),
        HistoryPage(numCuenta: widget.session.numCuenta),
        _buildSecurityTab(),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.session.nombreCliente,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => context.read<AuthCubit>().logout(),
          ),
        ],
      ),
      body: isWide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _tabIndex,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: (idx) {
                    setState(() => _tabIndex = idx);
                    if (idx == 1) {
                      context.read<HistoryCubit>().loadHistory(numCuenta: widget.session.numCuenta);
                    }
                  },
                  destinations: const [
                    NavigationRailDestination(icon: Icon(Icons.storefront_outlined), label: Text('Catálogo')),
                    NavigationRailDestination(icon: Icon(Icons.receipt_long_outlined), label: Text('Historial')),
                    NavigationRailDestination(icon: Icon(Icons.shield_outlined), label: Text('Seguridad')),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: bodyContent),
              ],
            )
          : bodyContent,
      bottomNavigationBar: isWide
          ? null
          : NavigationBar(
              selectedIndex: _tabIndex,
              backgroundColor: Colors.white,
              onDestinationSelected: (idx) {
                setState(() => _tabIndex = idx);
                if (idx == 1) {
                  context.read<HistoryCubit>().loadHistory(numCuenta: widget.session.numCuenta);
                }
              },
              destinations: const [
                NavigationDestination(icon: Icon(Icons.storefront_outlined), label: 'Catálogo'),
                NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Historial'),
                NavigationDestination(icon: Icon(Icons.shield_outlined), label: 'Seguridad'),
              ],
            ),
    );
  }
}
