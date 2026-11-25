package com.proyecto.servicios.controller;

import com.proyecto.servicios.model.GenericResponse;
import com.proyecto.servicios.model.cliente.FaceIdRequest;
import com.proyecto.servicios.model.cliente.LoginRequest;
import com.proyecto.servicios.model.cliente.LoginResponse;
import com.proyecto.servicios.model.cliente.RecoverAccessRequest;
import com.proyecto.servicios.model.cliente.RegisterResponse;
import com.proyecto.servicios.model.cliente.RegistroClienteRequest;
import com.proyecto.servicios.model.cliente.SessionStatusResponse;
import com.proyecto.servicios.model.cliente.Verify2faRequest;
import com.proyecto.servicios.security.jwt.KeycloakJwtDecoder;
import com.proyecto.servicios.service.AuthService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

@RestController
@RequestMapping("/auth")
@Tag(name = "Autenticación y Sesión Única", description = "Endpoints para login, 2FA (TOTP), Face ID, control de sesión única y JWKS RS256")
@Slf4j
public class AuthController {

    private final AuthService authService;
    private final KeycloakJwtDecoder jwtDecoder;

    public AuthController(AuthService authService, KeycloakJwtDecoder jwtDecoder) {
        this.authService = authService;
        this.jwtDecoder = jwtDecoder;
    }

    @PostMapping(value = "/login", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Paso 1: Inicio de sesión y detección de sesión única",
            description = "Valida credenciales (planas o cifradas en código AES-256-CBC), detecta sesión activa en otro dispositivo (409) y emite preAuthToken para 2FA.")
    @ApiResponse(responseCode = "200", description = "Credenciales válidas, requiere 2FA")
    @ApiResponse(responseCode = "401", description = "Credenciales incorrectas o usuario inactivo")
    @ApiResponse(responseCode = "409", description = "Existe otra sesión activa concurrente en otro dispositivo")
    public ResponseEntity<LoginResponse> login(@Valid @RequestBody LoginRequest request) {
        log.info("Recibida petición POST /auth/login");
        return ResponseEntity.ok(authService.login(request));
    }

    @GetMapping(value = "/check-availability", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Verificar disponibilidad en tiempo real de correo, CURP, RFC y teléfono móvil",
            description = "Permite a Web y Flutter validar en vivo si el correo, CURP, RFC o teléfono ya están registrados antes de avanzar en el registro.")
    public ResponseEntity<Map<String, Object>> checkAvailability(
            @RequestParam(value = "correo", required = false) String correo,
            @RequestParam(value = "curp", required = false) String curp,
            @RequestParam(value = "rfc", required = false) String rfc,
            @RequestParam(value = "telefonoMovil", required = false) String telefonoMovil) {
        return ResponseEntity.ok(authService.verificarDisponibilidad(correo, curp, rfc, telefonoMovil));
    }

    @PostMapping(value = "/register", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Registro público de nuevo cliente y cuenta bancaria",
            description = "Realiza el onboarding completo validando mayoría de edad, CURP/RFC únicos, crea cuenta bancaria y emite secreto TOTP único para 2FA.")
    @ApiResponse(responseCode = "201", description = "Usuario y cuenta creados exitosamente")
    public ResponseEntity<RegisterResponse> register(@Valid @RequestBody RegistroClienteRequest request) {
        log.info("Recibida petición POST /auth/register para correo {}", request.getCorreo());
        return ResponseEntity.status(HttpStatus.CREATED).body(authService.registrarNuevoUsuario(request));
    }

    @PostMapping(value = "/recover-access", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Recuperación de contraseña y rotación de 2FA",
            description = "Verifica identidad por correo, CURP y RFC, actualiza la contraseña y genera un nuevo secreto TOTP único.")
    public ResponseEntity<RegisterResponse> recoverAccess(@RequestBody RecoverAccessRequest request) {
        log.info("Recibida petición POST /auth/recover-access");
        return ResponseEntity.ok(authService.recuperarAcceso(request));
    }

    @PostMapping(value = "/verify-2fa", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Paso 2: Validación de segundo factor (TOTP o Face ID)",
            description = "Valida en servidor el código TOTP (sin reutilización y con bloqueo por intentos) o prueba biométrica Face ID y emite el JWT RS256 de sesión única.")
    public ResponseEntity<LoginResponse> verify2fa(@Valid @RequestBody Verify2faRequest request) {
        log.info("Recibida petición POST /auth/verify-2fa");
        return ResponseEntity.ok(authService.verificarSegundoFactor(request));
    }

    @PostMapping(value = "/face-id/register", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Registrar plantilla biométrica Face ID",
            description = "Vincula una plantilla Face ID al usuario autenticado para inicios de sesión futuros.")
    public ResponseEntity<LoginResponse> registerFaceId(Authentication authentication,
                                                        @RequestBody FaceIdRequest request) {
        return ResponseEntity.ok(authService.registrarFaceId(authentication.getName(), request));
    }

    @PostMapping(value = "/face-id/login", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Inicio de sesión directo con Face ID",
            description = "Valida la firma biométrica Face ID en el servidor aplicando las mismas reglas de sesión única.")
    public ResponseEntity<LoginResponse> loginFaceId(@RequestBody FaceIdRequest request) {
        return ResponseEntity.ok(authService.loginConFaceId(request));
    }

    @GetMapping(value = "/session-status", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Verificar validez de la sesión actual y saldo actualizado",
            description = "Permite a Web y Flutter validar en tiempo real que su sesión no fue revocada por otro dispositivo.")
    public ResponseEntity<SessionStatusResponse> sessionStatus(Authentication authentication) {
        return ResponseEntity.ok(authService.obtenerEstadoSesion(authentication.getName()));
    }

    @PostMapping(value = "/logout", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Cerrar sesión de forma segura en servidor",
            description = "Invalida inmediatamente el sessionId activo en PostgreSQL para que el JWT deje de ser aceptado.")
    public ResponseEntity<GenericResponse> logout(Authentication authentication) {
        authService.cerrarSesion(authentication.getName());
        GenericResponse response = new GenericResponse();
        response.setCodigo(0);
        response.setMensaje("Sesión cerrada de manera segura.");
        return ResponseEntity.ok(response);
    }

    @GetMapping(value = "/.well-known/jwks.json", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "JWKS público RS256 compatible con Keycloak")
    public ResponseEntity<Map<String, Object>> jwks() {
        return ResponseEntity.ok(jwtDecoder.getPublicJwks());
    }
}
