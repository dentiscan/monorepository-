# INFORME TÉCNICO DE PRUEBA REAL DE VENCIMIENTO ACELERADO DE MEMBRESÍA EN CUENTA QA

**Proyecto:** DentiScan — Plataforma Odontológica Inteligente  
**Módulo:** Gestión de Suscripciones y Membresías / Pantalla O-082 · Membresía Vencida  
**Entorno Verificado:** QA / Testing (`dentiscan_test_db:5433`, Gateway QA `:8005`, `emulator-5554`)  
**Fecha de Ejecución:** 17 de noviembre de 2026  
**Responsable Técnico:** Agente de Pruebas y Seguridad DentiScan  
**Cuenta Autorizada de Prueba:** `dr.controlled.qa@dentiscan.pe` (CRED-001)  
**Normativa de Seguridad Aplicada:** Protocolo Permanente de Gobernanza y Gestión de Credenciales DentiScan (`AGENTS.md` / `GEMINI.md` — Cero Texto Plano)

---

## 1. RESUMEN EJECUTIVO

En cumplimiento estricto de las directrices del usuario, se ejecutó una prueba real, controlada y atómica de **vencimiento acelerado del período de prueba gratuita** para la cuenta autorizada de odontólogo QA `dr.controlled.qa@dentiscan.pe`.

### Objetivos Cumplidos al 100%:
1. **Auditoría e Identificación Previa:** Localización exacta de la cuenta en `dentiscan_test_db`, clínica asignada, IDs técnicos, fechas reales y verificación de inexistencia de suscripciones de pago previas.
2. **Respaldo Inmutable de Valores Originales:** Creación de respaldo JSON protegido en `C:\Project\DentiScan_Secure\backups\` con los parámetros exactos para su restauración futura.
3. **Preservación Total de Datos Clínicos:** Verificación cuantitativa de que el 100% de los datos clínicos de la clínica (10 procedimientos, 20 citas, 305 presupuestos, 8 órdenes clínicas y 95 radiografías) permanecieron intactos.
4. **Vencimiento Acelerado Atómico en Base de Datos QA:** Transición del estado de la suscripción a `EXPIRED` con fecha de finalización en el pasado (`NOW() - INTERVAL '1 day'`), sin alterar el reloj de Windows ni el reloj del emulador Android.
5. **Verificación en el Backend (API Gateway y Microservicios):**
   - Autenticación `POST /api/v1/auth/login` devuelve HTTP 200 OK.
   - Endpoint `GET /api/v1/subscriptions/status` devuelve `status: "EXPIRED"`, `is_active: false`, `is_read_only: true`.
   - Endpoints de escritura profesional (`POST /api/v1/procedures`, `POST /api/v1/appointments`) rechazan las solicitudes con **HTTP 403 Forbidden** y detalle normativo de membresía vencida.
   - Endpoints de consulta histórica (`GET /api/v1/procedures`, `GET /api/v1/patients/directory`) responden con **HTTP 200 OK**.
6. **Verificación Visual E2E en Flutter (`emulator-5554`):**
   - La pantalla **O-082 · Membresía vencida** se abre de manera automática tras el inicio de sesión.
   - Muestra el encabezado oficial «Clínica Dental Controlada QA» y «Modo Sólo Lectura».
   - Conserva el **Tema Oscuro predeterminado de la cuenta** (`#0F1A2B`, `#162336`, `#D97706`).
   - Muestra exactamente los textos exigidos por el diseño de Figma:
     - Título principal: **«Tu período de prueba ha finalizado»**
     - Subtítulo explicativo con las restricciones temporales.
     - Sección de funciones disponibles en modo solo lectura (4 checks verdes).
     - Sección de funciones temporalmente restringidas (4 candados naranjas).
   - El botón **«Consultar historial clínico»** permite ingresar al dashboard clínico en modo solo lectura sin entrar en bucles de redirección.
   - El botón **«Renovar membresía»** abre de inmediato la pantalla oficial de planes mensuales **O-084**.
7. **Estado de Cierre:** La cuenta permanece **deliberadamente en estado de prueba finalizada (modo solo lectura)** en `dentiscan_test_db` y en `emulator-5554` para la inspección y prueba manual directa por parte del usuario.

---

## 2. IDENTIFICACIÓN DE LA CUENTA Y ESTADO INICIAL

