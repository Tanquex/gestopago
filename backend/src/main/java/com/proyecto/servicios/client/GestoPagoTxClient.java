package com.proyecto.servicios.client;

import org.springframework.cloud.openfeign.FeignClient;
import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestParam;

@FeignClient(name = "gestoPagoTx", url = "${gestopago.tx.url}")
public interface GestoPagoTxClient {

    @PostMapping(value = "/sistema/service/sendTx.do",
            consumes = MediaType.APPLICATION_FORM_URLENCODED_VALUE,
            produces = MediaType.ALL_VALUE)
    String enviarTransaccionFirmada(
            @RequestHeader("Authorization") String bearerToken,
            @RequestHeader(value = "X-API-Key", required = false) String apiKey,
            @RequestParam("random") String random,
            @RequestParam("signed") String signed
    );

    @PostMapping(value = "/sistema/service/confirmTx.do",
            consumes = MediaType.APPLICATION_FORM_URLENCODED_VALUE,
            produces = MediaType.ALL_VALUE)
    String confirmarTransaccion(
            @RequestHeader("Authorization") String bearerToken,
            @RequestHeader(value = "X-API-Key", required = false) String apiKey,
            @RequestParam("random") String random,
            @RequestParam("signed") String signed
    );

    @PostMapping(value = "/sistema/service/verifyReference.do",
            consumes = MediaType.APPLICATION_FORM_URLENCODED_VALUE,
            produces = MediaType.ALL_VALUE)
    String verificarReferencia(
            @RequestHeader("Authorization") String bearerToken,
            @RequestHeader(value = "X-API-Key", required = false) String apiKey,
            @RequestParam("random") String random,
            @RequestParam("signed") String signed
    );

    @GetMapping(value = "/sistema/service/getBalance.do", produces = MediaType.ALL_VALUE)
    String obtenerBalance(
            @RequestHeader("Authorization") String bearerToken,
            @RequestHeader(value = "X-API-Key", required = false) String apiKey
    );

    @GetMapping(value = "/sistema/service/validateMe.do", produces = MediaType.ALL_VALUE)
    String validarComercio(
            @RequestHeader("Authorization") String bearerToken,
            @RequestHeader(value = "X-API-Key", required = false) String apiKey
    );
}
