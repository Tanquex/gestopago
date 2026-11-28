package com.proyecto.servicios.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.proyecto.servicios.model.cliente.PagoServicioResponseDto;
import jakarta.mail.MessagingException;
import jakarta.mail.internet.MimeMessage;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.mail.MailException;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.mail.javamail.JavaMailSenderImpl;
import org.springframework.mail.javamail.MimeMessageHelper;
import org.springframework.stereotype.Service;

import java.io.IOException;
import java.net.SocketTimeoutException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.text.NumberFormat;
import java.time.Duration;
import java.time.format.DateTimeFormatter;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Properties;

@Service
@Slf4j
public class TicketEmailService {

    private static final DateTimeFormatter DATE_FMT = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm:ss");
    private static final String BREVO_API_URL = "https://api.brevo.com/v3/smtp/email";
    private static final String RESEND_API_URL = "https://api.resend.com/emails";

    private final ObjectProvider<JavaMailSender> mailSenderProvider;
    private final ObjectMapper objectMapper;
    private final HttpClient httpClient;

    @Value("${spring.mail.username:}")
    private String mailUsername;

    @Value("${spring.mail.password:}")
    private String mailPassword;

    @Value("${spring.mail.port:465}")
    private int mailPort;

    @Value("${gestopago.mail.from:}")
    private String mailFrom;

    @Value("${gestopago.mail.gmail-webhook-url:}")
    private String gmailWebhookUrl;

    @Value("${gestopago.mail.gmail-webhook-secret:}")
    private String gmailWebhookSecret;

    @Value("${gestopago.mail.brevo-api-key:}")
    private String brevoApiKey;

    @Value("${gestopago.mail.resend-api-key:}")
    private String resendApiKey;

    @Autowired
    public TicketEmailService(ObjectProvider<JavaMailSender> mailSenderProvider, ObjectMapper objectMapper) {
        this.mailSenderProvider = mailSenderProvider;
        this.objectMapper = objectMapper != null ? objectMapper : new ObjectMapper();
        this.httpClient = HttpClient.newBuilder()
                .followRedirects(HttpClient.Redirect.NORMAL)
                .connectTimeout(Duration.ofSeconds(10))
                .build();
    }

    public TicketEmailService(ObjectProvider<JavaMailSender> mailSenderProvider) {
        this(mailSenderProvider, new ObjectMapper());
    }

    private boolean hasGmailWebhook() {
        return gmailWebhookUrl != null && !gmailWebhookUrl.isBlank();
    }

    private boolean hasBrevoKey() {
        return brevoApiKey != null && !brevoApiKey.isBlank();
    }

    private boolean hasResendKey() {
        return resendApiKey != null && !resendApiKey.isBlank();
    }

    private boolean hasSmtpConfig() {
        return mailSenderProvider != null
                && mailSenderProvider.getIfAvailable() != null
                && mailUsername != null && !mailUsername.isBlank()
                && mailPassword != null && !mailPassword.isBlank();
    }

    public boolean estaConfigurado() {
        return hasGmailWebhook() || hasBrevoKey() || hasResendKey() || hasSmtpConfig();
    }

    public void enviarTicketAsync(String correoDestino, String nombreTitular, PagoServicioResponseDto ticket) {
        if (correoDestino == null || correoDestino.isBlank() || ticket == null) {
            return;
        }
        if (!estaConfigurado()) {
            log.debug("Envío automático de ticket omitido: no hay proveedor de correo configurado.");
            return;
        }
        Thread thread = new Thread(() -> {
            try {
                enviarCorreoHtml(correoDestino.trim(), nombreTitular, ticket);
                log.info("Ticket de compra {} enviado por correo a {}", ticket.getIdTransaccion(), correoDestino);
            } catch (Exception e) {
                log.warn("No se pudo enviar automáticamente el ticket {} a {}: {}",
                        ticket.getIdTransaccion(), correoDestino, e.getMessage());
            }
        }, "ticket-mail-sender");
        thread.setDaemon(true);
        thread.start();
    }

