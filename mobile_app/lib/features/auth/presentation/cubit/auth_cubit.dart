import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/error/exceptions.dart';
import '../../domain/entities/user_session.dart';
import '../../domain/repositories/auth_repository.dart';

abstract class AuthState extends Equatable {
  const AuthState();
  @override
  List<Object?> get props => [];
}

class AuthInitial extends AuthState {}

class AuthLoading extends AuthState {}

class AuthRequires2fa extends AuthState {
  final PreAuthChallenge challenge;
  const AuthRequires2fa(this.challenge);
  @override
  List<Object?> get props => [challenge];
}

class AuthSessionConflict extends AuthState {
  final String correo;
  final String password;
  final String? faceIdTemplate;
  final String activeDevice;
  final String? activeSince;
  final String message;

  const AuthSessionConflict({
    required this.correo,
    required this.password,
    this.faceIdTemplate,
    required this.activeDevice,
    this.activeSince,
    required this.message,
  });

  @override
  List<Object?> get props => [correo, faceIdTemplate, activeDevice, message];
}

class AuthAuthenticated extends AuthState {
  final UserSession session;
  const AuthAuthenticated(this.session);
  @override
  List<Object?> get props => [session];
}

class AuthUnauthenticated extends AuthState {
  final String? notice;
  const AuthUnauthenticated({this.notice});
  @override
  List<Object?> get props => [notice];
}

class AuthError extends AuthState {
  final String message;
  const AuthError(this.message);
  @override
  List<Object?> get props => [message];
}

class AuthRegistrationSuccess extends AuthState {
  final RegistrationResult result;
  const AuthRegistrationSuccess(this.result);
  @override
  List<Object?> get props => [result];
}

class AuthCubit extends Cubit<AuthState> {
  final AuthRepository _repo;
  bool _inFlight = false;

  AuthCubit({required AuthRepository repository})
      : _repo = repository,
        super(AuthInitial());

  Future<void> checkExistingSession() async {
    emit(AuthLoading());
    try {
      final session = await _repo.restoreSession();
      if (session != null) {
        emit(AuthAuthenticated(session));
      } else {
        emit(const AuthUnauthenticated());
      }
    } on SessionRevokedException catch (e) {
      emit(AuthUnauthenticated(notice: e.message));
    } catch (_) {
      emit(const AuthUnauthenticated());
    }
  }

  Future<void> login({
    required String correo,
    required String password,
    bool forceClosePreviousSession = false,
    String deviceInfo = 'Flutter Mobile',
  }) async {
    if (_inFlight) return;
    _inFlight = true;
    emit(AuthLoading());
    try {
      final challenge = await _repo.login(
        correo: correo,
        password: password,
        forceClosePreviousSession: forceClosePreviousSession,
        deviceInfo: deviceInfo,
      );
      emit(AuthRequires2fa(challenge));
    } on SessionConflictException catch (e) {
      emit(AuthSessionConflict(
        correo: correo,
        password: password,
        activeDevice: e.activeDevice,
        activeSince: e.activeSince,
        message: e.message,
      ));
    } on AppException catch (e) {
      emit(AuthError(e.message));
    } catch (_) {
      emit(const AuthError('Error inesperado al iniciar sesión.'));
    } finally {
      _inFlight = false;
    }
  }

  Future<void> verify2fa({
    required String preAuthToken,
    String? codigoOtp,
    bool useFaceId = false,
    String? faceIdProof,
    String deviceInfo = 'Flutter Mobile',
  }) async {
    if (_inFlight) return;
    _inFlight = true;
    emit(AuthLoading());
    try {
      final session = await _repo.verify2fa(
        preAuthToken: preAuthToken,
        codigoOtp: codigoOtp,
        useFaceId: useFaceId,
        faceIdProof: faceIdProof,
        deviceInfo: deviceInfo,
      );
      emit(AuthAuthenticated(session));
    } on AppException catch (e) {
      emit(AuthError(e.message));
    } catch (_) {
      emit(const AuthError('No fue posible validar el segundo factor.'));
    } finally {
      _inFlight = false;
    }
  }

