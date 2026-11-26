package com.proyecto.servicios.service;

import com.auth0.jwt.interfaces.DecodedJWT;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.proyecto.servicios.entity.cliente.Cliente;
import com.proyecto.servicios.entity.cliente.Cuenta;
import com.proyecto.servicios.entity.cliente.SecurityNonce;
import com.proyecto.servicios.entity.cliente.Usuario;
import com.proyecto.servicios.exception.CredencialesInvalidasException;
import com.proyecto.servicios.exception.SessionAlreadyActiveException;
import com.proyecto.servicios.exception.TooManyRequestsException;
import com.proyecto.servicios.exception.ValidacionNegocioException;
import com.proyecto.servicios.model.cliente.ClienteResponseDto;
import com.proyecto.servicios.model.cliente.CuentaResponseDto;
import com.proyecto.servicios.model.cliente.FaceIdRequest;
import com.proyecto.servicios.model.cliente.LoginRequest;
import com.proyecto.servicios.model.cliente.LoginResponse;
import com.proyecto.servicios.model.cliente.RecoverAccessRequest;
import com.proyecto.servicios.model.cliente.RegisterResponse;
import com.proyecto.servicios.model.cliente.RegistroClienteRequest;
import com.proyecto.servicios.model.cliente.SessionStatusResponse;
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
import com.proyecto.servicios.util.FaceBiometricMatcher;
import com.proyecto.servicios.util.TotpUtil;
import com.proyecto.servicios.util.XssSanitizer;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDateTime;
import java.util.ArrayDeque;
import java.util.Deque;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;

@Service
@Slf4j
public class AuthService {

    private static final String MSG_CREDENCIALES_INVALIDAS = "Credenciales inválidas o usuario inactivo.";
    private static final int MAX_2FA_INTENTOS = 5;
    private static final int LOCKOUT_MINUTOS = 5;
    private static final int RATE_LIMIT_MAX_REQUESTS = 12;
    private static final long RATE_LIMIT_WINDOW_SECONDS = 60L;
    private static final String PASSWORD_REGEX =
            "^(?=.*[a-z])(?=.*[A-Z])(?=.*\\d)(?=.*[@$!%*?&._#\\-])[A-Za-z\\d@$!%*?&._#\\-]{8,}$";

    private final UsuarioRepository usuarioRepository;
    private final ClienteRepository clienteRepository;
    private final CuentaRepository cuentaRepository;
    private final SecurityNonceRepository nonceRepository;
    private final ClienteService clienteService;
    private final PasswordEncoder passwordEncoder;
    private final KeycloakJwtDecoder jwtDecoder;
    private final JwtValidator jwtValidator;
    private final JwtSecurityProperties jwtProperties;
    private final AesEncryptionUtil aesUtil;
    private final ObjectMapper objectMapper;
    private final ConcurrentHashMap<String, Deque<Instant>> rateLimitBuckets = new ConcurrentHashMap<>();

    @Value("${gestopago.aes.secret-key:HPo7OLqB4Fkk4E2yGOtwqw8H5fHR9kNx67OR4g4UdlA=}")
    private String aesSecretKey;

    @Value("${gestopago.aes.iv:p5ldmBPdd/9pjC0bDC/nSg==}")
    private String aesIv;

