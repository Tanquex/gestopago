package com.proyecto.servicios.util;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.*;

class AesEncryptionUtilTest {

    private AesEncryptionUtil aesUtil;
    private final String secretKey = "MiClaveSecretaGP";

    @BeforeEach
    void setUp() {
        aesUtil = new AesEncryptionUtil();
    }

    @Test
    @DisplayName("Debe cifrar y descifrar un texto correctamente con AES-GCM")
    void testCifrarYDescifrar() {
        String textoOriginal = "{\"idProducto\":200,\"monto\":100.00,\"telefono\":\"5512345678\"}";

        String cifradoBase64 = aesUtil.cifrar(textoOriginal, secretKey);
        assertNotNull(cifradoBase64);
        assertFalse(cifradoBase64.isBlank());
        assertNotEquals(textoOriginal, cifradoBase64);

        String descifrado = aesUtil.descifrar(cifradoBase64, secretKey);
        assertEquals(textoOriginal, descifrado);
    }

    @Test
    @DisplayName("Debe cifrar y descifrar con AES-256-CBC oficial de PuntoRed / GestoPago")
    void testCifrarYDescifrarPuntoRedCbc() {
        String keyBase64 = "HPo7OLqB4Fkk4E2yGOtwqw8H5fHR9kNx67OR4g4UdlA=";
        String ivBase64 = "p5ldmBPdd/9pjC0bDC/nSg==";
        String payload = "{\"idProducto\":582,\"idServicio\":133,\"telefono\":\"5555555551\"}";

        String cifrado = aesUtil.cifrarGestoPagoCbc(payload, keyBase64, ivBase64);
        assertNotNull(cifrado);
        assertNotEquals(payload, cifrado);

        String descifrado = aesUtil.descifrarGestoPagoCbc(cifrado, keyBase64, ivBase64);
        assertEquals(payload, descifrado);
    }

    @Test
    @DisplayName("Debe manejar cadenas vacías o nulas sin lanzar excepciones no controladas")
    void testManejoCadenasVacias() {
        assertEquals("", aesUtil.cifrar("", secretKey));
        assertEquals("", aesUtil.cifrar(null, secretKey));
        assertEquals("", aesUtil.descifrar("", secretKey));
        assertEquals("", aesUtil.descifrar(null, secretKey));
    }

    @Test
    @DisplayName("Sin clave configurada debe fallar en lugar de usar una clave por defecto")
    void testSinClaveFalla() {
        assertThrows(IllegalStateException.class, () -> aesUtil.cifrar("dato", ""));
        assertThrows(IllegalStateException.class, () -> aesUtil.cifrar("dato", null));
        assertThrows(IllegalStateException.class, () -> aesUtil.cifrarGestoPagoCbc("dato", "", ""));
    }

    @Test
    @DisplayName("Descifrado con payload corrupto o clave incorrecta")
    void testDescifradoInvalido() {
        assertThrows(IllegalStateException.class, () -> aesUtil.descifrar("corto", secretKey));
        assertThrows(IllegalStateException.class, () -> aesUtil.descifrar("Y29ydG8=", secretKey));
        assertThrows(IllegalStateException.class, () -> aesUtil.descifrar("dGVzdA==", ""));
    }
}