  Future<void> loginWithFaceId({
    required String correo,
    required String faceIdTemplate,
    bool forceClosePreviousSession = false,
    String deviceInfo = 'Flutter Face ID',
  }) async {
    if (_inFlight) return;
    _inFlight = true;
    emit(AuthLoading());
    try {
      final session = await _repo.loginWithFaceId(
        correo: correo,
        faceIdTemplate: faceIdTemplate,
        forceClosePreviousSession: forceClosePreviousSession,
        deviceInfo: deviceInfo,
      );
      emit(AuthAuthenticated(session));
    } on SessionConflictException catch (e) {
      emit(AuthSessionConflict(
        correo: correo,
        password: '',
        faceIdTemplate: faceIdTemplate,
        activeDevice: e.activeDevice,
        activeSince: e.activeSince,
        message: e.message,
      ));
    } on AppException catch (e) {
      emit(AuthError(e.message));
    } finally {
      _inFlight = false;
    }
  }

  Future<void> registerFaceId(String faceIdTemplate) async {
    final current = state;
    if (current is! AuthAuthenticated) return;
    await _repo.registerFaceId(faceIdTemplate);
    emit(AuthAuthenticated(current.session.copyWith(
      faceIdEnabled: true,
      mobileBiometricEnabled: true,
    )));
  }

  Future<void> register(Map<String, dynamic> payload) async {
    if (_inFlight) return;
    _inFlight = true;
    emit(AuthLoading());
    try {
      final result = await _repo.register(payload);
      emit(AuthRegistrationSuccess(result));
    } on AppException catch (e) {
      emit(AuthError(e.message));
    } catch (_) {
      emit(const AuthError('No fue posible completar el registro.'));
    } finally {
      _inFlight = false;
    }
  }

  Future<void> recoverAccess({
    required String correo,
    required String curp,
    required String rfc,
    required String newPassword,
  }) async {
    if (_inFlight) return;
    _inFlight = true;
    emit(AuthLoading());
    try {
      final result = await _repo.recoverAccess(
        correo: correo,
        curp: curp,
        rfc: rfc,
        newPassword: newPassword,
      );
      emit(AuthRegistrationSuccess(result));
    } on AppException catch (e) {
      emit(AuthError(e.message));
    } catch (_) {
      emit(const AuthError('No fue posible recuperar el acceso.'));
    } finally {
      _inFlight = false;
    }
  }

  Future<Map<String, dynamic>> checkAvailability({
    String? correo,
    String? curp,
    String? rfc,
    String? telefonoMovil,
  }) {
    return _repo.checkAvailability(correo: correo, curp: curp, rfc: rfc, telefonoMovil: telefonoMovil);
  }

  Future<List<Map<String, String>>> fetchEstados() => _repo.fetchEstados();
  Future<List<Map<String, String>>> fetchMunicipios(String cveEstado) => _repo.fetchMunicipios(cveEstado);
  Future<List<Map<String, String>>> fetchColonias(String cveEstado, String cveMunicipio) =>
      _repo.fetchColonias(cveEstado, cveMunicipio);
  Future<Map<String, dynamic>> lookupPostalCode(String cp) => _repo.lookupPostalCode(cp);
  Future<List<Map<String, String>>> searchOcupaciones(String query) => _repo.searchOcupaciones(query);
  Future<List<Map<String, String>>> searchEmpresas(String query) => _repo.searchEmpresas(query);
  Future<Map<String, String>> addCustomEmpresa(String nombre) => _repo.addCustomEmpresa(nombre);

  void backToLogin() {
    emit(const AuthUnauthenticated());
  }

  void updateSaldo(double nuevoSaldo) {
    final current = state;
    if (current is AuthAuthenticated) {
      emit(AuthAuthenticated(current.session.copyWith(saldoDisponible: nuevoSaldo)));
    }
  }

  void handleRemoteSessionRevoked() {
    emit(const AuthUnauthenticated(
      notice: 'Tu sesión fue cerrada porque iniciaste sesión en otro dispositivo.',
    ));
  }

  Future<void> logout() async {
    await _repo.logout();
    emit(const AuthUnauthenticated());
  }
}
