package com.proyecto.servicios.security.jwt;

import lombok.Getter;

/**
 * Excepción especializada para fallos de validación criptográfica o de políticas de sesión en tokens JWT.
 */
@Getter
public class TokenValidationException extends RuntimeException {

    private final String errorCode;

    public TokenValidationException(String message) {
        super(message);
        this.errorCode = "INVALID_TOKEN";
    }

    public TokenValidationException(String errorCode, String message) {
        super(message);
        this.errorCode = errorCode;
    }

    public TokenValidationException(String errorCode, String message, Throwable cause) {
        super(message, cause);
        this.errorCode = errorCode;
    }
}
