package com.proyecto.servicios.security.jwt;

import lombok.Getter;
import lombok.Setter;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

/**
 * Propiedades centralizadas para validación de tokens JWT (Keycloak / RS256), sesión única y anti-replay.
 */
@Component
@ConfigurationProperties(prefix = "security.jwt")
@Getter
@Setter
public class JwtSecurityProperties {

    private String issuer = "https://gestopago-auth.internal/realms/gestopago";
    private String jwkSetUri = "";
    private String audience = "gestopago-ecosystem";
    private long expirationSeconds = 3600L;
    private long preAuthExpirationSeconds = 300L;
    private long leewaySeconds = 5L;
    private String authoritiesClaim = "roles";
    private boolean enforceSingleSession = true;
    private boolean requireTwoFactor = true;
    private long antiReplayWindowSeconds = 120L;
    private String privateKeyPem = "";
    private String publicKeyPem = "";
}
