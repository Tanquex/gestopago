package com.proyecto.servicios.security.jwt;

import com.auth0.jwt.interfaces.Claim;
import com.auth0.jwt.interfaces.DecodedJWT;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.stereotype.Component;

import java.util.Collection;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Convierte los claims de roles estilo Keycloak (realm_access.roles, resource_access y roles directos)
 * en autoridades reconocidas por Spring Security.
 */
@Component
public class JwtAuthoritiesConverter {

    private final JwtSecurityProperties properties;

    public JwtAuthoritiesConverter(JwtSecurityProperties properties) {
        this.properties = properties;
    }

    public Collection<GrantedAuthority> convert(DecodedJWT jwt) {
        Set<GrantedAuthority> authorities = new LinkedHashSet<>();

        // 1. Roles directos configurados en authoritiesClaim (por defecto "roles")
        Claim directRoles = jwt.getClaim(properties.getAuthoritiesClaim());
        if (!directRoles.isNull() && !directRoles.isMissing()) {
            List<String> roles = directRoles.asList(String.class);
            if (roles != null) {
                roles.forEach(role -> addAuthority(authorities, role));
            }
        }

        // 2. Roles estándar de Keycloak: realm_access.roles
        Claim realmAccessClaim = jwt.getClaim("realm_access");
        if (!realmAccessClaim.isNull() && !realmAccessClaim.isMissing()) {
            Map<String, Object> realmAccess = realmAccessClaim.asMap();
            if (realmAccess != null && realmAccess.get("roles") instanceof Collection<?> realmRoles) {
                for (Object roleObj : realmRoles) {
                    if (roleObj != null) {
                        addAuthority(authorities, roleObj.toString());
                    }
                }
            }
        }

        // 3. Garantizar rol base ROLE_USER si el token es válido y autenticado
        if (authorities.isEmpty()) {
            authorities.add(new SimpleGrantedAuthority("ROLE_USER"));
        }
        return authorities;
    }

    private void addAuthority(Set<GrantedAuthority> target, String rawRole) {
        if (rawRole == null || rawRole.isBlank()) {
            return;
        }
        String normalized = rawRole.trim().toUpperCase();
        if (!normalized.startsWith("ROLE_")) {
            normalized = "ROLE_" + normalized;
        }
        target.add(new SimpleGrantedAuthority(normalized));
    }
}
