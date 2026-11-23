# Inventario Oficial de Endpoints: GestoPago / PuntoRed y Backend Compartido

## 1. Endpoints Externos Consumidos de PuntoRed / GestoPago (`https://gestopago.portalventas.net`)

| # | Servicio | URL | Método | Headers | Entrada | Respuesta | Códigos HTTP / Negocio |
|---|---|---|---|---|---|---|---|
| 1 | **Authenticate** | `/sistema/app/jwt-gp/authenticate/` | `POST` | `X-API-Key` | `application/x-www-form-urlencoded`: `idDistribuidor`, `codigoDispositivo`, `password` | JSON `{ success, token }` (vigencia 24h) | `200 OK`, `401/403` |
| 2 | **getProductList** | `/sistema/service/getProductList.do` | `GET` | `Authorization: Bearer <token>` | N/A (Máximo 3 veces al día; se almacena en MongoDB) | XML `<RESPONSE><MENSAJE><CODIGO>01</CODIGO></MENSAJE><PRODUCTOS><producto .../></PRODUCTOS></RESPONSE>` | `200 OK`, `01` éxito, `403` token expirado |
| 3 | **sendTx** | `/sistema/service/sendTx.do` | `POST` | `Authorization: Bearer <token>`, `X-API-Key` | Form-urlencoded `random` + `signed` (JSON cifrado en código con **AES-256-CBC** `SECRET_KEY` + `IV`) | XML `<RESPONSE><ID_TX>`, `<NUM_AUTORIZACION>`, `<SALDO>`, `<MENSAJE><CODIGO>`, `<PIN>`, `<legend>` | `01` éxito, `02` rechazo/saldo, `06` duplicado, `82` timeout (>62s) |
| 4 | **confirmTx** | `/sistema/service/confirmTx.do` | `POST` | `Authorization: Bearer <token>`, `X-API-Key` | Form-urlencoded `random` + `signed` (exactamente el mismo JSON de `sendTx.do`) | XML con `<MENSAJE><CODIGO>` y `<ID_TX>` | `06` y `ID_TX != -1` = aplicada; `70` = no aplicada |
| 5 | **verifyReference** | `/sistema/service/verifyReference.do` | `POST` | `Authorization: Bearer <token>`, `X-API-Key` | Form-urlencoded `random` + `signed` (`idProducto`, `idServicio`, `referencia`) | XML `<CODIGO>01</CODIGO><SALDO>...</SALDO>` | `01` válida, `02` inválida |
| 6 | **getBalance** | `/sistema/service/getBalance.do` | `GET` | `Authorization: Bearer <token>`, `X-API-Key` | N/A | XML con saldo actual del distribuidor | `10` dispositivo identificado |
| 7 | **Service Logo** | `/sistema/images/gestopago/servicios/{idServicio}.png` | `GET` | Público | Path `idServicio` | Imagen PNG oficial | `200 OK` |
| 8 | **Reference Image** | `/sistema/images/gestopago/referencias/{idServicio}.jpg` | `GET` | Público | Path `idServicio` | Imagen JPG de ayuda visual | `200 OK` |

---

## 2. Endpoints del Backend Compartido (`http://localhost:8081`)

> Tanto la App Web (React) como la App Móvil (Flutter) consumen exactamente este mismo Backend sin duplicar servicios backend ni simular datos comerciales.

| Módulo | Método | Endpoint | Auth JWT | Descripción y Validaciones |
|---|---|---|---|---|
| **Auth** | `POST` | `/auth/login` | Pública | Valida credenciales (soporta `encryptedPayload` AES-256-CBC anti-replay). Si ya hay sesión activa en otro dispositivo y `forceClosePreviousSession=false`, responde `409 SESSION_ALREADY_ACTIVE`. Emite `preAuthToken` RS256. |
| **Auth** | `POST` | `/auth/verify-2fa` | Pública (PreAuth) | Valida código TOTP (RFC 6238) o `faceIdProof` en servidor, bloquea reuso de código OTP y tras 5 fallos bloquea 5 min. Asigna `activeSessionId` único y revoca la sesión del otro dispositivo. |
| **Auth** | `POST` | `/auth/face-id/register` | Bearer RS256 | Vincula plantilla biométrica Face ID cifrada con BCrypt al usuario autenticado. |
| **Auth** | `POST` | `/auth/face-id/login` | Pública | Inicia sesión directa con Face ID aplicando las mismas reglas de sesión única (`409`). |
| **Auth** | `GET` | `/auth/session-status` | Bearer RS256 | Verifica que el `sid` del JWT siga siendo la sesión activa en BD y retorna el saldo actualizado. |
| **Auth** | `POST` | `/auth/logout` | Bearer RS256 | Limpia `activeSessionId` en PostgreSQL invalidando el JWT de inmediato. |
| **Auth** | `GET` | `/auth/.well-known/jwks.json` | Pública | Expone la llave pública RSA-2048 en formato JWKS compatible con Keycloak. |
| **Catálogo** | `POST` | `/api/v1/catalogo/productos/paginado` | Bearer RS256 | Consulta productos desde MongoDB filtrados por categoría (`idCatTipoServicio`), búsqueda y paginación (`pagina`, `tamanoPagina`) con `logoUrl` oficial. |
| **Catálogo** | `POST` | `/api/v1/catalogo/sincronizar` | Bearer RS256 | Ejecuta sincronización manual contra `getProductList.do` de GestoPago. |
| **Compras** | `POST` | `/pagos/transaccion` | Bearer RS256 | Valida propietario de cuenta, saldo comprometido, catálogo, PIN o Face ID, idempotencia (`randomString`), cifra `signed` en código Java con `AES-256-CBC` y llama a `sendTx.do`. Solo descuenta saldo con código `01`. |
| **Compras** | `POST` | `/pagos/confirmar` | Bearer RS256 | Concilia una transacción `EN_REVISION` invocando `confirmTx.do` antes de permitir reintentos. |
| **Compras** | `POST` | `/pagos/verificar-referencia` | Bearer RS256 | Valida referencia de recibo contra `verifyReference.do`. |
| **Historial** | `POST` | `/pagos/consultar` | Bearer RS256 | Consulta paginada y cronológica filtrada automáticamente al usuario autenticado (evita fuga de información entre usuarios). |

---

## 3. Limitaciones Identificadas en la API Externa de GestoPago y Solución Implementada

1. **Sin control de sesiones concurrentes ni 2FA/Face ID nativo para clientes finales:** La API de GestoPago autentica al comercio/distribuidor (`idDistribuidor` + `codigoDispositivo`), no a usuarios finales de Web/Móvil. **Solución:** Se implementó un servidor centralizado de identidad y sesiones en Spring Boot con `KeycloakJwtDecoder` (RS256), `JwtValidator` (validación estricta de `active_session_id` en PostgreSQL), TOTP RFC 6238 en servidor y biometría Face ID.
2. **Límite de 3 llamadas diarias a `getProductList.do`:** Consultar el catálogo en cada pantalla bloquearía la IP. **Solución:** Sincronización diaria programada (`@Scheduled`) hacia MongoDB para consultas ilimitadas, rápidas y paginadas desde Web y Flutter.
3. **Incertidumbre ante timeout (>62s) en `sendTx.do`:** Un timeout no garantiza que la recarga falló. **Solución:** Estado `EN_REVISION` con saldo comprometido + endpoint `/pagos/confirmar` conectado a `confirmTx.do`.
