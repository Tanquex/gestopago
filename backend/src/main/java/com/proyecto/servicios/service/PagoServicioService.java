package com.proyecto.servicios.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.proyecto.servicios.client.GestoPagoTxClient;
import com.proyecto.servicios.entity.catalogo.ProductoDocument;
import com.proyecto.servicios.entity.cliente.Cuenta;
import com.proyecto.servicios.entity.cliente.SecurityNonce;
import com.proyecto.servicios.entity.cliente.TransaccionServicio;
import com.proyecto.servicios.entity.cliente.Usuario;
import com.proyecto.servicios.entity.gestopago.GestoPagoToken;
import com.proyecto.servicios.exception.CredencialesInvalidasException;
import com.proyecto.servicios.exception.CuentaNoEncontradaException;
import com.proyecto.servicios.exception.GestoPagoIntegrationException;
import com.proyecto.servicios.exception.GestoPagoResultadoInciertoException;
import com.proyecto.servicios.exception.TransaccionDuplicadaException;
import com.proyecto.servicios.exception.ValidacionNegocioException;
import com.proyecto.servicios.model.cliente.ConfirmTxRequest;
import com.proyecto.servicios.model.cliente.PagoServicioRequest;
import com.proyecto.servicios.model.cliente.PagoServicioResponseDto;
import com.proyecto.servicios.model.cliente.TransaccionConsultaRequest;
import com.proyecto.servicios.model.cliente.VerifyReferenceRequest;
import com.proyecto.servicios.model.gestopago.tx.TxDetalleXml;
import com.proyecto.servicios.model.gestopago.tx.TxXmlResponse;
import com.proyecto.servicios.repositorys.catalogo.ProductoMongoRepository;
import com.proyecto.servicios.repositorys.cliente.CuentaRepository;
import com.proyecto.servicios.repositorys.cliente.SecurityNonceRepository;
import com.proyecto.servicios.repositorys.cliente.TransaccionServicioRepository;
import com.proyecto.servicios.repositorys.cliente.UsuarioRepository;
import com.proyecto.servicios.security.jwt.TokenValidationException;
import com.proyecto.servicios.specification.TransaccionServicioSpecification;
import com.proyecto.servicios.util.AesEncryptionUtil;
import com.proyecto.servicios.util.FaceBiometricMatcher;
import com.proyecto.servicios.util.JaxbXmlParser;
import com.proyecto.servicios.util.TotpUtil;
import feign.FeignException;
import feign.RetryableException;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;

import java.math.BigDecimal;
import java.security.SecureRandom;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;

@Service
@Slf4j
public class PagoServicioService {

    private static final String ESTATUS_PENDIENTE = "PENDIENTE";
    private static final String ESTATUS_EXITOSA = "EXITOSA";
    private static final String ESTATUS_RECHAZADA = "RECHAZADA";
    private static final String ESTATUS_EN_REVISION = "EN_REVISION";
    private static final String CODIGO_EXITO = "01";
    private static final String CODIGO_DUPLICADO_CONFIRMTX = "06";
    private static final String CODIGO_NO_APLICADA = "70";
    private static final String CODIGO_TIMEOUT_GP = "82";
    private static final int MAX_2FA_INTENTOS = 5;
    private static final int LOCKOUT_MINUTOS = 5;
    private static final int MAX_LONGITUD_MENSAJE = 250;
    private static final int MAX_LONGITUD_CODIGO = 20;
    private static final SecureRandom SECURE_RANDOM = new SecureRandom();
    private static final String UPC_ALFANUM_LETRAS = "ABCDEFGHJKLMNPQRSTUVWXYZ";
    private static final String UPC_ALFANUM_DIGITOS = "2345678901";
    private static final String UPC_ALFANUM_ALL = UPC_ALFANUM_LETRAS + UPC_ALFANUM_DIGITOS;

    private final CuentaRepository cuentaRepository;
    private final TransaccionServicioRepository transaccionRepository;
    private final ProductoMongoRepository productoMongoRepository;
    private final UsuarioRepository usuarioRepository;
    private final SecurityNonceRepository nonceRepository;
    private final GestoPagoTokenService tokenService;
    private final GestoPagoTxClient txClient;
    private final AesEncryptionUtil aesUtil;
    private final PasswordEncoder passwordEncoder;
    private final JaxbXmlParser jaxbXmlParser;
    private final ObjectMapper objectMapper;
    private final TransactionTemplate transactionTemplate;
    private final TicketEmailService ticketEmailService;

    @Value("${gestopago.auth.id-distribuidor:83}")
    private Integer defaultDistribuidor;

    @Value("${gestopago.auth.codigo-dispositivo:GPS83-TPV-17}")
    private String defaultCodigoDispositivo;

    @Value("${gestopago.auth.api-key:YSX1HpAFum4TpCecyFBxs4eIjAlbhKqK6fpcSQp8}")
    private String gestoPagoApiKey;

    @Value("${gestopago.aes.secret-key:HPo7OLqB4Fkk4E2yGOtwqw8H5fHR9kNx67OR4g4UdlA=}")
    private String aesSecretKey;

    @Value("${gestopago.aes.iv:p5ldmBPdd/9pjC0bDC/nSg==}")
    private String aesIv;

    @Value("${gestopago.auth.token:}")
    private String fallbackToken;

