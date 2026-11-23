package com.proyecto.servicios.service;

import com.auth0.jwt.interfaces.DecodedJWT;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.proyecto.servicios.entity.cliente.Cuenta;
import com.proyecto.servicios.entity.cliente.SecurityNonce;
import com.proyecto.servicios.entity.cliente.Usuario;
import com.proyecto.servicios.exception.CredencialesInvalidasException;
import com.proyecto.servicios.exception.SessionAlreadyActiveException;
import com.proyecto.servicios.model.cliente.FaceIdRequest;
import com.proyecto.servicios.model.cliente.LoginRequest;
import com.proyecto.servicios.model.cliente.LoginResponse;
import com.proyecto.servicios.model.cliente.SessionStatusResponse;
import com.proyecto.servicios.model.cliente.Verify2faRequest;
import com.proyecto.servicios.repositorys.cliente.CuentaRepository;
import com.proyecto.servicios.repositorys.cliente.SecurityNonceRepository;
import com.proyecto.servicios.repositorys.cliente.UsuarioRepository;
import com.proyecto.servicios.security.jwt.JwtSecurityProperties;
import com.proyecto.servicios.security.jwt.JwtValidator;
import com.proyecto.servicios.security.jwt.KeycloakJwtDecoder;
import com.proyecto.servicios.security.jwt.TokenValidationException;
import com.proyecto.servicios.util.AesEncryptionUtil;
import com.proyecto.servicios.util.TotpUtil;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

@Service
@Slf4j
public class AuthService {

    private static final String MSG_CREDENCIALES_INVALIDAS = "Credenciales inválidas o usuario inactivo.";
    private static final int MAX_2FA_INTENTOS = 5;
    private static final int LOCKOUT_MINUTOS = 5;

    private final UsuarioRepository usuarioRepository;
    private final CuentaRepository cuentaRepository;
    private final SecurityNonceRepository nonceRepository;
    private final PasswordEncoder passwordEncoder;
    private final KeycloakJwtDecoder jwtDecoder;
    private final JwtValidator jwtValidator;
    private final JwtSecurityProperties jwtProperties;
    private final AesEncryptionUtil aesUtil;
    private final ObjectMapper objectMapper;

    @Value("${gestopago.aes.secret-key:HPo7OLqB4Fkk4E2yGOtwqw8H5fHR9kNx67OR4g4UdlA=}")
    private String aesSecretKey;

    @Value("${gestopago.aes.iv:p5ldmBPdd/9pjC0bDC/nSg==}")
    private String aesIv;

    public AuthService(UsuarioRepository usuarioRepository,
                       CuentaRepository cuentaRepository,
                       SecurityNonceRepository nonceRepository,
                       PasswordEncoder passwordEncoder,
                       KeycloakJwtDecoder jwtDecoder,
                       JwtValidator jwtValidator,
                       JwtSecurityProperties jwtProperties,
                       AesEncryptionUtil aesUtil,
                       ObjectMapper objectMapper) {
        this.usuarioRepository = usuarioRepository;
        this.cuentaRepository = cuentaRepository;
        this.nonceRepository = nonceRepository;
        this.passwordEncoder = passwordEncoder;
        this.jwtDecoder = jwtDecoder;
        this.jwtValidator = jwtValidator;
        this.jwtProperties = jwtProperties;
        this.aesUtil = aesUtil;
        this.objectMapper = objectMapper;
    }

