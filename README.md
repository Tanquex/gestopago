# Ecosistema de Comercio Digital GestoPago (Web + Flutter + Spring Boot)

Solución empresarial integrada sobre las APIs REST oficiales de **PuntoRed / GestoPago** con seguridad **Keycloak RS256 + Spring Security**, **Sesión Única Concurrente**, **2FA (TOTP)**, **Face ID**, **cifrado AES-256-CBC en código con protección Anti-Replay**, **Clean Architecture en Flutter (BLoC/Cubit)** y **Portal Web React + TypeScript**.

## Estructura del Repositorio
- [`backend/`](backend/README.md) — Microservicio Spring Boot 3.3.6 (Java 21) con paquete obligatorio `security/jwt/` (`KeycloakJwtDecoder`, `JwtValidator`, `JwtAuthoritiesConverter`, `JwtSecurityProperties`, `TokenValidationException`, `SecurityProperties`).
- [`mobile_app/`](mobile_app/lib/main.dart) — App móvil Flutter con Clean Architecture (`core`, `domain`, `data`, `presentation`), BLoC/Cubit, `dio`, `flutter_secure_storage` y `local_auth` (Face ID).
- [`web_app/`](web_app/src/App.tsx) — App Web responsiva en React + TypeScript + Vite + Tailwind CSS con rutas protegidas, Face ID Web y cifrado en código.
- [`docs/INVENTARIO_ENDPOINTS_GESTO_PAGO.md`](docs/INVENTARIO_ENDPOINTS_GESTO_PAGO.md) — Inventario técnico completo de endpoints GestoPago/PuntoRed y Backend.
- [`docs/ARQUITECTURA_Y_DECISIONES.md`](docs/ARQUITECTURA_Y_DECISIONES.md) — Decisiones de arquitectura, seguridad y cifrado.
- [`docs/GUIA_EVALUACION_PRACTICA.md`](docs/GUIA_EVALUACION_PRACTICA.md) — Guía paso a paso para la demostración práctica (Sección 10).
- [`docker-compose.yml`](docker-compose.yml) — PostgreSQL 16 + MongoDB 7 + Keycloak 26.
- [`.github/workflows/ci.yml`](.github/workflows/ci.yml) — Pipeline CI para Backend, Flutter y Web.

## Arranque Rápido
1. Levantar bases de datos: `docker compose up -d`
2. Arrancar Backend: `cd backend && ./gradlew bootRun` (Swagger en `http://localhost:8081/swagger-ui.html`)
3. Arrancar Web: `cd web_app && npm install && npm run dev`
4. Arrancar Flutter: `cd mobile_app && flutter pub get && flutter run`
