package com.proyecto.servicios.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.proyecto.servicios.model.cliente.PagoServicioResponseDto;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.test.util.ReflectionTestUtils;

import java.math.BigDecimal;
import java.time.LocalDateTime;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.mock;

class TicketEmailServiceTest {

    @Test
    @DisplayName("construirHtmlTicket incluye Fecha y hora en detalles y resume rechazo técnico de IP")
    void construirHtmlIncluyeFechaYResumenRechazo() {
        @SuppressWarnings("unchecked")
        ObjectProvider<JavaMailSender> provider = mock(ObjectProvider.class);
        TicketEmailService service = new TicketEmailService(provider, new ObjectMapper());

        PagoServicioResponseDto tx = PagoServicioResponseDto.builder()
                .idTransaccion(42L)
                .randomString("GP-ABC123")
                .numCuenta("4152********2222")
                .nombreServicio("Telcel")
                .nombreProducto("Recarga Telcel $100")
                .precio(new BigDecimal("100.00"))
                .telefonoReferencia("11******11")
                .estatus("RECHAZADA")
                .codigoProveedor("55")
                .autorizacionProveedor("-1")
                .mensajeProveedor("{validationCompleted=false, codigoDispositivo=GPS83-TPV-17, IP=74.220.48.235, isValid=false, validIPS=(83)}")
                .leyendaCanje("Recibe soporte las 24h marcando al *787. Conserva tu comprobante de pago.")
                .fechaTransaccion(LocalDateTime.of(2026, 11, 27, 12, 10, 5))
                .build();

        String html = service.construirHtmlTicket("Hasani Demo", tx);
        assertTrue(html.contains("Fecha y hora"));
        assertTrue(html.contains("27/11/2026 12:10:05"));
        assertTrue(html.contains("Hasani Demo"));
        assertTrue(html.contains("Telcel"));
        assertTrue(html.contains("Recarga Telcel $100"));
        assertTrue(html.contains("Operación RECHAZADA"));
        assertTrue(html.contains("Validación de origen / IP no autorizada en GestoPago."));
        assertTrue(html.contains("Información del servicio"));
        assertTrue(html.contains("Conserva tu comprobante de pago."));
    }

    @Test
    @DisplayName("estaConfigurado detecta llaves API HTTPS (Brevo / Resend) sin depender de puertos SMTP")
    void estaConfiguradoDetectaApiHttps() {
        @SuppressWarnings("unchecked")
        ObjectProvider<JavaMailSender> provider = mock(ObjectProvider.class);
        TicketEmailService service = new TicketEmailService(provider, new ObjectMapper());
        assertFalse(service.estaConfigurado());

        ReflectionTestUtils.setField(service, "brevoApiKey", "xkeysib-demo");
        assertTrue(service.estaConfigurado());

        ReflectionTestUtils.setField(service, "brevoApiKey", "");
        ReflectionTestUtils.setField(service, "gmailWebhookUrl", "https://script.google.com/macros/s/demo/exec");
        assertTrue(service.estaConfigurado());
    }
}
