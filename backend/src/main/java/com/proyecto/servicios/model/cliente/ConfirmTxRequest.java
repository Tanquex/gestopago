package com.proyecto.servicios.model.cliente;

import jakarta.validation.constraints.NotNull;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class ConfirmTxRequest {

    @NotNull(message = "El ID de transacción a conciliar es obligatorio")
    private Long idTransaccion;
}