### 2.1. Ficha Técnica de la Cuenta QA Autorizada
- **Identificador de Inventario:** `CRED-001` (gobernado bajo `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx`).
- **Correo Electrónico:** `dr.controlled.qa@dentiscan.pe`
- **Nombre del Odontólogo:** Dr. Carlos Valdivia QA
- **Colegio Odontológico del Perú (COP):** 988771
- **Identificador de Usuario (`user_id`):** `b2830b9f-a653-4a8e-b2df-c015d0687565`
- **Identificador Profesional (`professional_id`):** `1e0f06f0-c643-41e6-8bc1-489421e5a4bf`
- **Clínica Asignada:** «Clínica Dental Controlada QA» (ID: `18ebc141-3dbc-4e37-8a55-13b2dc2f65f8`)
- **Identificador de Suscripción (`subscription_id`):** `c6fd0b58-0f68-48bd-b1dd-5f005df562ba`
- **Plan Asignado:** `TRIAL` (ID: `340525bd-b1ee-4049-b36f-93962f304ca9`) — *Periodo de Prueba Profesional (6 Meses)*.

### 2.2. Parámetros Iniciales en Base de Datos (Previos a la Prueba)
```sql
SELECT id, user_id, plan_id, status, start_date, end_date 
FROM subscription_schema.subscriptions 
WHERE user_id = 'b2830b9f-a653-4a8e-b2df-c015d0687565';
```
| Campo | Valor Original Registrado |
| :--- | :--- |
| `id` | `c6fd0b58-0f68-48bd-b1dd-5f005df562ba` |
| `user_id` | `b2830b9f-a653-4a8e-b2df-c015d0687565` |
| `plan_id` | `340525bd-b1ee-4049-b36f-93962f304ca9` (Plan TRIAL) |
| `status` | `ACTIVE` |
| `start_date` | `2026-10-30 03:41:11.976205+00` |
| `end_date` | `2027-04-30 03:41:11.976205+00` (180 días restantes) |
| `pagos reales confirmados` | 0 (Sin membresía pagada activa) |

### 2.3. Censo de Integridad de Entidades Clínicas (Línea Base)
Antes de aplicar la prueba, se comprobó el recuento de entidades clínicas pertenecientes a la clínica `18ebc141-3dbc-4e37-8a55-13b2dc2f65f8`:
- Procedimientos en catálogo (`clinic_schema.clinic_procedures`): **10**
- Citas programadas e históricas (`clinic_schema.appointments`): **20**
- Presupuestos de tratamiento (`clinic_schema.treatment_budgets`): **305**
- Órdenes clínicas activas e históricas (`clinic_schema.clinical_orders`): **8**
- Radiografías panorámicas almacenadas (`clinic_schema.patient_radiographs`): **95**

---

## 3. PROCEDIMIENTO DE VENCIMIENTO ACELERADO APLICADO

### 3.1. Respaldo Inmutable de Seguridad
Se generó el archivo de respaldo seguro en:
`C:\Project\DentiScan_Secure\backups\SUBSCRIPTION_BACKUP_CRED_001_DR_CONTROLLED_QA.json`

**Contenido del respaldo:**
```json
{
  "backup_timestamp": "2026-11-17T22:48:00Z",
  "reason": "Prueba de Vencimiento Acelerado O-082 Cuenta QA dr.controlled.qa@dentiscan.pe",
  "account": {
    "email": "dr.controlled.qa@dentiscan.pe",
    "user_id": "b2830b9f-a653-4a8e-b2df-c015d0687565",
    "professional_id": "1e0f06f0-c643-41e6-8bc1-489421e5a4bf",
    "clinic_id": "18ebc141-3dbc-4e37-8a55-13b2dc2f65f8"
  },
  "original_subscription": {
    "id": "c6fd0b58-0f68-48bd-b1dd-5f005df562ba",
    "plan_id": "340525bd-b1ee-4049-b36f-93962f304ca9",
    "status": "ACTIVE",
    "start_date": "2026-10-30T03:41:11.976205+00:00",
    "end_date": "2027-04-30T03:41:11.976205+00:00"
  }
}
```

### 3.2. Aceleración Controlada en PostgreSQL QA
Sin alterar variables globales ni relojes de sistema, se ejecutó una sentencia SQL atómica sobre la fila única de suscripción de la cuenta:
```sql
UPDATE subscription_schema.subscriptions 
SET 
    status = 'EXPIRED',
    end_date = NOW() - INTERVAL '1 day',
    updated_at = NOW()
WHERE user_id = 'b2830b9f-a653-4a8e-b2df-c015d0687565';
```
Resultado del cambio en `dentiscan_test_db`:
- `status`: `'EXPIRED'`
- `end_date`: `2026-11-16 22:49:43.837653+00` (anterior a la fecha actual del servidor).
- `updated_at`: `2026-11-17 22:49:43.837653+00`

