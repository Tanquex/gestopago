package com.proyecto.servicios.model.cliente;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
@Schema(description = "Solicitud de autenticación de usuario (soporta payload cifrado AES en código)")
public class LoginRequest {

    @Schema(example = "demo@gestopago.com")
    private String correo;

    @Schema(example = "Password123*")
    private String password;

    @Schema(description = "Si es true, cierra la sesión activa en otro dispositivo antes de continuar", example = "false")
    @Builder.Default
    private Boolean forceClosePreviousSession = false;

    @Schema(description = "Identificador del dispositivo que inicia sesión", example = "Flutter Mobile Android")
    private String deviceInfo;

    @Schema(description = "Payload JSON cifrado dentro del código cliente con AES-256-CBC (incluye correo, password, nonce y timestamp)")
    private String encryptedPayload;
}