    @Autowired
    public PagoServicioService(CuentaRepository cuentaRepository,
                               TransaccionServicioRepository transaccionRepository,
                               ProductoMongoRepository productoMongoRepository,
                               UsuarioRepository usuarioRepository,
                               SecurityNonceRepository nonceRepository,
                               GestoPagoTokenService tokenService,
                               GestoPagoTxClient txClient,
                               AesEncryptionUtil aesUtil,
                               PasswordEncoder passwordEncoder,
                               JaxbXmlParser jaxbXmlParser,
                               ObjectMapper objectMapper,
                               PlatformTransactionManager transactionManager,
                               TicketEmailService ticketEmailService) {
        this.cuentaRepository = cuentaRepository;
        this.transaccionRepository = transaccionRepository;
        this.productoMongoRepository = productoMongoRepository;
        this.usuarioRepository = usuarioRepository;
        this.nonceRepository = nonceRepository;
        this.tokenService = tokenService;
        this.txClient = txClient;
        this.aesUtil = aesUtil;
        this.passwordEncoder = passwordEncoder;
        this.jaxbXmlParser = jaxbXmlParser;
        this.objectMapper = objectMapper;
        this.transactionTemplate = new TransactionTemplate(transactionManager);
        this.ticketEmailService = ticketEmailService;
    }

    public PagoServicioService(CuentaRepository cuentaRepository,
                               TransaccionServicioRepository transaccionRepository,
                               ProductoMongoRepository productoMongoRepository,
                               UsuarioRepository usuarioRepository,
                               SecurityNonceRepository nonceRepository,
                               GestoPagoTokenService tokenService,
                               GestoPagoTxClient txClient,
                               AesEncryptionUtil aesUtil,
                               PasswordEncoder passwordEncoder,
                               JaxbXmlParser jaxbXmlParser,
                               ObjectMapper objectMapper,
                               PlatformTransactionManager transactionManager) {
        this(cuentaRepository, transaccionRepository, productoMongoRepository, usuarioRepository,
                nonceRepository, tokenService, txClient, aesUtil, passwordEncoder, jaxbXmlParser,
                objectMapper, transactionManager, null);
    }

    public PagoServicioResponseDto procesarPagoServicio(PagoServicioRequest request, String correoAutenticado) {
        PagoServicioRequest requestResuelto = resolverPayloadCifrado(request, correoAutenticado);
        log.info("Iniciando pago de servicio: cuenta={}, idServicio={}, idProducto={}",
                enmascararCuenta(requestResuelto.getNumCuenta()),
                requestResuelto.getIdServicio(),
                requestResuelto.getIdProducto());

        PagoPreparado preparado = transactionTemplate.execute(status -> prepararPago(requestResuelto, correoAutenticado));
        if (preparado == null) {
            throw new IllegalStateException("Error al preparar la transacción de pago");
        }

        ResultadoProveedor resultado = invocarProveedor(preparado);

        if (resultado == null || CODIGO_TIMEOUT_GP.equals(resultado.codigo())) {
            registrarSinCobro(preparado.idTransaccion(), ESTATUS_EN_REVISION,
                    resultado != null ? resultado.codigo() : null,
                    resultado != null ? resultado.texto() : "Respuesta no concluyente del proveedor. Operación sujeta a conciliación.");
            throw new GestoPagoResultadoInciertoException(
                    "GestoPago devolvió timeout o respuesta incierta. La transacción quedó EN_REVISION y no se descontó saldo. Usa confirmTx para conciliar.");
        }

        PagoServicioResponseDto respuesta = transactionTemplate.execute(status -> liquidarPago(preparado, resultado));
        if (respuesta == null) {
            throw new IllegalStateException("Error al liquidar la transacción de pago");
        }
        if (ESTATUS_EXITOSA.equals(respuesta.getEstatus()) || ESTATUS_RECHAZADA.equals(respuesta.getEstatus())) {
            enviarTicketSiDisponible(preparado.correoTitular(), preparado.nombreTitular(), respuesta);
        }
        return respuesta;
    }

    public PagoServicioResponseDto procesarPagoServicio(PagoServicioRequest request) {
        return procesarPagoServicio(request, null);
    }

    public PagoServicioResponseDto confirmarTransaccionEnRevision(ConfirmTxRequest request, String correoAutenticado) {
        TransaccionServicio tx = cargarTransaccion(request.getIdTransaccion());
        validarPropietarioCuenta(tx.getCuenta(), correoAutenticado);

        if (!ESTATUS_EN_REVISION.equalsIgnoreCase(tx.getEstatus())) {
            return enriquecerRespuesta(tx);
        }

        String encryptedSigned = tx.getPayloadFirmadoAes();
        ResultadoProveedor resultado = invocarConfirmTx(tx.getRandomString(), encryptedSigned);
        if (resultado == null) {
            throw new GestoPagoResultadoInciertoException(
                    "confirmTx.do tampoco obtuvo respuesta concluyente. Reintenta conciliación.");
        }

        PagoServicioResponseDto respuesta = transactionTemplate.execute(status -> {
            TransaccionServicio actual = cargarTransaccion(tx.getId());
            if (!esAutorizacionRechazada(resultado)
                    && (esCodigoExito(resultado.codigo())
                    || (CODIGO_DUPLICADO_CONFIRMTX.equals(resultado.codigo())
                    && resultado.folio() != null && !"-1".equals(resultado.folio().trim())))) {
                int filas = cuentaRepository.descontarSaldoSiSuficiente(
                        actual.getCuenta().getNumeroCuenta(), actual.getPrecio());
                actual = cargarTransaccion(tx.getId());
                if (filas > 0) {
                    aplicarResultado(actual, ESTATUS_EXITOSA, resultado);
                } else {
                    aplicarResultado(actual, ESTATUS_EN_REVISION, resultado);
                    actual.setMensajeProveedor("Confirmada en GestoPago pero sin saldo suficiente para liquidar.");
                }
            } else {
                aplicarResultado(actual, ESTATUS_RECHAZADA, resultado);
            }
            return enriquecerRespuesta(transaccionRepository.save(actual));
        });
        if (respuesta != null && ESTATUS_EXITOSA.equals(respuesta.getEstatus())) {
            String dest = resolverCorreoTitular(tx.getCuenta(), correoAutenticado);
            String nombre = resolverNombreTitular(tx.getCuenta());
            enviarTicketSiDisponible(dest, nombre, respuesta);
        }
        return respuesta;
    }