    public Map<String, Object> enviarTicketSincrono(String correoDestino,
                                                    String nombreTitular,
                                                    PagoServicioResponseDto ticket) {
        if (correoDestino == null || correoDestino.isBlank()) {
            return Map.of(
                    "enviado", false,
                    "correo", "",
                    "mensaje", "No se encontró un correo electrónico asociado a la cuenta."
            );
        }
        if (!estaConfigurado()) {
            return Map.of(
                    "enviado", false,
                    "correo", correoDestino,
                    "mensaje", "Configura GMAIL_WEBHOOK_URL (Apps Script HTTPS) o credenciales SMTP válidas en Render."
            );
        }
        try {
            enviarCorreoHtml(correoDestino.trim(), nombreTitular, ticket);
            return Map.of(
                    "enviado", true,
                    "correo", correoDestino.trim(),
                    "mensaje", "Comprobante enviado correctamente a " + correoDestino.trim()
            );
        } catch (MailException | MessagingException | IOException e) {
            log.warn("Error enviando ticket {} a {}: {}",
                    ticket != null ? ticket.getIdTransaccion() : null, correoDestino, e.getMessage());
            if (esTimeoutSmtpBloqueado(e)) {
                return Map.of(
                        "enviado", false,
                        "correo", correoDestino.trim(),
                        "mensaje", "Render Free bloquea puertos SMTP salientes (" + mailPort + "). Configura GMAIL_WEBHOOK_URL con Google Apps Script (HTTPS 443 desde tu Gmail) para enviar sin bloqueo."
                );
            }
            return Map.of(
                    "enviado", false,
                    "correo", correoDestino.trim(),
                    "mensaje", "No se pudo enviar el correo: " + e.getMessage()
            );
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return Map.of(
                    "enviado", false,
                    "correo", correoDestino.trim(),
                    "mensaje", "Envío interrumpido al contactar al servicio de correo."
            );
        }
    }

    private boolean esTimeoutSmtpBloqueado(Throwable ex) {
        Throwable cur = ex;
        while (cur != null) {
            if (cur instanceof SocketTimeoutException) {
                return true;
            }
            String msg = cur.getMessage();
            if (msg != null && (msg.contains("Connect timed out") || msg.contains("Couldn't connect to host"))) {
                return true;
            }
            cur = cur.getCause();
        }
        return false;
    }

    private void enviarCorreoHtml(String correoDestino, String nombreTitular, PagoServicioResponseDto ticket)
            throws MessagingException, IOException, InterruptedException {
        String subject = "Comprobante Digital GestoPago (" + safeText(ticket.getEstatus()) + ") - "
                + safeText(ticket.getNombreProducto());
        String html = construirHtmlTicket(nombreTitular, ticket);
        String remite = resolverRemitente();

        if (hasGmailWebhook()) {
            enviarViaGmailWebhook(correoDestino, subject, html);
            return;
        }
        if (hasBrevoKey()) {
            enviarViaBrevoApi(remite, correoDestino, nombreTitular, subject, html);
            return;
        }
        if (hasResendKey()) {
            enviarViaResendApi(remite, correoDestino, subject, html);
            return;
        }

        JavaMailSender sender = mailSenderProvider != null ? mailSenderProvider.getIfAvailable() : null;
        if (sender == null) {
            throw new IllegalStateException("JavaMailSender no disponible.");
        }
        sincronizarPropiedadesPuerto(sender);

        MimeMessage message = sender.createMimeMessage();
        MimeMessageHelper helper = new MimeMessageHelper(message, "UTF-8");
        helper.setFrom(remite);
        helper.setTo(correoDestino);
        helper.setSubject(subject);
        helper.setText(html, true);
        sender.send(message);
    }

    private String resolverRemitente() {
        if (mailFrom != null && !mailFrom.isBlank()) {
            return mailFrom.trim();
        }
        if (mailUsername != null && !mailUsername.isBlank()) {
            return mailUsername.trim();
        }
        return "onboarding@resend.dev";
    }

    private void enviarViaGmailWebhook(String correoDestino, String subject, String html)
            throws IOException, InterruptedException {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("secret", gmailWebhookSecret != null ? gmailWebhookSecret.trim() : "");
        body.put("to", correoDestino);
        body.put("subject", subject);
        body.put("html", html);

        HttpRequest req = HttpRequest.newBuilder()
                .uri(URI.create(gmailWebhookUrl.trim()))
                .timeout(Duration.ofSeconds(15))
                .header("content-type", "application/json")
                .header("accept", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString(objectMapper.writeValueAsString(body)))
                .build();

        HttpResponse<String> res = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
        if (res.statusCode() < 200 || res.statusCode() >= 300) {
            throw new IOException("Gmail Apps Script HTTP " + res.statusCode() + ": " + res.body());
        }
        String respBody = res.body() != null ? res.body().trim() : "";
        if (respBody.startsWith("<")) {
            throw new IOException("Google Apps Script devolvió HTML (verifica acceso 'Cualquier persona' y autorización).");
        }
        if (respBody.contains("\"ok\":false") || respBody.contains("\"ok\": false")) {
            throw new IOException("Gmail Apps Script rechazó el envío: " + respBody);
        }
    }

