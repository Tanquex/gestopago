package com.proyecto.servicios.entity.cliente;

import jakarta.persistence.*;
import lombok.*;

import java.time.LocalDateTime;

@Entity
@Table(name = "catalogo_empresas")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class CatalogoEmpresa {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "nombre", nullable = false, length = 100)
    private String nombre;

    @Column(name = "nombre_normalizado", nullable = false, unique = true, length = 100)
    private String nombreNormalizado;

    @Column(name = "dominio", length = 120)
    private String dominio;

    @Column(name = "origen", nullable = false, length = 30)
    @Builder.Default
    private String origen = "USUARIO";

    @Column(name = "fecha_creacion", nullable = false, updatable = false)
    private LocalDateTime fechaCreacion;

    @PrePersist
    public void prePersist() {
        if (this.fechaCreacion == null) {
            this.fechaCreacion = LocalDateTime.now();
        }
        if (this.origen == null || this.origen.isBlank()) {
            this.origen = "USUARIO";
        }
    }
}