    @Transactional(readOnly = true)
    public Map<String, Object> enviarTicketPorCorreo(Long idTransaccion, String correoAutenticado) {
        TransaccionServicio tx = cargarTransaccion(idTransaccion);
        validarPropietarioCuenta(tx.getCuenta(), correoAutenticado);
        if (!ESTATUS_EXITOSA.equalsIgnoreCase(tx.getEstatus())
                && !ESTATUS_RECHAZADA.equalsIgnoreCase(tx.getEstatus())) {
            throw new ValidacionNegocioException(
                    "Solo es posible enviar por correo comprobantes de operaciones finalizadas (exitosas o rechazadas).");
        }
        PagoServicioResponseDto dto = enriquecerRespuesta(tx);
        String correoDestino = resolverCorreoTitular(tx.getCuenta(), correoAutenticado);
        String nombreTitular = resolverNombreTitular(tx.getCuenta());
        if (ticketEmailService == null) {
            return Map.of(
                    "enviado", false,
                    "correo", Optional.ofNullable(correoDestino).orElse(""),
                    "mensaje", "Servicio de correo no inicializado en el servidor."
            );
        }
        return ticketEmailService.enviarTicketSincrono(correoDestino, nombreTitular, dto);
    }

    public Map<String, Object> verificarReferencia(VerifyReferenceRequest request) {
        try {
            Map<String, Object> payload = new LinkedHashMap<>();
            payload.put("idProducto", request.getIdProducto());
            payload.put("idServicio", request.getIdServicio());
            payload.put("referencia", request.getReferencia().trim());
            String json = objectMapper.writeValueAsString(payload);
            String signed = aesUtil.cifrarGestoPagoCbc(json, aesSecretKey, aesIv);
            String random = System.currentTimeMillis() + "_ref";
            String raw = txClient.verificarReferencia("Bearer " + resolverToken(), gestoPagoApiKey, random, signed);
            ResultadoProveedor res = interpretar(raw);
            return Map.of(
                    "valida", res != null && !esAutorizacionRechazada(res) && esCodigoExito(res.codigo()),
                    "codigo", res != null ? Optional.ofNullable(res.codigo()).orElse("99") : "99",
                    "mensaje", res != null ? Optional.ofNullable(res.texto()).orElse("Sin detalle") : "Respuesta no concluyente"
            );
        } catch (Exception e) {
            throw new GestoPagoIntegrationException("No fue posible validar la referencia en GestoPago: " + e.getMessage(), e);
        }
    }

    public Map<String, Object> obtenerSaldoDistribuidor() {
        String raw = txClient.obtenerBalance("Bearer " + resolverToken(), gestoPagoApiKey);
        TxXmlResponse xml = raw != null && raw.trim().startsWith("<")
                ? jaxbXmlParser.unmarshal(raw, TxXmlResponse.class)
                : null;
        return Map.of(
                "codigo", xml != null && xml.getMensaje() != null ? Optional.ofNullable(xml.getMensaje().getCodigo()).orElse("") : "",
                "mensaje", xml != null && xml.getMensaje() != null ? Optional.ofNullable(xml.getMensaje().getTexto()).orElse("") : "Consulta realizada",
                "saldoDistribuidor", xml != null && xml.getSaldo() != null ? xml.getSaldo() : ""
        );
    }

    @Transactional(readOnly = true)
    public Page<PagoServicioResponseDto> consultarTransacciones(TransaccionConsultaRequest request, String correoAutenticado) {
        log.info("Consultando transacciones dinámicas");

        TransaccionConsultaRequest filtroSeguro = request != null ? request : new TransaccionConsultaRequest();
        if (correoAutenticado != null && !correoAutenticado.isBlank()) {
            Usuario usuario = usuarioRepository.findByCorreo(correoAutenticado.trim().toLowerCase()).orElse(null);
            if (usuario != null && usuario.getCliente() != null) {
                List<Cuenta> cuentas = cuentaRepository.findByClienteId(usuario.getCliente().getId());
                if (!cuentas.isEmpty()) {
                    // Impide ver transacciones de otros usuarios
                    filtroSeguro.setNumCuenta(cuentas.get(0).getNumeroCuenta());
                }
            }
        }

        int pagina = filtroSeguro.getPagina() != null ? filtroSeguro.getPagina() : 0;
        int tamano = filtroSeguro.getTamanoPagina() != null ? filtroSeguro.getTamanoPagina() : 20;
        String ordenarPor = (filtroSeguro.getOrdenarPor() != null && !filtroSeguro.getOrdenarPor().isBlank())
                ? filtroSeguro.getOrdenarPor() : "id";
        Sort.Direction direccion = "ASC".equalsIgnoreCase(filtroSeguro.getDireccionOrden())
                ? Sort.Direction.ASC : Sort.Direction.DESC;

        Pageable pageable = PageRequest.of(pagina, tamano, Sort.by(direccion, ordenarPor));
        Specification<TransaccionServicio> spec = TransaccionServicioSpecification.conFiltros(filtroSeguro);

        Map<Integer, ProductoDocument> catalogoCache = new ConcurrentHashMap<>();
        return transaccionRepository.findAll(spec, pageable)
                .map(tx -> {
                    ProductoDocument prod = catalogoCache.computeIfAbsent(
                            tx.getIdProducto(),
                            id -> productoMongoRepository.findByIdProducto(id).orElse(null));
                    String serv = prod != null ? prod.getServicio() : "Servicio #" + tx.getIdServicio();
                    String nom = prod != null ? prod.getProducto() : "Producto #" + tx.getIdProducto();
                    return construirRespuesta(tx, serv, nom, null, null);
                });
    }

