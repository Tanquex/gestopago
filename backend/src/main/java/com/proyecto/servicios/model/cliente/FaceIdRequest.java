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
@Schema(description = "Solicitud para registro o inicio de sesión con Face ID / WebAuthn / Biometría")
public class FaceIdRequest {

    @Schema(example = "demo@gestopago.com")
    private String correo;

    @Schema(description = "Descriptor o firma biométrica cifrada del dispositivo")
    private String faceIdTemplate;

    @Schema(description = "Identificador del dispositivo", example = "Flutter Face ID")
    private String deviceInfo;

    @Schema(description = "Si es true, cierra la sesión previa en otro dispositivo")
    @Builder.Default
    private Boolean forceClosePreviousSession = false;

    @Schema(description = "Payload cifrado en código AES-256-CBC (opcional)")
    private String encryptedPayload;
}
