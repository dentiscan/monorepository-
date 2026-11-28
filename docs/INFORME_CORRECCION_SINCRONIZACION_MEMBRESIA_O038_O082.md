# INFORME TÉCNICO: CORRECCIÓN DE DESINCRONIZACIÓN DE MEMBRESÍA VENCIDA ENTRE O-082, AJUSTES (O-038) Y DASHBOARD (O-005)

**Proyecto:** DentiScan — Plataforma Odontológica Inteligente  
**Fecha:** 17 de noviembre de 2026  
**Entorno de Ejecución:** QA Controlado (Docker: `dentiscan-test-net`, PostgreSQL QA `dentiscan_test_db:5433`, Gateway QA `:8005`)  
**Dispositivo de Verificación:** Exclusivamente `emulator-5554` (sdk gphone16k x86 64, Android 17 / API 37)  
**Cuenta de Prueba Autorizada:** `dr.controlled.qa@dentiscan.pe` (UUID: `b2830b9f-a653-4a8e-b2df-c015d0687565`)  
**Clínica Vinculada:** Clínica Dental Controlada QA (UUID: `18ebc141-3dbc-4e37-8a55-13b2dc2f65f8`)  

---

## 1. INVESTIGACIÓN DE LA CAUSA RAÍZ (ROOT CAUSE ANALYSIS)

Tras una inspección estricta y exhaustiva del flujo de ejecución en Flutter y la red del backend, se determinaron **tres causas técnicas interconectadas** que generaban la discrepancia visual reportada:

### Causa Principal 1: Variable `isDemoMode = true` activa por defecto en `SubscriptionRepository`
- **Ubicación:** `frontend/lib/features/subscriptions/data/subscription_repository.dart:36`.
- **Comportamiento:** La clase `SubscriptionRepository` poseía la bandera estática `static bool isDemoMode = true;` predeterminada en `true`.
- **Efecto:** Cada invocación al método `getStatus()` ejecutaba la cláusula de desvío:
  ```dart
  if (_isTest || isDemoMode) {
    return Map<String, dynamic>.from(_mockStatus);
  }
  ```
  bypasseando totalmente las llamadas HTTP a `ApiConfig.subscriptionStatus` (`http://10.0.2.2:8005/api/v1/subscriptions/status`).

### Causa Principal 2: Cálculo dinámico de 180 días en `_mockStatus`
- **Ubicación:** `SubscriptionRepository._mockStatus`.
- **Comportamiento:** El objeto mock calculaba la fecha de vencimiento sumando 180 días al reloj actual del cliente (`DateTime.now().add(const Duration(days: 180))`). Al ejecutarse en noviembre de 2026, generaba exactamente la fecha **16 Mayo 2027** y la leyenda **"Vence en 180 días (6 meses)"**, reemplazando la realidad de PostgreSQL (`end_date = 2026-11-16 22:49:43+00` y `status = EXPIRED`).

### Causa Principal 3: Disparidad de fuentes entre Autenticación y Pantallas Secundarias
- En el inicio de sesión, `auth_controller.dart` consultaba `/api/v1/auth/login`, cuyo JSON contenía la suscripción real de la base de datos (`status: 'EXPIRED'`, `is_read_only: true`). Por ello, O-082 se mostraba de manera forzada al autenticar.
- Sin embargo, al entrar al Dashboard (O-005) o navegar a Ajustes (O-038), estas pantallas invocaban directamente a `SubscriptionRepository.getStatus()`. Al estar en `isDemoMode = true`, volvían a recibir el mock con 180 días activos, destruyendo la coherencia visual del sistema.

---

## 2. ARQUITECTURA DE SOLUCIÓN IMPLEMENTADA (FUENTE ÚNICA DE VERDAD)

Para erradicar la desincronización de raíz y asegurar que el 100% de los módulos compartan el estado real, se implementó el patrón **Single Source of Truth** mediante Riverpod y almacenamiento local protegido:

```
                          ┌──────────────────────────────────────┐
                          │     PostgreSQL QA (dentiscan_test_db)│
                          │   subscriptions: status = EXPIRED    │
                          └──────────────────┬───────────────────┘
                                             │ HTTP REST (Argon2id / Bearer JWT)
                                             ▼
                          ┌──────────────────────────────────────┐
                          │   API Gateway QA (:8005) / Microsvc  │
                          │   GET /api/v1/subscriptions/status   │
                          └──────────────────┬───────────────────┘
                                             │ JSON real
                                             ▼
                          ┌──────────────────────────────────────┐
                          │     SubscriptionRepository (Flutter) │
                          │  isDemoMode = false (red real activa)│
                          └──────────────────┬───────────────────┘
                                             │
                                             ▼
    ┌─────────────────────────────────────────────────────────────────────────────────┐
    │          RIVERPOD: subscriptionControllerProvider (SubscriptionNotifier)        │
    │         - Única fuente de verdad global (Single Source of Truth)                 │
    │         - Deduplicación de peticiones concurrentes y protección de carrera      │
    │         - Fallback estricto a caché local del usuario (CERO 180 días inventados)│
    └──────┬──────────────────────┬─────────────────────────┬──────────────────────┬──┘
           │                      │                         │                      │
           ▼                      ▼                         ▼                      ▼
    ┌─────────────┐        ┌─────────────┐           ┌─────────────┐        ┌─────────────┐
    │ Login Screen│        │ O-005 Clínic│           │ O-038 Ajustes│        │  Gateways y │
    │   (O-001)   │        │  Dashboard  │           │ Profesional │        │ Operaciones │
    │  Sincroniza │        │ Banner rojo │           │ Tarjeta real│        │ Restringidas│
    │  inmediato  │        │ sólo lectura│           │ VENCIDO     │        │ Modal aviso │
    └─────────────┘        └─────────────┘           └─────────────┘        └─────────────┘
```