    @Transactional(readOnly = true)
    public Page<PagoServicioResponseDto> consultarTransacciones(TransaccionConsultaRequest request) {
        return consultarTransacciones(request, null);
    }

    private PagoServicioRequest resolverPayloadCifrado(PagoServicioRequest request, String correoAutenticado) {
        if (request.getEncryptedPayload() == null || request.getEncryptedPayload().isBlank()) {
            return request;
        }
        try {
            String jsonPlano = aesUtil.descifrarGestoPagoCbc(request.getEncryptedPayload(), aesSecretKey, aesIv);
            JsonNode root = objectMapper.readTree(jsonPlano);
            if (root.hasNonNull("timestamp")) {
                long diffSec = Math.abs(Instant.now().toEpochMilli() - root.get("timestamp").asLong()) / 1000L;
                if (diffSec > 120L) {
                    throw new TokenValidationException("REPLAY_EXPIRED", "La firma criptográfica de la compra expiró.");
                }
            }
            if (root.hasNonNull("nonce")) {
                String nonce = root.get("nonce").asText().trim();
                if (nonceRepository.existsById(nonce)) {
                    throw new TokenValidationException("REPLAY_DETECTED", "Intento de reutilización de cadena cifrada bloqueado.");
                }
                nonceRepository.save(SecurityNonce.builder().nonce(nonce).usuarioCorreo(correoAutenticado).build());
            }
            return PagoServicioRequest.builder()
                    .numCuenta(root.hasNonNull("numCuenta") ? root.get("numCuenta").asText() : request.getNumCuenta())
                    .idServicio(root.hasNonNull("idServicio") ? Integer.valueOf(root.get("idServicio").asInt()) : request.getIdServicio())
                    .idProducto(root.hasNonNull("idProducto") ? Integer.valueOf(root.get("idProducto").asInt()) : request.getIdProducto())
                    .precio(root.hasNonNull("precio") ? new BigDecimal(root.get("precio").asText()) : request.getPrecio())
                    .distribuidor(root.hasNonNull("distribuidor") ? Integer.valueOf(root.get("distribuidor").asInt()) : request.getDistribuidor())
                    .telefonoReferencia(root.hasNonNull("telefonoReferencia") ? root.get("telefonoReferencia").asText() : request.getTelefonoReferencia())
                    .bandera(root.hasNonNull("bandera") ? root.get("bandera").asText() : request.getBandera())
                    .pin(root.hasNonNull("pin") ? root.get("pin").asText() : request.getPin())
                    .codigoOtp(root.hasNonNull("codigoOtp") ? root.get("codigoOtp").asText() : request.getCodigoOtp())
                    .faceIdProof(root.hasNonNull("faceIdProof") ? root.get("faceIdProof").asText() : request.getFaceIdProof())
                    .randomString(root.hasNonNull("randomString") ? root.get("randomString").asText() : request.getRandomString())
                    .build();
        } catch (TokenValidationException e) {
            throw e;
        } catch (Exception e) {
            log.warn("Error al resolver payload cifrado de compra: {}", e.getMessage());
            throw new ValidacionNegocioException("No fue posible descifrar la orden de compra firmada.");
        }
    }

    private PagoPreparado prepararPago(PagoServicioRequest request, String correoAutenticado) {
        Cuenta cuenta = cuentaRepository.findByNumeroCuentaConBloqueo(request.getNumCuenta().trim())
                .orElseThrow(() -> new CuentaNoEncontradaException("La cuenta bancaria indicada no existe"));

        validarPropietarioCuenta(cuenta, correoAutenticado);
        validarCuentaYAutorizacion(cuenta, request);

        String randomString = request.getRandomString().trim();
        if (transaccionRepository.existsByRandomString(randomString)) {
            throw new TransaccionDuplicadaException(
                    "Ya existe una transacción con el mismo folio de idempotencia (randomString)");
        }

        validarSaldoDisponible(cuenta, request.getPrecio());
        ProductoDocument producto = validarProductoYMonto(request);
        String bandera = validarBanderaYReferencia(request);

        String horaLocal = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyyMMddHHmmss"));
        Integer distribuidor = request.getDistribuidor() != null ? request.getDistribuidor() : defaultDistribuidor;
        String upc = generarUpcAlfanumerico10();
        String jsonPayload = construirPayloadPuntoRed(request, producto, horaLocal, upc, distribuidor);
        String signedBase64 = aesUtil.cifrarGestoPagoCbc(jsonPayload, aesSecretKey, aesIv);

        TransaccionServicio tx = transaccionRepository.save(TransaccionServicio.builder()
                .cuenta(cuenta)
                .randomString(randomString)
                .upc(upc)
                .idServicio(request.getIdServicio())
                .idProducto(request.getIdProducto())
                .precio(request.getPrecio())
                .telefonoReferencia(request.getTelefonoReferencia().trim())
                .bandera(bandera)
                .distribuidor(distribuidor)
                .horaLocal(horaLocal)
                .payloadFirmadoAes(signedBase64)
                .estatus(ESTATUS_PENDIENTE)
                .build());

        return new PagoPreparado(
                tx.getId(),
                randomString,
                signedBase64,
                producto.getServicio(),
                producto.getProducto(),
                producto.getLegend(),
                resolverCorreoTitular(cuenta, correoAutenticado),
                resolverNombreTitular(cuenta)
        );
    }

    private void validarPropietarioCuenta(Cuenta cuenta, String correoAutenticado) {
        if (correoAutenticado == null || correoAutenticado.isBlank()) {
            return;
        }
        if (cuenta.getCliente() == null || cuenta.getCliente().getUsuario() == null
                || !correoAutenticado.trim().equalsIgnoreCase(cuenta.getCliente().getUsuario().getCorreo())) {
            throw new CredencialesInvalidasException("No tienes autorización para operar sobre esta cuenta.");
        }
    }

