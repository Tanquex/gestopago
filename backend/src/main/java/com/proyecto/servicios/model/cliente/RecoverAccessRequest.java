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
@Schema(description = "Solicitud de recuperación de contraseña y rotación de 2FA mediante verificación de identidad (CURP + RFC)")
public class RecoverAccessRequest {

    private String correo;
    private String curp;
    private String rfc;
    private String newPassword;
    private String encryptedPayload;
}
