package com.proyecto.servicios.controller;

import com.proyecto.servicios.model.cliente.ConfirmTxRequest;
import com.proyecto.servicios.model.cliente.PagoServicioRequest;
import com.proyecto.servicios.model.cliente.PagoServicioResponseDto;
import com.proyecto.servicios.model.cliente.TransaccionConsultaRequest;
import com.proyecto.servicios.model.cliente.VerifyReferenceRequest;
import com.proyecto.servicios.service.PagoServicioService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import lombok.extern.slf4j.Slf4j;
import org.springframework.data.domain.Page;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

@RestController
@RequestMapping("/pagos")
@Tag(name = "Pagos de Servicios y Tiempo Aire", description = "Endpoints para procesamiento seguro de compras hacia GestoPago (sendTx.do / confirmTx.do / verifyReference.do)")
@Slf4j
public class PagoServicioController {

    private final PagoServicioService pagoServicioService;

    public PagoServicioController(PagoServicioService pagoServicioService) {
        this.pagoServicioService = pagoServicioService;
    }

    @PostMapping(value = "/transaccion", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Procesar pago de servicio o recarga de tiempo aire (GestoPago sendTx.do)")
    @ApiResponse(responseCode = "200", description = "Transacción procesada exitosamente")
    @ApiResponse(responseCode = "409", description = "Folio o llave de idempotencia duplicada")
    @ApiResponse(responseCode = "504", description = "Tiempo de espera agotado con el proveedor externo")
    public ResponseEntity<PagoServicioResponseDto> procesarPago(@Valid @RequestBody PagoServicioRequest request,
                                                                Authentication authentication) {
        log.info("Recibida petición POST /pagos/transaccion");
        String correo = authentication != null ? authentication.getName() : null;
        PagoServicioResponseDto response = pagoServicioService.procesarPagoServicio(request, correo);
        return new ResponseEntity<>(response, HttpStatus.OK);
    }

    @PostMapping(value = "/confirmar", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Conciliar transacción EN_REVISION mediante GestoPago confirmTx.do")
    public ResponseEntity<PagoServicioResponseDto> confirmarTransaccion(@Valid @RequestBody ConfirmTxRequest request,
                                                                        Authentication authentication) {
        log.info("Recibida petición POST /pagos/confirmar para idTransaccion={}", request.getIdTransaccion());
        String correo = authentication != null ? authentication.getName() : null;
        return ResponseEntity.ok(pagoServicioService.confirmarTransaccionEnRevision(request, correo));
    }

    @PostMapping(value = "/verificar-referencia", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Validar referencia de servicio antes de cobrar (GestoPago verifyReference.do)")
    public ResponseEntity<Map<String, Object>> verificarReferencia(@Valid @RequestBody VerifyReferenceRequest request) {
        return ResponseEntity.ok(pagoServicioService.verificarReferencia(request));
    }

    @GetMapping(value = "/saldo-distribuidor", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Consultar saldo del distribuidor en GestoPago (getBalance.do)")
    public ResponseEntity<Map<String, Object>> saldoDistribuidor() {
        return ResponseEntity.ok(pagoServicioService.obtenerSaldoDistribuidor());
    }

    @PostMapping(value = "/consultar", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Consulta dinámica unificada de historial de compras del usuario autenticado (Paginado)")
    public ResponseEntity<Page<PagoServicioResponseDto>> consultarTransacciones(@Valid @RequestBody TransaccionConsultaRequest request,
                                                                                Authentication authentication) {
        log.info("Recibida petición POST /pagos/consultar");
        String correo = authentication != null ? authentication.getName() : null;
        Page<PagoServicioResponseDto> response = pagoServicioService.consultarTransacciones(request, correo);
        return ResponseEntity.ok(response);
    }

    @PostMapping(value = "/enviar-ticket", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Envía el comprobante digital de una operación exitosa al correo del usuario")
    public ResponseEntity<Map<String, Object>> enviarTicket(@Valid @RequestBody ConfirmTxRequest request,
                                                            Authentication authentication) {
        String correo = authentication != null ? authentication.getName() : null;
        return ResponseEntity.ok(pagoServicioService.enviarTicketPorCorreo(request.getIdTransaccion(), correo));
    }
}