    @Transactional
    public LoginResponse login(LoginRequest request) {
        CredencialesExtraidas creds = extraerCredenciales(request);
        String correo = creds.correo().trim().toLowerCase();
        log.info("Intento de autenticación para usuario: {}", correo);

        Usuario usuario = usuarioRepository.findByCorreo(correo)
                .orElseThrow(() -> new CredencialesInvalidasException(MSG_CREDENCIALES_INVALIDAS));

        if (!Boolean.TRUE.equals(usuario.getActivo())) {
            throw new CredencialesInvalidasException(MSG_CREDENCIALES_INVALIDAS);
        }

        if (!passwordEncoder.matches(creds.password(), usuario.getPassword())) {
            throw new CredencialesInvalidasException(MSG_CREDENCIALES_INVALIDAS);
        }

        // Control de Sesión Única respaldado por servidor
        if (jwtProperties.isEnforceSingleSession()
                && usuario.getActiveSessionId() != null
                && !usuario.getActiveSessionId().isBlank()
                && !Boolean.TRUE.equals(creds.forceClosePrevious())) {
            throw new SessionAlreadyActiveException(
                    "Ya existe una sesión activa en " + textoDispositivo(usuario.getActiveDeviceInfo())
                            + ". Finaliza la sesión anterior para continuar aquí.",
                    textoDispositivo(usuario.getActiveDeviceInfo()),
                    usuario.getActiveSessionAt()
            );
        }

        if (Boolean.TRUE.equals(creds.forceClosePrevious()) && usuario.getActiveSessionId() != null) {
            log.info("Cerrando sesión previa de {} en dispositivo {}", correo, usuario.getActiveDeviceInfo());
            usuario.setActiveSessionId(null);
            usuario.setActiveDeviceInfo(null);
            usuario.setActiveSessionAt(null);
            usuarioRepository.save(usuario);
        }

        if (usuario.getTotpSecret() == null || usuario.getTotpSecret().isBlank()) {
            usuario.setTotpSecret("JBSWY3DPEHPK3PXP");
            usuarioRepository.save(usuario);
        }

        Long clienteId = usuario.getCliente() != null ? usuario.getCliente().getId() : null;
        Cuenta cuenta = resolverCuentaPrincipal(clienteId);
        String preAuthToken = jwtDecoder.issueSessionToken(
                usuario.getCorreo(),
                clienteId,
                cuenta != null ? cuenta.getNumeroCuenta() : null,
                "PREAUTH-" + UUID.randomUUID(),
                false,
                false,
                List.of("PRE_AUTH"),
                jwtProperties.getPreAuthExpirationSeconds()
        );

        String otpActual = TotpUtil.generateCurrentCode(usuario.getTotpSecret());

        return LoginResponse.builder()
                .preAuthToken(preAuthToken)
                .tipoToken("Bearer")
                .correo(usuario.getCorreo())
                .clienteId(clienteId)
                .nombreCliente(resolverNombreCliente(usuario))
                .requires2fa(true)
                .faceIdEnabled(Boolean.TRUE.equals(usuario.getFaceIdEnabled()))
                .totpSecret(usuario.getTotpSecret())
                .otpauthUri(TotpUtil.buildOtpAuthUri("GestoPago", usuario.getCorreo(), usuario.getTotpSecret()))
                .demoCurrentOtpHint(otpActual)
                .mensaje("Credenciales válidas. Completa el segundo factor de autenticación (TOTP o Face ID).")
                .build();
    }

    @Transactional(noRollbackFor = {CredencialesInvalidasException.class, TokenValidationException.class})
    public LoginResponse verificarSegundoFactor(Verify2faRequest request) {
        DecodedJWT preAuth = jwtDecoder.decodeAndVerify(request.getPreAuthToken());
        jwtValidator.validatePreAuthToken(preAuth);

        String correo = preAuth.getSubject().trim().toLowerCase();
        Usuario usuario = usuarioRepository.findByCorreo(correo)
                .orElseThrow(() -> new CredencialesInvalidasException(MSG_CREDENCIALES_INVALIDAS));

        if (!Boolean.TRUE.equals(usuario.getActivo())) {
            throw new CredencialesInvalidasException(MSG_CREDENCIALES_INVALIDAS);
        }

        if (usuario.getLockoutUntil() != null && usuario.getLockoutUntil().isAfter(LocalDateTime.now())) {
            throw new CredencialesInvalidasException(
                    "Cuenta bloqueada temporalmente por intentos fallidos de 2FA. Intenta en unos minutos.");
        }

        boolean verificadoPorFaceId = false;
        if (Boolean.TRUE.equals(request.getUseFaceId())) {
            if (!Boolean.TRUE.equals(usuario.getFaceIdEnabled()) || usuario.getFaceIdTemplate() == null) {
                throw new CredencialesInvalidasException("Face ID no está registrado para este usuario.");
            }
            if (request.getFaceIdProof() == null || !passwordEncoder.matches(request.getFaceIdProof(), usuario.getFaceIdTemplate())) {
                registrarIntentoFallido(usuario);
                throw new CredencialesInvalidasException("Verificación biométrica Face ID inválida.");
            }
            verificadoPorFaceId = true;
        } else {
            String codigoOtp = extraerOtp(request);
            if (codigoOtp == null || !TotpUtil.verifyCode(usuario.getTotpSecret(), codigoOtp)) {
                registrarIntentoFallido(usuario);
                throw new CredencialesInvalidasException("Código de autenticación 2FA inválido o expirado.");
            }
            // Protección contra reutilización del mismo código OTP dentro de su ventana
            if (codigoOtp.equals(usuario.getLastUsedOtp())
                    && usuario.getLastUsedOtpAt() != null
                    && usuario.getLastUsedOtpAt().isAfter(LocalDateTime.now().minusSeconds(60))) {
                throw new CredencialesInvalidasException("Este código 2FA de un solo uso ya fue utilizado. Espera el siguiente.");
            }
            usuario.setLastUsedOtp(codigoOtp);
            usuario.setLastUsedOtpAt(LocalDateTime.now());
        }

        return emitirSesionDefinitiva(usuario, request.getDeviceInfo(), verificadoPorFaceId);
    }