    private void validarCuentaYAutorizacion(Cuenta cuenta, PagoServicioRequest request) {
        if (!Boolean.TRUE.equals(cuenta.getActivo()) || !"ACTIVA".equalsIgnoreCase(cuenta.getEstatus())) {
            throw new ValidacionNegocioException("La cuenta no se encuentra activa para operar.");
        }
        if (cuenta.getCliente() == null || !Boolean.TRUE.equals(cuenta.getCliente().getActivo())) {
            throw new ValidacionNegocioException("El cliente titular de la cuenta se encuentra inactivo.");
        }
        Usuario usuario = cuenta.getCliente().getUsuario();
        if (usuario == null || !Boolean.TRUE.equals(usuario.getActivo())) {
            throw new CredencialesInvalidasException("El usuario titular no está activo.");
        }

        if (usuario.getLockoutUntil() != null && usuario.getLockoutUntil().isAfter(LocalDateTime.now())) {
            throw new CredencialesInvalidasException(
                    "Cuenta bloqueada temporalmente por intentos fallidos de autorización 2FA. Intenta en unos minutos.");
        }

        boolean autorizadoPorFaceId = request.getFaceIdProof() != null && !request.getFaceIdProof().isBlank()
                && Boolean.TRUE.equals(usuario.getFaceIdEnabled())
                && FaceBiometricMatcher.matchesUserTemplates(
                        request.getFaceIdProof().trim(),
                        usuario.getFaceIdTemplate(),
                        usuario.getMobileBiometricTemplate(),
                        aesUtil,
                        aesSecretKey,
                        aesIv,
                        passwordEncoder
                );

        if (autorizadoPorFaceId) {
            usuario.setFailed2faAttempts(0);
            usuario.setLockoutUntil(null);
            usuarioRepository.save(usuario);
            return;
        }

        String codigoOtp = request.getCodigoOtp() != null ? request.getCodigoOtp().trim() : "";
        if (!codigoOtp.isEmpty()) {
            if (usuario.getTotpSecret() != null && TotpUtil.verifyCode(usuario.getTotpSecret(), codigoOtp)) {
                if (codigoOtp.equals(usuario.getLastUsedOtp())
                        && usuario.getLastUsedOtpAt() != null
                        && usuario.getLastUsedOtpAt().isAfter(LocalDateTime.now().minusSeconds(60))) {
                    throw new CredencialesInvalidasException(
                            "Este código 2FA de un solo uso ya fue utilizado. Espera el siguiente.");
                }
                usuario.setLastUsedOtp(codigoOtp);
                usuario.setLastUsedOtpAt(LocalDateTime.now());
                usuario.setFailed2faAttempts(0);
                usuario.setLockoutUntil(null);
                usuarioRepository.save(usuario);
                return;
            }
            registrarIntentoFallidoPago(usuario);
            throw new CredencialesInvalidasException("Código de autenticación 2FA (Google Authenticator) inválido o expirado.");
        }

        if (request.getFaceIdProof() != null && !request.getFaceIdProof().isBlank()) {
            registrarIntentoFallidoPago(usuario);
            throw new CredencialesInvalidasException("La verificación biométrica no coincide con el perfil registrado.");
        }

        throw new CredencialesInvalidasException(
                "Ingresa el código 2FA de 6 dígitos (Google Authenticator) o autoriza con biometría para pagar.");
    }

    private void registrarIntentoFallidoPago(Usuario usuario) {
        int intentos = (usuario.getFailed2faAttempts() != null ? usuario.getFailed2faAttempts() : 0) + 1;
        usuario.setFailed2faAttempts(intentos);
        if (intentos >= MAX_2FA_INTENTOS) {
            usuario.setLockoutUntil(LocalDateTime.now().plusMinutes(LOCKOUT_MINUTOS));
        }
        usuarioRepository.save(usuario);
    }

    private void validarSaldoDisponible(Cuenta cuenta, BigDecimal monto) {
        BigDecimal comprometido = transaccionRepository.sumarMontosComprometidos(cuenta.getId());
        BigDecimal disponible = cuenta.getSaldo().subtract(comprometido != null ? comprometido : BigDecimal.ZERO);
        if (disponible.compareTo(monto) < 0) {
            throw new ValidacionNegocioException("Saldo disponible insuficiente para realizar la operación.");
        }
    }

    private ProductoDocument validarProductoYMonto(PagoServicioRequest request) {
        ProductoDocument producto = productoMongoRepository
                .findByIdProductoAndIdServicio(request.getIdProducto(), request.getIdServicio())
                .orElseThrow(() -> new ValidacionNegocioException("El producto " + request.getIdProducto()
                        + " no pertenece al servicio " + request.getIdServicio() + " o no existe en el catálogo."));

        if (request.getPrecio() == null || request.getPrecio().compareTo(BigDecimal.ZERO) <= 0) {
            throw new ValidacionNegocioException("El monto de la operación debe ser mayor a cero.");
        }

        // En PuntoRed, tipoFront == 2 (pago de servicios) expone la comisión en "precio" y el monto del recibo es variable.
        boolean esPagoServicio = Integer.valueOf(2).equals(producto.getTipoFront());
        if (!esPagoServicio && producto.getPrecio() != null && producto.getPrecio() > 0.0) {
            BigDecimal precioCatalogo = BigDecimal.valueOf(producto.getPrecio());
            if (precioCatalogo.compareTo(request.getPrecio()) != 0) {
                throw new ValidacionNegocioException("El monto solicitado no coincide con el precio del producto en el catálogo.");
            }
        }
        return producto;
    }

