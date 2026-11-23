package com.proyecto.servicios.security.jwt;

import com.auth0.jwt.interfaces.DecodedJWT;
import com.proyecto.servicios.entity.cliente.Usuario;
import com.proyecto.servicios.repositorys.cliente.UsuarioRepository;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Component;

import java.util.Date;
import java.util.List;

/**
 * Validador de reglas de seguridad sobre el JWT decodificado:
 * audiencia, vigencia, verificación 2FA obligatoria y exclusividad de sesión única en servidor.
 */
@Component
@Slf4j
public class JwtValidator {

    private final JwtSecurityProperties properties;
    private final UsuarioRepository usuarioRepository;

    public JwtValidator(JwtSecurityProperties properties, UsuarioRepository usuarioRepository) {
        this.properties = properties;
        this.usuarioRepository = usuarioRepository;
    }

    public Usuario validateForBusinessAccess(DecodedJWT jwt) {
        validateCommonClaims(jwt);

        if (properties.isRequireTwoFactor()) {
            Boolean twoFactorVerified = jwt.getClaim("two_factor_verified").asBoolean();
            if (!Boolean.TRUE.equals(twoFactorVerified)) {
                throw new TokenValidationException("TWO_FACTOR_REQUIRED",
                        "Debe completar la autenticación multifactor (2FA) antes de acceder.");
            }
        }

        String subject = jwt.getSubject();
        Usuario usuario = usuarioRepository.findByCorreo(subject)
                .orElseThrow(() -> new TokenValidationException("USER_NOT_FOUND",
                        "El usuario asociado al token no existe."));

        if (!Boolean.TRUE.equals(usuario.getActivo())) {
            throw new TokenValidationException("USER_INACTIVE", "La cuenta de usuario se encuentra inactiva.");
        }

        if (properties.isEnforceSingleSession()) {
            String tokenSessionId = jwt.getClaim("sid").asString();
            if (tokenSessionId == null || tokenSessionId.isBlank()
                    || usuario.getActiveSessionId() == null
                    || !usuario.getActiveSessionId().equals(tokenSessionId)) {
                log.warn("Acceso rechazado para {} por sesión revocada o cerrada desde otro dispositivo", subject);
                throw new TokenValidationException("SESSION_REVOKED",
                        "Tu sesión fue cerrada o reemplazada por un inicio de sesión en otro dispositivo.");
            }
        }

        return usuario;
    }

    public void validatePreAuthToken(DecodedJWT jwt) {
        validateCommonClaims(jwt);
        if (jwt.getSubject() == null || jwt.getSubject().isBlank()) {
            throw new TokenValidationException("INVALID_SUBJECT", "El token no contiene sujeto válido.");
        }
    }

    private void validateCommonClaims(DecodedJWT jwt) {
        if (jwt.getExpiresAt() == null || jwt.getExpiresAt().before(new Date())) {
            throw new TokenValidationException("TOKEN_EXPIRED", "El token ha expirado.");
        }
        List<String> audiences = jwt.getAudience();
        if (properties.getAudience() != null && !properties.getAudience().isBlank()
                && (audiences == null || !audiences.contains(properties.getAudience()))) {
            throw new TokenValidationException("INVALID_AUDIENCE", "La audiencia del token no corresponde al ecosistema.");
        }
    }
}
