package com.proyecto.servicios.model.catalogo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
@Schema(description = "Criterios de consulta dinámica para catálogo de productos en MongoDB")
public class ProductoConsultaRequest {

    @Schema(description = "ID del producto específico", example = "582")
    private Integer idProducto;

    @Schema(description = "ID del servicio clasificador", example = "133")
    private Integer idServicio;

    @Schema(description = "ID de categoría de servicio PuntoRed", example = "2")
    private Integer idCatTipoServicio;

    @Schema(description = "Texto libre para buscar por nombre de servicio o producto", example = "Telcel")
    private String buscar;

    @Schema(description = "Número de página (base 0)", example = "0")
    private Integer pagina;

    @Schema(description = "Tamaño de página", example = "12")
    private Integer tamanoPagina;
}
