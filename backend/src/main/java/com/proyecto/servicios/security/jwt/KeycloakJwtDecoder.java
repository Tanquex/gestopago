package com.proyecto.servicios.security.jwt;

import com.auth0.jwk.Jwk;
import com.auth0.jwk.JwkProvider;
import com.auth0.jwk.JwkProviderBuilder;
import com.auth0.jwt.JWT;
import com.auth0.jwt.JWTCreator;
import com.auth0.jwt.JWTVerifier;
import com.auth0.jwt.algorithms.Algorithm;
import com.auth0.jwt.exceptions.JWTVerificationException;
import com.auth0.jwt.exceptions.TokenExpiredException;
import com.auth0.jwt.interfaces.DecodedJWT;
import jakarta.annotation.PostConstruct;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Component;

import java.math.BigInteger;
import java.net.URI;
import java.security.KeyFactory;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.interfaces.RSAPrivateKey;
import java.security.interfaces.RSAPublicKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.security.spec.X509EncodedKeySpec;
import java.time.Instant;
import java.util.Base64;
import java.util.Date;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.TimeUnit;

/**
 * Decodificador y emisor JWT asimétrico (RS256) compatible con Keycloak JWKS.
 * Rechaza algoritmos débiles o manipulados (como "none" o "HS256") para impedir falsificación de tokens.
 */
@Component
@Slf4j
public class KeycloakJwtDecoder {

    private static final String KEY_ID = "gestopago-rs256-key-1";

    private final JwtSecurityProperties properties;
    private RSAPublicKey localPublicKey;
    private RSAPrivateKey localPrivateKey;
    private JwkProvider remoteJwkProvider;

    public KeycloakJwtDecoder(JwtSecurityProperties properties) {
        this.properties = properties;
        initKeys();
    }

    @PostConstruct
    public void initKeys() {
        if (localPublicKey != null && localPrivateKey != null) {
            return;
        }
        try {
            if (hasText(properties.getPublicKeyPem()) && hasText(properties.getPrivateKeyPem())) {
                KeyFactory kf = KeyFactory.getInstance("RSA");
                byte[] pubBytes = Base64.getDecoder().decode(cleanPem(properties.getPublicKeyPem()));
                byte[] privBytes = Base64.getDecoder().decode(cleanPem(properties.getPrivateKeyPem()));
                this.localPublicKey = (RSAPublicKey) kf.generatePublic(new X509EncodedKeySpec(pubBytes));
                this.localPrivateKey = (RSAPrivateKey) kf.generatePrivate(new PKCS8EncodedKeySpec(privBytes));
            } else {
                KeyPairGenerator kpg = KeyPairGenerator.getInstance("RSA");
                kpg.initialize(2048);
                KeyPair pair = kpg.generateKeyPair();
                this.localPublicKey = (RSAPublicKey) pair.getPublic();
                this.localPrivateKey = (RSAPrivateKey) pair.getPrivate();
            }

            if (hasText(properties.getJwkSetUri())) {
                this.remoteJwkProvider = new JwkProviderBuilder(URI.create(properties.getJwkSetUri()).toURL())
                        .cached(10, 24, TimeUnit.HOURS)
                        .rateLimited(10, 1, TimeUnit.MINUTES)
                        .build();
                log.info("KeycloakJwtDecoder inicializado con JWKS remoto: {}", properties.getJwkSetUri());
            } else {
                log.info("KeycloakJwtDecoder inicializado con par de llaves RSA-2048 (RS256) interno");
            }
        } catch (Exception e) {
            throw new IllegalStateException("No fue posible inicializar las llaves RSA de KeycloakJwtDecoder", e);
        }
    }

