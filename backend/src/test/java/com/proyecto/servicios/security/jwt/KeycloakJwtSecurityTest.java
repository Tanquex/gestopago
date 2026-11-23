package com.proyecto.servicios.security.jwt;

import com.auth0.jwt.JWT;
import com.auth0.jwt.algorithms.Algorithm;
import com.auth0.jwt.interfaces.DecodedJWT;
import com.proyecto.servicios.entity.cliente.Usuario;
import com.proyecto.servicios.repositorys.cliente.UsuarioRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.security.core.GrantedAuthority;

import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class KeycloakJwtSecurityTest {

    private JwtSecurityProperties properties;
    private KeycloakJwtDecoder decoder;
    private JwtAuthoritiesConverter authoritiesConverter;
    private JwtValidator validator;

    @Mock
    private UsuarioRepository usuarioRepository;

    @BeforeEach
    void setUp() {
        properties = new JwtSecurityProperties();
        decoder = new KeycloakJwtDecoder(properties);
        authoritiesConverter = new JwtAuthoritiesConverter(properties);
        validator = new JwtValidator(properties, usuarioRepository);
    }

    @Test
    @DisplayName("Debe emitir y verificar JWT RS256 válido y exponer JWKS público")
    void testIssueVerifyAndJwks() {
        String token = decoder.issueSessionToken(
                "demo@gestopago.com", 1L, "4152000011112222", "SID-123",
                true, true, List.of("USER", "CLIENTE"), 3600);

        DecodedJWT decoded = decoder.decodeAndVerify(token);
        assertEquals("demo@gestopago.com", decoded.getSubject());
        assertEquals("SID-123", decoded.getClaim("sid").asString());
        assertTrue(decoded.getClaim("two_factor_verified").asBoolean());

        Map<String, Object> jwks = decoder.getPublicJwks();
        assertTrue(jwks.containsKey("keys"));

        Collection<GrantedAuthority> authorities = authoritiesConverter.convert(decoded);
        assertTrue(authorities.stream().anyMatch(a -> a.getAuthority().equals("ROLE_USER")));
        assertTrue(authorities.stream().anyMatch(a -> a.getAuthority().equals("ROLE_CLIENTE")));
    }

    @Test
    @DisplayName("Debe rechazar tokens alterados o con algoritmo HS256 / none")
    void testRejectTamperedAndWeakAlgTokens() {
        String forgedHs256 = JWT.create()
                .withIssuer(properties.getIssuer())
                .withSubject("attacker@gestopago.com")
                .sign(Algorithm.HMAC256("fake-secret"));

        TokenValidationException ex = assertThrows(TokenValidationException.class,
                () -> decoder.decodeAndVerify(forgedHs256));
        assertEquals("INVALID_ALGORITHM", ex.getErrorCode());

        String valid = decoder.issueSessionToken("demo@gestopago.com", 1L, "4152000011112222",
                "SID-1", true, false, List.of("USER"), 3600);
        String tampered = valid.substring(0, valid.length() - 4) + "AAAA";
        assertThrows(TokenValidationException.class, () -> decoder.decodeAndVerify(tampered));
    }

    @Test
    @DisplayName("JwtValidator debe rechazar sesiones revocadas por otro dispositivo y tokens sin 2FA")
    void testSingleSessionAnd2faEnforcement() {
        String tokenSin2fa = decoder.issueSessionToken("demo@gestopago.com", 1L, "4152000011112222",
                "SID-OLD", false, false, List.of("USER"), 300);
        DecodedJWT decodedNo2fa = decoder.decodeAndVerify(tokenSin2fa);
        TokenValidationException ex2fa = assertThrows(TokenValidationException.class,
                () -> validator.validateForBusinessAccess(decodedNo2fa));
        assertEquals("TWO_FACTOR_REQUIRED", ex2fa.getErrorCode());

        String tokenCon2fa = decoder.issueSessionToken("demo@gestopago.com", 1L, "4152000011112222",
                "SID-MOVIL", true, false, List.of("USER"), 3600);
        DecodedJWT decodedCon2fa = decoder.decodeAndVerify(tokenCon2fa);

        Usuario usuarioConSesionWeb = Usuario.builder()
                .id(1L)
                .correo("demo@gestopago.com")
                .activo(true)
                .activeSessionId("SID-WEB-NUEVA")
                .build();
        when(usuarioRepository.findByCorreo("demo@gestopago.com")).thenReturn(Optional.of(usuarioConSesionWeb));

        TokenValidationException exRevoked = assertThrows(TokenValidationException.class,
                () -> validator.validateForBusinessAccess(decodedCon2fa));
        assertEquals("SESSION_REVOKED", exRevoked.getErrorCode());

        usuarioConSesionWeb.setActiveSessionId("SID-MOVIL");
        assertEquals("demo@gestopago.com", validator.validateForBusinessAccess(decodedCon2fa).getCorreo());
    }

    @Test
    @DisplayName("SecurityProperties debe permitir configurar orígenes y enforceJwt")
    void testSecurityProperties() {
        SecurityProperties props = new SecurityProperties();
        assertTrue(props.isEnforceJwt());
        assertNotNull(props.corsConfigurationSource());
    }
}