    @Transactional
    public LoginResponse registrarFaceId(String correoAutenticado, FaceIdRequest request) {
        Usuario usuario = usuarioRepository.findByCorreo(correoAutenticado.trim().toLowerCase())
                .orElseThrow(() -> new CredencialesInvalidasException(MSG_CREDENCIALES_INVALIDAS));

        String template = resolverFaceIdTemplate(request);
        usuario.setFaceIdTemplate(passwordEncoder.encode(template));
        usuario.setFaceIdEnabled(true);
        usuarioRepository.save(usuario);

        return LoginResponse.builder()
                .correo(usuario.getCorreo())
                .faceIdEnabled(true)
                .mensaje("Face ID biométrico registrado y vinculado de forma segura en el servidor.")
                .build();
    }

    @Transactional
    public LoginResponse loginConFaceId(FaceIdRequest request) {
        String correo = request.getCorreo() != null ? request.getCorreo().trim().toLowerCase() : "";
        String template = resolverFaceIdTemplate(request);
        String deviceInfo = request.getDeviceInfo();
        boolean forceClose = Boolean.TRUE.equals(request.getForceClosePreviousSession());

        if (request.getEncryptedPayload() != null && !request.getEncryptedPayload().isBlank()) {
            JsonNode node = descifrarYValidarAntiReplay(request.getEncryptedPayload(), correo);
            if (node.hasNonNull("correo")) {
                correo = node.get("correo").asText().trim().toLowerCase();
            }
            if (node.hasNonNull("faceIdTemplate")) {
                template = node.get("faceIdTemplate").asText();
            }
            if (node.hasNonNull("deviceInfo")) {
                deviceInfo = node.get("deviceInfo").asText();
            }
            if (node.hasNonNull("forceClosePreviousSession")) {
                forceClose = node.get("forceClosePreviousSession").asBoolean();
            }
        }

        Usuario usuario = usuarioRepository.findByCorreo(correo)
                .orElseThrow(() -> new CredencialesInvalidasException(MSG_CREDENCIALES_INVALIDAS));

        if (!Boolean.TRUE.equals(usuario.getActivo())
                || !Boolean.TRUE.equals(usuario.getFaceIdEnabled())
                || usuario.getFaceIdTemplate() == null
                || !passwordEncoder.matches(template, usuario.getFaceIdTemplate())) {
            throw new CredencialesInvalidasException("No se pudo validar Face ID. Verifica tu registro biométrico.");
        }

        if (jwtProperties.isEnforceSingleSession()
                && usuario.getActiveSessionId() != null
                && !usuario.getActiveSessionId().isBlank()
                && !forceClose) {
            throw new SessionAlreadyActiveException(
                    "Ya existe una sesión activa en " + textoDispositivo(usuario.getActiveDeviceInfo())
                            + ". Finaliza la sesión anterior para continuar.",
                    textoDispositivo(usuario.getActiveDeviceInfo()),
                    usuario.getActiveSessionAt()
            );
        }

        return emitirSesionDefinitiva(usuario, deviceInfo, true);
    }

