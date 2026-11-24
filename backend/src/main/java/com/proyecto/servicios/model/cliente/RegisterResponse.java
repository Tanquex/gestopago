package com.proyecto.servicios.model.cliente;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.math.BigDecimal;

@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
@Schema(description = "Respuesta de registro de usuario nuevo o recuperación de acceso con secreto TOTP único")
public class RegisterResponse {

    private Long clienteId;
    private String correo;
    private String nombreCompleto;
    private String numCuenta;
    private BigDecimal saldoDisponible;
    private String totpSecret;
    private String otpauthUri;
    private String mensaje;
}
