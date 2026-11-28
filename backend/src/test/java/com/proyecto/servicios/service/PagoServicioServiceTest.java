package com.proyecto.servicios.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.proyecto.servicios.client.GestoPagoTxClient;
import com.proyecto.servicios.entity.catalogo.ProductoDocument;
import com.proyecto.servicios.entity.cliente.Cliente;
import com.proyecto.servicios.entity.cliente.Cuenta;
import com.proyecto.servicios.entity.cliente.TransaccionServicio;
import com.proyecto.servicios.entity.cliente.Usuario;
import com.proyecto.servicios.entity.gestopago.GestoPagoToken;
import com.proyecto.servicios.exception.CredencialesInvalidasException;
import com.proyecto.servicios.exception.GestoPagoIntegrationException;
import com.proyecto.servicios.exception.GestoPagoResultadoInciertoException;
import com.proyecto.servicios.exception.TransaccionDuplicadaException;
import com.proyecto.servicios.exception.ValidacionNegocioException;
import com.proyecto.servicios.model.cliente.ConfirmTxRequest;
import com.proyecto.servicios.model.cliente.PagoServicioRequest;
import com.proyecto.servicios.model.cliente.PagoServicioResponseDto;
import com.proyecto.servicios.model.cliente.TransaccionConsultaRequest;
import com.proyecto.servicios.repositorys.catalogo.ProductoMongoRepository;
import com.proyecto.servicios.repositorys.cliente.CuentaRepository;
import com.proyecto.servicios.repositorys.cliente.SecurityNonceRepository;
import com.proyecto.servicios.repositorys.cliente.TransaccionServicioRepository;
import com.proyecto.servicios.repositorys.cliente.UsuarioRepository;
import com.proyecto.servicios.util.AesEncryptionUtil;
import com.proyecto.servicios.util.JaxbXmlParser;
import com.proyecto.servicios.util.TotpUtil;
import feign.FeignException;
import feign.Request;
import feign.RetryableException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.transaction.PlatformTransactionManager;

