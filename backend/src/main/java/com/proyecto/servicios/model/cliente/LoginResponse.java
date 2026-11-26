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
@Schema(description = "Respuesta de autenticación, desafío 2FA y datos de cuenta")
public class LoginResponse {

    @Schema(example = "eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9...")
    private String token;

    @Schema(example = "eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9...")
    private String preAuthToken;

    @Schema(example = "Bearer")
    @Builder.Default
    private String tipoToken = "Bearer";

    @Schema(example = "demo@gestopago.com")
    private String correo;

    @Schema(example = "1")
    private Long clienteId;

    @Schema(example = "Hasani Demo")
    private String nombreCliente;

    @Schema(example = "4152000011112222")
    private String numCuenta;

    @Schema(example = "15000.00")
    private BigDecimal saldoDisponible;

    @Schema(example = "true")
    private Boolean requires2fa;

    @Schema(example = "false")
    private Boolean faceIdEnabled;

    @Schema(example = "false")
    private Boolean webFaceIdEnabled;

    @Schema(example = "false")
    private Boolean mobileBiometricEnabled;

    @Schema(example = "otpauth://totp/GestoPago:demo@gestopago.com?secret=JBSWY3DPEHPK3PXP...")
    private String otpauthUri;

    @Schema(description = "Secreto TOTP en Base32 para vincular Google Authenticator / Authy", example = "JBSWY3DPEHPK3PXP")
    private String totpSecret;

    @Schema(description = "Código TOTP temporal mostrado solo para pruebas de demostración cuando no hay app externa vinculada")
    private String demoCurrentOtpHint;

    @Schema(description = "Identificador único de la sesión activa en servidor")
    private String sessionId;

    @Schema(example = "Autenticación exitosa")
    private String mensaje;
}
