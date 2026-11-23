package com.proyecto.servicios.util;

import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Component;

import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.IvParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.util.Arrays;
import java.util.Base64;

@Component
@Slf4j
public class AesEncryptionUtil {

    private static final String ALGORITMO = "AES";
    private static final String TRANSFORMACION_GCM = "AES/GCM/NoPadding";
    private static final String TRANSFORMACION_CBC = "AES/CBC/PKCS5Padding";
    private static final int LONGITUD_CLAVE_BYTES = 16;
    private static final int LONGITUD_IV_BYTES = 12;
    private static final int LONGITUD_TAG_BITS = 128;
    private final SecureRandom secureRandom = new SecureRandom();

    public String cifrar(String textoPlano, String claveSecreta) {
        if (textoPlano == null || textoPlano.isBlank()) {
            return "";
        }
        try {
            byte[] iv = new byte[LONGITUD_IV_BYTES];
            secureRandom.nextBytes(iv);
            GCMParameterSpec spec = new GCMParameterSpec(LONGITUD_TAG_BITS, iv);

            Cipher cipher = Cipher.getInstance(TRANSFORMACION_GCM);
            cipher.init(Cipher.ENCRYPT_MODE, generarSecretKey(claveSecreta), spec);
            byte[] bytesCifrados = cipher.doFinal(textoPlano.getBytes(StandardCharsets.UTF_8));

            byte[] resultado = new byte[iv.length + bytesCifrados.length];
            System.arraycopy(iv, 0, resultado, 0, iv.length);
            System.arraycopy(bytesCifrados, 0, resultado, iv.length, bytesCifrados.length);

            return Base64.getEncoder().encodeToString(resultado);
        } catch (IllegalStateException e) {
            throw e;
        } catch (Exception e) {
            log.error("Error al cifrar información con AES-GCM", e);
            throw new IllegalStateException("Error interno al firmar la transacción mediante AES", e);
        }
    }

    public String descifrar(String textoCifrado, String claveSecreta) {
        if (textoCifrado == null || textoCifrado.isBlank()) {
            return "";
        }
        try {
            byte[] bytesTotales = Base64.getDecoder().decode(textoCifrado);
            if (bytesTotales.length < LONGITUD_IV_BYTES) {
                throw new IllegalArgumentException("Payload cifrado inválido: longitud insuficiente para IV");
            }

            byte[] iv = Arrays.copyOfRange(bytesTotales, 0, LONGITUD_IV_BYTES);
            byte[] bytesCifrados = Arrays.copyOfRange(bytesTotales, LONGITUD_IV_BYTES, bytesTotales.length);
            GCMParameterSpec spec = new GCMParameterSpec(LONGITUD_TAG_BITS, iv);

            Cipher cipher = Cipher.getInstance(TRANSFORMACION_GCM);
            cipher.init(Cipher.DECRYPT_MODE, generarSecretKey(claveSecreta), spec);
            byte[] bytesOriginales = cipher.doFinal(bytesCifrados);
            return new String(bytesOriginales, StandardCharsets.UTF_8);
        } catch (IllegalStateException e) {
            throw e;
        } catch (Exception e) {
            log.error("Error al descifrar información con AES-GCM", e);
            throw new IllegalStateException("Error interno al descifrar la transacción mediante AES", e);
        }
    }

    /**
     * Cifrado oficial de PuntoRed / GestoPago en código: AES-256-CBC con PKCS5Padding,
     * llave de 32 bytes en Base64 e IV de 16 bytes en Base64.
     */
    public String cifrarGestoPagoCbc(String textoPlano, String base64SecretKey, String base64Iv) {
        if (textoPlano == null || textoPlano.isBlank()) {
            return "";
        }
        validarParametrosCbc(base64SecretKey, base64Iv);
        try {
            byte[] keyBytes = Base64.getDecoder().decode(base64SecretKey.trim());
            byte[] ivBytes = Base64.getDecoder().decode(base64Iv.trim());
            Cipher cipher = Cipher.getInstance(TRANSFORMACION_CBC);
            cipher.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(keyBytes, ALGORITMO), new IvParameterSpec(ivBytes));
            byte[] encrypted = cipher.doFinal(textoPlano.getBytes(StandardCharsets.UTF_8));
            return Base64.getEncoder().encodeToString(encrypted);
        } catch (Exception e) {
            log.error("Error al cifrar payload GestoPago AES-256-CBC");
            throw new IllegalStateException("Error interno al cifrar payload AES-256-CBC", e);
        }
    }

    /**
     * Descifrado oficial AES-256-CBC para payloads cifrados en código por Flutter, Web o GestoPago.
     */
    public String descifrarGestoPagoCbc(String textoCifradoBase64, String base64SecretKey, String base64Iv) {
        if (textoCifradoBase64 == null || textoCifradoBase64.isBlank()) {
            return "";
        }
        validarParametrosCbc(base64SecretKey, base64Iv);
        try {
            byte[] keyBytes = Base64.getDecoder().decode(base64SecretKey.trim());
            byte[] ivBytes = Base64.getDecoder().decode(base64Iv.trim());
            byte[] encryptedBytes = Base64.getDecoder().decode(textoCifradoBase64.trim());
            Cipher cipher = Cipher.getInstance(TRANSFORMACION_CBC);
            cipher.init(Cipher.DECRYPT_MODE, new SecretKeySpec(keyBytes, ALGORITMO), new IvParameterSpec(ivBytes));
            byte[] decrypted = cipher.doFinal(encryptedBytes);
            return new String(decrypted, StandardCharsets.UTF_8);
        } catch (Exception e) {
            log.error("Error al descifrar payload AES-256-CBC");
            throw new IllegalStateException("Payload cifrado inválido o corrupto", e);
        }
    }

    private void validarParametrosCbc(String base64SecretKey, String base64Iv) {
        if (base64SecretKey == null || base64SecretKey.isBlank() || base64Iv == null || base64Iv.isBlank()) {
            throw new IllegalStateException("La clave AES y el IV son obligatorios para AES-256-CBC");
        }
    }

    private SecretKeySpec generarSecretKey(String clave) {
        if (clave == null || clave.isBlank()) {
            throw new IllegalStateException("La clave AES no está configurada (variable de entorno GESTOPAGO_AES_KEY)");
        }
        byte[] keyBytes = Arrays.copyOf(clave.getBytes(StandardCharsets.UTF_8), LONGITUD_CLAVE_BYTES);
        return new SecretKeySpec(keyBytes, ALGORITMO);
    }
}
