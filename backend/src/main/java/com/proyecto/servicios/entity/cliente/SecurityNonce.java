package com.proyecto.servicios.entity.cliente;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.PrePersist;
import jakarta.persistence.Table;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.LocalDateTime;

@Entity
@Table(name = "security_nonces")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class SecurityNonce {

    @Id
    @Column(name = "nonce", length = 100)
    private String nonce;

    @Column(name = "usuario_correo", length = 100)
    private String usuarioCorreo;

    @Column(name = "fecha_uso", nullable = false, updatable = false)
    private LocalDateTime fechaUso;

    @PrePersist
    public void prePersist() {
        if (this.fechaUso == null) {
            this.fechaUso = LocalDateTime.now();
        }
    }
}