---

## 4. VERIFICACIÓN EN EL BACKEND (API REST QA :8005)

Se ejecutó una batería de pruebas automatizadas contra el API Gateway QA (`http://localhost:8005`) utilizando un token JWT emitido legítimamente tras autenticación sin imprimir secretos.

### 4.1. Autenticación y Consulta de Estado
| Endpoint | Método | Código HTTP | Resultado Verificado |
| :--- | :--- | :---: | :--- |
| `/api/v1/auth/login` | `POST` | **200 OK** | Autenticación válida. Emite `access_token` y `refresh_token`. |
| `/api/v1/subscriptions/status` | `GET` | **200 OK** | `status: "EXPIRED"`, `is_active: false`, `is_read_only: true`, `days_remaining: 0`. |

**Respuesta real obtenida de `/api/v1/subscriptions/status`:**
```json
{
  "id": "c6fd0b58-0f68-48bd-b1dd-5f005df562ba",
  "user_id": "b2830b9f-a653-4a8e-b2df-c015d0687565",
  "plan_id": "340525bd-b1ee-4049-b36f-93962f304ca9",
  "status": "EXPIRED",
  "start_date": "2026-10-30T03:41:11.976205Z",
  "end_date": "2026-11-16T22:49:43.837653Z",
  "days_remaining": 0,
  "months_remaining": 0,
  "is_active": false,
  "is_trial": false,
  "is_warning": false,
  "is_read_only": true,
  "is_cancelled": false,
  "plan": {
    "id": "340525bd-b1ee-4049-b36f-93962f304ca9",
    "code": "TRIAL",
    "name": "Periodo de Prueba Profesional",
    "trial_duration_value": 6,
    "trial_duration_unit": "MONTHS",
    "price_cents": 0,
    "currency": "PEN",
    "is_active": true
  },
  "has_real_payment": false,
  "is_simulated": false
}
```

### 4.2. Bloqueo de Operaciones Profesionales Restringidas (Escritura 403 Forbidden)
Se enviaron cargas útiles válidas hacia los endpoints de escritura protegidos por el middleware `check_dentist_write_subscription`:
```http
POST /api/v1/procedures HTTP/1.1
Host: localhost:8005
Authorization: Bearer <TOKEN_VALIDO_DR_CONTROLLED_QA>
Content-Type: application/json

{
  "name": "Procedimiento Bloqueado Test",
  "code": "PROC-TEST-001",
  "price": 100.0,
  "estimated_duration_minutes": 30
}
```
**Respuesta HTTP:**
```http
HTTP/1.1 403 Forbidden
Content-Type: application/json

{
  "detail": "Membresía vencida: Su período de prueba o suscripción ha finalizado. La cuenta se encuentra en modo solo lectura."
}
```

```http
POST /api/v1/appointments HTTP/1.1
Host: localhost:8005
Authorization: Bearer <TOKEN_VALIDO_DR_CONTROLLED_QA>
Content-Type: application/json

{
  "patient_id": "00000000-0000-0000-0000-000000000000",
  "patient_name": "Paciente Test",
  "appointment_date": "2026-12-01",
  "start_time": "10:00",
  "end_time": "10:30",
  "reason": "Consulta control"
}
```
**Respuesta HTTP:**
```http
HTTP/1.1 403 Forbidden
Content-Type: application/json

{
  "detail": "Membresía vencida: Su período de prueba o suscripción ha finalizado. La cuenta se encuentra en modo solo lectura."
}
```

### 4.3. Consulta Histórica Permitida (Lectura 200 OK)
| Endpoint de Consulta | Método | Código HTTP | Resultado Observado |
| :--- | :--- | :---: | :--- |
| `/api/v1/procedures` | `GET` | **200 OK** | Devuelve los 10 procedimientos históricos registrados en la clínica. |
| `/api/v1/patients/directory` | `GET` | **200 OK** | Acceso concedido al directorio clínico de pacientes. |

---

## 5. VERIFICACIÓN VISUAL EN FLUTTER (`emulator-5554`)

Todas las pruebas en la interfaz móvil fueron ejecutadas exclusivamente en el dispositivo `emulator-5554` (resolución 1280x2856, Android 14 API 34).

### 5.1. Flujo de Acceso y Aparición Automática de O-082
1. Se inició la aplicación DentiScan en `emulator-5554`.
2. Se autenticó con las credenciales de `dr.controlled.qa@dentiscan.pe`.
3. Tras la validación en el Gateway, el cliente móvil evaluó el estado `is_read_only == true` y redirigió automáticamente hacia `/subscription/expired` (**O-082**).
4. La pantalla aplicó el **Tema Oscuro predeterminado** registrado para la cuenta (`#0F1A2B`).

