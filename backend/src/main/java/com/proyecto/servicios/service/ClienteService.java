package com.proyecto.servicios.service;

import com.proyecto.servicios.entity.cliente.Cliente;
import com.proyecto.servicios.entity.cliente.Cuenta;
import com.proyecto.servicios.entity.cliente.Domicilio;
import com.proyecto.servicios.entity.cliente.Usuario;
import com.proyecto.servicios.exception.ClienteNoEncontradoException;
import com.proyecto.servicios.exception.ClienteYaExisteException;
import com.proyecto.servicios.exception.ValidacionNegocioException;
import com.proyecto.servicios.model.cliente.ActualizaClienteRequest;
import com.proyecto.servicios.model.cliente.BajaClienteRequest;
import com.proyecto.servicios.model.cliente.ClienteConsultaRequest;
import com.proyecto.servicios.model.cliente.ClienteResponseDto;
import com.proyecto.servicios.model.cliente.RegistroClienteRequest;
import com.proyecto.servicios.repositorys.cliente.ClienteRepository;
import com.proyecto.servicios.repositorys.cliente.CuentaRepository;
import com.proyecto.servicios.repositorys.cliente.DomicilioRepository;
import com.proyecto.servicios.repositorys.cliente.UsuarioRepository;
import com.proyecto.servicios.specification.ClienteSpecification;
import com.proyecto.servicios.util.GeneradorCuentaUtil;
import com.proyecto.servicios.util.TotpUtil;
import com.proyecto.servicios.util.XssSanitizer;
import lombok.extern.slf4j.Slf4j;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.Period;

@Service
@Slf4j
public class ClienteService {

    private static final String MSG_CLIENTE_NO_ENCONTRADO = "No se encontró ningún cliente con ID: ";

    private final ClienteRepository clienteRepository;
    private final CuentaRepository cuentaRepository;
    private final UsuarioRepository usuarioRepository;
    private final DomicilioRepository domicilioRepository;
    private final GeneradorCuentaUtil generadorCuentaUtil;
    private final PasswordEncoder passwordEncoder;
    private CatalogoRegistroService catalogoRegistroService;

    public ClienteService(ClienteRepository clienteRepository,
                          CuentaRepository cuentaRepository,
                          UsuarioRepository usuarioRepository,
                          DomicilioRepository domicilioRepository,
                          GeneradorCuentaUtil generadorCuentaUtil,
                          PasswordEncoder passwordEncoder) {
        this.clienteRepository = clienteRepository;
        this.cuentaRepository = cuentaRepository;
        this.usuarioRepository = usuarioRepository;
        this.domicilioRepository = domicilioRepository;
        this.generadorCuentaUtil = generadorCuentaUtil;
        this.passwordEncoder = passwordEncoder;
    }

    @org.springframework.beans.factory.annotation.Autowired(required = false)
    public void setCatalogoRegistroService(CatalogoRegistroService catalogoRegistroService) {
        this.catalogoRegistroService = catalogoRegistroService;
    }

