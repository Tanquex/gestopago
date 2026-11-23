# Guía del Escenario Práctico de Evaluación (Sección 10)

## Credenciales de Prueba Listas
- **Usuario demo:** `demo@gestopago.com`
- **Contraseña / PIN:** `Password123*`
- **Cuenta bancaria:** `4152000011112222` (Saldo inicial: `$15,000.00 MXN`)
- **Secreto TOTP (Google Authenticator):** `JBSWY3DPEHPK3PXP` *(además la pantalla 2FA muestra el código TOTP en vivo generado por el servidor para agilizar pruebas sin teléfono adicional)*.

---

## Paso a Paso para la Demostración en Vivo

1. **Arrancar Infraestructura y Backend:**
   ```bash
   docker-compose up -d
   cd backend
   ./gradlew bootRun
   ```
2. **Escenario 1 — Flujo completo en Flutter (`mobile_app`):**
   - Abrir la app en Flutter, iniciar sesión con `demo@gestopago.com` / `Password123*` (o registrar/usar **Face ID**).
   - Completar el segundo factor **2FA** con el código TOTP de 6 dígitos validado en servidor.
   - Navegar por el **Catálogo** (scroll horizontal de categorías + scroll vertical de productos con logos oficiales de GestoPago).
   - Seleccionar un producto (ej. *Recarga Telcel $100*), ingresar teléfono/referencia y confirmar compra.
   - Ir a **Historial** y comprobar que aparece la transacción `EXITOSA` con su folio y monto, y que el saldo bajó a `$14,900.00`.
3. **Escenario 2 — Sesión Única Concurrente (Flutter vs Web):**
   - Con la sesión activa en Flutter, abrir la **App Web** (`cd web_app && npm run dev`).
   - Intentar iniciar sesión con el mismo usuario `demo@gestopago.com`.
   - Comprobar el diálogo `409 SESSION_ALREADY_ACTIVE`: *"Sesión Activa Detectada en Flutter Mobile App"*.
   - Hacer clic en **"Finalizar sesión anterior y entrar"** y completar el 2FA en Web.
   - Regresar a **Flutter** y tocar cualquier acción (recargar catálogo o historial): el servidor responde `401 SESSION_REVOKED`, limpia `flutter_secure_storage` y expulsa a Flutter al Login.
4. **Escenario 3 — Pruebas de Estrés, Seguridad y Consistencia:**
   - **Doble clic rápido en Comprar:** El botón se deshabilita en el primer clic y el mutex de `CheckoutCubit` / `purchaseLockRef` ignora el segundo clic (solo 1 petición HTTP).
   - **Acceso directo sin autenticación:** Abrir `/dashboard` en una ventana de incógnito redirige inmediatamente a `/login`.
   - **Copiar cadena cifrada (Anti-Replay):** Copiar el `encryptedPayload` desde DevTools $\rightarrow$ Network y reenviarlo en Postman provoca `401 REPLAY_DETECTED`.
   - **Consistencia Web vs Móvil:** Verificar que tanto Web como Flutter muestran exactamente los mismos productos, saldo e historial de compras.
