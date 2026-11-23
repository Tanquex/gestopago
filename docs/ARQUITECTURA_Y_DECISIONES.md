# Arquitectura Empresarial y Decisiones Técnicas de Seguridad

## 1. Arquitectura General (Un Solo Backend Compartido)
El ecosistema se compone de **tres piezas integradas**:
1. **Backend Central (`backend/` - Spring Boot 3.3.6 / Java 21):** Única puerta hacia las APIs reales de PuntoRed/GestoPago. Centraliza PostgreSQL (clientes, cuentas, sesiones, nonces, transacciones), MongoDB (catálogo de productos) y la seguridad RS256/Keycloak.
2. **Aplicación Móvil (`mobile_app/` - Flutter / Dart):** Organizada bajo **Clean Architecture** (`core`, `domain`, `data`, `presentation`) con **BLoC/Cubit**, `dio` con interceptores de revocación de sesión, `flutter_secure_storage`, `local_auth` (Face ID) y cifrado `AES-256-CBC` en código Dart.
3. **Aplicación Web (`web_app/` - React + TypeScript + Vite + Tailwind):** Arquitectura modular con rutas protegidas (`ProtectedRoute`), sanitización anti-XSS, CSP en `index.html`, escáner biométrico Face ID (WebAuthn + Cámara Web) y cifrado `AES-256-CBC` en código TypeScript.

> **¿Por qué no se duplicó el backend?** Ambas aplicaciones consumen exactamente los mismos endpoints REST del backend compartido, garantizando consistencia total de catálogo, saldo, sesiones activas e historial de compras.

---

## 2. Paquete Obligatorio `security/jwt/` (Keycloak + Spring Security RS256)
Ubicado en `backend/src/main/java/com/proyecto/servicios/security/jwt/`:
- **`KeycloakJwtDecoder.java`**: Emite y verifica tokens firmados con **RSA-2048 (`RS256`)** (soporta `jwkSetUri` de Keycloak y par de llaves asimétricas propio). Rechaza explícitamente algoritmos manipulados (`HS256` o `none`).
- **`JwtValidator.java`**: Valida expiración, audiencia, `two_factor_verified == true` y **exclusividad de sesión única (`sid == usuario.activeSessionId`)** directamente contra PostgreSQL.
- **`JwtAuthoritiesConverter.java`**: Extrae roles estilo Keycloak (`realm_access.roles` y `roles`) a `GrantedAuthority`.
- **`JwtSecurityProperties.java`**: Parametrización externa de emisor, audiencia, TTL, JWKS URI y ventana anti-replay.
- **`TokenValidationException.java`**: Excepción tipificada (`SESSION_REVOKED`, `TOKEN_EXPIRED`, `INVALID_SIGNATURE`, `TWO_FACTOR_REQUIRED`, `REPLAY_DETECTED`).
- **`SecurityProperties.java`**: Configura `SecurityFilterChain` stateless, cabeceras de seguridad HTTP (`nosniff`, `DENY`), CORS y el filtro `KeycloakBearerJwtFilter`.

---

## 3. Justificación de Decisiones de Seguridad

### ¿Por qué el 2FA (TOTP) nunca debe validarse solo en el Frontend?
1. Un atacante puede inspeccionar o modificar el JavaScript (DevTools) o descompilar el APK de Flutter para saltarse un `if (otp === expectedOtp)` en el cliente.
2. El secreto TOTP (`totp_secret`) jamás debe viajar para validación local; el servidor calcula la ventana HMAC-SHA1 (RFC 6238), registra el último código aceptado (`last_used_otp`) para **impedir su reutilización** y bloquea la cuenta tras **5 intentos fallidos** (`lockout_until`).

### Cifrado en Código y Protección Anti-Replay ("No se puede copiar la cadena")
- **En el código cliente (Dart y TypeScript)** se cifra el payload con `AES-256-CBC` (`PKCS7`/`PKCS5Padding`) **inyectando un `nonce` UUID v4 único y un `timestamp`**.
- El servidor descifra la cadena, valida la ventana de tiempo (`<= 120s`) y registra el `nonce` en la tabla `security_nonces`. Si un evaluador copia el payload cifrado desde Network/DevTools y lo pega en Postman, el servidor responde `401 REPLAY_DETECTED`.
- **Hacia GestoPago**, `AesEncryptionUtil.cifrarGestoPagoCbc(...)` cifra dentro del código Java (sin llamar a `/sistema/app/public/encrypt`) usando la `SECRET_KEY` y el `IV` oficiales de PuntoRed.

### Prevención de Compras Duplicadas y Manejo de Timeouts
1. **UI & Estado:** `CheckoutCubit` (Flutter) y `purchaseLockRef` (Web) bloquean el botón e ignoran clics paralelos mientras la petición está en curso.
2. **Idempotencia:** Cada intento envía un `randomString` / `upc` único con restricción `UNIQUE` en PostgreSQL (`409 Conflict` si se repite).
3. **Timeout (`504` / código `82`):** La compra queda en `EN_REVISION` comprometiendo temporalmente el saldo sin descontarlo, y se habilita el botón **Verificar Estado (`confirmTx.do`)** para conciliar antes de reintentar.
