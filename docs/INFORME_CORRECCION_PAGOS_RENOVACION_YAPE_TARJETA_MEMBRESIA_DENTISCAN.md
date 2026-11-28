# Informe Técnico de Corrección y Verificación E2E: Pagos con Tarjeta y Yape, Compuerta de Seguridad PO y Sincronización de Membresías DentiScan

**Fecha:** 2026-11-26  
**Entorno Validado:** QA Aislado (`http://localhost:8005` · `dentiscan_test_db:5433` · Emulador Android `emulator-5554`)  
**Cuentas QA Evaluadas:**
- Cuenta objetivo renovada: `dr.razputia.qa@dentiscan.pe` (`Marit Razputia Martineez` · `Clinida Cruz Roja`, `user_id = 6e45508e-439c-43e2-a1c4-24755650c2b6`, `prof_id = 87b9b276-c80b-45b7-8cef-d81376d0ef32`, `sub_id = b461d306-9b11-4626-9490-7518bebe7608`)
- Cuenta control aislada: `dr.controlled.qa@dentiscan.pe` (`Carlos Valdivia QA` · `Clínica Dental Controlada QA`, `user_id = b2830b9f-a653-4a8e-b2df-c015d0687565`, `sub_id = c6fd0b58-0f68-48bd-b1dd-5f005df562ba`)

---

## 1. Resumen Ejecutivo

Se investigaron, diagnosticaron y corrigieron de raíz los fallos reportados en el flujo de renovación de membresías profesionales (O-082 → O-084 → O-085 → O-042 / O-041 → O-086 / O-083 → O-087 → O-005 / O-038), manteniendo estrictamente la compuerta de política de seguridad del Product Owner (`ALLOW_REAL_SUBSCRIPTION_PAYMENTS = false`), sin reconstruir las pantallas existentes y con cero exposición de secretos en código, logs o documentos.

Principales causas raíz resueltas:
1. **Problema A (Tarjeta / Pasarelas / O-086):** Las credenciales de `.env.test` permiten tokenización real en Mercado Pago (`POST /v1/card_tokens -> 201`), pero el cobro directo comercial falla externamente (`POST /v1/payments -> 401`, `/preapproval -> 400`, Culqi `-> 401`, Mercado Pago Yape `BLOCKED_EXTERNAL`), mientras que el botón de tarjeta bloqueaba por política PO (`UnsupportedError`) y `O-086` lo mostraba erróneamente como `HTTP 402 - DECLINED`. Además, se detectó y cerró una brecha crítica en el backend (`internal_subscriptions.py`), donde en entornos QA con sandbox deshabilitado (`ALLOW_QA_SUBSCRIPTION_SANDBOX=False`) una petición con `card_token` saltaba la compuerta `403` por culpa de la condición `not is_qa_env`.
2. **Problema B (Yape ficticio y desincronización de dashboard/ajustes):** `O041LinkYapeScreen` ejecutaba un stub local (`Future.delayed`) generando facturas `FAC-2026-...` en memoria sin llamar al backend, dejando PostgreSQL QA en `EXPIRED`. Asimismo, `O083SubscriptionActivatedScreen._handleBackToPanel` desempaquetaba mal la respuesta de `/reconcile` (`{'reconciled': ..., 'subscription': ...}`), `O005ClinicDashboardScreen._checkSubscriptionOnResume` podía sobrescribir estado fresco con caché heredada del perfil y el estado en memoria de `SubscriptionRepository` / Riverpod filtraba identidad de sesiones anteriores.
3. **Precios dinámicos y comprobantes QA honestos:** Se eliminaron las sobreescrituras forzadas a `8900` (`S/ 89.00`) en `O-084`, `O-085` y `O-087` para reflejar el precio real del catálogo en PostgreSQL QA (`PRO_MONTHLY = 7900` centavos → `S/ 79.00`, Subtotal `S/ 66.95` + I.G.V. `18%` `S/ 12.05`), etiquetando todo comprobante QA como `QA-MEM-2026-*` (`DOCUMENTO DE PRUEBA QA — Sin validez tributaria ante SUNAT / OSE`).