    public AuthService(UsuarioRepository usuarioRepository,
                       ClienteRepository clienteRepository,
                       CuentaRepository cuentaRepository,
                       SecurityNonceRepository nonceRepository,
                       ClienteService clienteService,
                       PasswordEncoder passwordEncoder,
                       KeycloakJwtDecoder jwtDecoder,
                       JwtValidator jwtValidator,
                       JwtSecurityProperties jwtProperties,
                       AesEncryptionUtil aesUtil,
                       ObjectMapper objectMapper) {
        this.usuarioRepository = usuarioRepository;
        this.clienteRepository = clienteRepository;
        this.cuentaRepository = cuentaRepository;
        this.nonceRepository = nonceRepository;
        this.clienteService = clienteService;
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
        verificarRateLimit("login:" + correo);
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
            usuario.setTotpSecret(TotpUtil.generateSecret());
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
                .faceIdEnabled(isWebFaceIdActive(usuario) || isMobileBiometricActive(usuario))
                .webFaceIdEnabled(isWebFaceIdActive(usuario))
                .mobileBiometricEnabled(isMobileBiometricActive(usuario))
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
        verificarRateLimit("2fa:" + correo);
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
            String faceIdProof = extraerFaceIdProof2fa(request);
            if (!Boolean.TRUE.equals(usuario.getFaceIdEnabled())
                    || (!hasWebFaceId(usuario) && !hasMobileBiometric(usuario))) {
                throw new CredencialesInvalidasException("Face ID no está registrado para este usuario.");
            }
            if (FaceBiometricMatcher.isWebFaceTemplate(faceIdProof) && !hasWebFaceId(usuario)) {
                throw new CredencialesInvalidasException("Face ID web no está registrado para este usuario.");
            }
            if (FaceBiometricMatcher.isMobileHardwareTemplate(faceIdProof) && !hasMobileBiometric(usuario)) {
                throw new CredencialesInvalidasException("La biometría móvil no está registrada para este usuario.");
            }
            if (!FaceBiometricMatcher.matchesUserTemplates(
                    faceIdProof,
                    usuario.getFaceIdTemplate(),
                    usuario.getMobileBiometricTemplate(),
                    aesUtil,
                    aesSecretKey,
                    aesIv,
                    passwordEncoder)) {
                registrarIntentoFallido(usuario);
                throw new CredencialesInvalidasException("El rostro no coincide con el perfil biométrico registrado.");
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

        String template = extraerTemplateFaceId(request, correoAutenticado);
        String encoded = FaceBiometricMatcher.encodeForStorage(
                template, aesUtil, aesSecretKey, aesIv, passwordEncoder);
        if (FaceBiometricMatcher.isWebFaceTemplate(template)) {
            usuario.setFaceIdTemplate(encoded);
        } else {
            usuario.setMobileBiometricTemplate(encoded);
        }
        usuario.setFaceIdEnabled(true);
        usuarioRepository.save(usuario);

        return LoginResponse.builder()
                .correo(usuario.getCorreo())
                .faceIdEnabled(true)
                .webFaceIdEnabled(isWebFaceIdActive(usuario))
                .mobileBiometricEnabled(isMobileBiometricActive(usuario))
                .mensaje("Biometría real registrada y vinculada de forma independiente en el servidor.")
                .build();
    }

    @Transactional
    public LoginResponse loginConFaceId(FaceIdRequest request) {
        String correo = request.getCorreo() != null ? request.getCorreo().trim().toLowerCase() : "";
        String template = request.getFaceIdTemplate();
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

        if (correo.isBlank() || template == null || template.isBlank()) {
            throw new CredencialesInvalidasException("El correo y la muestra biométrica Face ID son obligatorios.");
        }
        verificarRateLimit("faceid:" + correo);

        Usuario usuario = usuarioRepository.findByCorreo(correo)
                .orElseThrow(() -> new CredencialesInvalidasException(MSG_CREDENCIALES_INVALIDAS));

        if (!Boolean.TRUE.equals(usuario.getActivo())
                || !Boolean.TRUE.equals(usuario.getFaceIdEnabled())
                || (!hasWebFaceId(usuario) && !hasMobileBiometric(usuario))) {
            throw new CredencialesInvalidasException("Face ID no está habilitado para esta cuenta.");
        }

        if (FaceBiometricMatcher.isWebFaceTemplate(template) && !hasWebFaceId(usuario)) {
            throw new CredencialesInvalidasException(
                    "Face ID web no está registrado para esta cuenta. Inicia sesión con contraseña para activarlo.");
        }
        if (FaceBiometricMatcher.isMobileHardwareTemplate(template) && !hasMobileBiometric(usuario)) {
            throw new CredencialesInvalidasException(
                    "La biometría móvil no está registrada para esta cuenta. Inicia sesión con contraseña para activarla.");
        }

        if (usuario.getLockoutUntil() != null && usuario.getLockoutUntil().isAfter(LocalDateTime.now())) {
            throw new CredencialesInvalidasException(
                    "Cuenta bloqueada temporalmente por intentos biométricos fallidos.");
        }

        if (!FaceBiometricMatcher.matchesUserTemplates(
                template,
                usuario.getFaceIdTemplate(),
                usuario.getMobileBiometricTemplate(),
                aesUtil,
                aesSecretKey,
                aesIv,
                passwordEncoder)) {
            registrarIntentoFallido(usuario);
            throw new CredencialesInvalidasException("Rostro no reconocido. La muestra biométrica no coincide con el perfil registrado.");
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
        boolean webFace = isWebFaceIdActive(usuario);
        boolean mobileBio = isMobileBiometricActive(usuario);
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
                .faceIdEnabled(webFace || mobileBio)
                .webFaceIdEnabled(webFace)
                .mobileBiometricEnabled(mobileBio)
                .build();
    }

    @Transactional(readOnly = true)
    public Map<String, Object> verificarDisponibilidad(String correo, String curp, String rfc) {
        return verificarDisponibilidad(correo, curp, rfc, null);
    }

    @Transactional(readOnly = true)
    public Map<String, Object> verificarDisponibilidad(String correo, String curp, String rfc, String telefonoMovil) {
        Map<String, Object> result = new LinkedHashMap<>();
        boolean correoDisponible = true;
        boolean curpDisponible = true;
        boolean rfcDisponible = true;
        boolean telefonoDisponible = true;
        boolean faceIdEnabled = false;
        boolean webFaceIdEnabled = false;
        boolean mobileBiometricEnabled = false;
        String mensaje = null;

        if (correo != null && !correo.isBlank()) {
            String clean = XssSanitizer.validarSinXss(correo, "correo").toLowerCase();
            Optional<Usuario> existingUser = usuarioRepository.findByCorreo(clean);
            correoDisponible = existingUser.isEmpty() && !usuarioRepository.existsByCorreo(clean) && !clienteRepository.existsByCorreo(clean);
            if (existingUser.isPresent()) {
                Usuario u = existingUser.get();
                webFaceIdEnabled = isWebFaceIdActive(u);
                mobileBiometricEnabled = isMobileBiometricActive(u);
                faceIdEnabled = webFaceIdEnabled || mobileBiometricEnabled;
            }
            if (!correoDisponible) {
                mensaje = "Este correo electrónico ya se encuentra registrado.";
            }
        }
        if (curp != null && !curp.isBlank()) {
            String cleanCurp = XssSanitizer.validarSinXss(curp, "curp").toUpperCase();
            curpDisponible = !clienteRepository.existsByCurp(cleanCurp);
            if (!curpDisponible && mensaje == null) {
                mensaje = "Esta CURP ya está asociada a otra cuenta.";
            }
        }
        if (rfc != null && !rfc.isBlank()) {
            String cleanRfc = XssSanitizer.validarSinXss(rfc, "rfc").toUpperCase();
            rfcDisponible = !clienteRepository.existsByRfc(cleanRfc);
            if (!rfcDisponible && mensaje == null) {
                mensaje = "Este RFC ya se encuentra registrado.";
            }
        }
        if (telefonoMovil != null && !telefonoMovil.isBlank()) {
            String cleanTel = XssSanitizer.validarSinXss(telefonoMovil, "telefonoMovil").trim();
            telefonoDisponible = !clienteRepository.existsByTelefonoMovil(cleanTel);
            if (!telefonoDisponible && mensaje == null) {
                mensaje = "Este número de teléfono móvil ya está registrado en otra cuenta.";
            }
        }

        result.put("correoDisponible", correoDisponible);
        result.put("curpDisponible", curpDisponible);
        result.put("rfcDisponible", rfcDisponible);
        result.put("telefonoDisponible", telefonoDisponible);
        result.put("faceIdEnabled", faceIdEnabled);
        result.put("webFaceIdEnabled", webFaceIdEnabled);
        result.put("mobileBiometricEnabled", mobileBiometricEnabled);
        result.put("disponible", correoDisponible && curpDisponible && rfcDisponible && telefonoDisponible);
        if (mensaje != null) {
            result.put("mensaje", mensaje);
        }
        return result;
    }

    @Transactional
    public RegisterResponse registrarNuevoUsuario(RegistroClienteRequest request) {
        ClienteResponseDto cliente = clienteService.registrarCliente(request);
        String correo = cliente.getCorreo().trim().toLowerCase();
        Usuario usuario = usuarioRepository.findByCorreo(correo)
                .orElseThrow(() -> new CredencialesInvalidasException("No se pudo localizar el usuario recién creado."));

        if (usuario.getTotpSecret() == null || usuario.getTotpSecret().isBlank()) {
            usuario.setTotpSecret(TotpUtil.generateSecret());
            usuarioRepository.save(usuario);
        }

        String numCuenta = null;
        BigDecimal saldo = BigDecimal.ZERO;
        if (cliente.getCuentas() != null && !cliente.getCuentas().isEmpty()) {
            CuentaResponseDto cuentaPrincipal = cliente.getCuentas().get(0);
            numCuenta = cuentaPrincipal.getNumeroCuenta();
            saldo = cuentaPrincipal.getSaldo() != null ? cuentaPrincipal.getSaldo() : BigDecimal.ZERO;
        }

        return RegisterResponse.builder()
                .clienteId(cliente.getId())
                .correo(correo)
                .nombreCompleto(cliente.getNombreCompleto())
                .numCuenta(numCuenta)
                .saldoDisponible(saldo)
                .totpSecret(usuario.getTotpSecret())
                .otpauthUri(TotpUtil.buildOtpAuthUri("GestoPago", correo, usuario.getTotpSecret()))
                .mensaje("Cuenta creada exitosamente. Vincula tu código 2FA en Google Authenticator antes de iniciar sesión.")
                .build();
    }

    @Transactional
    public RegisterResponse recuperarAcceso(RecoverAccessRequest request) {
        String correo = request.getCorreo() != null ? request.getCorreo().trim().toLowerCase() : "";
        String curp = request.getCurp() != null ? request.getCurp().trim().toUpperCase() : "";
        String rfc = request.getRfc() != null ? request.getRfc().trim().toUpperCase() : "";
        String newPassword = request.getNewPassword();

        if (request.getEncryptedPayload() != null && !request.getEncryptedPayload().isBlank()) {
            JsonNode node = descifrarYValidarAntiReplay(request.getEncryptedPayload(), correo);
            if (node.hasNonNull("correo")) {
                correo = node.get("correo").asText().trim().toLowerCase();
            }
            if (node.hasNonNull("curp")) {
                curp = node.get("curp").asText().trim().toUpperCase();
            }
            if (node.hasNonNull("rfc")) {
                rfc = node.get("rfc").asText().trim().toUpperCase();
            }
            if (node.hasNonNull("newPassword")) {
                newPassword = node.get("newPassword").asText();
            }
        }

        if (correo.isBlank() || curp.isBlank() || rfc.isBlank() || newPassword == null || !newPassword.matches(PASSWORD_REGEX)) {
            throw new ValidacionNegocioException(
                    "Datos inválidos. Verifica correo, CURP, RFC y una contraseña segura (mínimo 8 caracteres, mayúscula, minúscula, número y símbolo).");
        }
        verificarRateLimit("recover:" + correo);

        Usuario usuario = usuarioRepository.findByCorreo(correo)
                .orElseThrow(() -> new CredencialesInvalidasException(
                        "Los datos de identidad (correo, CURP y RFC) no coinciden con ningún titular activo."));

        Cliente cliente = usuario.getCliente();
        if (!Boolean.TRUE.equals(usuario.getActivo())
                || cliente == null
                || !Boolean.TRUE.equals(cliente.getActivo())
                || !curp.equalsIgnoreCase(cliente.getCurp())
                || !rfc.equalsIgnoreCase(cliente.getRfc())) {
            throw new CredencialesInvalidasException(
                    "Los datos de identidad (correo, CURP y RFC) no coinciden con ningún titular activo.");
        }

        String newTotpSecret = TotpUtil.generateSecret();
        usuario.setPassword(passwordEncoder.encode(newPassword));
        usuario.setTotpSecret(newTotpSecret);
        usuario.setTotpEnabled(true);
        usuario.setFailed2faAttempts(0);
        usuario.setLockoutUntil(null);
        usuario.setLastUsedOtp(null);
        usuario.setLastUsedOtpAt(null);
        usuario.setActiveSessionId(null);
        usuario.setActiveDeviceInfo(null);
        usuario.setActiveSessionAt(null);
        usuarioRepository.save(usuario);

        Cuenta cuenta = resolverCuentaPrincipal(cliente.getId());
        log.info("Acceso y secreto 2FA rotados correctamente para {}", correo);

        return RegisterResponse.builder()
                .clienteId(cliente.getId())
                .correo(correo)
                .nombreCompleto(resolverNombreCliente(usuario))
                .numCuenta(cuenta != null ? cuenta.getNumeroCuenta() : null)
                .saldoDisponible(cuenta != null ? cuenta.getSaldo() : BigDecimal.ZERO)
                .totpSecret(newTotpSecret)
                .otpauthUri(TotpUtil.buildOtpAuthUri("GestoPago", correo, newTotpSecret))
                .mensaje("Contraseña y clave 2FA actualizadas correctamente. Escanea el nuevo QR en Google Authenticator.")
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

        boolean webFace = isWebFaceIdActive(usuario);
        boolean mobileBio = isMobileBiometricActive(usuario);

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
                .faceIdEnabled(webFace || mobileBio)
                .webFaceIdEnabled(webFace)
                .mobileBiometricEnabled(mobileBio)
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

    private String extraerFaceIdProof2fa(Verify2faRequest request) {
        if (request.getEncryptedPayload() != null && !request.getEncryptedPayload().isBlank()) {
            JsonNode node = descifrarYValidarAntiReplay(request.getEncryptedPayload(), "2fa-faceid");
            if (node.hasNonNull("faceIdProof")) {
                return node.get("faceIdProof").asText();
            }
        }
        return request.getFaceIdProof();
    }

    private String extraerTemplateFaceId(FaceIdRequest request, String correoContexto) {
        String template = request.getFaceIdTemplate();
        if (request.getEncryptedPayload() != null && !request.getEncryptedPayload().isBlank()) {
            JsonNode node = descifrarYValidarAntiReplay(request.getEncryptedPayload(), correoContexto);
            if (node.hasNonNull("faceIdTemplate")) {
                template = node.get("faceIdTemplate").asText();
            }
        }
        if (template == null || template.isBlank()) {
            throw new CredencialesInvalidasException("La plantilla biométrica Face ID es obligatoria.");
        }
        return template.trim();
    }

    private void verificarRateLimit(String key) {
        Instant ahora = Instant.now();
        Instant corte = ahora.minusSeconds(RATE_LIMIT_WINDOW_SECONDS);
        Deque<Instant> timestamps = rateLimitBuckets.computeIfAbsent(key, k -> new ArrayDeque<>());
        synchronized (timestamps) {
            while (!timestamps.isEmpty() && timestamps.peekFirst().isBefore(corte)) {
                timestamps.pollFirst();
            }
            if (timestamps.size() >= RATE_LIMIT_MAX_REQUESTS) {
                throw new TooManyRequestsException(
                        "Demasiadas solicitudes de autenticación en poco tiempo. Espera 60 segundos.");
            }
            timestamps.addLast(ahora);
        }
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

    private boolean hasWebFaceId(Usuario usuario) {
        return FaceBiometricMatcher.isStoredWebFaceTemplate(usuario.getFaceIdTemplate());
    }

    private boolean hasMobileBiometric(Usuario usuario) {
        if (usuario.getMobileBiometricTemplate() != null && !usuario.getMobileBiometricTemplate().isBlank()) {
            return true;
        }
        String legacy = usuario.getFaceIdTemplate();
        return legacy != null && !legacy.isBlank() && !FaceBiometricMatcher.isStoredWebFaceTemplate(legacy);
    }

    private boolean isWebFaceIdActive(Usuario usuario) {
        return Boolean.TRUE.equals(usuario.getFaceIdEnabled()) && hasWebFaceId(usuario);
    }

    private boolean isMobileBiometricActive(Usuario usuario) {
        return Boolean.TRUE.equals(usuario.getFaceIdEnabled()) && hasMobileBiometric(usuario);
    }

    private String textoDispositivo(String deviceInfo) {
        return (deviceInfo != null && !deviceInfo.isBlank()) ? deviceInfo.trim() : "Dispositivo Externo";
    }

    private record CredencialesExtraidas(String correo, String password, boolean forceClosePrevious, String deviceInfo) {
    }
}
