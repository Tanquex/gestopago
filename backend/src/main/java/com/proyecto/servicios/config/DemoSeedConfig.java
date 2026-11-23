package com.proyecto.servicios.config;

import com.proyecto.servicios.entity.catalogo.ProductoDocument;
import com.proyecto.servicios.entity.cliente.Cliente;
import com.proyecto.servicios.entity.cliente.Cuenta;
import com.proyecto.servicios.entity.cliente.Domicilio;
import com.proyecto.servicios.entity.cliente.Usuario;
import com.proyecto.servicios.repositorys.catalogo.ProductoMongoRepository;
import com.proyecto.servicios.repositorys.cliente.ClienteRepository;
import com.proyecto.servicios.repositorys.cliente.CuentaRepository;
import com.proyecto.servicios.repositorys.cliente.UsuarioRepository;
import com.proyecto.servicios.service.CatalogoProductoService;
import com.proyecto.servicios.service.GestoPagoTokenService;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.CommandLineRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

/**
 * Garantiza un usuario demo listo para pruebas en PostgreSQL y sincroniza el catálogo inicial
 * desde GestoPago (con respaldo de productos reales PuntoRed si el proveedor externo no es alcanzable).
 */
@Component
@Slf4j
public class DemoSeedConfig implements CommandLineRunner {

    private final UsuarioRepository usuarioRepository;
    private final ClienteRepository clienteRepository;
    private final CuentaRepository cuentaRepository;
    private final ProductoMongoRepository productoMongoRepository;
    private final CatalogoProductoService catalogoService;
    private final GestoPagoTokenService tokenService;
    private final PasswordEncoder passwordEncoder;

    @Value("${gestopago.auth.id-distribuidor:83}")
    private Integer idDistribuidor;

    @Value("${gestopago.auth.codigo-dispositivo:GPS83-TPV-17}")
    private String codigoDispositivo;

    public DemoSeedConfig(UsuarioRepository usuarioRepository,
                          ClienteRepository clienteRepository,
                          CuentaRepository cuentaRepository,
                          ProductoMongoRepository productoMongoRepository,
                          CatalogoProductoService catalogoService,
                          GestoPagoTokenService tokenService,
                          PasswordEncoder passwordEncoder) {
        this.usuarioRepository = usuarioRepository;
        this.clienteRepository = clienteRepository;
        this.cuentaRepository = cuentaRepository;
        this.productoMongoRepository = productoMongoRepository;
        this.catalogoService = catalogoService;
        this.tokenService = tokenService;
        this.passwordEncoder = passwordEncoder;
    }

    @Override
    @Transactional
    public void run(String... args) {
        seedDemoUsuario();
        seedCatalogoInicial();
    }

    private void seedDemoUsuario() {
        String demoEmail = "demo@gestopago.com";
        if (usuarioRepository.existsByCorreo(demoEmail)) {
            return;
        }
        try {
            // Domicilio se persiste por cascada CascadeType.ALL en Cliente (evita detached entity)
            Domicilio dom = Domicilio.builder()
                    .calle("Av. Paseo de la Reforma")
                    .numeroExterior("250")
                    .colonia("Juárez")
                    .municipio("Cuauhtémoc")
                    .estado("Ciudad de México")
                    .codigoPostal("06600")
                    .pais("México")
                    .build();

            Cliente cliente = clienteRepository.save(Cliente.builder()
                    .domicilio(dom)
                    .nombre("Hasani")
                    .apellidoPaterno("Demo")
                    .apellidoMaterno("GestoPago")
                    .fechaNacimiento(LocalDate.of(1998, 5, 15))
                    .curp("DEMH980515HDFRSL01")
                    .rfc("DEMH980515AB1")
                    .sexo("M")
                    .nacionalidad("Mexicana")
                    .estadoCivil("Soltero")
                    .correo(demoEmail)
                    .telefonoMovil("5512345678")
                    .ocupacion("Ingeniero de Software")
                    .empresa("GestoPago Ecosystem")
                    .ingresoMensual(new BigDecimal("25000.00"))
                    .activo(true)
                    .build());

            cuentaRepository.save(Cuenta.builder()
                    .cliente(cliente)
                    .numeroCuenta("4152000011112222")
                    .saldo(new BigDecimal("15000.00"))
                    .estatus("ACTIVA")
                    .activo(true)
                    .build());

            usuarioRepository.save(Usuario.builder()
                    .cliente(cliente)
                    .correo(demoEmail)
                    .password(passwordEncoder.encode("Password123*"))
                    .totpSecret("JBSWY3DPEHPK3PXP")
                    .totpEnabled(true)
                    .activo(true)
                    .build());

            log.info("Usuario demo inicializado: {} / cuenta 4152000011112222 ($15,000.00)", demoEmail);
        } catch (Exception e) {
            log.warn("No se pudo inicializar el usuario demo (posible conflicto previo): {}", e.getMessage());
        }
    }

