package com.proyecto.servicios.util;

import com.proyecto.servicios.exception.CredencialesInvalidasException;
import org.springframework.security.crypto.password.PasswordEncoder;

/**
 * Utilidad de verificación biométrica real para Face ID.
 * <ul>
 *   <li>Web / Cámara neuronal: descriptores faciales 128-D (prefix {@code VEC128:}) almacenados
 *       cifrados con AES-256-CBC ({@code ENC_VEC128:}) y comparados por distancia euclidiana
 *       ({@code <= 0.50}) y similitud coseno ({@code >= 0.90}).</li>
 *   <li>Móvil nativo (KeyStore/Keychain + local_auth): llaves criptográficas de 256 bits
 *       (prefix {@code HWBIO:}) protegidas con BCrypt.</li>
 * </ul>
 */
public final class FaceBiometricMatcher {

    public static final String PREFIX_VEC128 = "VEC128:";
    public static final String PREFIX_ENC_VEC128 = "ENC_VEC128:";
    public static final String PREFIX_HWBIO = "HWBIO:";

    private static final int VECTOR_DIMENSIONS = 128;
    private static final double MAX_EUCLIDEAN_DISTANCE = 0.50d;
    private static final double MIN_COSINE_SIMILARITY = 0.90d;
    private static final double MIN_L2_NORM = 0.1d;

    private FaceBiometricMatcher() {
    }

    public static boolean isValidRawTemplate(String raw) {
        if (raw == null || raw.isBlank()) {
            return false;
        }
        String trimmed = raw.trim();
        if (trimmed.startsWith(PREFIX_VEC128)) {
            return parseVector128(trimmed) != null;
        }
        if (trimmed.startsWith(PREFIX_HWBIO)) {
            String hex = trimmed.substring(PREFIX_HWBIO.length()).trim();
            return hex.matches("^[0-9a-fA-F]{64}$");
        }
        return false;
    }

    public static String encodeForStorage(String raw,
                                          AesEncryptionUtil aesUtil,
                                          String aesSecretKey,
                                          String aesIv,
                                          PasswordEncoder passwordEncoder) {
        if (!isValidRawTemplate(raw)) {
            throw new CredencialesInvalidasException(
                    "Plantilla biométrica Face ID inválida. Se requiere descriptor facial 128-D real o llave biométrica de dispositivo.");
        }
        String trimmed = raw.trim();
        if (trimmed.startsWith(PREFIX_VEC128)) {
            String cipher = aesUtil.cifrarGestoPagoCbc(trimmed, aesSecretKey, aesIv);
            return PREFIX_ENC_VEC128 + cipher;
        }
        return passwordEncoder.encode(trimmed);
    }

    public static boolean isWebFaceTemplate(String raw) {
        return raw != null && raw.trim().startsWith(PREFIX_VEC128);
    }

    public static boolean isStoredWebFaceTemplate(String stored) {
        return stored != null && stored.startsWith(PREFIX_ENC_VEC128);
    }

    public static boolean isMobileHardwareTemplate(String raw) {
        return raw != null && raw.trim().startsWith(PREFIX_HWBIO);
    }

    public static boolean matchesUserTemplates(String candidateRaw,
                                               String webFaceTemplate,
                                               String mobileBiometricTemplate,
                                               AesEncryptionUtil aesUtil,
                                               String aesSecretKey,
                                               String aesIv,
                                               PasswordEncoder passwordEncoder) {
        if (candidateRaw == null || candidateRaw.isBlank()) {
            return false;
        }
        if (isWebFaceTemplate(candidateRaw)) {
            return matches(candidateRaw, webFaceTemplate, aesUtil, aesSecretKey, aesIv, passwordEncoder);
        }
        if (isMobileHardwareTemplate(candidateRaw)) {
            if (mobileBiometricTemplate != null && !mobileBiometricTemplate.isBlank()) {
                return matches(candidateRaw, mobileBiometricTemplate, aesUtil, aesSecretKey, aesIv, passwordEncoder);
            }
            if (webFaceTemplate != null && !isStoredWebFaceTemplate(webFaceTemplate)) {
                return matches(candidateRaw, webFaceTemplate, aesUtil, aesSecretKey, aesIv, passwordEncoder);
            }
            return false;
        }
        return false;
    }

    public static boolean matches(String candidateRaw,
                                  String storedTemplate,
                                  AesEncryptionUtil aesUtil,
                                  String aesSecretKey,
                                  String aesIv,
                                  PasswordEncoder passwordEncoder) {
        if (candidateRaw == null || candidateRaw.isBlank()
                || storedTemplate == null || storedTemplate.isBlank()) {
            return false;
        }
        String candidate = candidateRaw.trim();
        if (storedTemplate.startsWith(PREFIX_ENC_VEC128)) {
            if (!candidate.startsWith(PREFIX_VEC128)) {
                return false;
            }
            double[] candVec = parseVector128(candidate);
            if (candVec == null) {
                return false;
            }
            try {
                String decrypted = aesUtil.descifrarGestoPagoCbc(
                        storedTemplate.substring(PREFIX_ENC_VEC128.length()), aesSecretKey, aesIv);
                double[] storedVec = parseVector128(decrypted);
                if (storedVec == null) {
                    return false;
                }
                double distance = euclideanDistance(candVec, storedVec);
                double cosine = cosineSimilarity(candVec, storedVec);
                return distance <= MAX_EUCLIDEAN_DISTANCE && cosine >= MIN_COSINE_SIMILARITY;
            } catch (Exception e) {
                return false;
            }
        }
        if (candidate.startsWith(PREFIX_HWBIO)) {
            return isValidRawTemplate(candidate) && passwordEncoder.matches(candidate, storedTemplate);
        }
        return false;
    }

    public static double[] parseVector128(String raw) {
        if (raw == null || !raw.startsWith(PREFIX_VEC128)) {
            return null;
        }
        String body = raw.substring(PREFIX_VEC128.length()).trim();
        String[] parts = body.split(",");
        if (parts.length != VECTOR_DIMENSIONS) {
            return null;
        }
        double[] vector = new double[VECTOR_DIMENSIONS];
        double normSq = 0.0d;
        for (int i = 0; i < VECTOR_DIMENSIONS; i++) {
            try {
                double val = Double.parseDouble(parts[i].trim());
                if (!Double.isFinite(val)) {
                    return null;
                }
                vector[i] = val;
                normSq += val * val;
            } catch (NumberFormatException e) {
                return null;
            }
        }
        return Math.sqrt(normSq) >= MIN_L2_NORM ? vector : null;
    }

    public static double euclideanDistance(double[] a, double[] b) {
        double sum = 0.0d;
        for (int i = 0; i < a.length; i++) {
            double diff = a[i] - b[i];
            sum += diff * diff;
        }
        return Math.sqrt(sum);
    }

    public static double cosineSimilarity(double[] a, double[] b) {
        double dot = 0.0d;
        double normA = 0.0d;
        double normB = 0.0d;
        for (int i = 0; i < a.length; i++) {
            dot += a[i] * b[i];
            normA += a[i] * a[i];
            normB += b[i] * b[i];
        }
        double denom = Math.sqrt(normA) * Math.sqrt(normB);
        return denom > 0.0d ? dot / denom : 0.0d;
    }
}