    public DecodedJWT decodeAndVerify(String rawToken) {
        if (!hasText(rawToken)) {
            throw new TokenValidationException("MISSING_TOKEN", "El token de autorización es obligatorio.");
        }
        try {
            DecodedJWT unverified = JWT.decode(rawToken);
            if (!"RS256".equalsIgnoreCase(unverified.getAlgorithm())) {
                throw new TokenValidationException("INVALID_ALGORITHM",
                        "Algoritmo JWT no permitido. Se requiere firma asimétrica RS256.");
            }

            RSAPublicKey verificationKey = resolveVerificationKey(unverified);
            Algorithm algorithm = Algorithm.RSA256(verificationKey, null);

            JWTVerifier verifier = JWT.require(algorithm)
                    .withIssuer(properties.getIssuer())
                    .acceptLeeway(properties.getLeewaySeconds())
                    .build();

            return verifier.verify(rawToken);
        } catch (TokenExpiredException e) {
            throw new TokenValidationException("TOKEN_EXPIRED", "La sesión o token ha expirado.", e);
        } catch (TokenValidationException e) {
            throw e;
        } catch (JWTVerificationException e) {
            throw new TokenValidationException("INVALID_SIGNATURE",
                    "La firma del token JWT es inválida o fue alterada.", e);
        } catch (Exception e) {
            throw new TokenValidationException("INVALID_TOKEN", "El formato del token JWT es inválido.", e);
        }
    }

    public String issueSessionToken(String subject,
                                    Long clienteId,
                                    String numCuenta,
                                    String sessionId,
                                    boolean twoFactorVerified,
                                    boolean biometricVerified,
                                    List<String> roles,
                                    long ttlSeconds) {
        Instant now = Instant.now();
        Instant exp = now.plusSeconds(ttlSeconds);

        Algorithm algorithm = Algorithm.RSA256(localPublicKey, localPrivateKey);
        JWTCreator.Builder builder = JWT.create()
                .withKeyId(KEY_ID)
                .withJWTId(UUID.randomUUID().toString())
                .withIssuer(properties.getIssuer())
                .withAudience(properties.getAudience())
                .withSubject(subject)
                .withIssuedAt(Date.from(now))
                .withExpiresAt(Date.from(exp))
                .withClaim("sid", sessionId)
                .withClaim("two_factor_verified", twoFactorVerified)
                .withClaim("biometric_verified", biometricVerified)
                .withClaim(properties.getAuthoritiesClaim(), roles)
                .withClaim("realm_access", Map.of("roles", roles));

        if (clienteId != null) {
            builder.withClaim("clienteId", clienteId);
        }
        if (hasText(numCuenta)) {
            builder.withClaim("numCuenta", numCuenta);
        }

        return builder.sign(algorithm);
    }

    public Map<String, Object> getPublicJwks() {
        Map<String, Object> jwk = new LinkedHashMap<>();
        jwk.put("kty", "RSA");
        jwk.put("alg", "RS256");
        jwk.put("use", "sig");
        jwk.put("kid", KEY_ID);
        jwk.put("n", encodeUnsignedBigInt(localPublicKey.getModulus()));
        jwk.put("e", encodeUnsignedBigInt(localPublicKey.getPublicExponent()));
        return Map.of("keys", List.of(jwk));
    }

    private RSAPublicKey resolveVerificationKey(DecodedJWT unverified) {
        if (remoteJwkProvider != null && hasText(unverified.getKeyId()) && !KEY_ID.equals(unverified.getKeyId())) {
            try {
                Jwk jwk = remoteJwkProvider.get(unverified.getKeyId());
                return (RSAPublicKey) jwk.getPublicKey();
            } catch (Exception e) {
                throw new TokenValidationException("JWKS_KEY_NOT_FOUND",
                        "No se encontró la llave pública en Keycloak JWKS para el kid proporcionado.", e);
            }
        }
        return localPublicKey;
    }

    private String encodeUnsignedBigInt(BigInteger value) {
        byte[] bytes = value.toByteArray();
        if (bytes.length > 1 && bytes[0] == 0) {
            byte[] stripped = new byte[bytes.length - 1];
            System.arraycopy(bytes, 1, stripped, 0, stripped.length);
            bytes = stripped;
        }
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }

    private String cleanPem(String pem) {
        return pem.replaceAll("-----BEGIN [A-Z ]+-----", "")
                .replaceAll("-----END [A-Z ]+-----", "")
                .replaceAll("\\s+", "");
    }

    private boolean hasText(String value) {
        return value != null && !value.isBlank();
    }
}
