package com.proyecto.servicios.util;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.nio.ByteBuffer;
import java.security.SecureRandom;
import java.time.Instant;
import java.util.Locale;

/**
 * Implementación RFC 6238 (TOTP - Time-Based One-Time Password) compatible con Google Authenticator y Authy.
 */
public final class TotpUtil {

    private static final String BASE32_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
    private static final int TIME_STEP_SECONDS = 30;
    private static final int DIGITS = 6;
    private static final SecureRandom SECURE_RANDOM = new SecureRandom();

    private TotpUtil() {
    }

    public static String generateSecret() {
        StringBuilder sb = new StringBuilder(16);
        for (int i = 0; i < 16; i++) {
            sb.append(BASE32_ALPHABET.charAt(SECURE_RANDOM.nextInt(BASE32_ALPHABET.length())));
        }
        return sb.toString();
    }

    public static String generateCurrentCode(String base32Secret) {
        long timeStep = Instant.now().getEpochSecond() / TIME_STEP_SECONDS;
        return generateCodeForStep(base32Secret, timeStep);
    }

    public static boolean verifyCode(String base32Secret, String candidateCode) {
        if (base32Secret == null || base32Secret.isBlank() || candidateCode == null) {
            return false;
        }
        String sanitized = candidateCode.trim();
        if (!sanitized.matches("\\d{6}")) {
            return false;
        }
        long currentStep = Instant.now().getEpochSecond() / TIME_STEP_SECONDS;
        for (long offset = -1; offset <= 1; offset++) {
            if (generateCodeForStep(base32Secret, currentStep + offset).equals(sanitized)) {
                return true;
            }
        }
        return false;
    }

    public static String buildOtpAuthUri(String issuer, String accountEmail, String base32Secret) {
        return String.format("otpauth://totp/%s:%s?secret=%s&issuer=%s&digits=6&period=30",
                issuer, accountEmail, base32Secret, issuer);
    }

    static String generateCodeForStep(String base32Secret, long timeStep) {
        try {
            byte[] key = decodeBase32(base32Secret);
            byte[] data = ByteBuffer.allocate(8).putLong(timeStep).array();
            Mac mac = Mac.getInstance("HmacSHA1");
            mac.init(new SecretKeySpec(key, "HmacSHA1"));
            byte[] hash = mac.doFinal(data);

            int offset = hash[hash.length - 1] & 0x0F;
            int binary = ((hash[offset] & 0x7F) << 24)
                    | ((hash[offset + 1] & 0xFF) << 16)
                    | ((hash[offset + 2] & 0xFF) << 8)
                    | (hash[offset + 3] & 0xFF);
            int otp = binary % (int) Math.pow(10, DIGITS);
            return String.format(Locale.ROOT, "%06d", otp);
        } catch (Exception e) {
            throw new IllegalStateException("Error al calcular código TOTP", e);
        }
    }

    private static byte[] decodeBase32(String input) {
        String normalized = input.trim().toUpperCase(Locale.ROOT).replaceAll("[=\\s]", "");
        int byteCount = (normalized.length() * 5) / 8;
        byte[] result = new byte[byteCount];
        int buffer = 0;
        int bitsLeft = 0;
        int index = 0;
        for (int i = 0; i < normalized.length(); i++) {
            int val = BASE32_ALPHABET.indexOf(normalized.charAt(i));
            if (val < 0) {
                throw new IllegalArgumentException("Carácter Base32 inválido en secreto TOTP");
            }
            buffer = (buffer << 5) | val;
            bitsLeft += 5;
            if (bitsLeft >= 8) {
                result[index++] = (byte) ((buffer >> (bitsLeft - 8)) & 0xFF);
                bitsLeft -= 8;
            }
        }
        return result;
    }
}