import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.util.Collections;
import java.util.Date;
import java.util.Optional;
import java.util.concurrent.atomic.AtomicReference;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class PagoServicioServiceTest {

    private static final String NUM_CUENTA = "4152849102938475";
    private static final String TOTP_SECRET = "JBSWY3DPEHPK3PXP";
    private static final String XML_EXITO = "<?xml version='1.0' encoding='UTF-8'?>"
            + "<RESPONSE><ID_TX>291437188</ID_TX><NUM_AUTORIZACION>100024988</NUM_AUTORIZACION>"
            + "<MENSAJE><CODIGO>01</CODIGO><TEXTO>Operacion realizada con exito</TEXTO></MENSAJE></RESPONSE>";
    private static final String XML_RECHAZO = "<?xml version='1.0' encoding='UTF-8'?>"
            + "<RESPONSE><MENSAJE><CODIGO>02</CODIGO><TEXTO>Telefono invalido</TEXTO></MENSAJE></RESPONSE>";
    private static final String XML_CONFIRMTX_APLICADA = "<?xml version='1.0' encoding='UTF-8'?>"
            + "<RESPONSE><NUM_AUTORIZACION>100024988</NUM_AUTORIZACION>"
            + "<MENSAJE><CODIGO>06</CODIGO><TEXTO>Transaccion aplicada</TEXTO><ID_TX>291437188</ID_TX></MENSAJE></RESPONSE>";
    private static final String XML_ORIGEN_VALIDO = "<?xml version='1.0' encoding='UTF-8'?>"
            + "<RESPONSE><NUM_AUTORIZACION>-1</NUM_AUTORIZACION>"
            + "<MENSAJE><CODIGO>55</CODIGO><TEXTO>Origen Valido</TEXTO></MENSAJE></RESPONSE>";

    @Mock
    private CuentaRepository cuentaRepository;
    @Mock
    private TransaccionServicioRepository transaccionRepository;
    @Mock
    private ProductoMongoRepository productoMongoRepository;
    @Mock
    private UsuarioRepository usuarioRepository;
    @Mock
    private SecurityNonceRepository nonceRepository;
    @Mock
    private GestoPagoTokenService tokenService;
    @Mock
    private GestoPagoTxClient txClient;
    @Mock
    private PasswordEncoder passwordEncoder;
    @Mock
    private PlatformTransactionManager transactionManager;
    @Mock
    private TicketEmailService ticketEmailService;

    private PagoServicioService servicio;
    private Usuario usuario;
    private Cuenta cuenta;
    private final AtomicReference<TransaccionServicio> guardada = new AtomicReference<>();

    @BeforeEach
    void setUp() {
        servicio = new PagoServicioService(
                cuentaRepository, transaccionRepository, productoMongoRepository,
                usuarioRepository, nonceRepository, tokenService, txClient,
                new AesEncryptionUtil(), passwordEncoder, new JaxbXmlParser(),
                new ObjectMapper(), transactionManager, ticketEmailService);
        ReflectionTestUtils.setField(servicio, "defaultDistribuidor", 83);
        ReflectionTestUtils.setField(servicio, "defaultCodigoDispositivo", "GPS83-TPV-17");
        ReflectionTestUtils.setField(servicio, "gestoPagoApiKey", "YSX1HpAFum4TpCecyFBxs4eIjAlbhKqK6fpcSQp8");
        ReflectionTestUtils.setField(servicio, "aesSecretKey", "HPo7OLqB4Fkk4E2yGOtwqw8H5fHR9kNx67OR4g4UdlA=");
        ReflectionTestUtils.setField(servicio, "aesIv", "p5ldmBPdd/9pjC0bDC/nSg==");

        usuario = Usuario.builder().id(1L).correo("carlos@example.com")
                .password("$2a$10$encodedHash123").totpSecret(TOTP_SECRET).activo(true).build();
        Cliente cliente = Cliente.builder().id(1L).nombre("Carlos").activo(true).usuario(usuario).build();
        cuenta = Cuenta.builder().id(10L).numeroCuenta(NUM_CUENTA).saldo(new BigDecimal("2500.00"))
                .estatus("ACTIVA").activo(true).cliente(cliente).build();

        lenient().when(cuentaRepository.findByNumeroCuentaConBloqueo(NUM_CUENTA)).thenReturn(Optional.of(cuenta));
        lenient().when(transaccionRepository.existsByRandomString(anyString())).thenReturn(false);
        lenient().when(transaccionRepository.sumarMontosComprometidos(10L)).thenReturn(BigDecimal.ZERO);
        lenient().when(productoMongoRepository.findByIdProductoAndIdServicio(200, 71)).thenReturn(Optional.of(
                ProductoDocument.builder().id("mongo-id").idProducto(200).idServicio(71)
                        .servicio("Amazon").producto("Amazon $100").precio(100.0).tipoFront(1)
                        .legend("Recibe soporte las 24h marcando al *787. Conserva tu comprobante de pago.")
                        .build()));
        lenient().when(transaccionRepository.save(any(TransaccionServicio.class))).thenAnswer(inv -> {
            TransaccionServicio tx = inv.getArgument(0);
            if (tx.getId() == null) {
                tx.setId(100L);
            }
            guardada.set(tx);
            return tx;
        });
        lenient().when(transaccionRepository.findById(100L)).thenAnswer(inv -> Optional.ofNullable(guardada.get()));

        GestoPagoToken token = new GestoPagoToken();
        token.setToken("fake-jwt-token");
        lenient().when(tokenService.obtenerTokenActivo(eq(83), anyString())).thenReturn(Optional.of(token));
    }

    private PagoServicioRequest solicitud(String precio) {
        return PagoServicioRequest.builder().numCuenta(NUM_CUENTA).idServicio(71).idProducto(200)
                .precio(new BigDecimal(precio)).telefonoReferencia("5512345678").bandera("SIN_REFERENCIA")
                .codigoOtp(TotpUtil.generateCurrentCode(TOTP_SECRET)).randomString("TX-TEST-0001").build();
    }

    private RetryableException timeout() {
        Request feignRequest = Request.create(Request.HttpMethod.POST, "/sistema/service/sendTx.do",
                Collections.emptyMap(), null, StandardCharsets.UTF_8, null);
        return new RetryableException(504, "Read timed out", Request.HttpMethod.POST, new Date(), feignRequest);
    }

    @Test
    @DisplayName("Con código 01 descuenta el saldo y deja la transacción EXITOSA")
    void codigo01DescuentaSaldo() {
        when(txClient.enviarTransaccionFirmada(anyString(), anyString(), anyString(), anyString())).thenReturn(XML_EXITO);
        when(cuentaRepository.descontarSaldoSiSuficiente(NUM_CUENTA, new BigDecimal("100.00"))).thenAnswer(inv -> {
            cuenta.setSaldo(new BigDecimal("2400.00"));
            return 1;
        });

        PagoServicioResponseDto respuesta = servicio.procesarPagoServicio(solicitud("100.00"));

        assertEquals("EXITOSA", respuesta.getEstatus());
        assertEquals("01", respuesta.getCodigoProveedor());
        assertEquals("291437188", respuesta.getFolioProveedor());
        assertEquals("100024988", respuesta.getAutorizacionProveedor());
        assertNotNull(respuesta.getUpc());
        assertTrue(respuesta.getUpc().matches("^(?=.*[A-Z])(?=.*\\d)[A-Z0-9]{10}$"));
        assertEquals(respuesta.getUpc(), guardada.get().getUpc());
        assertEquals("Recibe soporte las 24h marcando al *787. Conserva tu comprobante de pago.", respuesta.getLeyendaCanje());
        assertEquals(new BigDecimal("2400.00"), respuesta.getSaldoRestante());
        verify(cuentaRepository, times(1)).descontarSaldoSiSuficiente(NUM_CUENTA, new BigDecimal("100.00"));
        verify(ticketEmailService, times(1)).enviarTicketAsync(eq("carlos@example.com"), eq("Carlos"), any());
    }

    @Test
    @DisplayName("Si GestoPago incluye UPC en el XML de respuesta, se conserva exactamente ese UPC")
    void conservaUpcDevueltoPorGestoPago() {
        String xmlConUpc = "<?xml version='1.0' encoding='UTF-8'?>"
                + "<RESPONSE><ID_TX>291437999</ID_TX><NUM_AUTORIZACION>100024999</NUM_AUTORIZACION><UPC>GP9X4K2M81</UPC>"
                + "<MENSAJE><CODIGO>01</CODIGO><TEXTO>Operacion realizada con exito</TEXTO></MENSAJE></RESPONSE>";
        when(txClient.enviarTransaccionFirmada(anyString(), anyString(), anyString(), anyString())).thenReturn(xmlConUpc);
        when(cuentaRepository.descontarSaldoSiSuficiente(NUM_CUENTA, new BigDecimal("100.00"))).thenAnswer(inv -> {
            cuenta.setSaldo(new BigDecimal("2400.00"));
            return 1;
        });

        PagoServicioResponseDto respuesta = servicio.procesarPagoServicio(solicitud("100.00"));

        assertEquals("EXITOSA", respuesta.getEstatus());
        assertEquals("GP9X4K2M81", respuesta.getUpc());
        assertEquals("GP9X4K2M81", guardada.get().getUpc());
    }

    @Test
    @DisplayName("Un timeout deja EN_REVISION y confirmTx.do con código 06 liquida a EXITOSA")
    void timeoutYConfirmTxConcilia() {
        when(txClient.enviarTransaccionFirmada(anyString(), anyString(), anyString(), anyString())).thenThrow(timeout());

        PagoServicioRequest request = solicitud("100.00");
        assertThrows(GestoPagoResultadoInciertoException.class, () -> servicio.procesarPagoServicio(request));
        assertEquals("EN_REVISION", guardada.get().getEstatus());

        when(txClient.confirmarTransaccion(anyString(), anyString(), anyString(), anyString())).thenReturn(XML_CONFIRMTX_APLICADA);
        when(cuentaRepository.descontarSaldoSiSuficiente(NUM_CUENTA, new BigDecimal("100.00"))).thenAnswer(inv -> {
            cuenta.setSaldo(new BigDecimal("2400.00"));
            return 1;
        });

        PagoServicioResponseDto conciliada = servicio.confirmarTransaccionEnRevision(
                ConfirmTxRequest.builder().idTransaccion(100L).build(), "carlos@example.com");
        assertEquals("EXITOSA", conciliada.getEstatus());
    }

    @Test
    @DisplayName("Con un código distinto de 01 no se descuenta saldo y queda RECHAZADA")
    void rechazoNoDescuenta() {
        when(txClient.enviarTransaccionFirmada(anyString(), anyString(), anyString(), anyString())).thenReturn(XML_RECHAZO);

        PagoServicioResponseDto respuesta = servicio.procesarPagoServicio(solicitud("100.00"));

        assertEquals("RECHAZADA", respuesta.getEstatus());
        assertEquals("02", respuesta.getCodigoProveedor());
        verify(cuentaRepository, never()).descontarSaldoSiSuficiente(anyString(), any(BigDecimal.class));
    }

    @Test
    @DisplayName("Sin token activo la operación no se envía y queda RECHAZADA sin cobro")
    void sinTokenNoSeEnvia() {
        when(tokenService.obtenerTokenActivo(eq(83), anyString())).thenReturn(Optional.empty());
        PagoServicioRequest request = solicitud("100.00");
        assertThrows(GestoPagoIntegrationException.class, () -> servicio.procesarPagoServicio(request));
        assertEquals("RECHAZADA", guardada.get().getEstatus());
    }

    @Test
    @DisplayName("Un código 2FA incorrecto o reutilizado se rechaza antes de contactar al proveedor")
    void pinIncorrecto() {
        PagoServicioRequest requestBad = PagoServicioRequest.builder().numCuenta(NUM_CUENTA).idServicio(71).idProducto(200)
                .precio(new BigDecimal("100.00")).telefonoReferencia("5512345678").bandera("SIN_REFERENCIA")
                .codigoOtp("000000").randomString("TX-BAD-OTP").build();
        assertThrows(CredencialesInvalidasException.class, () -> servicio.procesarPagoServicio(requestBad));
        verify(txClient, never()).enviarTransaccionFirmada(anyString(), anyString(), anyString(), anyString());

        usuario.setLastUsedOtp("654321");
        usuario.setLastUsedOtpAt(java.time.LocalDateTime.now());
        PagoServicioRequest validOnce = solicitud("100.00");
        when(txClient.enviarTransaccionFirmada(anyString(), anyString(), anyString(), anyString())).thenReturn(XML_EXITO);
        when(cuentaRepository.descontarSaldoSiSuficiente(NUM_CUENTA, new BigDecimal("100.00"))).thenReturn(1);
        servicio.procesarPagoServicio(validOnce);

        PagoServicioRequest reuseReq = PagoServicioRequest.builder().numCuenta(NUM_CUENTA).idServicio(71).idProducto(200)
                .precio(new BigDecimal("100.00")).telefonoReferencia("5512345678").bandera("SIN_REFERENCIA")
                .codigoOtp(validOnce.getCodigoOtp()).randomString("TX-REUSE-OTP").build();
        assertThrows(CredencialesInvalidasException.class, () -> servicio.procesarPagoServicio(reuseReq));
    }

    @Test
    @DisplayName("Un randomString repetido devuelve conflicto y no genera un segundo cargo")
    void randomStringDuplicado() {
        when(transaccionRepository.existsByRandomString("TX-TEST-0001")).thenReturn(true);
        PagoServicioRequest request = solicitud("100.00");
        assertThrows(TransaccionDuplicadaException.class, () -> servicio.procesarPagoServicio(request));
    }

    @Test
    @DisplayName("El saldo ya comprometido por operaciones EN_REVISION no se puede gastar dos veces")
    void saldoComprometidoNoSeGastaDosVeces() {
        when(transaccionRepository.sumarMontosComprometidos(10L)).thenReturn(new BigDecimal("2450.00"));
        PagoServicioRequest request = solicitud("100.00");
        assertThrows(ValidacionNegocioException.class, () -> servicio.procesarPagoServicio(request));
    }

    @Test
    @DisplayName("Debe descifrar encryptedPayload con codigoOtp 2FA y procesar el pago")
    void testPayloadCifradoSinDistribuidor() {
        AesEncryptionUtil aes = new AesEncryptionUtil();
        String otp = TotpUtil.generateCurrentCode(TOTP_SECRET);
        String json = String.format(
                "{\"numCuenta\":\"%s\",\"idServicio\":71,\"idProducto\":200,\"precio\":100.00,"
                        + "\"telefonoReferencia\":\"5512345678\",\"bandera\":\"SIN_REFERENCIA\","
                        + "\"codigoOtp\":\"%s\",\"randomString\":\"TX-ENC-01\",\"nonce\":\"N-ENC-1\",\"timestamp\":%d}",
                NUM_CUENTA, otp, System.currentTimeMillis());
        String encrypted = aes.cifrarGestoPagoCbc(
                json, "HPo7OLqB4Fkk4E2yGOtwqw8H5fHR9kNx67OR4g4UdlA=", "p5ldmBPdd/9pjC0bDC/nSg==");

        when(txClient.enviarTransaccionFirmada(anyString(), anyString(), anyString(), anyString())).thenReturn(XML_EXITO);
        when(cuentaRepository.descontarSaldoSiSuficiente(eq(NUM_CUENTA), any(BigDecimal.class))).thenReturn(1);

        PagoServicioRequest req = PagoServicioRequest.builder()
                .numCuenta(NUM_CUENTA).idServicio(71).idProducto(200)
                .precio(new BigDecimal("100.00")).telefonoReferencia("5512345678")
                .bandera("SIN_REFERENCIA").randomString("TX-ENC-01").encryptedPayload(encrypted).build();

        PagoServicioResponseDto resp = servicio.procesarPagoServicio(req, "carlos@example.com");
        assertEquals("EXITOSA", resp.getEstatus());
    }

    @Test
    @DisplayName("Autorización -1 de GestoPago marca la transacción RECHAZADA sin inventar datos ni descontar saldo")
    void autorizacionMenosUnoMarcaRechazadaSinDescontar() {
        when(txClient.enviarTransaccionFirmada(anyString(), anyString(), anyString(), anyString()))
                .thenReturn(XML_ORIGEN_VALIDO);

        PagoServicioResponseDto rechazo = servicio.procesarPagoServicio(solicitud("100.00"));
        assertEquals("RECHAZADA", rechazo.getEstatus());
        assertEquals("55", rechazo.getCodigoProveedor());
        assertEquals("-1", rechazo.getAutorizacionProveedor());
        assertNotNull(rechazo.getUpc());
        assertTrue(rechazo.getUpc().matches("^(?=.*[A-Z])(?=.*\\d)[A-Z0-9]{10}$"));
        assertEquals(new BigDecimal("2500.00"), rechazo.getSaldoRestante());

        String xmlAutMenosUnoCon01 = "<?xml version='1.0' encoding='UTF-8'?>"
                + "<RESPONSE><NUM_AUTORIZACION>-1</NUM_AUTORIZACION>"
                + "<MENSAJE><CODIGO>01</CODIGO><TEXTO>Autorizacion rechazada</TEXTO></MENSAJE></RESPONSE>";
        usuario.setLastUsedOtp(null);
        when(txClient.enviarTransaccionFirmada(anyString(), anyString(), anyString(), anyString()))
                .thenReturn(xmlAutMenosUnoCon01);

        PagoServicioRequest req2 = PagoServicioRequest.builder()
                .numCuenta(NUM_CUENTA).idServicio(71).idProducto(200)
                .precio(new BigDecimal("100.00")).telefonoReferencia("1111111111")
                .bandera("SIN_REFERENCIA").codigoOtp(TotpUtil.generateCurrentCode(TOTP_SECRET))
                .randomString("TX-AUTH-MINUS1").build();
        PagoServicioResponseDto rechazo2 = servicio.procesarPagoServicio(req2);
        assertEquals("RECHAZADA", rechazo2.getEstatus());
        assertEquals("-1", rechazo2.getAutorizacionProveedor());
        verify(cuentaRepository, never()).descontarSaldoSiSuficiente(anyString(), any(BigDecimal.class));
        verify(ticketEmailService, times(2)).enviarTicketAsync(eq("carlos@example.com"), eq("Carlos"), any());
    }

    @Test
    @DisplayName("Pago de servicio (tipoFront=2) acepta monto variable del recibo aunque catálogo tenga comisión")
    void pagoServicioTipoFront2AceptaMontoVariable() {
        when(productoMongoRepository.findByIdProductoAndIdServicio(271, 107)).thenReturn(Optional.of(
                ProductoDocument.builder().id("telmex-id").idProducto(271).idServicio(107)
                        .servicio("Telmex").producto("Telmex").precio(10.0).tipoFront(2).build()));
        when(txClient.enviarTransaccionFirmada(anyString(), anyString(), anyString(), anyString())).thenReturn(XML_EXITO);
        when(cuentaRepository.descontarSaldoSiSuficiente(NUM_CUENTA, new BigDecimal("389.00"))).thenAnswer(inv -> {
            cuenta.setSaldo(new BigDecimal("2111.00"));
            return 1;
        });

        PagoServicioRequest req = PagoServicioRequest.builder()
                .numCuenta(NUM_CUENTA).idServicio(107).idProducto(271)
                .precio(new BigDecimal("389.00")).telefonoReferencia("5512345678")
                .bandera("CON_REFERENCIA").codigoOtp(TotpUtil.generateCurrentCode(TOTP_SECRET))
                .randomString("TX-TELMEX-1").build();

        PagoServicioResponseDto resp = servicio.procesarPagoServicio(req);
        assertEquals("EXITOSA", resp.getEstatus());
        assertEquals(new BigDecimal("2111.00"), resp.getSaldoRestante());

        usuario.setLastUsedOtp(null);
        PagoServicioRequest badRecarga = PagoServicioRequest.builder()
                .numCuenta(NUM_CUENTA).idServicio(71).idProducto(200)
                .precio(new BigDecimal("99.00")).telefonoReferencia("5512345678")
                .bandera("SIN_REFERENCIA").codigoOtp(TotpUtil.generateCurrentCode(TOTP_SECRET))
                .randomString("TX-BAD-MONTO").build();
        assertThrows(ValidacionNegocioException.class, () -> servicio.procesarPagoServicio(badRecarga));
    }

    @Test
    @DisplayName("Consultar transacciones con paginación y filtros")
    void testConsultarTransacciones() {
        when(transaccionRepository.findAll(any(Specification.class), any(Pageable.class))).thenReturn(Page.empty());
        assertNotNull(servicio.consultarTransacciones(TransaccionConsultaRequest.builder().pagina(0).tamanoPagina(10).build()));
        assertNotNull(servicio.consultarTransacciones(null));
    }
}
