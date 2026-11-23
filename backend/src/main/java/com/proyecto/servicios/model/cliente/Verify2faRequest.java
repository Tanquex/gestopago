package com.proyecto.servicios.model.cliente;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
@Schema(description = "Solicitud de validación del segundo factor (TOTP o Face ID)")
public class Verify2faRequest {

    @NotBlank(message = "El token temporal de pre-autenticación es obligatorio")
    private String preAuthToken;

    @Schema(description = "Código TOTP de 6 dígitos generado por Google Authenticator o equivalente", example = "123456")
    private String codigoOtp;

    @Schema(description = "Identificador del dispositivo que completa la sesión", example = "Web Browser Chrome")
    private String deviceInfo;

    @Schema(description = "Si es true, valida el segundo factor mediante Face ID registrado")
    @Builder.Default
    private Boolean useFaceId = false;

    @Schema(description = "Firma biométrica de Face ID para validar en servidor")
    private String faceIdProof;

    @Schema(description = "Payload cifrado en código AES-256-CBC (opcional)")
    private String encryptedPayload;
}
