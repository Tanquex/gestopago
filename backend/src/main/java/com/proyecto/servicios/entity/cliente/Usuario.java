package com.proyecto.servicios.entity.cliente;

import com.fasterxml.jackson.annotation.JsonIgnore;
import com.proyecto.servicios.util.TotpUtil;
import jakarta.persistence.*;
import lombok.*;

import java.time.LocalDateTime;

@Entity
@Table(name = "usuarios")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class Usuario {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @OneToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "cliente_id", nullable = false, unique = true)
    @JsonIgnore
    private Cliente cliente;

    @Column(name = "correo", nullable = false, unique = true, length = 100)
    private String correo;

    @Column(name = "password", nullable = false, columnDefinition = "TEXT")
    private String password;

    @Column(name = "activo", nullable = false)
    @Builder.Default
    private Boolean activo = true;

    @Column(name = "active_session_id", length = 100)
    private String activeSessionId;

    @Column(name = "active_device_info", length = 150)
    private String activeDeviceInfo;

    @Column(name = "active_session_at")
    private LocalDateTime activeSessionAt;

    @Column(name = "totp_secret", length = 64)
    private String totpSecret;

    @Column(name = "totp_enabled", nullable = false)
    @Builder.Default
    private Boolean totpEnabled = true;

    @Column(name = "last_used_otp", length = 16)
    private String lastUsedOtp;

    @Column(name = "last_used_otp_at")
    private LocalDateTime lastUsedOtpAt;

    @Column(name = "failed_2fa_attempts", nullable = false)
    @Builder.Default
    private Integer failed2faAttempts = 0;

    @Column(name = "lockout_until")
    private LocalDateTime lockoutUntil;

    @Column(name = "face_id_template", columnDefinition = "TEXT")
    private String faceIdTemplate;

    @Column(name = "mobile_biometric_template", columnDefinition = "TEXT")
    private String mobileBiometricTemplate;

    @Column(name = "face_id_enabled", nullable = false)
    @Builder.Default
    private Boolean faceIdEnabled = false;

    @Column(name = "fecha_creacion", nullable = false, updatable = false)
    private LocalDateTime fechaCreacion;

    @Column(name = "fecha_actualizacion", nullable = false)
    private LocalDateTime fechaActualizacion;

    @PrePersist
    public void prePersist() {
        this.fechaCreacion = LocalDateTime.now();
        this.fechaActualizacion = LocalDateTime.now();
        if (this.activo == null) {
            this.activo = true;
        }
        if (this.totpSecret == null || this.totpSecret.isBlank()) {
            this.totpSecret = TotpUtil.generateSecret();
        }
        if (this.totpEnabled == null) {
            this.totpEnabled = true;
        }
        if (this.failed2faAttempts == null) {
            this.failed2faAttempts = 0;
        }
        if (this.faceIdEnabled == null) {
            this.faceIdEnabled = false;
        }
    }

    @PreUpdate
    public void preUpdate() {
        this.fechaActualizacion = LocalDateTime.now();
    }
}