    @Transactional
    public ClienteResponseDto registrarCliente(RegistroClienteRequest request) {
        log.info("Iniciando proceso de Onboarding para cliente con CURP: {}", request.getCurp());

        // 0. Validación estricta anti-XSS en todos los campos de texto
        String nombreLimpio = XssSanitizer.validarSinXss(request.getNombre(), "nombre");
        String segundoNombreLimpio = request.getSegundoNombre() != null && !request.getSegundoNombre().isBlank()
                ? XssSanitizer.validarSinXss(request.getSegundoNombre(), "segundoNombre") : null;
        String paternoLimpio = XssSanitizer.validarSinXss(request.getApellidoPaterno(), "apellidoPaterno");
        String maternoLimpio = XssSanitizer.validarSinXss(request.getApellidoMaterno(), "apellidoMaterno");
        String correoLimpio = XssSanitizer.validarSinXss(request.getCorreo(), "correo").toLowerCase();
        String ocupacionLimpia = XssSanitizer.validarSinXss(request.getOcupacion(), "ocupacion");
        String empresaLimpia = XssSanitizer.validarSinXss(request.getEmpresa(), "empresa");

        // 1. Validar mayoría de edad (18 a 100 años)
        int edad = Period.between(request.getFechaNacimiento(), LocalDate.now()).getYears();
        if (edad < 18) {
            log.warn("Rechazo de registro: Cliente menor de edad ({} años). CURP={}", edad, request.getCurp());
            throw new ValidacionNegocioException("El cliente debe ser mayor de edad (18 años o más). Edad calculada: " + edad + " años.");
        }
        if (edad > 100) {
            log.warn("Rechazo de registro: Edad fuera de rango ({} años). CURP={}", edad, request.getCurp());
            throw new ValidacionNegocioException("Verifica la fecha de nacimiento (edad máxima permitida: 100 años).");
        }

        // 2. Validar reglas de unicidad
        if (clienteRepository.existsByCurp(request.getCurp().trim().toUpperCase())) {
            log.warn("Rechazo de registro: CURP ya registrada: {}", request.getCurp());
            throw new ClienteYaExisteException("Ya existe un cliente registrado con la CURP: " + request.getCurp());
        }
        if (clienteRepository.existsByRfc(request.getRfc().trim().toUpperCase())) {
            log.warn("Rechazo de registro: RFC ya registrado: {}", request.getRfc());
            throw new ClienteYaExisteException("Ya existe un cliente registrado con el RFC: " + request.getRfc());
        }
        if (clienteRepository.existsByCorreo(correoLimpio) || usuarioRepository.existsByCorreo(correoLimpio)) {
            log.warn("Rechazo de registro: Correo ya registrado: {}", correoLimpio);
            throw new ClienteYaExisteException("Ya existe un cliente registrado con el correo: " + correoLimpio);
        }
        String telefonoLimpio = request.getTelefonoMovil().trim();
        if (clienteRepository.existsByTelefonoMovil(telefonoLimpio)) {
            log.warn("Rechazo de registro: Teléfono móvil ya registrado: {}", telefonoLimpio);
            throw new ClienteYaExisteException("Ya existe un cliente registrado con el teléfono móvil: " + telefonoLimpio);
        }

        // 3. Crear Domicilio y Cliente (sanitizando domicilio contra XSS)
        Domicilio domicilio = request.getDomicilio().toEntity();
        domicilio.setCalle(XssSanitizer.validarSinXss(domicilio.getCalle(), "calle"));
        if (domicilio.getNumeroExterior() != null && !domicilio.getNumeroExterior().isBlank()) {
            domicilio.setNumeroExterior(XssSanitizer.validarSinXss(domicilio.getNumeroExterior(), "numeroExterior"));
        } else {
            domicilio.setNumeroExterior(null);
        }
        if (domicilio.getNumeroInterior() != null) {
            domicilio.setNumeroInterior(XssSanitizer.validarSinXss(domicilio.getNumeroInterior(), "numeroInterior"));
        }
        domicilio.setColonia(XssSanitizer.validarSinXss(domicilio.getColonia(), "colonia"));
        domicilio.setMunicipio(XssSanitizer.validarSinXss(domicilio.getMunicipio(), "municipio"));
        domicilio.setEstado(XssSanitizer.validarSinXss(domicilio.getEstado(), "estado"));
        domicilio = domicilioRepository.save(domicilio);

        Cliente cliente = Cliente.builder()
                .domicilio(domicilio)
                .nombre(nombreLimpio)
                .segundoNombre(segundoNombreLimpio)
                .apellidoPaterno(paternoLimpio)
                .apellidoMaterno(maternoLimpio)
                .fechaNacimiento(request.getFechaNacimiento())
                .curp(request.getCurp().trim().toUpperCase())
                .rfc(request.getRfc().trim().toUpperCase())
                .sexo(request.getSexo().trim().toUpperCase())
                .nacionalidad(request.getNacionalidad() != null ? XssSanitizer.validarSinXss(request.getNacionalidad(), "nacionalidad") : "Mexicana")
                .estadoCivil(request.getEstadoCivil().trim().toUpperCase())
                .correo(correoLimpio)
                .telefonoMovil(telefonoLimpio)
                .telefonoAlternativo(request.getTelefonoAlternativo() != null ? request.getTelefonoAlternativo().trim() : null)
                .ocupacion(ocupacionLimpia)
                .empresa(empresaLimpia)
                .ingresoMensual(request.getIngresoMensual())
                .activo(true)
                .build();

        cliente = clienteRepository.save(cliente);

        if (catalogoRegistroService != null && !empresaLimpia.isBlank()) {
            try {
                catalogoRegistroService.registrarEmpresaPersonalizada(empresaLimpia, null);
            } catch (Exception ex) {
                log.debug("No se pudo guardar empresa {} en catálogo comunitario: {}", empresaLimpia, ex.getMessage());
            }
        }

        // 4. Crear Cuenta bancaria automática asociada
        String numeroCuenta = generadorCuentaUtil.generarNumeroCuentaUnico();
        BigDecimal saldoInicial = request.getSaldoInicial() != null ? request.getSaldoInicial() : BigDecimal.ZERO;

        Cuenta cuenta = Cuenta.builder()
                .cliente(cliente)
                .numeroCuenta(numeroCuenta)
                .saldo(saldoInicial)
                .estatus("ACTIVA")
                .activo(true)
                .build();

        cuenta = cuentaRepository.save(cuenta);
        cliente.getCuentas().add(cuenta);

        // 5. Crear Usuario de acceso asociado con contraseña BCrypt y secreto TOTP único
        Usuario usuario = Usuario.builder()
                .cliente(cliente)
                .correo(request.getCorreo().trim().toLowerCase())
                .password(passwordEncoder.encode(request.getPassword()))
                .totpSecret(TotpUtil.generateSecret())
                .totpEnabled(true)
                .activo(true)
                .build();

        usuario = usuarioRepository.save(usuario);
        cliente.setUsuario(usuario);

        log.info("Onboarding completado exitosamente para clienteId={}, cuenta={}, usuario={}",
                cliente.getId(), numeroCuenta, usuario.getCorreo());

        return ClienteResponseDto.fromEntity(cliente);
    }