    private String validarBanderaYReferencia(PagoServicioRequest request) {
        String bandera = request.getBandera().trim().toUpperCase();
        String referencia = request.getTelefonoReferencia().trim();
        if ("SIN_REFERENCIA".equals(bandera) || "TIEMPO_AIRE".equals(bandera)) {
            if (!referencia.matches("\\d{10}")) {
                throw new ValidacionNegocioException(
                        "Para operaciones sin referencia (tiempo aire) el teléfono debe tener exactamente 10 dígitos.");
            }
        } else if ("CON_REFERENCIA".equals(bandera) || "PAGO_SERVICIO".equals(bandera)) {
            if (referencia.length() < 3) {
                throw new ValidacionNegocioException("La referencia del servicio debe tener al menos 3 caracteres.");
            }
        } else {
            throw new ValidacionNegocioException(
                    "Bandera no válida. Valores permitidos: SIN_REFERENCIA, TIEMPO_AIRE, CON_REFERENCIA, PAGO_SERVICIO.");
        }
        return bandera;
    }

    /**
     * Construye el payload JSON exacto según la especificación oficial de PuntoRed / GestoPago (tipoFront 1 / 2 y pines 10/11).
     */
    private String construirPayloadPuntoRed(PagoServicioRequest request,
                                            ProductoDocument producto,
                                            String horaLocal,
                                            String upc,
                                            Integer distribuidor) {
        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("idProducto", request.getIdProducto());
        payload.put("idServicio", request.getIdServicio());

        Integer tipoFront = producto.getTipoFront() != null ? producto.getTipoFront() : 1;
        Integer idCat = producto.getIdCatTipoServicio();

        if (Integer.valueOf(2).equals(tipoFront)) {
            payload.put("telefono", "1111111111");
            payload.put("referencia", request.getTelefonoReferencia().trim());
            payload.put("montoPago", request.getPrecio());
        } else if (Integer.valueOf(10).equals(idCat) || Integer.valueOf(11).equals(idCat)) {
            payload.put("telefono", "#1111111111");
        } else {
            payload.put("telefono", request.getTelefonoReferencia().trim());
        }

        payload.put("horaLocal", horaLocal);
        payload.put("upc", upc);
        payload.put("unidad", String.format("%03d", distribuidor));

        try {
            return objectMapper.writeValueAsString(payload);
        } catch (Exception e) {
            throw new IllegalStateException("Error al serializar el payload de la transacción");
        }
    }

    private ResultadoProveedor invocarProveedor(PagoPreparado preparado) {
        String bearer;
        try {
            bearer = "Bearer " + resolverToken();
        } catch (GestoPagoIntegrationException e) {
            registrarSinCobro(preparado.idTransaccion(), ESTATUS_RECHAZADA, null,
                    "No fue posible autenticarse con el proveedor; la operación no se envió.");
            throw e;
        }

        try {
            return interpretar(txClient.enviarTransaccionFirmada(
                    bearer, gestoPagoApiKey, preparado.randomString(), preparado.signedPayload()));
        } catch (RetryableException e) {
            log.error("Timeout de red en sendTx.do; la transacción {} queda EN_REVISION", preparado.idTransaccion());
            registrarSinCobro(preparado.idTransaccion(), ESTATUS_EN_REVISION, CODIGO_TIMEOUT_GP,
                    "Timeout de comunicación con el proveedor. Operación sujeta a conciliación con confirmTx.");
            throw new GestoPagoResultadoInciertoException(
                    "Tiempo de espera agotado con GestoPago. La transacción quedó EN_REVISION y no se descontó saldo.");
        } catch (FeignException e) {
            log.warn("GestoPago respondió HTTP {} para la transacción {}", e.status(), preparado.idTransaccion());
            ResultadoProveedor interpretado = interpretar(e.contentUTF8());
            if (interpretado != null) {
                return interpretado;
            }
            if (e.status() >= 400 && e.status() < 500) {
                return new ResultadoProveedor(String.valueOf(e.status()), "El proveedor rechazó la solicitud", null, "-1", null, null, null);
            }
            registrarSinCobro(preparado.idTransaccion(), ESTATUS_EN_REVISION, String.valueOf(e.status()),
                    "Error del servidor del proveedor. Operación sujeta a conciliación.");
            throw new GestoPagoResultadoInciertoException(
                    "GestoPago respondió con un error de servidor. La transacción quedó EN_REVISION y no se descontó saldo.");
        }
    }

    private ResultadoProveedor invocarConfirmTx(String randomString, String signedPayload) {
        try {
            String raw = txClient.confirmarTransaccion(
                    "Bearer " + resolverToken(), gestoPagoApiKey, randomString, signedPayload);
            return interpretar(raw);
        } catch (Exception e) {
            log.warn("Error al ejecutar confirmTx.do: {}", e.getMessage());
            return null;
        }
    }

    private boolean esAutorizacionRechazada(ResultadoProveedor resultado) {
        if (resultado == null) {
            return true;
        }
        String aut = resultado.autorizacion() != null ? resultado.autorizacion().trim() : "";
        String folio = resultado.folio() != null ? resultado.folio().trim() : "";
        String codigo = resultado.codigo() != null ? resultado.codigo().trim() : "";
        return "-1".equals(aut) || "-1".equals(folio) || "-1".equals(codigo);
    }

    private boolean esCodigoExito(String codigo) {
        if (codigo == null) {
            return false;
        }
        String c = codigo.trim();
        return CODIGO_EXITO.equals(c) || "1".equals(c);
    }