    @Transactional(readOnly = true)
    public SessionStatusResponse obtenerEstadoSesion(String correo) {
        Usuario usuario = usuarioRepository.findByCorreo(correo.trim().toLowerCase())
                .orElseThrow(() -> new CredencialesInvalidasException(MSG_CREDENCIALES_INVALIDAS));
        Long clienteId = usuario.getCliente() != null ? usuario.getCliente().getId() : null;
        Cuenta cuenta = resolverCuentaPrincipal(clienteId);
        return SessionStatusResponse.builder()
                .active(usuario.getActiveSessionId() != null)
                .correo(usuario.getCorreo())
                .clienteId(clienteId)
                .nombreCliente(resolverNombreCliente(usuario))
                .numCuenta(cuenta != null ? cuenta.getNumeroCuenta() : null)
                .saldoDisponible(cuenta != null ? cuenta.getSaldo() : BigDecimal.ZERO)
                .activeDevice(usuario.getActiveDeviceInfo())
                .sessionId(usuario.getActiveSessionId())
                .activeSince(usuario.getActiveSessionAt())
                .faceIdEnabled(Boolean.TRUE.equals(usuario.getFaceIdEnabled()))
                .build();
    }

    @Transactional
    public void cerrarSesion(String correo) {
        usuarioRepository.findByCorreo(correo.trim().toLowerCase()).ifPresent(usuario -> {
            usuario.setActiveSessionId(null);
            usuario.setActiveDeviceInfo(null);
            usuario.setActiveSessionAt(null);
            usuarioRepository.save(usuario);
            log.info("Sesión cerrada de forma segura en servidor para {}", correo);
        });
    }

    private LoginResponse emitirSesionDefinitiva(Usuario usuario, String deviceInfo, boolean biometricVerified) {
        String sessionId = UUID.randomUUID().toString();
        usuario.setFailed2faAttempts(0);
        usuario.setLockoutUntil(null);
        usuario.setActiveSessionId(sessionId);
        usuario.setActiveDeviceInfo(textoDispositivo(deviceInfo));
        usuario.setActiveSessionAt(LocalDateTime.now());
        usuarioRepository.save(usuario);

        Long clienteId = usuario.getCliente() != null ? usuario.getCliente().getId() : null;
        Cuenta cuenta = resolverCuentaPrincipal(clienteId);
        String numCuenta = cuenta != null ? cuenta.getNumeroCuenta() : null;
        BigDecimal saldo = cuenta != null ? cuenta.getSaldo() : BigDecimal.ZERO;

        String token = jwtDecoder.issueSessionToken(
                usuario.getCorreo(),
                clienteId,
                numCuenta,
                sessionId,
                true,
                biometricVerified,
                List.of("USER", "CLIENTE"),
                jwtProperties.getExpirationSeconds()
        );

        log.info("Sesión definitiva RS256 emitida para {} en {}", usuario.getCorreo(), usuario.getActiveDeviceInfo());
        return LoginResponse.builder()
                .token(token)
                .tipoToken("Bearer")
                .correo(usuario.getCorreo())
                .clienteId(clienteId)
                .nombreCliente(resolverNombreCliente(usuario))
                .numCuenta(numCuenta)
                .saldoDisponible(saldo)
                .requires2fa(false)
                .faceIdEnabled(Boolean.TRUE.equals(usuario.getFaceIdEnabled()))
                .sessionId(sessionId)
                .mensaje("Autenticación multifactor completada exitosamente")
                .build();
    }

    private void registrarIntentoFallido(Usuario usuario) {
        int intentos = (usuario.getFailed2faAttempts() != null ? usuario.getFailed2faAttempts() : 0) + 1;
        usuario.setFailed2faAttempts(intentos);
        if (intentos >= MAX_2FA_INTENTOS) {
            usuario.setLockoutUntil(LocalDateTime.now().plusMinutes(LOCKOUT_MINUTOS));
        }
        usuarioRepository.save(usuario);
    }

