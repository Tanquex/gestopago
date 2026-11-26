package com.proyecto.servicios.model.cliente;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.math.BigDecimal;
import java.time.LocalDateTime;

@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class SessionStatusResponse {

    private boolean active;
    private String correo;
    private Long clienteId;
    private String nombreCliente;
    private String numCuenta;
    private BigDecimal saldoDisponible;
    private String activeDevice;
    private String sessionId;
    private LocalDateTime activeSince;
    private boolean faceIdEnabled;
    private boolean webFaceIdEnabled;
    private boolean mobileBiometricEnabled;
}
