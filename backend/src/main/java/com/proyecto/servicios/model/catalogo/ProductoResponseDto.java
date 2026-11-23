package com.proyecto.servicios.model.catalogo;

import com.proyecto.servicios.entity.catalogo.ProductoDocument;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDateTime;
import java.util.Map;

@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class ProductoResponseDto {

    private static final String BASE_LOGO_URL = "https://gestopago.portalventas.net/sistema/images/gestopago/servicios/";
    private static final String BASE_REF_URL = "https://gestopago.portalventas.net/sistema/images/gestopago/referencias/";

    private static final Map<Integer, String> CATEGORIAS_PUNTORED = Map.ofEntries(
            Map.entry(1, "Movistar"),
            Map.entry(2, "Telcel"),
            Map.entry(3, "AT&T / Iusacell"),
            Map.entry(4, "Unefon"),
            Map.entry(5, "Pago de Servicios"),
            Map.entry(6, "Nextel"),
            Map.entry(7, "Gobierno e Impuestos"),
            Map.entry(8, "Productos Financieros"),
            Map.entry(9, "Productos por Catálogo"),
            Map.entry(10, "Servicios de Prepago"),
            Map.entry(11, "Entretenimiento"),
            Map.entry(12, "Virgin"),
            Map.entry(13, "Otras Recargas"),
            Map.entry(14, "Venta de Seguros"),
            Map.entry(15, "Agua"),
            Map.entry(16, "Juegos y Sorteos"),
            Map.entry(18, "Autopistas y Transportes")
    );

    private Integer idProducto;
    private Integer idServicio;
    private String servicio;
    private String producto;
    private Integer idCatTipoServicio;
    private String categoria;
    private Integer tipoFront;
    private Boolean hasDigitoVerificador;
    private Double precio;
    private Boolean showAyuda;
    private String tipoReferencia;
    private String legend;
    private String logoUrl;
    private String referenciaImagenUrl;
    private LocalDateTime fechaSincronizacion;

    public static ProductoResponseDto fromEntity(ProductoDocument doc) {
        if (doc == null) {
            return null;
        }
        String categoria = doc.getIdCatTipoServicio() != null
                ? CATEGORIAS_PUNTORED.getOrDefault(doc.getIdCatTipoServicio(), "Otros Servicios")
                : "General";
        String logo = doc.getIdServicio() != null ? BASE_LOGO_URL + doc.getIdServicio() + ".png" : null;
        String refImg = doc.getIdServicio() != null ? BASE_REF_URL + doc.getIdServicio() + ".jpg" : null;

        return ProductoResponseDto.builder()
                .idProducto(doc.getIdProducto())
                .idServicio(doc.getIdServicio())
                .servicio(doc.getServicio())
                .producto(doc.getProducto())
                .idCatTipoServicio(doc.getIdCatTipoServicio())
                .categoria(categoria)
                .tipoFront(doc.getTipoFront())
                .hasDigitoVerificador(doc.getHasDigitoVerificador())
                .precio(doc.getPrecio())
                .showAyuda(doc.getShowAyuda())
                .tipoReferencia(doc.getTipoReferencia())
                .legend(doc.getLegend())
                .logoUrl(logo)
                .referenciaImagenUrl(refImg)
                .fechaSincronizacion(doc.getFechaSincronizacion())
                .build();
    }
}