    private PagoServicioResponseDto liquidarPago(PagoPreparado preparado, ResultadoProveedor resultado) {
        if (esAutorizacionRechazada(resultado) || !esCodigoExito(resultado.codigo())) {
            TransaccionServicio tx = cargarTransaccion(preparado.idTransaccion());
            aplicarResultado(tx, ESTATUS_RECHAZADA, resultado);
            if ((tx.getMensajeProveedor() == null || tx.getMensajeProveedor().isBlank()) && esAutorizacionRechazada(resultado)) {
                tx.setMensajeProveedor("Pago rechazado por GestoPago (autorización -1).");
            }
            return respuesta(transaccionRepository.save(tx), preparado, resultado);
        }

        TransaccionServicio original = cargarTransaccion(preparado.idTransaccion());
        int filas = cuentaRepository.descontarSaldoSiSuficiente(original.getCuenta().getNumeroCuenta(), original.getPrecio());

        TransaccionServicio tx = cargarTransaccion(preparado.idTransaccion());
        if (filas == 0) {
            aplicarResultado(tx, ESTATUS_EN_REVISION, resultado);
            tx.setMensajeProveedor("Confirmada por el proveedor pero sin saldo para asentar el cargo. Requiere conciliación.");
        } else {
            aplicarResultado(tx, ESTATUS_EXITOSA, resultado);
        }
        return respuesta(transaccionRepository.save(tx), preparado, resultado);
    }

    private void aplicarResultado(TransaccionServicio tx, String estatus, ResultadoProveedor resultado) {
        tx.setEstatus(estatus);
        tx.setCodigoRespuestaProveedor(abreviar(resultado.codigo(), MAX_LONGITUD_CODIGO));
        tx.setMensajeProveedor(abreviar(resultado.texto(), MAX_LONGITUD_MENSAJE));
        tx.setFolioProveedor(resultado.folio());
        tx.setAutorizacionProveedor(resultado.autorizacion());
        if (resultado.upc() != null && !resultado.upc().isBlank()) {
            tx.setUpc(abreviar(resultado.upc().trim(), 64));
        }
    }

    private void registrarSinCobro(Long idTransaccion, String estatus, String codigo, String mensaje) {
        transactionTemplate.executeWithoutResult(status -> {
            TransaccionServicio tx = cargarTransaccion(idTransaccion);
            tx.setEstatus(estatus);
            tx.setCodigoRespuestaProveedor(codigo);
            tx.setMensajeProveedor(mensaje);
            transaccionRepository.save(tx);
        });
    }

    private TransaccionServicio cargarTransaccion(Long id) {
        return transaccionRepository.findById(id)
                .orElseThrow(() -> new IllegalStateException("No se encontró la transacción " + id));
    }

    private PagoServicioResponseDto enriquecerRespuesta(TransaccionServicio tx) {
        ProductoDocument prod = tx.getIdServicio() != null
                ? productoMongoRepository.findByIdProductoAndIdServicio(tx.getIdProducto(), tx.getIdServicio())
                        .or(() -> productoMongoRepository.findByIdProducto(tx.getIdProducto()))
                        .orElse(null)
                : productoMongoRepository.findByIdProducto(tx.getIdProducto()).orElse(null);
        String serv = prod != null ? prod.getServicio() : "Servicio #" + tx.getIdServicio();
        String nom = prod != null ? prod.getProducto() : "Producto #" + tx.getIdProducto();
        String leyenda = prod != null ? prod.getLegend() : null;
        return construirRespuesta(tx, serv, nom, null, leyenda);
    }

    private PagoServicioResponseDto respuesta(TransaccionServicio tx, PagoPreparado preparado, ResultadoProveedor resultado) {
        String leyenda = firstNonBlank(
                resultado != null ? resultado.leyenda() : null,
                preparado.leyendaProducto()
        );
        return construirRespuesta(tx, preparado.nombreServicio(), preparado.nombreProducto(),
                resultado != null ? resultado.pinDigital() : null,
                leyenda);
    }

    private PagoServicioResponseDto construirRespuesta(TransaccionServicio tx,
                                                       String nombreServicio,
                                                       String nombreProducto,
                                                       String pinDigital,
                                                       String leyendaCanje) {
        return PagoServicioResponseDto.builder()
                .idTransaccion(tx.getId())
                .randomString(tx.getRandomString())
                .upc(resolverUpc(tx))
                .numCuenta(enmascararCuenta(tx.getCuenta().getNumeroCuenta()))
                .idServicio(tx.getIdServicio())
                .idProducto(tx.getIdProducto())
                .nombreServicio(nombreServicio)
                .nombreProducto(nombreProducto)
                .precio(tx.getPrecio())
                .saldoRestante(tx.getCuenta().getSaldo())
                .telefonoReferencia(enmascararReferencia(tx.getTelefonoReferencia()))
                .bandera(tx.getBandera())
                .estatus(tx.getEstatus())
                .codigoProveedor(tx.getCodigoRespuestaProveedor())
                .mensajeProveedor(tx.getMensajeProveedor())
                .folioProveedor(tx.getFolioProveedor())
                .autorizacionProveedor(tx.getAutorizacionProveedor())
                .pinDigital(pinDigital)
                .leyendaCanje(leyendaCanje)
                .fechaTransaccion(tx.getFechaCreacion())
                .build();
    }

    private String resolverToken() {
        Optional<GestoPagoToken> tokenOpt = tokenService.obtenerTokenActivo(defaultDistribuidor, defaultCodigoDispositivo);
        if (tokenOpt.isPresent() && tokenOpt.get().getToken() != null && !tokenOpt.get().getToken().isBlank()) {
            return tokenOpt.get().getToken();
        }
        if (fallbackToken != null && !fallbackToken.isBlank()) {
            return fallbackToken;
        }
        throw new GestoPagoIntegrationException("No existe un token de sesión activo para comunicarse con GestoPago");
    }