    private void enviarViaBrevoApi(String remite,
                                   String correoDestino,
                                   String nombreTitular,
                                   String subject,
                                   String html) throws IOException, InterruptedException {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("sender", Map.of("name", "GestoPago", "email", remite));
        Map<String, Object> recipient = new LinkedHashMap<>();
        recipient.put("email", correoDestino);
        if (nombreTitular != null && !nombreTitular.isBlank()) {
            recipient.put("name", nombreTitular.trim());
        }
        body.put("to", List.of(recipient));
        body.put("subject", subject);
        body.put("htmlContent", html);

        HttpRequest req = HttpRequest.newBuilder()
                .uri(URI.create(BREVO_API_URL))
                .timeout(Duration.ofSeconds(12))
                .header("accept", "application/json")
                .header("content-type", "application/json")
                .header("api-key", brevoApiKey.trim())
                .POST(HttpRequest.BodyPublishers.ofString(objectMapper.writeValueAsString(body)))
                .build();

        HttpResponse<String> res = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
        if (res.statusCode() < 200 || res.statusCode() >= 300) {
            throw new IOException("Brevo API HTTP " + res.statusCode() + ": " + res.body());
        }
    }

    private void enviarViaResendApi(String remite,
                                    String correoDestino,
                                    String subject,
                                    String html) throws IOException, InterruptedException {
        String fromHeader = remite.contains("<") ? remite : "GestoPago <" + remite + ">";
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("from", fromHeader);
        body.put("to", List.of(correoDestino));
        body.put("subject", subject);
        body.put("html", html);

        HttpRequest req = HttpRequest.newBuilder()
                .uri(URI.create(RESEND_API_URL))
                .timeout(Duration.ofSeconds(12))
                .header("content-type", "application/json")
                .header("Authorization", "Bearer " + resendApiKey.trim())
                .POST(HttpRequest.BodyPublishers.ofString(objectMapper.writeValueAsString(body)))
                .build();

        HttpResponse<String> res = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
        if (res.statusCode() < 200 || res.statusCode() >= 300) {
            throw new IOException("Resend API HTTP " + res.statusCode() + ": " + res.body());
        }
    }

    private void sincronizarPropiedadesPuerto(JavaMailSender sender) {
        if (sender instanceof JavaMailSenderImpl impl) {
            if (mailPassword != null && !mailPassword.isBlank()) {
                impl.setPassword(mailPassword.replaceAll("\\s+", ""));
            }
            Properties props = impl.getJavaMailProperties();
            props.put("mail.smtp.auth", "true");
            if (mailPort == 465) {
                props.put("mail.smtp.ssl.enable", "true");
                props.put("mail.smtp.starttls.enable", "false");
                props.put("mail.smtp.starttls.required", "false");
            } else {
                props.put("mail.smtp.ssl.enable", "false");
                props.put("mail.smtp.starttls.enable", "true");
                props.put("mail.smtp.starttls.required", "true");
            }
        }
    }