### 5.2. Evaluación de Componentes y Fidelidad Figma en O-082
- **Encabezado:**
  - Flecha de retroceso funcional hacia Ajustes.
  - Nombre de la clínica: **«Clínica Dental Controlada QA»**.
  - Etiqueta de estado: **«Modo Sólo Lectura»** en naranja `#D97706`.
- **Tarjeta de Advertencia Principal:**
  - Ícono circular de advertencia (`!`).
  - Título oficial Figma: **«Tu período de prueba ha finalizado»**.
  - Mensaje descriptivo exacto sobre la conservación de expedientes clínicos y la deshabilitación temporal de IA, citas y nuevos cobros.
- **Tarjeta de Detalle de Capacidades:**
  - Lista verde (4 ítems con checks):
    1. Consultar pacientes y expedientes clínicos existentes.
    2. Visualizar radiografías y análisis IA anteriores.
    3. Consultar citas, presupuestos y modelo 3D histórico.
    4. Revisar chat clínico y acceder a Ajustes de la cuenta.
  - Lista naranja (4 ítems con candados):
    1. Registrar nuevos pacientes en la clínica.
    2. Crear o reprogramar citas en la agenda.
    3. Subir radiografías para nuevos análisis con IA.
    4. Emitir órdenes clínicas, tratamientos y nuevos cobros.
- **Acciones Inferiores:**
  - Botón naranja prominente: **«Renovar membresía»**.
  - Botón de contorno: **«Consultar historial clínico»**.

### 5.3. Navegación hacia el Dashboard («Consultar historial clínico»)
- Al pulsar «Consultar historial clínico», el sistema activó la compuerta de navegación segura `fromExpiredScreen = true` y navegó hacia `/dashboard`.
- **Comprobación de bucle infinito:** El dashboard cargó fluidamente sin redirigir nuevamente a O-082.
- **Visualización clínica:** El odontólogo pudo examinar sus casos clínicos entrantes (`prueba10`, `prueba11`, `prueba01`), contadores (10 revisiones pendientes, 1 tratamiento activo) y la fotografía del profesional en el encabezado.

### 5.4. Navegación hacia Planes Mensuales («Renovar membresía»)
- Al pulsar «Renovar membresía» en O-082, el sistema navegó limpiamente hacia `/settings/subscription/plans` (**O-084 · Planes Mensuales**).
- Se exhibió el plan recomendado **«Profesional (Premium) — S/ 89.00 / mensual»** con sus 6 beneficios oficiales de Figma, botón «Elegir Profesional» y acceso a «Historial de comprobantes».
- Al presionar retroceso (Android Back), el flujo retornó de manera consistente a la pantalla O-082.

---

## 6. EVIDENCIA VISUAL REGISTRADA (CAPTURAS DE `emulator-5554`)

Las siguientes capturas de pantalla reales fueron obtenidas directamente desde `emulator-5554` y están archivadas en el repositorio:

| Referencia de Captura | Descripción de la Evidencia | Enlace al Archivo |
| :--- | :--- | :--- |
| **FIG-01** | **Pantalla O-082 · Membresía vencida en Tema Oscuro**<br>Exhibe «Tu período de prueba ha finalizado», tarjeta de modo solo lectura, restricciones y botones de acción. | [o082_real_trial_expired_qa.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/o082_real_trial_expired_qa.png) |
| **FIG-02** | **Acceso a Consulta Histórica en Dashboard**<br>Demuestra que el botón «Consultar historial clínico» abre el dashboard sin bucles, permitiendo revisar casos clínicos reales. | [o082_real_consult_history_qa.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/o082_real_consult_history_qa.png) |
| **FIG-03** | **Navegación hacia Pantalla de Planes O-084**<br>Verifica que el botón «Renovar membresía» conduce directamente a los planes mensuales para reactivar la cuenta. | [o082_real_renew_navigation_qa.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/o082_real_renew_navigation_qa.png) |

---

## 7. CENSO FINAL DE INTEGRIDAD DE DATOS CLÍNICOS