    private ResultadoProveedor interpretar(String raw) {
        if (raw == null || raw.isBlank()) {
            return null;
        }
        String contenido = raw.trim();
        try {
            if (contenido.startsWith("<")) {
                TxXmlResponse xml = jaxbXmlParser.unmarshal(contenido, TxXmlResponse.class);
                if (xml.getMensaje() == null || xml.getMensaje().getCodigo() == null) {
                    return null;
                }
                TxDetalleXml detalle = xml.getTransaccion();
                String folio = detalle != null && detalle.getFolio() != null
                        ? detalle.getFolio()
                        : (xml.getIdTx() != null ? xml.getIdTx() : xml.getMensaje().getIdTx());
                String autorizacion = firstNonBlank(
                        detalle != null ? detalle.getAutorizacion() : null,
                        xml.getNumAutorizacion(),
                        xml.getMensaje().getAutorizacion()
                );
                String upcProveedor = firstNonBlank(
                        detalle != null ? detalle.getUpc() : null,
                        xml.getUpc(),
                        xml.getMensaje().getUpc()
                );
                return new ResultadoProveedor(
                        xml.getMensaje().getCodigo().trim(),
                        xml.getMensaje().getTexto(),
                        folio,
                        autorizacion,
                        xml.getMensaje().getPin(),
                        xml.getMensaje().getLegend(),
                        upcProveedor
                );
            }
            if (contenido.startsWith("{")) {
                JsonNode root = objectMapper.readTree(contenido);
                String codigo = valorDe(root, "codigo", "CODIGO");
                if (codigo == null) {
                    return null;
                }
                return new ResultadoProveedor(codigo.trim(), valorDe(root, "mensaje", "texto", "TEXTO"),
                        valorDe(root, "folio", "FOLIO", "ID_TX"), valorDe(root, "autorizacion", "AUTORIZACION", "NUM_AUTORIZACION"),
                        valorDe(root, "pin", "PIN"), valorDe(root, "legend", "leyenda"),
                        valorDe(root, "upc", "UPC"));
            }
        } catch (Exception e) {
            log.warn("La respuesta del proveedor no pudo interpretarse");
        }
        return null;
    }

    private String valorDe(JsonNode root, String... nombres) {
        for (String nombre : nombres) {
            if (root.hasNonNull(nombre)) {
                return root.get(nombre).asText();
            }
        }
        return null;
    }

    private String abreviar(String texto, int maximo) {
        if (texto == null) {
            return null;
        }
        return texto.length() <= maximo ? texto : texto.substring(0, maximo);
    }

    private void enviarTicketSiDisponible(String correo, String nombre, PagoServicioResponseDto dto) {
        if (ticketEmailService != null && correo != null && !correo.isBlank()) {
            ticketEmailService.enviarTicketAsync(correo, nombre, dto);
        }
    }

    private String resolverCorreoTitular(Cuenta cuenta, String correoFallback) {
        if (cuenta != null && cuenta.getCliente() != null && cuenta.getCliente().getUsuario() != null
                && cuenta.getCliente().getUsuario().getCorreo() != null) {
            return cuenta.getCliente().getUsuario().getCorreo().trim().toLowerCase();
        }
        return correoFallback != null ? correoFallback.trim().toLowerCase() : null;
    }

    private String resolverNombreTitular(Cuenta cuenta) {
        if (cuenta == null || cuenta.getCliente() == null) {
            return null;
        }
        String n = Optional.ofNullable(cuenta.getCliente().getNombre()).orElse("");
        String ap = Optional.ofNullable(cuenta.getCliente().getApellidoPaterno()).orElse("");
        return (n + " " + ap).trim();
    }

    private String firstNonBlank(String... values) {
        for (String v : values) {
            if (v != null && !v.isBlank()) {
                return v.trim();
            }
        }
        return null;
    }

    private String generarUpcAlfanumerico10() {
        char[] chars = new char[10];
        for (int i = 0; i < 4; i++) {
            chars[i] = UPC_ALFANUM_LETRAS.charAt(SECURE_RANDOM.nextInt(UPC_ALFANUM_LETRAS.length()));
        }
        for (int i = 4; i < 8; i++) {
            chars[i] = UPC_ALFANUM_DIGITOS.charAt(SECURE_RANDOM.nextInt(UPC_ALFANUM_DIGITOS.length()));
        }
        for (int i = 8; i < 10; i++) {
            chars[i] = UPC_ALFANUM_ALL.charAt(SECURE_RANDOM.nextInt(UPC_ALFANUM_ALL.length()));
        }
        for (int i = chars.length - 1; i > 0; i--) {
            int j = SECURE_RANDOM.nextInt(i + 1);
            char tmp = chars[i];
            chars[i] = chars[j];
            chars[j] = tmp;
        }
        return new String(chars);
    }

    private String resolverUpc(TransaccionServicio tx) {
        if (tx.getUpc() != null && !tx.getUpc().isBlank()) {
            return tx.getUpc().trim();
        }
        long base = tx.getId() != null ? tx.getId() : 1L;
        String numPart = String.format("%06d", Math.abs(base * 7919L) % 1_000_000L);
        return "GP" + numPart + "TX";
    }

    private String enmascararCuenta(String cuenta) {
        if (cuenta == null || cuenta.length() < 8) {
            return "****";
        }
        return cuenta.substring(0, 4) + "********" + cuenta.substring(cuenta.length() - 4);
    }

    private String enmascararReferencia(String referencia) {
        if (referencia == null || referencia.length() < 4) {
            return "****";
        }
        if (referencia.length() == 10) {
            return referencia.substring(0, 2) + "******" + referencia.substring(8);
        }
        return referencia.substring(0, 2) + "****" + referencia.substring(referencia.length() - 2);
    }

    private record PagoPreparado(Long idTransaccion, String randomString, String signedPayload,
                                 String nombreServicio, String nombreProducto, String leyendaProducto,
                                 String correoTitular, String nombreTitular) {
    }

    private record ResultadoProveedor(String codigo, String texto, String folio, String autorizacion,
                                      String pinDigital, String leyenda, String upc) {
    }
}
