package com.proyecto.servicios.util;

import com.proyecto.servicios.exception.CredencialesInvalidasException;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;

import static org.junit.jupiter.api.Assertions.*;

class FaceBiometricMatcherTest {

    private static final String AES_KEY = "HPo7OLqB4Fkk4E2yGOtwqw8H5fHR9kNx67OR4g4UdlA=";
    private static final String AES_IV = "p5ldmBPdd/9pjC0bDC/nSg==";

    private final AesEncryptionUtil aesUtil = new AesEncryptionUtil();
    private final PasswordEncoder passwordEncoder = new BCryptPasswordEncoder();

    private String buildVector(double base, double noise) {
        StringBuilder sb = new StringBuilder(FaceBiometricMatcher.PREFIX_VEC128);
        for (int i = 0; i < 128; i++) {
            if (i > 0) sb.append(',');
            double val = (i % 2 == 0 ? base : -base * 0.5) + ((i % 5) * noise);
            sb.append(String.format(java.util.Locale.ROOT, "%.5f", val));
        }
        return sb.toString();
    }

    private String buildOrthogonalVector() {
        StringBuilder sb = new StringBuilder(FaceBiometricMatcher.PREFIX_VEC128);
        for (int i = 0; i < 128; i++) {
            if (i > 0) sb.append(',');
            double val = i % 2 == 0 ? -0.18 : 0.25;
            sb.append(String.format(java.util.Locale.ROOT, "%.5f", val));
        }
        return sb.toString();
    }

    @Test
    @DisplayName("Vector 128-D del mismo rostro cifra en ENC_VEC128, acepta ruido leve y rechaza otro rostro")
    void vector128RealMatching() {
        String enrolled = buildVector(0.15, 0.002);
        String samePersonSlightlyMoved = buildVector(0.15, 0.005);
        String differentPerson = buildOrthogonalVector();

        String stored = FaceBiometricMatcher.encodeForStorage(enrolled, aesUtil, AES_KEY, AES_IV, passwordEncoder);
        assertTrue(stored.startsWith(FaceBiometricMatcher.PREFIX_ENC_VEC128));

        assertTrue(FaceBiometricMatcher.matches(samePersonSlightlyMoved, stored, aesUtil, AES_KEY, AES_IV, passwordEncoder));
        assertFalse(FaceBiometricMatcher.matches(differentPerson, stored, aesUtil, AES_KEY, AES_IV, passwordEncoder));
    }

    @Test
    @DisplayName("Llave hardware biométrica HWBIO valida correctamente y rechaza hashes predecibles")
    void hwBioAndInvalidTemplates() {
        String hwKey = "HWBIO:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";
        String stored = FaceBiometricMatcher.encodeForStorage(hwKey, aesUtil, AES_KEY, AES_IV, passwordEncoder);

        assertTrue(FaceBiometricMatcher.matches(hwKey, stored, aesUtil, AES_KEY, AES_IV, passwordEncoder));
        assertFalse(FaceBiometricMatcher.matches("HWBIO:ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
                stored, aesUtil, AES_KEY, AES_IV, passwordEncoder));

        assertThrows(CredencialesInvalidasException.class, () ->
                FaceBiometricMatcher.encodeForStorage("FACEID-fake-email-hash", aesUtil, AES_KEY, AES_IV, passwordEncoder));
    }
}
