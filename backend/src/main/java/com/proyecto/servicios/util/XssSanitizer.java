package com.proyecto.servicios.util;

import com.proyecto.servicios.exception.ValidacionNegocioException;

import java.util.List;
import java.util.regex.Pattern;

/**
 * Protección estricta en servidor contra inyección XSS y etiquetas HTML/JavaScript maliciosas.
 */
public final class XssSanitizer {

    private static final List<Pattern> XSS_PATTERNS = List.of(
            Pattern.compile("<\\s*/?\\s*(script|iframe|object|embed|svg|img|body|style|link|meta|form|input|button)", Pattern.CASE_INSENSITIVE),
            Pattern.compile("javascript\\s*:", Pattern.CASE_INSENSITIVE),
            Pattern.compile("vbscript\\s*:", Pattern.CASE_INSENSITIVE),
            Pattern.compile("data\\s*:\\s*text/html", Pattern.CASE_INSENSITIVE),
            Pattern.compile("\\bon[a-z]{2,}\\s*=", Pattern.CASE_INSENSITIVE),
            Pattern.compile("expression\\s*\\(", Pattern.CASE_INSENSITIVE),
            Pattern.compile("[<>]")
    );

    private XssSanitizer() {
    }

    public static boolean containsXss(String value) {
        if (value == null || value.isBlank()) {
            return false;
        }
        for (Pattern pattern : XSS_PATTERNS) {
            if (pattern.matcher(value).find()) {
                return true;
            }
        }
        return false;
    }

    public static String validarSinXss(String value, String fieldLabel) {
        if (value == null) {
            return null;
        }
        if (containsXss(value)) {
            throw new ValidacionNegocioException(
                    "Contenido no permitido detectado en '" + fieldLabel + "' (caracteres o etiquetas HTML/XSS bloqueadas).");
        }
        return value.trim();
    }
}