    @Transactional(readOnly = true)
    public Page<ClienteResponseDto> consultarClientes(ClienteConsultaRequest request) {
        log.info("Consultando clientes con criterios dinámicos");

        int pagina = (request != null && request.getPagina() != null) ? request.getPagina() : 0;
        int tamano = (request != null && request.getTamanoPagina() != null) ? request.getTamanoPagina() : 20;
        String ordenarPor = (request != null && request.getOrdenarPor() != null && !request.getOrdenarPor().isBlank()) ? request.getOrdenarPor() : "id";
        Sort.Direction direccion = (request != null && "DESC".equalsIgnoreCase(request.getDireccionOrden())) ? Sort.Direction.DESC : Sort.Direction.ASC;

        Pageable pageable = PageRequest.of(pagina, tamano, Sort.by(direccion, ordenarPor));
        Specification<Cliente> spec = ClienteSpecification.conFiltros(request);

        return clienteRepository.findAll(spec, pageable).map(ClienteResponseDto::fromEntity);
    }

    @Transactional(readOnly = true)
    public ClienteResponseDto obtenerClientePorId(Long id) {
        return clienteRepository.findById(id)
                .map(ClienteResponseDto::fromEntity)
                .orElseThrow(() -> new ClienteNoEncontradoException(MSG_CLIENTE_NO_ENCONTRADO + id));
    }

    @Transactional
    public ClienteResponseDto actualizarParcial(ActualizaClienteRequest request) {
        Long id = request.getId();
        log.info("Actualizando información parcial para cliente ID: {}", id);

        Cliente cliente = clienteRepository.findById(id)
                .orElseThrow(() -> new ClienteNoEncontradoException(MSG_CLIENTE_NO_ENCONTRADO + id));

        // Regla: No se permite modificar CURP ni RFC ni número de cuenta (campos controlados por el servidor)
        actualizarDatosPersonales(cliente, request);
        actualizarDatosContacto(cliente, request);
        actualizarDatosLaborales(cliente, request);
        actualizarDomicilio(cliente, request);

        cliente = clienteRepository.save(cliente);
        log.info("Cliente ID: {} actualizado exitosamente", id);
        return ClienteResponseDto.fromEntity(cliente);
    }

    private void actualizarDatosPersonales(Cliente cliente, ActualizaClienteRequest request) {
        if (request.getNombre() != null && !request.getNombre().isBlank()) {
            cliente.setNombre(request.getNombre().trim());
        }
        if (request.getSegundoNombre() != null) {
            cliente.setSegundoNombre(request.getSegundoNombre().trim());
        }
        if (request.getApellidoPaterno() != null && !request.getApellidoPaterno().isBlank()) {
            cliente.setApellidoPaterno(request.getApellidoPaterno().trim());
        }
        if (request.getApellidoMaterno() != null && !request.getApellidoMaterno().isBlank()) {
            cliente.setApellidoMaterno(request.getApellidoMaterno().trim());
        }
        if (request.getEstadoCivil() != null && !request.getEstadoCivil().isBlank()) {
            cliente.setEstadoCivil(request.getEstadoCivil().trim().toUpperCase());
        }
    }

