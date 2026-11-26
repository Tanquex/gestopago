package com.proyecto.servicios.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.proyecto.servicios.entity.cliente.Cliente;
import com.proyecto.servicios.entity.cliente.Cuenta;
import com.proyecto.servicios.entity.cliente.Usuario;
import com.proyecto.servicios.exception.CredencialesInvalidasException;
import com.proyecto.servicios.exception.SessionAlreadyActiveException;
import com.proyecto.servicios.exception.TooManyRequestsException;
import com.proyecto.servicios.model.cliente.ClienteResponseDto;
import com.proyecto.servicios.model.cliente.CuentaResponseDto;
import com.proyecto.servicios.model.cliente.FaceIdRequest;
import com.proyecto.servicios.model.cliente.LoginRequest;
import com.proyecto.servicios.model.cliente.LoginResponse;
import com.proyecto.servicios.model.cliente.RecoverAccessRequest;
import com.proyecto.servicios.model.cliente.RegisterResponse;
import com.proyecto.servicios.model.cliente.RegistroClienteRequest;
import com.proyecto.servicios.model.cliente.Verify2faRequest;
import com.proyecto.servicios.repositorys.cliente.ClienteRepository;
import com.proyecto.servicios.repositorys.cliente.CuentaRepository;
import com.proyecto.servicios.repositorys.cliente.SecurityNonceRepository;
import com.proyecto.servicios.repositorys.cliente.UsuarioRepository;
import com.proyecto.servicios.security.jwt.JwtSecurityProperties;
import com.proyecto.servicios.security.jwt.JwtValidator;
import com.proyecto.servicios.security.jwt.KeycloakJwtDecoder;
import com.proyecto.servicios.security.jwt.TokenValidationException;
import com.proyecto.servicios.util.AesEncryptionUtil;
import com.proyecto.servicios.util.TotpUtil;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.util.ReflectionTestUtils;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class AuthServiceTest {

    @Mock
    private UsuarioRepository usuarioRepository;
    @Mock
    private ClienteRepository clienteRepository;
    @Mock
    private CuentaRepository cuentaRepository;
    @Mock
    private SecurityNonceRepository nonceRepository;
    @Mock
    private ClienteService clienteService;
    @Mock
    private PasswordEncoder passwordEncoder;

    private KeycloakJwtDecoder jwtDecoder;
    private JwtValidator jwtValidator;
    private JwtSecurityProperties jwtProperties;
    private AesEncryptionUtil aesUtil;
    private AuthService authService;

    @BeforeEach
    void setUp() {
        jwtProperties = new JwtSecurityProperties();
        jwtDecoder = new KeycloakJwtDecoder(jwtProperties);
        jwtValidator = new JwtValidator(jwtProperties, usuarioRepository);
        aesUtil = new AesEncryptionUtil();
        authService = new AuthService(
                usuarioRepository, clienteRepository, cuentaRepository, nonceRepository, clienteService,
                passwordEncoder, jwtDecoder, jwtValidator, jwtProperties,
                aesUtil, new ObjectMapper());
        ReflectionTestUtils.setField(authService, "aesSecretKey", "HPo7OLqB4Fkk4E2yGOtwqw8H5fHR9kNx67OR4g4UdlA=");
        ReflectionTestUtils.setField(authService, "aesIv", "p5ldmBPdd/9pjC0bDC/nSg==");
    }

    @Test
    @DisplayName("Flujo completo Login -> PreAuth -> 2FA TOTP emite JWT RS256 y bloquea reuso del código OTP")
    void testLoginY2faExitosoYAntiReuso() {
        Cliente cliente = Cliente.builder().id(5L).nombre("Juan").apellidoPaterno("Pérez").build();
        Cuenta cuenta = Cuenta.builder().id(10L).numeroCuenta("4152000011112222").saldo(new BigDecimal("5000.00")).build();
        Usuario usuario = Usuario.builder()
                .id(1L).cliente(cliente).correo("juan@test.com")
                .password("$2a$10$hashedPassword").totpSecret("JBSWY3DPEHPK3PXP").activo(true).build();

        when(usuarioRepository.findByCorreo("juan@test.com")).thenReturn(Optional.of(usuario));
        when(passwordEncoder.matches("Password123", "$2a$10$hashedPassword")).thenReturn(true);
        when(cuentaRepository.findByClienteId(5L)).thenReturn(List.of(cuenta));
        when(usuarioRepository.save(any(Usuario.class))).thenAnswer(inv -> inv.getArgument(0));

        LoginResponse step1 = authService.login(LoginRequest.builder()
                .correo("juan@test.com").password("Password123").build());

        assertTrue(Boolean.TRUE.equals(step1.getRequires2fa()));
        assertNotNull(step1.getPreAuthToken());
        assertNull(step1.getToken());

        String otp = TotpUtil.generateCurrentCode("JBSWY3DPEHPK3PXP");
        LoginResponse step2 = authService.verificarSegundoFactor(Verify2faRequest.builder()
                .preAuthToken(step1.getPreAuthToken())
                .codigoOtp(otp)
                .deviceInfo("Flutter Android")
                .build());

        assertNotNull(step2.getToken());
        assertEquals(3, step2.getToken().split("\\.").length);
        assertFalse(Boolean.TRUE.equals(step2.getRequires2fa()));
        assertNotNull(usuario.getActiveSessionId());

        // Intentar reutilizar exactamente el mismo OTP debe fallar
        Verify2faRequest reuseReq = Verify2faRequest.builder()
                .preAuthToken(step1.getPreAuthToken())
                .codigoOtp(otp)
                .build();
        assertThrows(CredencialesInvalidasException.class, () -> authService.verificarSegundoFactor(reuseReq));
    }

    @Test
    @DisplayName("Control de sesión única devuelve 409 SessionAlreadyActiveException y permite forzar cierre")
    void testSesionUnicaYForzarCierre() {
        Usuario usuario = Usuario.builder()
                .id(1L).correo("juan@test.com").password("$hash").activo(true)
                .activeSessionId("SESION-MOVIL-1").activeDeviceInfo("Flutter Mobile")
                .activeSessionAt(LocalDateTime.now()).build();

        when(usuarioRepository.findByCorreo("juan@test.com")).thenReturn(Optional.of(usuario));
        when(passwordEncoder.matches("Password123", "$hash")).thenReturn(true);

        LoginRequest reqSinForzar = LoginRequest.builder()
                .correo("juan@test.com").password("Password123").forceClosePreviousSession(false).build();
        assertThrows(SessionAlreadyActiveException.class, () -> authService.login(reqSinForzar));

        LoginRequest reqForzado = LoginRequest.builder()
                .correo("juan@test.com").password("Password123").forceClosePreviousSession(true).build();
        LoginResponse resp = authService.login(reqForzado);
        assertNotNull(resp.getPreAuthToken());
        assertNull(usuario.getActiveSessionId());
    }

    @Test
    @DisplayName("Payload cifrado en código AES-256-CBC con nonce repetido debe bloquearse por Anti-Replay")
    void testPayloadCifradoAntiReplay() {
        String json = String.format("{\"correo\":\"juan@test.com\",\"password\":\"Password123\",\"nonce\":\"N-1\",\"timestamp\":%d}",
                Instant.now().toEpochMilli());
        String cifrado = aesUtil.cifrarGestoPagoCbc(json, "HPo7OLqB4Fkk4E2yGOtwqw8H5fHR9kNx67OR4g4UdlA=", "p5ldmBPdd/9pjC0bDC/nSg==");

        when(nonceRepository.existsById("N-1")).thenReturn(true);
        LoginRequest req = LoginRequest.builder().encryptedPayload(cifrado).build();
        TokenValidationException ex = assertThrows(TokenValidationException.class, () -> authService.login(req));
        assertEquals("REPLAY_DETECTED", ex.getErrorCode());
    }

    private String buildVec128(double evenVal, double oddVal) {
        StringBuilder sb = new StringBuilder("VEC128:");
        for (int i = 0; i < 128; i++) {
            if (i > 0) sb.append(',');
            sb.append(String.format(java.util.Locale.ROOT, "%.4f", i % 2 == 0 ? evenVal : oddVal));
        }
        return sb.toString();
    }

    @Test
    @DisplayName("Registro y login biométrico real Face ID 128-D acepta mismo rostro y rechaza rostro ajeno")
    void testFaceIdRegisterYLogin() {
        Usuario usuario = Usuario.builder().id(1L).correo("juan@test.com").activo(true).build();
        when(usuarioRepository.findByCorreo("juan@test.com")).thenReturn(Optional.of(usuario));
        when(usuarioRepository.save(any(Usuario.class))).thenAnswer(inv -> inv.getArgument(0));

        String enrolledFace = buildVec128(0.14, -0.09);
        String sameFaceSlightlyMoved = buildVec128(0.141, -0.088);
        String intruderFace = buildVec128(-0.22, 0.19);

        LoginResponse reg = authService.registrarFaceId("juan@test.com",
                FaceIdRequest.builder().faceIdTemplate(enrolledFace).build());
        assertTrue(Boolean.TRUE.equals(reg.getFaceIdEnabled()));
        assertTrue(Boolean.TRUE.equals(reg.getWebFaceIdEnabled()));
        assertFalse(Boolean.TRUE.equals(reg.getMobileBiometricEnabled()));
        assertTrue(usuario.getFaceIdTemplate().startsWith("ENC_VEC128:"));

        assertThrows(CredencialesInvalidasException.class, () -> authService.loginConFaceId(
                FaceIdRequest.builder().correo("juan@test.com").faceIdTemplate(intruderFace).deviceInfo("Intruso").build()));
        assertNull(usuario.getActiveSessionId());

        LoginResponse login = authService.loginConFaceId(
                FaceIdRequest.builder().correo("juan@test.com").faceIdTemplate(sameFaceSlightlyMoved).deviceInfo("Web Face ID").build());
        assertNotNull(login.getToken());
        assertEquals("Web Face ID", usuario.getActiveDeviceInfo());
    }

    @Test
    @DisplayName("Face ID Web 128-D y Biometría Móvil HWBIO coexisten sin sobrescribirse")
    void testWebFaceIdYBiometriaMovilCoexistenSinSobrescribirse() {
        Usuario usuario = Usuario.builder().id(11L).correo("dual@test.com").activo(true).build();
        String enrolledFace = buildVec128(0.18, -0.11);
        String mobileHwKey = "HWBIO:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";

        when(usuarioRepository.findByCorreo("dual@test.com")).thenReturn(Optional.of(usuario));
        when(usuarioRepository.save(any(Usuario.class))).thenAnswer(inv -> inv.getArgument(0));
        when(passwordEncoder.encode(mobileHwKey)).thenReturn("$2a$10$mobileHash");
        when(passwordEncoder.matches(mobileHwKey, "$2a$10$mobileHash")).thenReturn(true);

        LoginResponse webReg = authService.registrarFaceId("dual@test.com",
                FaceIdRequest.builder().faceIdTemplate(enrolledFace).build());
        assertTrue(Boolean.TRUE.equals(webReg.getWebFaceIdEnabled()));
        assertFalse(Boolean.TRUE.equals(webReg.getMobileBiometricEnabled()));

        LoginResponse mobileReg = authService.registrarFaceId("dual@test.com",
                FaceIdRequest.builder().faceIdTemplate(mobileHwKey).build());
        assertTrue(Boolean.TRUE.equals(mobileReg.getWebFaceIdEnabled()));
        assertTrue(Boolean.TRUE.equals(mobileReg.getMobileBiometricEnabled()));
        assertNotNull(usuario.getFaceIdTemplate());
        assertTrue(usuario.getFaceIdTemplate().startsWith("ENC_VEC128:"));
        assertEquals("$2a$10$mobileHash", usuario.getMobileBiometricTemplate());

        LoginResponse mobileLogin = authService.loginConFaceId(
                FaceIdRequest.builder().correo("dual@test.com").faceIdTemplate(mobileHwKey).deviceInfo("Flutter Mobile").build());
        assertNotNull(mobileLogin.getToken());
        assertTrue(Boolean.TRUE.equals(mobileLogin.getWebFaceIdEnabled()));
        assertTrue(Boolean.TRUE.equals(mobileLogin.getMobileBiometricEnabled()));

        LoginResponse webLogin = authService.loginConFaceId(
                FaceIdRequest.builder()
                        .correo("dual@test.com")
                        .faceIdTemplate(enrolledFace)
                        .forceClosePreviousSession(true)
                        .deviceInfo("Web Portal")
                        .build());
        assertNotNull(webLogin.getToken());

        var avail = authService.verificarDisponibilidad("dual@test.com", null, null, null);
        assertEquals(true, avail.get("webFaceIdEnabled"));
        assertEquals(true, avail.get("mobileBiometricEnabled"));
    }

    @Test
    @DisplayName("Registro público crea usuario con secreto TOTP único y cuenta de 16 dígitos")
    void testRegistroPublico() {
        RegistroClienteRequest req = RegistroClienteRequest.builder().correo("nuevo@test.com").build();
        ClienteResponseDto dto = ClienteResponseDto.builder()
                .id(20L).correo("nuevo@test.com").nombreCompleto("Ana López")
                .cuentas(List.of(CuentaResponseDto.builder().numeroCuenta("4152999988887777").saldo(new BigDecimal("1000.00")).build()))
                .build();
        Usuario u = Usuario.builder().id(9L).correo("nuevo@test.com").totpSecret("MFRGGZDFMZTWQ2LK").activo(true).build();

        when(clienteService.registrarCliente(req)).thenReturn(dto);
        when(usuarioRepository.findByCorreo("nuevo@test.com")).thenReturn(Optional.of(u));

        RegisterResponse resp = authService.registrarNuevoUsuario(req);
        assertEquals("4152999988887777", resp.getNumCuenta());
        assertEquals("MFRGGZDFMZTWQ2LK", resp.getTotpSecret());
        assertTrue(resp.getOtpauthUri().contains("nuevo@test.com"));
    }

    @Test
    @DisplayName("Recuperación de acceso valida CURP + RFC, actualiza contraseña y rota secreto 2FA")
    void testRecuperacionAcceso() {
        Cliente cliente = Cliente.builder().id(5L).nombre("Ana").apellidoPaterno("López")
                .curp("LOPA900101HDFRNN01").rfc("LOPA900101AA1").activo(true).build();
        Usuario usuario = Usuario.builder().id(9L).correo("ana@test.com").cliente(cliente)
                .totpSecret("OLDSECRET1234567").activo(true).activeSessionId("OLD-SID").build();

        when(usuarioRepository.findByCorreo("ana@test.com")).thenReturn(Optional.of(usuario));
        when(passwordEncoder.encode("NuevaPass123*")).thenReturn("$newHash");
        when(usuarioRepository.save(any(Usuario.class))).thenAnswer(inv -> inv.getArgument(0));

        assertThrows(CredencialesInvalidasException.class, () -> authService.recuperarAcceso(
                RecoverAccessRequest.builder().correo("ana@test.com").curp("OTRA900101HDFRNN01").rfc("LOPA900101AA1")
                        .newPassword("NuevaPass123*").build()));

        RegisterResponse res = authService.recuperarAcceso(
                RecoverAccessRequest.builder().correo("ana@test.com").curp("LOPA900101HDFRNN01").rfc("LOPA900101AA1")
                        .newPassword("NuevaPass123*").build());

        assertNotEquals("OLDSECRET1234567", res.getTotpSecret());
        assertNull(usuario.getActiveSessionId());
        assertEquals("$newHash", usuario.getPassword());
    }

    @Test
    @DisplayName("Rate limiting bloquea exceso de intentos de autenticación en ventana de 60 segundos")
    void testRateLimitingLogin() {
        when(usuarioRepository.findByCorreo("flood@test.com")).thenReturn(Optional.empty());
        LoginRequest req = LoginRequest.builder().correo("flood@test.com").password("Wrong123*").build();
        for (int i = 0; i < 12; i++) {
            assertThrows(CredencialesInvalidasException.class, () -> authService.login(req));
        }
        assertThrows(TooManyRequestsException.class, () -> authService.login(req));
    }

    @Test
    @DisplayName("Verificar disponibilidad detecta correo, CURP, RFC y teléfono duplicados en tiempo real")
    void testVerificarDisponibilidad() {
        Usuario conWebFace = Usuario.builder()
                .correo("usado@gestopago.com")
                .faceIdEnabled(true)
                .faceIdTemplate("ENC_VEC128:abc")
                .build();
        when(usuarioRepository.findByCorreo("usado@gestopago.com")).thenReturn(Optional.of(conWebFace));
        when(usuarioRepository.findByCorreo("libre@gestopago.com")).thenReturn(Optional.empty());
        when(usuarioRepository.existsByCorreo("libre@gestopago.com")).thenReturn(false);
        when(clienteRepository.existsByCorreo("libre@gestopago.com")).thenReturn(false);
        when(clienteRepository.existsByCurp("PEGJ950515HDFRMN02")).thenReturn(true);
        when(clienteRepository.existsByTelefonoMovil("5512345678")).thenReturn(true);
        when(clienteRepository.existsByTelefonoMovil("5599887766")).thenReturn(false);

        var dup = authService.verificarDisponibilidad("usado@gestopago.com", "PEGJ950515HDFRMN02", null, "5512345678");
        assertEquals(false, dup.get("correoDisponible"));
        assertEquals(false, dup.get("curpDisponible"));
        assertEquals(false, dup.get("telefonoDisponible"));
        assertEquals(true, dup.get("faceIdEnabled"));
        assertEquals(true, dup.get("webFaceIdEnabled"));
        assertEquals(false, dup.get("disponible"));

        var ok = authService.verificarDisponibilidad("libre@gestopago.com", null, null, "5599887766");
        assertEquals(true, ok.get("correoDisponible"));
        assertEquals(true, ok.get("telefonoDisponible"));
        assertEquals(false, ok.get("faceIdEnabled"));
        assertEquals(false, ok.get("webFaceIdEnabled"));
        assertEquals(true, ok.get("disponible"));
    }

    @Test
    @DisplayName("Login con correo inexistente o usuario inactivo lanza CredencialesInvalidasException")
    void testLoginInvalido() {
        when(usuarioRepository.findByCorreo("x@test.com")).thenReturn(Optional.empty());
        assertThrows(CredencialesInvalidasException.class,
                () -> authService.login(LoginRequest.builder().correo("x@test.com").password("123").build()));
    }
}