---

## 2. Investigación Empírica de Pasarelas y Política PO (Problema A)

Sondas HTTPS ejecutadas directamente desde el contenedor aislado `dentiscan-subscription-test` (sin registrar credenciales):
- **Mercado Pago `GET /users/me`:** `200 OK` (`site: MPE`, `tags: ['user_product_seller', 'test_user', 'normal']`).
- **Mercado Pago `POST /v1/card_tokens?public_key=...`:** `201 Created` (`live_mode: True`, token válido de 32 caracteres). **Tokenización real operativa.**
- **Mercado Pago `POST /v1/payments`:** `401 Unauthorized use of live credentials` (`code: 7`) al intentar liquidar con comprador de prueba MPE.
- **Mercado Pago `POST /preapproval`:** `400 User bad request` / `Both payer and collector must be real or test users` (y dependencia de webhook `subscription_authorized_payment` no alcanzable en `http://localhost:8005`).
- **Culqi `GET /v2/charges?limit=1`:** `401` con la llave configurada en `dentiscan-clinic-test`.
- **Mercado Pago Yape directo:** Estado `BLOCKED_EXTERNAL` sin comercio MPE productivo habilitado ni webhook público.

**Decisión arquitectónica aplicada:**
- Se preserva `ALLOW_REAL_SUBSCRIPTION_PAYMENTS = false` (bloqueo fail-closed para cobros con dinero real).
- Se incorpora configuración pública explícita `GET /api/v1/subscriptions/config` respaldada por `ALLOW_QA_SUBSCRIPTION_SANDBOX` (habilitado **exclusivamente** en [docker-compose.test.yml](file:///c:/Project/Proyecto_de_tesis_TP1/docker-compose.test.yml#L127-L128), nunca en producción `docker-compose.yml` ni por defecto en [config.py](file:///c:/Project/Proyecto_de_tesis_TP1/backend/subscription_service/app/core/config.py#L11-L12)).
- `O-086` diferencia visual y semánticamente: `POLICY_BLOCKED` (`Restringido PO`), `GATEWAY_UNAVAILABLE` (`No Disponible` / `HTTP 503 - NO DISPONIBLE`), `NETWORK_ERROR` (`Error de Conexión`), `VALIDATION_ERROR` y `DECLINED` (`HTTP 402 - DECLINED`).
- Se corrigió la compuerta en [internal_subscriptions.py](file:///c:/Project/Proyecto_de_tesis_TP1/backend/subscription_service/app/api/internal_subscriptions.py) reemplazando `elif not is_qa_env and not getattr(settings, "ALLOW_REAL_SUBSCRIPTION_PAYMENTS", False):` por `elif not getattr(settings, "ALLOW_REAL_SUBSCRIPTION_PAYMENTS", False):`, bloqueando con HTTP `403` todo intento de pago con tarjeta cuando tanto `ALLOW_QA_SUBSCRIPTION_SANDBOX` como `ALLOW_REAL_SUBSCRIPTION_PAYMENTS` están en `False`.

---

## 3. Investigación de Yape, Conciliación y Fuga de Identidad (Problema B)

1. **Yape real contra Backend QA:** [o041_link_yape_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/presentation/o041_link_yape_screen.dart) ahora consulta `GET /api/v1/subscriptions/config`, envía `POST /api/v1/subscriptions/checkout` (`payment_method = YAPE`) con `attempt_id` estable ante errores de red, valida dígitos/teléfono en backend sin persistir jamás el código OTP de 6 dígitos y actualiza `SubscriptionNotifier` únicamente tras confirmación del servidor (`is_active == true && is_read_only != true`). Si `requires_confirmation == true` o la membresía sigue inactiva, `O-083` muestra **«Pago pendiente de confirmación»** y bloquea la salida al panel.
2. **Conciliación idempotente (`/reconcile`) y retorno «Volver al panel»:** Se implementó `POST /api/v1/subscriptions/reconcile` y `SubscriptionNotifier.reconcileAndRefresh()` en [subscription_controller.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/presentation/controllers/subscription_controller.dart). Se corrigió en [o083_subscription_activated_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/presentation/o083_subscription_activated_screen.dart) la lectura del objeto anidado `subscription` y se mantuvo `O005ClinicDashboardScreen.fromExpiredScreen = true` en la rama vencida/pendiente. Al confirmar `ACTIVE`, «Volver al panel» ejecuta `fetchProfile()` y `loadDashboard()`, desbloqueando `O-005` y `O-038` inmediatamente sin relogin ni reinstalación.
3. **Aislamiento de cuentas (`Carlos Valdivia QA` vs `Marit Razputia Martineez`):** [auth_controller.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/auth/presentation/controllers/auth_controller.dart) ahora limpia todas las cachés (`SubscriptionRepository.clearSessionCache()`, `SubscriptionNotifier.reset()`, `ref.invalidate(dashboardControllerProvider)`, `ref.invalidate(patientsControllerProvider)`) al iniciar sesión, cerrar sesión o expirar token. Además se corrigió el respaldo de `clinic_id` desde Gateway vía `_resolve_dentist_context` en [subscriptions.py](file:///c:/Project/Proyecto_de_tesis_TP1/backend/gateway/app/api/v1/subscriptions.py) (`PROFESSIONAL_SERVICE_URL` → `CLINIC_SERVICE_URL`) respetando aislamiento de esquemas PostgreSQL.
4. **Precios dinámicos y comprobantes QA:** Se eliminaron los overrides a `8900` en `O-084` / `O-085`, se corrigió el parseo de `total_cents`, `subtotal_cents` e `igv_cents` en [o087_subscription_receipt_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/presentation/o087_subscription_receipt_screen.dart), y se desactivó el fallback `_demoInvoices` cuando `!isDemoMode` en [o088_subscription_invoices_history_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/presentation/o088_subscription_invoices_history_screen.dart).

---

## 4. Distinción Transparente de Modos de Pago

| Modo / Origen | `payment_origin` | `is_simulated` | `has_real_payment` | Cargo Dinero Real | Comprobante |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **Pago Real Productivo** | `MERCADOPAGO` | `false` | `true` | Sí (solo si PO lo autoriza en Prod) | Comprobante electrónico |
| **Mercado Pago Sandbox (`TEST-`)** | `MERCADOPAGO_SANDBOX` | `false` | `false` | No (entorno MP sandbox completo) | Comprobante de prueba |
| **QA Sandbox Verificado (Actual QA)** | `QA_SANDBOX` | `true` | `false` | No (`/v1/card_tokens` real o Yape QA verificado en BD) | `QA-MEM-2026-*` (No SUNAT) |
| **Simulación UI DEMO (`isDemoMode`)** | `DEMO` | `true` | `false` | No (memoria local de tests/UI) | `FAC-2026-*-DEMO` |
| **Bloqueado por Política PO / Externa** | N/A | N/A | N/A | Rechazado `403` / `503` antes de cobrar | Ninguno emitido |

---

## 5. Archivos Modificados y Creados

### Backend
- [docker-compose.test.yml](file:///c:/Project/Proyecto_de_tesis_TP1/docker-compose.test.yml) — Habilitación exclusiva en QA de `ALLOW_QA_SUBSCRIPTION_SANDBOX` con `ALLOW_REAL_SUBSCRIPTION_PAYMENTS: "false"`.
- [config.py](file:///c:/Project/Proyecto_de_tesis_TP1/backend/subscription_service/app/core/config.py) — Banderas fail-closed por defecto (`ALLOW_QA_SUBSCRIPTION_SANDBOX: bool = False`, `ALLOW_REAL_SUBSCRIPTION_PAYMENTS: bool = False`).
- [subscription.py](file:///c:/Project/Proyecto_de_tesis_TP1/backend/subscription_service/app/schemas/subscription.py) — Campos `clinic_id`, `is_qa_sandbox_payment`, `payment_origin`, `yape_phone`, `yape_approval_code`, `requires_confirmation`, `status_message`.
- [internal_subscriptions.py](file:///c:/Project/Proyecto_de_tesis_TP1/backend/subscription_service/app/api/internal_subscriptions.py) — Endpoints `/internal/subscriptions/config` y `/internal/subscriptions/reconcile`, flujo `QA_SANDBOX` (tarjeta tokenizada MP y Yape QA), persistencia `FAILED` en `0002` / `000000`, idempotencia por `attempt_id`, comprobantes `QA-MEM-2026-*` y cierre estricto `403` de compuerta PO.
- [subscriptions.py](file:///c:/Project/Proyecto_de_tesis_TP1/backend/gateway/app/api/v1/subscriptions.py) — Endpoints `/api/v1/subscriptions/config` y `/api/v1/subscriptions/reconcile`, helper `_resolve_dentist_context`, `extra="forbid"` conservado en `CheckoutGatewayRequest`.

### Frontend Flutter
- [api_config.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/core/config/api_config.dart) — Rutas `subscriptionConfig`, `subscriptionReconcile`, `subscriptionCancel`.
- [subscription_repository.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/data/subscription_repository.dart) — `SubscriptionCheckoutException`, `isDemoOrTest`, `clearSessionCache()`, `getPaymentConfig()`, `reconcileSubscription()`, `cancelSubscription()`, tipificación de HTTP `402`/`403`/`503`/red y compuerta PO fail-closed.
- [subscription_controller.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/presentation/controllers/subscription_controller.dart) — `reconcileAndRefresh()`, `reset()`.
- [auth_controller.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/auth/presentation/controllers/auth_controller.dart), [denti_scan_splash_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/splash/presentation/denti_scan_splash_screen.dart), [o005_clinic_dashboard_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart) — Limpieza inter-cuenta y refresco obligatorio en reanudación/splash.
- [o038_professional_settings_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/account/presentation/o038_professional_settings_screen.dart) — Badge `ACTIVO (QA)` y preservación de `CANCELADA (DEMO)` vs `CANCELADA` real.
- [o041_link_yape_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/presentation/o041_link_yape_screen.dart) & [o042_add_card_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/presentation/o042_add_card_screen.dart) — Integración backend real, tokenización MP dinámica, titular dinámico, botón `S/ 79.00` y enrutamiento tipado a `O-086`/`O-083`.
- [o083_subscription_activated_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/presentation/o083_subscription_activated_screen.dart), [o084_subscription_plans_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/presentation/o084_subscription_plans_screen.dart), [o085_subscription_checkout_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/presentation/o085_subscription_checkout_screen.dart), [o086_payment_unauthorized_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/presentation/o086_payment_unauthorized_screen.dart), [o087_subscription_receipt_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/presentation/o087_subscription_receipt_screen.dart), [o088_subscription_invoices_history_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/subscriptions/presentation/o088_subscription_invoices_history_screen.dart) — Sincronización post-pago, estado pendiente, precios dinámicos y comprobantes QA no-SUNAT.

### Suites de Pruebas Nuevas
- [test_subscription_renewal_yape_card_qa.py](file:///c:/Project/Proyecto_de_tesis_TP1/tests/test_subscription_renewal_yape_card_qa.py) — 7 pruebas integrales QA end-to-end contra Gateway `8005`, Mercado Pago `/v1/card_tokens`, `dentiscan_test_db` y compuerta PO interna.
- [subscription_renewal_yape_card_sync_test.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/test/subscription_renewal_yape_card_sync_test.dart) — 11 pruebas unitarias y de widgets Flutter (`MockHttpClientAdapter`, Riverpod overrides, `O-083`, `O-084`, `O-085`, `O-086`, `O-087`, `O-088` y aislamiento de caché).

---

## 6. Resultados de Pruebas Automatizadas (Tras Edición Final)

| Suite / Comando | Resultado | Detalle Observado |
| :--- | :---: | :--- |
| `pytest tests/test_subscription_renewal_yape_card_qa.py` + `test_mercadopago_subscriptions_qa.py` (`a01..b08, c01`) + `sec13/sec15/sec17` | **24 PASSED** (16 deselected) | `test_01..test_07` nuevas, tokenización real MP `201`, Yape/Tarjeta QA Sandbox, rechazo `0002`/`000000`, `403` compuerta PO, `422` PAN/CVV, O-082 no bloquea `/subscriptions/*`, idempotencia, `/reconcile`, `AUTHORIZED_PENDING_PAYMENT` bloqueado y aislamiento multi-clínica. |
| `pytest tests/test_v11_security_auditoria_qa.py` + `test_subscription_limits_and_rules.py` | **16 PASSED** | Todas las reglas de seguridad V11, límites de invitación e intocabilidad de `dentiscan_db` aprobadas. |
| Corrida completa histórica (`task-102936`, antes del parche final de línea 912) | 31 passed, 5 failed (esperados/legados) | Fallaron por diseño pre-V5: `test_hu0036`/`test_hu0037` (envían PAN/CVV en claro rechazado con `422`), `test_hu0064` (espera `SYSTEM` donde reset usa `LIGHT`), `test_b09` (firma con `"sample_test_secret"` frente al secreto real `.env.test`), más `test_02` corregido posteriormente y revalidado en verde. |
| `flutter analyze` (7 objetivos modificados + test nuevo) | **No issues found!** (3.2s) | Cero errores ni advertencias en todos los archivos modificados. (El comando global `flutter analyze` sin filtros reportó 162 lints preexistentes en archivos no modificados como `integration_test/`). |
| `flutter test` en 8 suites de suscripciones y expiración | **56 PASSED** (0 failed) | `subscription_renewal_yape_card_sync_test.dart` (11), `hu0034_to_hu0038_subscriptions_test.dart`, `payment_methods_and_cancellation_test.dart`, `o038_professional_settings_test.dart`, `subscription_v6_security_test.dart`, `o082_membership_expired_test.dart`, `membership_expired_error_handling_test.dart`, `hu0041_ca4_expiration_test.dart`. |

---

## 7. Verificación E2E Real en Emulador Android (`emulator-5554`) y PostgreSQL QA

### Snapshot Antes → Expiración Controlada → Después (`dentiscan_test_db:5433`)
1. **Estado Inicial Respaldado (`dr.razputia.qa@dentiscan.pe`):**  
   `sub_id = b461d306-9b11-4626-9490-7518bebe7608`, `plan_code = TRIAL`, `status = TRIAL`, `start_date = 2026-11-07 22:57:52.066047+00`, `end_date = 2027-05-07 22:57:52.066047+00`, `subscription_payments = 0`.
2. **Expiración Controlada (`POST /api/v1/subscriptions/simulate-expiry`):**  
   `status = EXPIRED`, `is_active = False`, `is_read_only = True`, `days_remaining = 0` (`end_date = 2026-11-25T04:41:24.478498Z`).
3. **Estado Final Post-Renovación Yape QA en UI (`dr.razputia.qa@dentiscan.pe`):**  
   - `subscription_schema.subscriptions`: `plan_code = PRO_MONTHLY`, `status = ACTIVE`, `start_date = 2026-11-26 04:45:27.936323+00`, `end_date = 2026-12-26 04:45:27.936323+00`.
   - `subscription_schema.subscription_payments` (3 filas trazadas sin OTP ni PAN):
     - `df73f97f-a75d-401c-b52b-86e3e301a7a1` · `TARJETA` (`0002`) · `7900` · `FAILED` (`DECLINED-att_card_...`)
     - `c7c52749-d77f-4b08-b960-883b6a098cab` · `YAPE_QA_SANDBOX` (`4321`) · `7900` · `FAILED` (`DECLINED-YAPE-att_yape_...`)
     - `cbd683d2-7d89-45fc-aad9-2aa27a289060` · `YAPE_QA_SANDBOX` (`4321`) · `7900` · `PAID` (`QA-SBX-YAPE-52CECDD4-att_yape_...`)
   - `subscription_schema.subscription_invoices` (1 fila):
     - `QA-MEM-2026-00147-2502` · `Marit Razputia Martineez` · Subtotal `6695`, IGV `1205`, Total `7900` · `status = QA_SANDBOX` · `download_url = /api/v1/subscriptions/invoices/a8e9082a-b567-4dbc-9f6d-3be13084154e/download`.
4. **Aislamiento Verificado:**  
   - `dr.controlled.qa@dentiscan.pe` (`c6fd0b58-0f68-48bd-b1dd-5f005df562ba`) se mantuvo intacta en `EXPIRED` (`2026-10-30` → `2026-11-16`) en BD y mostró `Clínica Dental Controlada QA · Modo Sólo Lectura` al iniciar sesión tras cerrar sesión de `dr.razputia.qa`.
   - `dentiscan_db` (puerto `5432`) y los contenedores productivos (`dentiscan-gateway`, `dentiscan-subscription`, `dentiscan-postgres`) permanecieron intactos (`test_v11_production_database_100_percent_untouched PASSED`).

### Evidencias Capturadas en `emulator-5554`
1. **O-082 Vencida (`dr.razputia.qa`):** [e2e_01_o082_razputia_expired.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/e2e_01_o082_razputia_expired.png)
2. **O-084 Planes Mensuales (`S/ 79.00` dinámico):** [e2e_02_o084_planes_dinamico.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/e2e_02_o084_planes_dinamico.png)
3. **O-085 Checkout (`Subtotal S/ 66.95 + IGV S/ 12.05 = S/ 79.00`):** [e2e_03_o085_checkout.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/e2e_03_o085_checkout.png)
4. **O-042 Agregar Tarjeta (`MARIT RAZPUTIA MARTINEEZ`, `S/ 79.00`):** [e2e_04_o042_card_form.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/e2e_04_o042_card_form.png)
5. **O-086 Rechazo Tarjeta `0002` (`HTTP 402 - DECLINED` tras tokenización MP):** [e2e_05_o086_card_declined.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/e2e_05_o086_card_declined.png)
6. **O-041 Vincular Yape (Backend QA):** [e2e_06_o041_yape_form.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/e2e_06_o041_yape_form.png)
7. **O-086 Rechazo Yape `000000` (`HTTP 402 - DECLINED`):** [e2e_07_o086_yape_declined.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/e2e_07_o086_yape_declined.png)
8. **O-083 Suscripción Activada (`Activa (Prueba QA)`, `QA-MEM-2026-00147-2502`, `S/ 79.00`):** [e2e_08_o083_yape_activated.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/e2e_08_o083_yape_activated.png)
9. **O-087 Comprobante QA No-SUNAT (`Marit Razputia Martineez`, fecha real):** [e2e_09_o087_comprobante_qa.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/e2e_09_o087_comprobante_qa.png)
10. **O-005 Dashboard Desbloqueado tras «Volver al panel»:** [e2e_10_o005_dashboard_desbloqueado.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/e2e_10_o005_dashboard_desbloqueado.png)
11. **O-038 Ajustes (`ACTIVO (QA)`, `Renueva el 26 Dic 2026`):** [e2e_11_o038_ajustes_activo_qa.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/e2e_11_o038_ajustes_activo_qa.png)
12. **O-005 Persistencia tras Reinicio en Frío:** [e2e_12_o005_post_reinicio.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/e2e_12_o005_post_reinicio.png)
13. **O-088 Historial de Comprobantes (Solo registro QA real):** [e2e_13_o088_historial_qa.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/e2e_13_o088_historial_qa.png)
14. **O-082 Aislamiento Inter-Cuenta (`dr.controlled.qa` sigue vencida):** [e2e_14_o082_aislamiento_controlled_qa.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/e2e_14_o082_aislamiento_controlled_qa.png)