    private CredencialesExtraidas extraerCredenciales(LoginRequest request) {
        if (request.getEncryptedPayload() != null && !request.getEncryptedPayload().isBlank()) {
            JsonNode node = descifrarYValidarAntiReplay(request.getEncryptedPayload(), request.getCorreo());
            String correo = node.path("correo").asText("");
            String password = node.path("password").asText("");
            boolean force = node.path("forceClosePreviousSession").asBoolean(
                    Boolean.TRUE.equals(request.getForceClosePreviousSession()));
            String device = node.hasNonNull("deviceInfo") ? node.get("deviceInfo").asText() : request.getDeviceInfo();
            if (correo.isBlank() || password.isBlank()) {
                throw new CredencialesInvalidasException("Credenciales incompletas en payload cifrado.");
            }
            return new CredencialesExtraidas(correo, password, force, device);
        }

        if (request.getCorreo() == null || request.getCorreo().isBlank()
                || request.getPassword() == null || request.getPassword().isBlank()) {
            throw new CredencialesInvalidasException("El correo y la contraseña son obligatorios.");
        }
        return new CredencialesExtraidas(
                request.getCorreo(),
                request.getPassword(),
                Boolean.TRUE.equals(request.getForceClosePreviousSession()),
                request.getDeviceInfo()
        );
    }

    private String extraerOtp(Verify2faRequest request) {
        if (request.getEncryptedPayload() != null && !request.getEncryptedPayload().isBlank()) {
            JsonNode node = descifrarYValidarAntiReplay(request.getEncryptedPayload(), "2fa");
            return node.path("codigoOtp").asText(null);
        }
        return request.getCodigoOtp();
    }

    private String resolverFaceIdTemplate(FaceIdRequest request) {
        if (request.getFaceIdTemplate() != null && !request.getFaceIdTemplate().isBlank()) {
            return request.getFaceIdTemplate().trim();
        }
        throw new CredencialesInvalidasException("La plantilla biométrica Face ID es obligatoria.");
    }

    /**
     * Descifra el payload cifrado dentro del código cliente (AES-256-CBC) y valida timestamp + nonce único
     * para impedir que alguien copie la cadena cifrada desde DevTools/Proxy y la reenvíe en Postman.
     */
    public JsonNode descifrarYValidarAntiReplay(String encryptedPayload, String correoContexto) {
        String jsonPlano;
        try {
            jsonPlano = aesUtil.descifrarGestoPagoCbc(encryptedPayload, aesSecretKey, aesIv);
            JsonNode root = objectMapper.readTree(jsonPlano);
            if (root.hasNonNull("timestamp")) {
                long ts = root.get("timestamp").asLong();
                long now = Instant.now().toEpochMilli();
                long diffSeconds = Math.abs(now - ts) / 1000L;
                if (diffSeconds > jwtProperties.getAntiReplayWindowSeconds()) {
                    throw new TokenValidationException("REPLAY_EXPIRED",
                            "La firma de la petición expiró (ventana anti-replay excedida).");
                }
            }
            if (root.hasNonNull("nonce")) {
                String nonce = root.get("nonce").asText().trim();
                if (nonceRepository.existsById(nonce)) {
                    throw new TokenValidationException("REPLAY_DETECTED",
                            "Cadena cifrada duplicada detectada (ataque replay bloqueado).");
                }
                nonceRepository.save(SecurityNonce.builder()
                        .nonce(nonce)
                        .usuarioCorreo(correoContexto)
                        .build());
            }
            return root;
        } catch (TokenValidationException e) {
            throw e;
        } catch (Exception e) {
            throw new TokenValidationException("INVALID_ENCRYPTED_PAYLOAD",
                    "No se pudo verificar la integridad criptográfica del payload.");
        }
    }

    private Cuenta resolverCuentaPrincipal(Long clienteId) {
        if (clienteId == null) {
            return null;
        }
        List<Cuenta> cuentas = cuentaRepository.findByClienteId(clienteId);
        return cuentas.isEmpty() ? null : cuentas.get(0);
    }

    private String resolverNombreCliente(Usuario usuario) {
        if (usuario.getCliente() == null) {
            return usuario.getCorreo();
        }
        return (usuario.getCliente().getNombre() + " " + Optional.ofNullable(usuario.getCliente().getApellidoPaterno()).orElse("")).trim();
    }

    private String textoDispositivo(String deviceInfo) {
        return (deviceInfo != null && !deviceInfo.isBlank()) ? deviceInfo.trim() : "Dispositivo Externo";
    }

    private record CredencialesExtraidas(String correo, String password, boolean forceClosePrevious, String deviceInfo) {
    }
}
