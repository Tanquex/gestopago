package com.proyecto.servicios.model.cliente;

import io.swagger.v3.oas.annotations.media.Schema;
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
@Schema(description = "Respuesta del procesamiento de pago de servicio hacia GestoPago")
public class PagoServicioResponseDto {

    private Long idTransaccion;
    private String randomString;
    private String upc;
    private String numCuenta;
    private Integer idServicio;
    private Integer idProducto;
    private String nombreServicio;
    private String nombreProducto;
    private BigDecimal precio;
    private BigDecimal saldoRestante;
    private String telefonoReferencia;
    private String bandera;
    private String estatus;
    private String codigoProveedor;
    private String mensajeProveedor;
    private String folioProveedor;
    private String autorizacionProveedor;
    private String pinDigital;
    private String leyendaCanje;
    private LocalDateTime fechaTransaccion;
}
