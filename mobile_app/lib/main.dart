import 'package:flutter/material.dart';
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
    _biometricService = BiometricAuthService();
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
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _authCubit),
        BlocProvider(create: (_) => CatalogCubit(repository: CatalogRepositoryImpl(client: _dioClient))),
        BlocProvider(create: (_) => CheckoutCubit(repository: CheckoutRepositoryImpl(client: _dioClient))),
        BlocProvider(create: (_) => HistoryCubit(repository: HistoryRepositoryImpl(client: _dioClient))),
      ],
      child: MaterialApp(
        title: 'GestoPago Digital',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0284C7)),
          useMaterial3: true,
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
          const SnackBar(content: Text('Face ID vinculado correctamente.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.session.nombreCliente, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            Text(
              'Saldo: ${_currency.format(widget.session.saldoDisponible)}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF0284C7), fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          if (!widget.session.faceIdEnabled)
            IconButton(
              tooltip: 'Activar Face ID',
              icon: const Icon(Icons.face_retouching_natural),
              onPressed: _enrollFaceId,
            ),
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => context.read<AuthCubit>().logout(),
          ),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          CatalogPage(
            session: widget.session,
            biometricService: widget.biometricService,
            onPurchaseCompleted: () {
              context.read<HistoryCubit>().loadHistory(numCuenta: widget.session.numCuenta);
            },
          ),
          HistoryPage(numCuenta: widget.session.numCuenta),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) {
          setState(() => _tabIndex = idx);
          if (idx == 1) {
            context.read<HistoryCubit>().loadHistory(numCuenta: widget.session.numCuenta);
          }
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.storefront_outlined), label: 'Catálogo'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Historial'),
        ],
      ),
    );
  }
}
