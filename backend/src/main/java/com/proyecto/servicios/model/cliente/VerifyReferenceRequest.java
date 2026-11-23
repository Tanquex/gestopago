package com.proyecto.servicios.model.cliente;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class VerifyReferenceRequest {

    @NotNull(message = "El ID de servicio es obligatorio")
    private Integer idServicio;

    @NotNull(message = "El ID de producto es obligatorio")
    private Integer idProducto;

    @NotBlank(message = "La referencia a verificar es obligatoria")
    private String referencia;
}
