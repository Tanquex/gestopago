package com.proyecto.servicios.model.cliente;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.math.BigDecimal;

@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
@Schema(description = "Solicitud de pago de servicios o recarga de tiempo aire hacia GestoPago")
public class PagoServicioRequest {

    @NotBlank(message = "El número de cuenta es obligatorio")
    @Size(min = 16, max = 16, message = "El número de cuenta debe contener exactamente 16 dígitos")
    private String numCuenta;

    @NotNull(message = "El ID de servicio es obligatorio")
    private Integer idServicio;

    @NotNull(message = "El ID de producto es obligatorio")
    private Integer idProducto;

    @NotNull(message = "El precio es obligatorio")
    @DecimalMin(value = "0.01", message = "El precio debe ser mayor a cero")
    private BigDecimal precio;

    private Integer distribuidor;

    @NotBlank(message = "El teléfono o referencia es obligatorio")
    private String telefonoReferencia;

    @NotBlank(message = "La bandera es obligatoria")
    private String bandera;

    @Schema(description = "Credencial heredada opcional (reemplazada por codigoOtp 2FA o biometría)")
    private String pin;

    @Schema(description = "Código 2FA TOTP de 6 dígitos (Google Authenticator / Authy) para autorizar el pago")
    private String codigoOtp;

    @Schema(description = "Firma biométrica Face ID cuando se confirma la compra con rostro")
    private String faceIdProof;

    @NotBlank(message = "El folio de idempotencia (randomString) es obligatorio")
    @Size(min = 8, max = 64, message = "El randomString debe tener entre 8 y 64 caracteres")
    @Pattern(regexp = "^[A-Za-z0-9_-]+$", message = "El randomString solo admite letras, números, guiones y guion bajo")
    private String randomString;

    @Schema(description = "Sobre cifrado en código AES-256-CBC con nonce y timestamp para protección anti-replay")
    private String encryptedPayload;
}