    String construirHtmlTicket(String nombreTitular, PagoServicioResponseDto tx) {
        NumberFormat mxn = NumberFormat.getCurrencyInstance(new Locale("es", "MX"));
        String monto = tx.getPrecio() != null ? mxn.format(tx.getPrecio()) : "$0.00";
        String fecha = tx.getFechaTransaccion() != null ? DATE_FMT.format(tx.getFechaTransaccion()) : "N/A";
        String folio = (tx.getFolioProveedor() != null && !tx.getFolioProveedor().isBlank())
                ? tx.getFolioProveedor()
                : safeText(tx.getRandomString());
        boolean rechazada = "RECHAZADA".equalsIgnoreCase(tx.getEstatus());
        String statusColor = rechazada ? "#fca5a5" : "#6ee7b7";
        String statusLabel = rechazada
                ? "Operación RECHAZADA (no se descontó saldo)"
                : "Operación " + safeText(tx.getEstatus());
        String upcRow = (tx.getUpc() != null && !tx.getUpc().isBlank())
                ? filaHtml("UPC", escapeHtml(tx.getUpc()))
                : "";
        String pinRow = (tx.getPinDigital() != null && !tx.getPinDigital().isBlank())
                ? filaHtml("PIN digital", escapeHtml(tx.getPinDigital()))
                : "";
        String titularRow = (nombreTitular != null && !nombreTitular.isBlank())
                ? filaHtml("Titular", escapeHtml(nombreTitular))
                : "";
        String fechaRow = filaHtml("Fecha y hora", escapeHtml(fecha));
        String codigoRow = rechazada
                ? filaHtml("Código proveedor", escapeHtml(safeText(tx.getCodigoProveedor())))
                : "";
        String motivoResumen = resumirMotivoRechazo(tx.getMensajeProveedor());
        String motivoRow = rechazada && !motivoResumen.isBlank()
                ? filaHtml("Motivo del proveedor", escapeHtml(motivoResumen))
                : "";
        String leyendaBlock = (tx.getLeyendaCanje() != null && !tx.getLeyendaCanje().isBlank())
                ? "<div style=\"margin-top:16px;padding:12px 14px;background:#f8fafc;border:1px solid #e2e8f0;border-radius:12px;font-size:12px;line-height:1.5;color:#475569;\">"
                  + "<div style=\"font-size:10px;font-weight:700;text-transform:uppercase;letter-spacing:0.06em;color:#64748b;margin-bottom:4px;\">Información del servicio</div>"
                  + escapeHtml(tx.getLeyendaCanje().trim())
                  + "</div>"
                : "";

        return """
                <!doctype html>
                <html lang="es">
                <body style="margin:0;padding:24px;background:#f8fafc;font-family:Arial,Helvetica,sans-serif;color:#0f172a;">
                  <div style="max-width:460px;margin:0 auto;background:#ffffff;border:1px solid #e2e8f0;border-radius:16px;overflow:hidden;">
                    <div style="background:#0b1120;color:#ffffff;padding:22px 24px;">
                      <div style="font-size:12px;color:#cbd5e1;font-weight:700;">GestoPago • Comprobante Digital</div>
                      <div style="font-size:28px;font-weight:800;margin-top:8px;">%s</div>
                      <div style="font-size:13px;color:%s;margin-top:4px;font-weight:700;">%s</div>
                      <div style="font-size:11px;color:#94a3b8;margin-top:6px;">%s</div>
                    </div>
                    <div style="padding:20px 24px;">
                      <table style="width:100%%;border-collapse:collapse;font-size:13px;">
                        %s
                        %s
                        %s
                        %s
                        %s
                        %s
                        %s
                        %s
                        %s
                        %s
                        %s
                        %s
                      </table>
                      %s
                    </div>
                  </div>
                </body>
                </html>
                """.formatted(
                escapeHtml(monto),
                statusColor,
                escapeHtml(statusLabel),
                escapeHtml(fecha),
                titularRow,
                fechaRow,
                filaHtml("Servicio", escapeHtml(safeText(tx.getNombreServicio()))),
                filaHtml("Producto", escapeHtml(safeText(tx.getNombreProducto()))),
                filaHtml("Cuenta origen", escapeHtml(safeText(tx.getNumCuenta()))),
                filaHtml("Número / Referencia", escapeHtml(safeText(tx.getTelefonoReferencia()))),
                filaHtml("Folio proveedor", escapeHtml(folio)),
                filaHtml("No. Autorización", escapeHtml(safeText(tx.getAutorizacionProveedor()))),
                codigoRow,
                motivoRow,
                upcRow,
                pinRow,
                leyendaBlock
        );
    }

    private String resumirMotivoRechazo(String raw) {
        if (raw == null || raw.isBlank()) {
            return "Operación rechazada por el proveedor.";
        }
        String lower = raw.toLowerCase(Locale.ROOT);
        if (lower.contains("validips") || lower.contains("isvalid=false") || lower.contains("validationcompleted=false")) {
            return "Validación de origen / IP no autorizada en GestoPago.";
        }
        return raw.trim();
    }

    private String filaHtml(String label, String value) {
        return "<tr>"
                + "<td style=\"padding:7px 0;color:#64748b;border-bottom:1px solid #f1f5f9;\">" + label + "</td>"
                + "<td style=\"padding:7px 0;text-align:right;font-weight:700;font-family:monospace;color:#0f172a;border-bottom:1px solid #f1f5f9;\">"
                + value + "</td>"
                + "</tr>";
    }

    private String safeText(String val) {
        return (val == null || val.isBlank()) ? "N/A" : val.trim();
    }

    private String escapeHtml(String input) {
        if (input == null) {
            return "";
        }
        return input.replace("&", "&amp;")
                .replace("<", "&lt;")
                .replace(">", "&gt;")
                .replace("\"", "&quot;")
                .replace("'", "&#39;");
    }
}
