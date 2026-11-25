package com.proyecto.servicios.util;

import com.proyecto.servicios.exception.ValidacionNegocioException;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.*;

class XssSanitizerTest {

    @Test
    @DisplayName("Bloquea payloads XSS clásicos en entradas de usuario")
    void bloqueaXss() {
        assertTrue(XssSanitizer.containsXss("<script>alert(1)</script>"));
        assertTrue(XssSanitizer.containsXss("<img src=x onerror=alert(1)>"));
        assertTrue(XssSanitizer.containsXss("javascript:alert(document.cookie)"));
        assertTrue(XssSanitizer.containsXss("<svg onload=fetch('https://evil.com')>"));
        assertTrue(XssSanitizer.containsXss("Juan onload=alert(1)"));

        assertThrows(ValidacionNegocioException.class,
                () -> XssSanitizer.validarSinXss("<script>alert(1)</script>", "nombre"));
    }

    @Test
    @DisplayName("Acepta nombres reales mexicanos con acentos y ñ")
    void aceptaTextoValido() {
        assertFalse(XssSanitizer.containsXss("José María Peña Núñez"));
        assertEquals("José María Peña Núñez",
                XssSanitizer.validarSinXss("  José María Peña Núñez  ", "nombre"));
    }
}
