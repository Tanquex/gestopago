package com.proyecto.servicios.service;

import com.proyecto.servicios.model.cliente.PagoServicioResponseDto;
import jakarta.mail.MessagingException;
import jakarta.mail.internet.MimeMessage;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.mail.MailException;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.mail.javamail.JavaMailSenderImpl;
import org.springframework.mail.javamail.MimeMessageHelper;
import org.springframework.stereotype.Service;

import java.text.NumberFormat;
import java.time.format.DateTimeFormatter;
import java.util.Locale;
import java.util.Map;
import java.util.Properties;

@Service
@Slf4j
public class TicketEmailService {

    private static final DateTimeFormatter DATE_FMT = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm:ss");

    private final ObjectProvider<JavaMailSender> mailSenderProvider;

    @Value("${spring.mail.username:}")
    private String mailUsername;

    @Value("${spring.mail.password:}")
    private String mailPassword;

    @Value("${spring.mail.port:465}")
    private int mailPort;

    @Value("${gestopago.mail.from:}")
    private String mailFrom;

    public TicketEmailService(ObjectProvider<JavaMailSender> mailSenderProvider) {
        this.mailSenderProvider = mailSenderProvider;
    }

    public boolean estaConfigurado() {
        return mailSenderProvider.getIfAvailable() != null
                && mailUsername != null && !mailUsername.isBlank()
                && mailPassword != null && !mailPassword.isBlank();
    }

    public void enviarTicketAsync(String correoDestino, String nombreTitular, PagoServicioResponseDto ticket) {
        if (correoDestino == null || correoDestino.isBlank() || ticket == null) {
            return;
        }
        if (!estaConfigurado()) {
            log.debug("Envío automático de ticket omitido: MAIL_USERNAME / MAIL_PASSWORD no configurados.");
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
                    "mensaje", "El servidor SMTP aún no tiene MAIL_USERNAME / MAIL_PASSWORD configurados en Render."
            );
        }
        try {
            enviarCorreoHtml(correoDestino.trim(), nombreTitular, ticket);
            return Map.of(
                    "enviado", true,
                    "correo", correoDestino.trim(),
                    "mensaje", "Comprobante enviado correctamente a " + correoDestino.trim()
            );
        } catch (MailException | MessagingException e) {
            log.warn("Error SMTP enviando ticket {} a {}: {}",
                    ticket != null ? ticket.getIdTransaccion() : null, correoDestino, e.getMessage());
            return Map.of(
                    "enviado", false,
                    "correo", correoDestino.trim(),
                    "mensaje", "No se pudo enviar el correo vía SMTP (puerto " + mailPort + "): " + e.getMessage()
            );
        }
    }

    private void enviarCorreoHtml(String correoDestino, String nombreTitular, PagoServicioResponseDto ticket)
            throws MessagingException {
        JavaMailSender sender = mailSenderProvider.getIfAvailable();
        if (sender == null) {
            throw new IllegalStateException("JavaMailSender no disponible.");
        }
        sincronizarPropiedadesPuerto(sender);

        MimeMessage message = sender.createMimeMessage();
        MimeMessageHelper helper = new MimeMessageHelper(message, "UTF-8");
        String remite = (mailFrom != null && !mailFrom.isBlank()) ? mailFrom.trim() : mailUsername.trim();
        helper.setFrom(remite);
        helper.setTo(correoDestino);
        helper.setSubject("Comprobante Digital GestoPago (" + safeText(ticket.getEstatus()) + ") - "
                + safeText(ticket.getNombreProducto()));
        helper.setText(construirHtmlTicket(nombreTitular, ticket), true);
        sender.send(message);
    }

    private void sincronizarPropiedadesPuerto(JavaMailSender sender) {
        if (sender instanceof JavaMailSenderImpl impl) {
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

    private String construirHtmlTicket(String nombreTitular, PagoServicioResponseDto tx) {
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
        String codigoRow = rechazada
                ? filaHtml("Código proveedor", escapeHtml(safeText(tx.getCodigoProveedor())))
                : "";
        String motivoRow = rechazada && tx.getMensajeProveedor() != null && !tx.getMensajeProveedor().isBlank()
                ? filaHtml("Motivo del proveedor", escapeHtml(tx.getMensajeProveedor().trim()))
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
                      </table>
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
                filaHtml("Servicio", escapeHtml(safeText(tx.getNombreServicio()))),
                filaHtml("Producto", escapeHtml(safeText(tx.getNombreProducto()))),
                filaHtml("Cuenta origen", escapeHtml(safeText(tx.getNumCuenta()))),
                filaHtml("Número / Referencia", escapeHtml(safeText(tx.getTelefonoReferencia()))),
                filaHtml("Folio proveedor", escapeHtml(folio)),
                filaHtml("No. Autorización", escapeHtml(safeText(tx.getAutorizacionProveedor()))),
                codigoRow,
                motivoRow,
                upcRow,
                pinRow
        );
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