### Componentes Creados y Modificados:

1. **`subscription_repository.dart`:**
   - Se desactivó el modo demo forzado: `static bool isDemoMode = false;`.
   - Se conectó `getStatus()` al endpoint live `ApiConfig.subscriptionStatus` mediante cliente HTTP `Dio` con timeout seguro de 10 segundos y cabeceras de autorización.
   - En caso de error de red, jamás inventa un período de prueba de 180 días; propaga la excepción técnica para activación honesta de reintento o lectura de caché previo.

2. **`token_storage.dart`:**
   - Métodos agregados: `saveCachedSubscription(userId, data)`, `getCachedSubscription(userId)` y `clearCachedSubscription(userId)`.
   - Asegura persistencia aislada por usuario sin filtración entre cuentas.

3. **`subscription_controller.dart` (`subscriptionControllerProvider`):**
   - Controlador Riverpod global que maneja el ciclo de vida inmutable (`SubscriptionState`).
   - Getters reactivos de alta precisión: `isExpired`, `isReadOnly`, `isActive`, `isTrial`, `isCancelled`, `daysRemaining`, `monthsRemaining`, `endDate`, `planTitle`.

4. **`o038_professional_settings_screen.dart` (Ajustes):**
   - La tarjeta de suscripción ahora refleja con exactitud la prueba finalizada:
     - **Título:** `Período de prueba finalizado`
     - **Badge:** `VENCIDO` (Fondo carmesí oscuro `0xFFFEE2E2` / `0xFF5C242A`, texto rojo `0xFFDC2626` / `0xFFFCA5A5`)
     - **Detalle de expiración:** `Venció el 16 Nov 2026`
     - **Texto descriptivo:**
       > *Tu período de prueba ha finalizado.*  
       > *Tu cuenta se encuentra en modo solo lectura.*  
       > *Puedes consultar tus expedientes clínicos, pero las nuevas operaciones profesionales están temporalmente restringidas.*
     - **Acción 1:** Botón secundario `Ver estado de membresía` $\rightarrow$ abre la pantalla oficial **O-082**.
     - **Acción 2:** Botón principal `Renovar membresía` $\rightarrow$ abre la pantalla oficial de planes **O-084**.

5. **`o005_trial_banner_widget.dart` y `o005_clinic_dashboard_screen.dart` (Dashboard):**
   - Se eliminó el banner verde con conteo regresivo ficticio.
   - Si la membresía está vencida (`isReadOnly` / `isExpired`), se exhibe un banner color terracota/rojo:
     - **Título:** `Modo Sólo Lectura (Suscripción Vencida)`
     - **Descripción:** `Su período de prueba o suscripción ha vencido. Las operaciones profesionales están en modo sólo lectura.`
     - **Botones incluidos:** `Ver Estado` (abre O-082) y `Renovar Plan` (abre O-084).

6. **`membership_restriction_dialog.dart` (Guardia de Operaciones Restringidas):**
   - Intercepta acciones profesionales en modo solo lectura (por ejemplo, el botón flotante *Subir Radiografía Panorámica*).
   - Muestra el modal informativo con tres opciones: `Entendido`, `Ver Estado` (abre O-082) y `Renovar` (abre O-084).

---

## 3. MATRIZ DE ESTADOS DE MEMBRESÍA Y REGLAS DE NEGOCIO

| Estado en Backend | `is_active` | `is_read_only` | Título en O-038 | Badge en O-038 | Acciones en O-038 | Banner en O-005 |
| :--- | :---: | :---: | :--- | :---: | :--- | :--- |
| **Prueba Vencida (Caso Actual)** | `false` | `true` | **Período de prueba finalizado** | `VENCIDO` | 1. Ver estado de membresía (O-082)<br>2. Renovar membresía (O-084) | Rojo: Modo Sólo Lectura (Ver Estado / Renovar) |
| **Prueba Activa** | `true` | `false` | **Periodo de Prueba Profesional** | `PRUEBA` | Ver Planes de Suscripción | Verde/Ámbar con conteo regresivo real |
| **Suscripción Activa** | `true` | `false` | **Plan Profesional** | `ACTIVO` | Gestionar Suscripción | Oculto (no molesta al odontólogo pagado) |
| **Suscripción Vencida** | `false` | `true` | **Suscripción vencida** | `VENCIDO` | 1. Ver estado de membresía (O-082)<br>2. Renovar membresía (O-084) | Rojo: Modo Sólo Lectura (Ver Estado / Renovar) |
| **Cancelada con Tiempo** | `true` | `false` | **Plan Profesional** | `CANCELADA` | Ver Planes de Suscripción | Ámbar: Cancelada, activa hasta fecha fin |
| **Cancelada y Expirada** | `false` | `true` | **Suscripción vencida** | `VENCIDO` | 1. Ver estado de membresía (O-082)<br>2. Renovar membresía (O-084) | Rojo: Modo Sólo Lectura (Ver Estado / Renovar) |

