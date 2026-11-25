package com.proyecto.servicios.security.jwt;

import com.auth0.jwt.interfaces.DecodedJWT;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.proyecto.servicios.entity.cliente.Usuario;
import com.proyecto.servicios.model.ErrorResponseDto;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import lombok.Getter;
import lombok.Setter;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.CorsConfigurationSource;
import org.springframework.web.cors.UrlBasedCorsConfigurationSource;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.time.LocalDateTime;
import java.util.Arrays;
import java.util.Collection;
import java.util.List;

/**
 * Configuración central de Spring Security, CORS, cabeceras de endurecimiento y filtro JWT
 * respaldado por KeycloakJwtDecoder, JwtValidator y JwtAuthoritiesConverter.
 */
@Configuration
@EnableWebSecurity
@ConfigurationProperties(prefix = "security.config")
@Getter
@Setter
public class SecurityProperties {

    private boolean enforceJwt = true;
    private String allowedOrigins = "*";

    @Bean
    public SecurityFilterChain securityFilterChain(HttpSecurity http,
                                                   KeycloakJwtDecoder jwtDecoder,
                                                   JwtValidator jwtValidator,
                                                   JwtAuthoritiesConverter authoritiesConverter,
                                                   ObjectMapper objectMapper) throws Exception {
        OncePerRequestFilter jwtFilter = new KeycloakBearerJwtFilter(
                jwtDecoder, jwtValidator, authoritiesConverter, objectMapper, this);

        http
                .csrf(AbstractHttpConfigurer::disable)
                .cors(cors -> cors.configurationSource(corsConfigurationSource()))
                .sessionManagement(sm -> sm.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .headers(headers -> headers
                        .contentTypeOptions(opt -> {})
                        .frameOptions(frame -> frame.deny())
                )
                .exceptionHandling(ex -> ex
                        .authenticationEntryPoint((request, response, authException) ->
                                writeUnauthorized(response, objectMapper, "UNAUTHORIZED",
                                        "Acceso denegado: se requiere autenticación válida."))
                )
                .authorizeHttpRequests(auth -> {
                    auth.requestMatchers(HttpMethod.OPTIONS, "/**").permitAll();
                    auth.requestMatchers(HttpMethod.POST, "/clientes").permitAll();
                    auth.requestMatchers(
                            "/",
                            "/auth/login",
                            "/auth/register",
                            "/auth/check-availability",
                            "/auth/recover-access",
                            "/auth/verify-2fa",
                            "/auth/face-id/login",
                            "/auth/.well-known/jwks.json",
                            "/api/v1/catalogos-registro/**",
                            "/swagger-ui/**",
                            "/swagger-ui.html",
                            "/v3/api-docs/**",
                            "/actuator/health"
                    ).permitAll();
                    if (enforceJwt) {
                        auth.anyRequest().authenticated();
                    } else {
                        auth.anyRequest().permitAll();
                    }
                })
                .addFilterBefore(jwtFilter, UsernamePasswordAuthenticationFilter.class);

        return http.build();
    }

    @Bean
    public CorsConfigurationSource corsConfigurationSource() {
        CorsConfiguration configuration = new CorsConfiguration();
        List<String> origins = Arrays.stream(allowedOrigins.split(","))
                .map(String::trim)
                .filter(s -> !s.isBlank())
                .toList();
        configuration.setAllowedOriginPatterns(origins.isEmpty() ? List.of("*") : origins);
        configuration.setAllowedMethods(List.of("GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"));
        configuration.setAllowedHeaders(List.of("*"));
        configuration.setExposedHeaders(List.of("Authorization", "X-Session-Status"));
        configuration.setAllowCredentials(false);
        configuration.setMaxAge(3600L);

        UrlBasedCorsConfigurationSource source = new UrlBasedCorsConfigurationSource();
        source.registerCorsConfiguration("/**", configuration);
        return source;
    }

    private static void writeUnauthorized(HttpServletResponse response,
                                          ObjectMapper objectMapper,
                                          String errorCode,
                                          String message) throws IOException {
        response.setStatus(HttpStatus.UNAUTHORIZED.value());
        response.setContentType(MediaType.APPLICATION_JSON_VALUE);
        response.setCharacterEncoding("UTF-8");
        ErrorResponseDto dto = ErrorResponseDto.builder()
                .codigo(HttpStatus.UNAUTHORIZED.value())
                .mensaje(errorCode + ": " + message)
                .timestamp(LocalDateTime.now())
                .build();
        response.getWriter().write(objectMapper.writeValueAsString(dto));
    }

    private static final class KeycloakBearerJwtFilter extends OncePerRequestFilter {

        private final KeycloakJwtDecoder jwtDecoder;
        private final JwtValidator jwtValidator;
        private final JwtAuthoritiesConverter authoritiesConverter;
        private final ObjectMapper objectMapper;
        private final SecurityProperties securityProperties;

        private KeycloakBearerJwtFilter(KeycloakJwtDecoder jwtDecoder,
                                        JwtValidator jwtValidator,
                                        JwtAuthoritiesConverter authoritiesConverter,
                                        ObjectMapper objectMapper,
                                        SecurityProperties securityProperties) {
            this.jwtDecoder = jwtDecoder;
            this.jwtValidator = jwtValidator;
            this.authoritiesConverter = authoritiesConverter;
            this.objectMapper = objectMapper;
            this.securityProperties = securityProperties;
        }

        @Override
        protected boolean shouldNotFilter(HttpServletRequest request) {
            if ("OPTIONS".equalsIgnoreCase(request.getMethod())) {
                return true;
            }
            String path = request.getServletPath();
            if ("POST".equalsIgnoreCase(request.getMethod()) && "/clientes".equals(path)) {
                return true;
            }
            return "/auth/login".equals(path)
                    || "/auth/register".equals(path)
                    || "/auth/check-availability".equals(path)
                    || "/auth/recover-access".equals(path)
                    || "/auth/verify-2fa".equals(path)
                    || "/auth/face-id/login".equals(path)
                    || "/auth/.well-known/jwks.json".equals(path)
                    || path.startsWith("/api/v1/catalogos-registro")
                    || path.startsWith("/swagger-ui")
                    || path.startsWith("/v3/api-docs")
                    || "/".equals(path)
                    || "/actuator/health".equals(path);
        }

        @Override
        protected void doFilterInternal(HttpServletRequest request,
                                        HttpServletResponse response,
                                        FilterChain filterChain) throws ServletException, IOException {
            String authHeader = request.getHeader("Authorization");
            if (authHeader == null || !authHeader.startsWith("Bearer ")) {
                if (!securityProperties.isEnforceJwt()) {
                    filterChain.doFilter(request, response);
                    return;
                }
                writeUnauthorized(response, objectMapper, "MISSING_TOKEN",
                        "Cabecera Authorization Bearer requerida.");
                return;
            }

            try {
                String token = authHeader.substring(7).trim();
                DecodedJWT decoded = jwtDecoder.decodeAndVerify(token);
                Usuario usuario = jwtValidator.validateForBusinessAccess(decoded);
                Collection<GrantedAuthority> authorities = authoritiesConverter.convert(decoded);

                UsernamePasswordAuthenticationToken authentication =
                        new UsernamePasswordAuthenticationToken(usuario.getCorreo(), null, authorities);
                authentication.setDetails(decoded.getClaim("sid").asString());
                SecurityContextHolder.getContext().setAuthentication(authentication);

                filterChain.doFilter(request, response);
            } catch (TokenValidationException ex) {
                SecurityContextHolder.clearContext();
                writeUnauthorized(response, objectMapper, ex.getErrorCode(), ex.getMessage());
            }
        }
    }
}
