import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestopago_mobile/core/error/exceptions.dart';
import 'package:gestopago_mobile/features/auth/domain/entities/user_session.dart';
import 'package:gestopago_mobile/features/auth/domain/repositories/auth_repository.dart';
import 'package:gestopago_mobile/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:mocktail/mocktail.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late MockAuthRepository mockRepo;

  setUp(() {
    mockRepo = MockAuthRepository();
  });

  const challenge = PreAuthChallenge(
    preAuthToken: 'pre-jwt',
    correo: 'demo@gestopago.com',
    totpSecret: 'JBSWY3DPEHPK3PXP',
    demoCurrentOtpHint: '123456',
    faceIdEnabled: true,
  );

  const session = UserSession(
    token: 'jwt-rs256',
    correo: 'demo@gestopago.com',
    clienteId: 1,
    nombreCliente: 'Hasani Demo',
    numCuenta: '4152000011112222',
    saldoDisponible: 15000.0,
    sessionId: 'SID-1',
    faceIdEnabled: true,
  );

  group('AuthCubit - Sesión Única y 2FA', () {
    blocTest<AuthCubit, AuthState>(
      'Login exitoso pasa a AuthRequires2fa y verify2fa pasa a AuthAuthenticated',
      build: () {
        when(() => mockRepo.login(
              correo: 'demo@gestopago.com',
              password: 'Password123*',
              forceClosePreviousSession: false,
              deviceInfo: 'Flutter Mobile',
            )).thenAnswer((_) async => challenge);
        when(() => mockRepo.verify2fa(
              preAuthToken: 'pre-jwt',
              codigoOtp: '123456',
              useFaceId: false,
              faceIdProof: null,
              deviceInfo: 'Flutter Mobile',
            )).thenAnswer((_) async => session);
        return AuthCubit(repository: mockRepo);
      },
      act: (cubit) async {
        await cubit.login(correo: 'demo@gestopago.com', password: 'Password123*');
        await cubit.verify2fa(preAuthToken: 'pre-jwt', codigoOtp: '123456');
      },
      expect: () => [
        AuthLoading(),
        const AuthRequires2fa(challenge),
        AuthLoading(),
        const AuthAuthenticated(session),
      ],
    );

    blocTest<AuthCubit, AuthState>(
      'Conflicto de sesión única emite AuthSessionConflict para pedir cierre previo',
      build: () {
        when(() => mockRepo.login(
              correo: 'demo@gestopago.com',
              password: 'Password123*',
              forceClosePreviousSession: false,
              deviceInfo: 'Flutter Mobile',
            )).thenThrow(const SessionConflictException(
          message: 'Sesión activa en Web',
          activeDevice: 'Web Browser Chrome',
        ));
        return AuthCubit(repository: mockRepo);
      },
      act: (cubit) => cubit.login(correo: 'demo@gestopago.com', password: 'Password123*'),
      expect: () => [
        AuthLoading(),
        const AuthSessionConflict(
          correo: 'demo@gestopago.com',
          password: 'Password123*',
          activeDevice: 'Web Browser Chrome',
          message: 'Sesión activa en Web',
        ),
      ],
    );

    blocTest<AuthCubit, AuthState>(
      'handleRemoteSessionRevoked cierra la sesión en Flutter con aviso',
      build: () => AuthCubit(repository: mockRepo),
      act: (cubit) => cubit.handleRemoteSessionRevoked(),
      expect: () => [
        const AuthUnauthenticated(
          notice: 'Tu sesión fue cerrada porque iniciaste sesión en otro dispositivo.',
        ),
      ],
    );

    blocTest<AuthCubit, AuthState>(
      'register emite AuthRegistrationSuccess con cuenta y secreto TOTP único',
      build: () {
        const regResult = RegistrationResult(
          clienteId: 2,
          correo: 'nuevo@gestopago.com',
          nombreCompleto: 'Ana López',
          numCuenta: '4152111122223333',
          saldoDisponible: 5000.0,
          totpSecret: 'MFRGGZDFMZTWQ2LK',
          otpauthUri: 'otpauth://totp/GestoPago:nuevo@gestopago.com?secret=MFRGGZDFMZTWQ2LK',
          mensaje: 'Cuenta creada',
        );
        when(() => mockRepo.register(any())).thenAnswer((_) async => regResult);
        return AuthCubit(repository: mockRepo);
      },
      act: (cubit) => cubit.register({'correo': 'nuevo@gestopago.com'}),
      expect: () => [
        AuthLoading(),
        isA<AuthRegistrationSuccess>()
            .having((s) => s.result.numCuenta, 'numCuenta', '4152111122223333')
            .having((s) => s.result.totpSecret, 'totpSecret', 'MFRGGZDFMZTWQ2LK'),
      ],
    );
  });
}