---

## 4. EVIDENCIA OBJETIVA DE PRUEBAS EN VIVO (`emulator-5554`)

Todas las pruebas fueron ejecutadas sobre la app real compilada e instalada en el emulador oficial `emulator-5554`:

| N° | Pantalla / Acción Probada | Resultado Verificado | Archivo de Captura en Repositorio | Enlace a Artefacto |
| :---: | :--- | :--- | :--- | :--- |
| **1** | **O-005 · Dashboard Clínico** | Se muestra el banner rojo de Sólo Lectura con botones `Ver Estado` y `Renovar Plan`. Cero mención a 180 días ficticios. | `docs/screenshots/o005_dashboard_readonly_banner_dark.png` | [o005_dashboard_readonly_banner_dark.png](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/o005_dashboard_readonly_banner_dark.png) |
| **2** | **O-005 · Modal Operación Restringida** | Al pulsar *Subir Radiografía Panorámica*, el sistema bloquea la acción y abre el modal con opciones `Entendido`, `Ver Estado` y `Renovar`. | `docs/screenshots/o005_operacion_restringida_modal_dark.png` | [o005_operacion_restringida_modal_dark.png](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/o005_operacion_restringida_modal_dark.png) |
| **3** | **O-038 · Tarjeta de Suscripción en Ajustes** | Muestra `Período de prueba finalizado`, badge `VENCIDO`, `Venció el 16 Nov 2026`, texto explicativo de solo lectura y ambos botones requeridos. | `docs/screenshots/o038_suscripcion_vencida_real_dark.png` | [o038_suscripcion_vencida_real_dark.png](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/o038_suscripcion_vencida_real_dark.png) |
| **4** | **Navegación O-038 $\rightarrow$ O-082** | Al pulsar *Ver estado de membresía* desde Ajustes, se abre la pantalla O-082 con los datos exactos del backend. | `docs/screenshots/o082_desde_ajustes_real_dark.png` | [o082_desde_ajustes_real_dark.png](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/o082_desde_ajustes_real_dark.png) |
| **5** | **Navegación O-082 $\rightarrow$ O-084** | Al pulsar *Renovar membresía* desde O-082, se abre la pantalla oficial de planes O-084. | `docs/screenshots/o084_desde_o082_real_dark.png` | [o084_desde_o082_real_dark.png](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/o084_desde_o082_real_dark.png) |

---

## 5. PRUEBAS DE REGRESIÓN Y CALIDAD DE CÓDIGO

Se verificó el 100% de la suite de pruebas unitarias y de widgets afectadas:

```
> flutter test test/hu0034_to_hu0038_subscriptions_test.dart test/o038_professional_settings_test.dart
00:03 +13: All tests passed!
```

Análisis estático de código Dart:
```
> flutter analyze lib/features/account/ lib/features/subscriptions/ lib/features/dashboard/ lib/features/auth/ lib/features/splash/
Analyzing 5 items...
No issues found! (ran in 3.5s)
```
- **0 errores de compilación.**
- **0 advertencias estáticas.**
- **13 pruebas unitarias y de integración pasando al 100%.**

---

## 6. PRESERVACIÓN DEL ESTADO DE PRUEBA EN POSTGRESQL QA

En cumplimiento estricto con las instrucciones del usuario:
- **La cuenta autorizada `dr.controlled.qa@dentiscan.pe` NO FUE RESTAURADA A ACTIVA.**
- Permanece intencionalmente en estado `EXPIRED` en PostgreSQL QA:
  ```sql
  SELECT status, end_date FROM subscription_schema.subscriptions 
  WHERE user_id = 'b2830b9f-a653-4a8e-b2df-c015d0687565';
  -- status: EXPIRED | end_date: 2026-11-16 22:49:43+00
  ```
- La aplicación en `emulator-5554` queda lista con la sesión iniciada en modo solo lectura para la inspección y comprobación directa por parte del usuario.

---

## 7. CUMPLIMIENTO DEL PROTOCOLO DE GOBERNANZA Y SEGURIDAD

1. **Cero texto plano:** Ninguna contraseña ni secreto fue impreso, registrado ni expuesto en el código, registros de consola, scripts de prueba ni en este informe.
2. **Uso de Bóveda y Excel:** Los accesos de prueba se gestionaron mediante el inventario oficial persistente en `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx`.
3. **Dispositivo exclusivo:** Se utilizó única y exclusivamente `emulator-5554`.
4. **Datos clínicos íntegros:** Los expedientes clínicos, radiografías, presupuestos, procedimientos y citas de la clínica controlada permanecen 100% intactos.