    private void actualizarDatosContacto(Cliente cliente, ActualizaClienteRequest request) {
        if (request.getCorreo() != null && !request.getCorreo().isBlank()) {
            String nuevoCorreo = request.getCorreo().trim().toLowerCase();
            if (!nuevoCorreo.equalsIgnoreCase(cliente.getCorreo()) && clienteRepository.existsByCorreo(nuevoCorreo)) {
                throw new ClienteYaExisteException("El correo ya está en uso por otro cliente: " + nuevoCorreo);
            }
            cliente.setCorreo(nuevoCorreo);
            if (cliente.getUsuario() != null) {
                cliente.getUsuario().setCorreo(nuevoCorreo);
            }
        }
        if (request.getTelefonoMovil() != null && !request.getTelefonoMovil().isBlank()) {
            String nuevoTel = request.getTelefonoMovil().trim();
            if (!nuevoTel.equals(cliente.getTelefonoMovil()) && clienteRepository.existsByTelefonoMovil(nuevoTel)) {
                throw new ClienteYaExisteException("El teléfono móvil ya está en uso por otro cliente: " + nuevoTel);
            }
            cliente.setTelefonoMovil(nuevoTel);
        }
        if (request.getTelefonoAlternativo() != null) {
            cliente.setTelefonoAlternativo(request.getTelefonoAlternativo().trim());
        }
    }

    private void actualizarDatosLaborales(Cliente cliente, ActualizaClienteRequest request) {
        if (request.getOcupacion() != null && !request.getOcupacion().isBlank()) {
            cliente.setOcupacion(request.getOcupacion().trim());
        }
        if (request.getEmpresa() != null && !request.getEmpresa().isBlank()) {
            cliente.setEmpresa(request.getEmpresa().trim());
        }
        if (request.getIngresoMensual() != null) {
            cliente.setIngresoMensual(request.getIngresoMensual());
        }
    }

    private void actualizarDomicilio(Cliente cliente, ActualizaClienteRequest request) {
        if (request.getDomicilio() != null && cliente.getDomicilio() != null) {
            Domicilio dom = cliente.getDomicilio();
            if (request.getDomicilio().getCalle() != null) dom.setCalle(request.getDomicilio().getCalle().trim());
            if (request.getDomicilio().getNumeroExterior() != null) {
                String numExt = request.getDomicilio().getNumeroExterior().trim();
                dom.setNumeroExterior(numExt.isEmpty() ? null : numExt);
            }
            if (request.getDomicilio().getNumeroInterior() != null) dom.setNumeroInterior(request.getDomicilio().getNumeroInterior().trim());
            if (request.getDomicilio().getColonia() != null) dom.setColonia(request.getDomicilio().getColonia().trim());
            if (request.getDomicilio().getMunicipio() != null) dom.setMunicipio(request.getDomicilio().getMunicipio().trim());
            if (request.getDomicilio().getEstado() != null) dom.setEstado(request.getDomicilio().getEstado().trim());
            if (request.getDomicilio().getCodigoPostal() != null) dom.setCodigoPostal(request.getDomicilio().getCodigoPostal().trim());
            if (request.getDomicilio().getPais() != null) dom.setPais(request.getDomicilio().getPais().trim());
        }
    }

    @Transactional
    public void darDeBajaLogica(BajaClienteRequest request) {
        Long id = request.getId();
        log.info("Ejecutando baja lógica para cliente ID: {}", id);

        Cliente cliente = clienteRepository.findById(id)
                .orElseThrow(() -> new ClienteNoEncontradoException(MSG_CLIENTE_NO_ENCONTRADO + id));

        // Regla: Desactivar cliente
        cliente.setActivo(false);

        // Regla: Desactivar cuentas en cascada
        if (cliente.getCuentas() != null) {
            for (Cuenta cuenta : cliente.getCuentas()) {
                cuenta.setActivo(false);
                cuenta.setEstatus("INACTIVA");
            }
        }

        // Regla: Desactivar usuario en cascada
        if (cliente.getUsuario() != null) {
            cliente.getUsuario().setActivo(false);
        }

        clienteRepository.save(cliente);
        log.info("Baja lógica completada exitosamente para cliente ID: {}", id);
    }
}
