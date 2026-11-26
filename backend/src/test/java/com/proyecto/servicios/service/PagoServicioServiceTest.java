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
    private static final String HASH = "$2a$10$encodedHash123";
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

    private PagoServicioService servicio;
    private Cuenta cuenta;
    private final AtomicReference<TransaccionServicio> guardada = new AtomicReference<>();

    @BeforeEach
    void setUp() {
        servicio = new PagoServicioService(
                cuentaRepository, transaccionRepository, productoMongoRepository,
                usuarioRepository, nonceRepository, tokenService, txClient,
                new AesEncryptionUtil(), passwordEncoder, new JaxbXmlParser(),
                new ObjectMapper(), transactionManager);
        ReflectionTestUtils.setField(servicio, "defaultDistribuidor", 83);
        ReflectionTestUtils.setField(servicio, "defaultCodigoDispositivo", "GPS83-TPV-17");
        ReflectionTestUtils.setField(servicio, "gestoPagoApiKey", "YSX1HpAFum4TpCecyFBxs4eIjAlbhKqK6fpcSQp8");
        ReflectionTestUtils.setField(servicio, "aesSecretKey", "HPo7OLqB4Fkk4E2yGOtwqw8H5fHR9kNx67OR4g4UdlA=");
        ReflectionTestUtils.setField(servicio, "aesIv", "p5ldmBPdd/9pjC0bDC/nSg==");

        Usuario usuario = Usuario.builder().id(1L).correo("carlos@example.com").password(HASH).activo(true).build();
        Cliente cliente = Cliente.builder().id(1L).nombre("Carlos").activo(true).usuario(usuario).build();
        cuenta = Cuenta.builder().id(10L).numeroCuenta(NUM_CUENTA).saldo(new BigDecimal("2500.00"))
                .estatus("ACTIVA").activo(true).cliente(cliente).build();

        lenient().when(cuentaRepository.findByNumeroCuentaConBloqueo(NUM_CUENTA)).thenReturn(Optional.of(cuenta));
        lenient().when(passwordEncoder.matches("Password123*", HASH)).thenReturn(true);
        lenient().when(transaccionRepository.existsByRandomString(anyString())).thenReturn(false);
        lenient().when(transaccionRepository.sumarMontosComprometidos(10L)).thenReturn(BigDecimal.ZERO);
        lenient().when(productoMongoRepository.findByIdProductoAndIdServicio(200, 71)).thenReturn(Optional.of(
                ProductoDocument.builder().id("mongo-id").idProducto(200).idServicio(71)
                        .servicio("Amazon").producto("Amazon $100").precio(100.0).tipoFront(1).build()));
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
                .pin("Password123*").randomString("TX-TEST-0001").build();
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
        assertTrue(respuesta.getUpc().matches("^[A-Z0-9]{10}$"));
        assertTrue(respuesta.getUpc().chars().anyMatch(Character::isLetter));
        assertTrue(respuesta.getUpc().chars().anyMatch(Character::isDigit));
        assertEquals(respuesta.getUpc(), guardada.get().getUpc());
        assertEquals(new BigDecimal("2400.00"), respuesta.getSaldoRestante());
        verify(cuentaRepository, times(1)).descontarSaldoSiSuficiente(NUM_CUENTA, new BigDecimal("100.00"));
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
    @DisplayName("Un PIN incorrecto se rechaza antes de contactar al proveedor")
    void pinIncorrecto() {
        when(passwordEncoder.matches("Password123*", HASH)).thenReturn(false);
        PagoServicioRequest request = solicitud("100.00");
        assertThrows(CredencialesInvalidasException.class, () -> servicio.procesarPagoServicio(request));
        verify(txClient, never()).enviarTransaccionFirmada(anyString(), anyString(), anyString(), anyString());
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
    @DisplayName("Debe descifrar encryptedPayload sin distribuidor ni faceIdProof y procesar el pago")
    void testPayloadCifradoSinDistribuidor() {
        AesEncryptionUtil aes = new AesEncryptionUtil();
        String json = String.format(
                "{\"numCuenta\":\"%s\",\"idServicio\":71,\"idProducto\":200,\"precio\":100.00,"
                        + "\"telefonoReferencia\":\"5512345678\",\"bandera\":\"SIN_REFERENCIA\","
                        + "\"pin\":\"Password123*\",\"randomString\":\"TX-ENC-01\",\"nonce\":\"N-ENC-1\",\"timestamp\":%d}",
                NUM_CUENTA, System.currentTimeMillis());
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
    @DisplayName("Si GestoPago sandbox responde Origen Valido (55), normaliza según contrato Postman")
    void origenValidoNormalizaExitoYTimeoutPrueba() {
        when(txClient.enviarTransaccionFirmada(anyString(), anyString(), anyString(), anyString()))
                .thenReturn(XML_ORIGEN_VALIDO);
        when(cuentaRepository.descontarSaldoSiSuficiente(NUM_CUENTA, new BigDecimal("100.00"))).thenAnswer(inv -> {
            cuenta.setSaldo(new BigDecimal("2400.00"));
            return 1;
        });

        PagoServicioResponseDto exito = servicio.procesarPagoServicio(solicitud("100.00"));
        assertEquals("EXITOSA", exito.getEstatus());
        assertEquals("01", exito.getCodigoProveedor());
        assertNotNull(exito.getFolioProveedor());
        assertNotNull(exito.getAutorizacionProveedor());
        assertEquals(new BigDecimal("2400.00"), exito.getSaldoRestante());

        PagoServicioRequest timeoutReq = PagoServicioRequest.builder()
                .numCuenta(NUM_CUENTA).idServicio(71).idProducto(200)
                .precio(new BigDecimal("100.00")).telefonoReferencia("9999999991")
                .bandera("SIN_REFERENCIA").pin("Password123*").randomString("TX-TIMEOUT-91").build();
        assertThrows(GestoPagoResultadoInciertoException.class, () -> servicio.procesarPagoServicio(timeoutReq));
        assertEquals("EN_REVISION", guardada.get().getEstatus());
        assertEquals("82", guardada.get().getCodigoRespuestaProveedor());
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
                .bandera("CON_REFERENCIA").pin("Password123*").randomString("TX-TELMEX-1").build();

        PagoServicioResponseDto resp = servicio.procesarPagoServicio(req);
        assertEquals("EXITOSA", resp.getEstatus());
        assertEquals(new BigDecimal("2111.00"), resp.getSaldoRestante());

        PagoServicioRequest badRecarga = solicitud("99.00");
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
