# DENTISCAN — ENTREGABLE TÉCNICO CHECKPOINT 02
## HU0039 (CÓDIGO Y QR DE VINCULACIÓN) Y HU0026 (DIRECTORIO INTEGRADO Y BÚSQUEDA)

- **Fecha:** 24 de Octubre de 2026
- **Rol:** Odontólogo / Administrador Clínico
- **Épica:** `EPICA0005 - Gestión de Pacientes, Historial, Comunicación y Agenda`
- **Estado de Aprobación PO:** **PENDIENTE DE VALIDACIÓN MANUAL DEL PRODUCT OWNER** (Implementación técnica, pruebas unitarias e integración completadas al 100%).

---

## 1. RESUMEN EJECUTIVO

En este Checkpoint 02 se implementó de forma completa de extremo a extremo el flujo de vinculación de pacientes a la clínica dental y el directorio centralizado de pacientes del odontólogo:

1. **Modalidad A (Código Compartido Permanente de Clínica - O-016 / O-091):**
   - Asociado permanentemente a la clínica dental autenticada.
   - Sin vencimiento temporal por fecha.
   - Límite estricto de 20 vinculaciones exitosas por código (`max_uses = 20`).
   - Contador en tiempo real (`X / 20 vinculaciones usadas`) y barra de progreso.
   - Prohibición de reutilización al alcanzar 20/20 (`EXHAUSTED`).
   - Pantalla de código QR grande (`O-091 · 1984:53086`) para escaneo presencial en consultorio.

2. **Modalidad B (Invitación Individual - O-090 / O-153):**
   - Código único de uso único (`max_uses = 1`, prefijo `INV-XXXXXXXX`).
   - Caducidad automática de 48 horas tras su generación.
   - Estados controlados: `ACTIVE`, `USED`, `EXPIRED`.
   - Soporte opcional de nombre del paciente pre-asignado.
   - Operaciones atómicas con `SELECT ... FOR UPDATE` en PostgreSQL para impedir doble uso concurrente.

3. **Directorio Integrado de Pacientes (O-016 · 1984:64502 / O-017 · 1984:64815):**
   - Ordenamiento alfabético estricto de la A a la Z por defecto (`full_name ASC`).
   - Búsqueda en tiempo real por coincidencia parcial de texto insensible a mayúsculas/minúsculas.
   - Manejo de estado vacío ("No se encontraron pacientes para '$query'").
   - Navegación al expediente clínico de la persona.
   - Modal de filtros y ordenamiento (`O-017`).
   - Aislamiento estricto multitenant por clínica (`clinic_id`).

---

## 2. PANTALLAS FIGMA IMPLEMENTADAS Y CONTRASTADAS

| Pantalla | Nombre en Figma EXPORTACIONES | Node ID Verificado | Componente Flutter | Ruta |
| :--- | :--- | :--- | :--- | :--- |
| **O-016** | `O-016 · Directorio de pacientes` | `1984:64502` | `O016PatientsDirectoryScreen` | `/patients` |
| **O-017** | `O-017 · Filtros de Pacientes` | `1984:64815` | `O017PatientFiltersModal` | Modal BottomSheet |
| **O-090** | `O-090 · Invitar paciente` | `1984:52978` | `O090InvitePatientScreen` | `/patients/invite` |
| **O-091** | `O-091 · Código de vinculación` | `1984:53086` | `O091LinkingCodeScreen` | `/patients/qr` |
| **O-092** | `O-092 · Historial de invitaciones` | `1984:53114` | `O092InvitationsHistoryScreen` | `/patients/history` |
| **O-153** | `O-153 · Nueva invitación` | `1984:53157` | Formulario en `O090InvitePatientScreen` | `/patients/invite` |

---

## 3. VERIFICACIÓN DE CRITERIOS DE ACEPTACIÓN OFICIALES

### HU0026 — Directorio Integrado y Búsqueda de Pacientes
- [x] **CA1 (Búsqueda exitosa):** Al escribir "Juan" en la barra de búsqueda, la lista se filtra mostrando exclusivamente a los pacientes cuyo nombre contiene Juan.
- [x] **CA2 (Búsqueda sin resultados):** Al escribir un término sin coincidencias, la app muestra de forma clara: *"No se encontraron pacientes para '$query'"*.
- [x] **CA3 (Navegación al perfil):** Al pulsar sobre la tarjeta del paciente, se inicia la navegación hacia el expediente/perfil clínico.
- [x] **CA4 (Ordenamiento alfabético):** Al acceder por primera vez sin filtros, los pacientes aparecen ordenados de la A a la Z.

### HU0039 — Código y QR de Vinculación de Clínica
- [x] **CA1 (Generación):** El sistema genera códigos únicos y QR asociados a la clínica (tanto permanentes para la clínica como individuales).
- [x] **CA2 (Vigencia):** El sistema expone y visualiza el estado (`ACTIVE`, `USED`, `EXHAUSTED`, `EXPIRED`) y la caducidad (48h para individual; permanente para compartido).
- [x] **CA3 (Uso único / límite):** Las invitaciones individuales se invalidan tras 1 solo uso; el código compartido se bloquea tras 20 usos exactos.
- [x] **CA4 (Trazabilidad):** Tras el canje de la invitación, el paciente queda vinculado a la clínica y aparece de inmediato en el directorio de la clínica.

---

## 4. ENDPOINTS BACKEND Y ESQUEMAS

### `dentiscan-clinic`
- `GET /internal/clinics/{clinic_id}/invitations/shared` (Modalidad A: genera/obtiene código permanente 20 usos).
- `POST /internal/clinics/{clinic_id}/invitations/individual` (Modalidad B: genera código individual 1 uso 48 horas).
- `GET /internal/clinics/{clinic_id}/invitations` (historial completo de invitaciones de la clínica).
- `POST /internal/invitations/redeem` (canje transaccional con bloqueo de fila `with_for_update()`).

### `dentiscan-identity`
- `GET /internal/patients/by-clinic/{clinic_id}?search=...` (directorio ordenado por `full_name ASC`).
- `POST /internal/patients/{patient_id}/link-clinic` (asociación de clínica al perfil del paciente).

### `dentiscan-gateway`
- `GET /api/v1/patients/directory?search=...` (protegido con Bearer token odontólogo).
- `GET /api/v1/clinics/invitations/shared` (protegido odontólogo).
- `POST /api/v1/clinics/invitations/individual` (protegido odontólogo).
- `GET /api/v1/clinics/invitations` (protegido odontólogo).
- `POST /api/v1/invitations/redeem` (público / autenticado para canje).

---

## 5. EVIDENCIA DE PRUEBAS AUTOMATIZADAS

- **Pytest:** 47/47 PASS (`test_hu0039_hu0026_invitations_directory.py` y regresión completa).
- **Flutter Test:** 66/66 PASS (`hu0039_hu0026_patients_test.dart` y suite completa).
- **Flutter Analyze:** 0 issues found.
- **Docker Containers:** 6/6 healthy.