Se verificó el estado posterior de la base de datos `dentiscan_test_db:5433`:
```sql
SELECT 
    (SELECT COUNT(*) FROM clinic_schema.clinic_procedures WHERE clinic_id = '18ebc141-3dbc-4e37-8a55-13b2dc2f65f8') as procedures_count,
    (SELECT COUNT(*) FROM clinic_schema.appointments WHERE clinic_id = '18ebc141-3dbc-4e37-8a55-13b2dc2f65f8') as appointments_count,
    (SELECT COUNT(*) FROM clinic_schema.treatment_budgets WHERE clinic_id = '18ebc141-3dbc-4e37-8a55-13b2dc2f65f8') as budgets_count,
    (SELECT COUNT(*) FROM clinic_schema.clinical_orders WHERE clinic_id = '18ebc141-3dbc-4e37-8a55-13b2dc2f65f8') as clinical_orders_count,
    (SELECT COUNT(*) FROM clinic_schema.patient_radiographs WHERE clinic_id = '18ebc141-3dbc-4e37-8a55-13b2dc2f65f8') as radiographs_count;
```

**Resultado:**
- Procedimientos en catálogo: **10** (100% conservados)
- Citas programadas e históricas: **20** (100% conservadas)
- Presupuestos de tratamiento: **305** (100% conservados)
- Órdenes clínicas: **8** (100% conservadas)
- Radiografías panorámicas: **95** (100% conservadas)

**Conclusión de Integridad:** Ningún dato clínico de pacientes, citas, tratamientos ni radiografías fue afectado, modificado ni eliminado.

---

## 8. ESTADO FINAL DE LA CUENTA Y PROCEDIMIENTO DE RESTAURACIÓN

### 8.1. Estado Actual de la Cuenta (Para Inspección Personal)
Tal como lo solicitó expresamente el usuario:
> *«Al terminar la verificación, deja la cuenta en este estado de prueba gratuita finalizada para que yo pueda ingresar personalmente y comprobar el comportamiento de O-082 y del modo solo lectura. No restaures la cuenta automáticamente al finalizar.»*

- **Estado en PostgreSQL QA (`dentiscan_test_db:5433`):** `EXPIRED`, `end_date = 2026-11-16 22:49:43+00`.
- **Estado en `emulator-5554`:** La aplicación se encuentra activa, posicionada en la pantalla **O-082 · Membresía vencida** en **Tema Oscuro**, lista para la interacción del usuario.

### 8.2. Procedimiento Exacto y Seguro para Restaurar la Cuenta
Cuando el usuario lo autorice, la cuenta podrá restaurarse a su vigencia original de prueba gratuita de 6 meses mediante cualquiera de los siguientes dos métodos:

#### Método A: Sentencia SQL Directa en Contenedor PostgreSQL QA
Ejecutar en PowerShell:
```powershell
docker exec dentiscan-postgres-test psql -U dentiscan_test_admin -d dentiscan_test_db -c "
UPDATE subscription_schema.subscriptions 
SET 
    status = 'ACTIVE',
    end_date = '2027-04-30 03:41:11.976205+00',
    updated_at = NOW()
WHERE user_id = 'b2830b9f-a653-4a8e-b2df-c015d0687565';
"
```

#### Método B: Script Python Utilizando el Respaldo Inmutable JSON
Ejecutar en PowerShell:
```powershell
python -c "
import json, subprocess

with open(r'C:\Project\DentiScan_Secure\backups\SUBSCRIPTION_BACKUP_CRED_001_DR_CONTROLLED_QA.json', 'r') as f:
    backup = json.load(f)

uid = backup['account']['user_id']
status = backup['original_subscription']['status']
end_date = backup['original_subscription']['end_date']

sql = f\"UPDATE subscription_schema.subscriptions SET status = '{status}', end_date = '{end_date}', updated_at = NOW() WHERE user_id = '{uid}';\"
cmd = ['docker', 'exec', 'dentiscan-postgres-test', 'psql', '-U', 'dentiscan_test_admin', '-d', 'dentiscan_test_db', '-c', sql]
subprocess.run(cmd, check=True)
print('[RESTORE] Cuenta dr.controlled.qa@dentiscan.pe restaurada exitosamente a su estado TRIAL original.')
"
```

---

## 9. DECLARACIÓN DE CUMPLIMIENTO NORMATIVO Y DE SEGURIDAD

1. **Protocolo Cero Texto Plano:** Ninguna contraseña maestra de KeePassXC, token JWT sensible, ni secreto corporativo fue expuesto en logs, código fuente, commits ni Markdown.
2. **Aislamiento de Entorno:** Todas las modificaciones se limitaron estrictamente al contenedor Docker `dentiscan-postgres-test:5433` y a la cuenta `dr.controlled.qa@dentiscan.pe`. Ninguna otra cuenta ni base de producción fue tocada.
3. **Dispositivo Único:** Se operó única y exclusivamente sobre `emulator-5554`, sin abrir nuevos emuladores ni interactuar con dispositivos físicos.