    private void seedCatalogoInicial() {
        try {
            if (productoMongoRepository.count() > 10) {
                return;
            }
            try {
                if (tokenService.obtenerTokenActivo(idDistribuidor, codigoDispositivo).isEmpty()) {
                    tokenService.renovarToken();
                }
                List<ProductoDocument> synced = catalogoService.sincronizarCatalogo();
                if (!synced.isEmpty()) {
                    return;
                }
            } catch (Exception ex) {
                log.warn("No fue posible sincronizar catálogo remoto en arranque ({}). Cargando productos oficiales de referencia PuntoRed.", ex.getMessage());
            }

            if (productoMongoRepository.count() > 0) {
                return;
            }
            LocalDateTime now = LocalDateTime.now();
            productoMongoRepository.saveAll(List.of(
                    ProductoDocument.builder().idProducto(582).idServicio(133).servicio("Telcel").producto("Recarga Telcel $100")
                            .idCatTipoServicio(2).tipoFront(1).precio(100.0).tipoReferencia("TEL").hasDigitoVerificador(false)
                            .legend("Ingresa tu número Telcel a 10 dígitos para abono inmediato.").fechaSincronizacion(now).build(),
                    ProductoDocument.builder().idProducto(308).idServicio(116).servicio("Movistar").producto("Recarga Movistar $50")
                            .idCatTipoServicio(1).tipoFront(1).precio(50.0).tipoReferencia("TEL").hasDigitoVerificador(false)
                            .legend("Ingresa tu número Movistar a 10 dígitos.").fechaSincronizacion(now).build(),
                    ProductoDocument.builder().idProducto(272).idServicio(108).servicio("AT&T").producto("Recarga AT&T $150")
                            .idCatTipoServicio(3).tipoFront(1).precio(150.0).tipoReferencia("TEL").hasDigitoVerificador(false)
                            .legend("Ingresa los 10 dígitos de tu número AT&T.").fechaSincronizacion(now).build(),
                    ProductoDocument.builder().idProducto(205).idServicio(76).servicio("CFE").producto("Pago de Luz CFE")
                            .idCatTipoServicio(5).tipoFront(2).precio(601.99).tipoReferencia("REF").hasDigitoVerificador(true)
                            .legend("Ingresa la referencia numérica de tu recibo CFE.").fechaSincronizacion(now).build(),
                    ProductoDocument.builder().idProducto(271).idServicio(107).servicio("Telmex").producto("Pago Recibo Telmex")
                            .idCatTipoServicio(5).tipoFront(2).precio(389.00).tipoReferencia("REF").hasDigitoVerificador(false)
                            .legend("Ingresa tu número telefónico o referencia Telmex.").fechaSincronizacion(now).build(),
                    ProductoDocument.builder().idProducto(7030).idServicio(178).servicio("Netflix").producto("Tarjeta Regalo Netflix $300")
                            .idCatTipoServicio(11).tipoFront(1).precio(300.0).tipoReferencia("PIN").hasDigitoVerificador(false)
                            .legend("Código digital canjeable en www.netflix.com/codigo.").fechaSincronizacion(now).build(),
                    ProductoDocument.builder().idProducto(200).idServicio(71).servicio("Amazon").producto("Amazon Gift Card $100")
                            .idCatTipoServicio(10).tipoFront(1).precio(100.0).tipoReferencia("PIN").hasDigitoVerificador(false)
                            .legend("Pin electrónico para compras en Amazon México.").fechaSincronizacion(now).build(),
                    ProductoDocument.builder().idProducto(597).idServicio(166).servicio("Spotify").producto("Spotify Premium 1 Mes")
                            .idCatTipoServicio(11).tipoFront(1).precio(129.0).tipoReferencia("PIN").hasDigitoVerificador(false)
                            .legend("Canjea el PIN en spotify.com/redeem.").fechaSincronizacion(now).build()
            ));
            log.info("Catálogo inicial PuntoRed cargado en MongoDB.");
        } catch (Exception e) {
            log.warn("MongoDB no disponible en el arranque para precarga de catálogo: {}", e.getMessage());
        }
    }
}
