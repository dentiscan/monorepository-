# CHECKPOINT 03 — DASHBOARD CLÍNICO Y FILTROS MULTIDIMENSIONALES (HU0050 Y HU0051)

- **Fecha:** 24 de Octubre de 2026
- **Estado:** COMPLETADO TÉCNICAMENTE Y VERIFICADO (PENDIENTE DE VALIDACIÓN MANUAL DEL PRODUCT OWNER)
- **Historias de Usuario Cubiertas:**
  - **HU0050:** Dashboard Clínico del Odontólogo (Métricas de clínica y lista de casos recientes).
  - **HU0051:** Filtros y Búsqueda Avanzada de Casos en Dashboard.
- **Pantallas Figma Verificadas:**
  - `O-005 · Panel clínico (Dashboard)`: Node ID `1984:49495` y variante `1984:82357`.
  - `O-017 · Filtros de pacientes / casos`: Node ID `1984:64815`.

---

## 1. RESUMEN EJECUTIVO Y CRITERIOS DE ACEPTACIÓN

### HU0050 — Dashboard Clínico del Odontólogo
- **CA1 (Métricas Clínicas Reales):** Visualización de tarjetas métricas calculadas auténticamente desde PostgreSQL (`total_patients`, `pending_reviews`, `active_treatments`, `high_priority_cases`).
- **CA2 (Casos Prioritarios con Distinción Manual):** Los casos clínicos muestran la prioridad asignada explícitamente como manual (`is_manual_priority: true`, `"Prioridad Alta (Manual)"`), respetando la directiva de no simular ni inventar severidades de Inteligencia Artificial.
- **CA3 (Navegación Integrada):** Clic en un paciente o caso navega directamente a su expediente clínico (`/patients/:id`).
- **CA4 (Manejo de Estados Vacíos):** Cuando la clínica no cuenta con pacientes o cuando un filtro no arroja resultados, se presenta un estado visual descriptivo sin inventar datos falsos ni mockups engañosos.

### HU0051 — Filtros y Búsqueda de Casos en Dashboard
- **CA1 (Filtrado Multidimensional):** Filtros combinables por prioridad (`HIGH`, `MEDIUM`, `LOW`, `NONE`), estado de tratamiento (`PENDING`, `IN_PROGRESS`, `COMPLETED`) y estado de pago (`PENDING`, `PARTIAL`, `PAID`).
- **CA2 (Chips Visuales de Filtros Activos):** Indicador dinámico de filtros aplicados en el header con posibilidad de remover filtros individualmente.
- **CA3 (Ordenamiento Flexible):** Capacidad de ordenar por prioridad descendente (`priority_desc`), nombre alfabético (`name_asc`) o casos más recientes (`recent_desc`).
- **CA4 (Restablecimiento / Limpiar Filtros):** Botón `"Limpiar filtros"` que reinicia inmediatamente el conjunto de filtros aplicados y restaura la visualización completa de los pacientes de la clínica.

---

## 2. CAMBIOS EN BASE DE DATOS Y BACKEND

### Migración de Base de Datos
- **Migración:** `backend/identity_service/alembic/versions/0005_add_clinical_status_to_patient_profiles.py`
- **Tabla modificada:** `identity_schema.patient_profiles`
- **Columnas agregadas:**
  - `priority`: VARCHAR(20) DEFAULT 'NONE' (`HIGH`, `MEDIUM`, `LOW`, `NONE`).
  - `treatment_status`: VARCHAR(30) DEFAULT 'PENDING' (`PENDING`, `IN_PROGRESS`, `COMPLETED`).
  - `payment_status`: VARCHAR(30) DEFAULT 'PENDING' (`PENDING`, `PARTIAL`, `PAID`).
  - `notes`: TEXT (nullable).
- **Ejecución:** Aplicada en el contenedor `dentiscan-identity` y persistida en PostgreSQL.

### Endpoints Implementados / Actualizados
1. `GET /api/v1/clinics/dashboard`:
   - Enrutado a través de `dentiscan-gateway` hacia `dentiscan-identity`.
   - Soporta parámetros de consulta `priority`, `treatment_status`, `payment_status`, `order_by`.
   - Retorna métricas cuantitativas y casos clínicos etiquetados con distinción de prioridad manual.
2. `PATCH /api/v1/patients/{patient_id}/status`:
   - Permite al odontólogo actualizar la prioridad clínica, estado de tratamiento y estado de pago de forma atómica.
3. `GET /internal/patients/by-clinic/{clinic_id}`:
   - Endpoint interno en `dentiscan-identity` con soporte de filtrado dinámico SQL y joins con perfiles clínicos.

---

## 3. IMPLEMENTACIÓN EN FRONTEND (FLUTTER)

- **Repositorio y Estado:**
  - `DashboardRepository` (`frontend/lib/features/dashboard/data/dashboard_repository.dart`): Cliente HTTP con manejo seguro de errores de red y protección en entornos de test.
  - `DashboardController` (`frontend/lib/features/dashboard/presentation/controllers/dashboard_controller.dart`): Controlador de estado para métricas, casos clínicos y filtros aplicados.
- **Componentes UI de Alta Fidelidad:**
  - `O005ClinicDashboardScreen` (`frontend/lib/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart`):
    - Tarjetas métricas interactivas (`Total Pacientes`, `Por Revisar`, `En Tratamiento`, `Prioridad Alta`).
    - Chips de filtros activos con opción de remoción rápida.
    - Badges de prioridad visualmente diferenciados (`Prioridad Alta (Manual)` en rojo, `Media (Manual)` en naranja).
    - Estado vacío con ilustración y botón `"Limpiar filtros"`.
  - `O017DashboardFiltersModal` (`frontend/lib/features/dashboard/presentation/screens/o017_dashboard_filters_modal.dart`):
    - Modal BottomSheet alineado con Figma `1984:64815`.
    - Selector segmentado para prioridad, estado de tratamiento, estado de pago y ordenamiento.
    - Botones de acción `"Limpiar filtros"` y `"Aplicar filtros"`.

---

## 4. PRUEBAS AUTOMATIZADAS Y VERIFICACIÓN

- **Backend Pytest:**
  - Suite específica: `tests/test_hu0050_hu0051_dashboard_filters.py` (3 tests ejecutados y aprobados).
  - Suite de regresión completa: **50/50 tests PASSED**.
- **Frontend Flutter Test:**
  - Suite específica: `frontend/test/hu0050_hu0051_dashboard_test.dart` (3 tests ejecutados y aprobados).
  - Suite de regresión completa: **69/69 tests PASSED**.
- **Flutter Analyze:**
  - `0 issues found`.

---

## 5. TRAZABILIDAD Y REGISTRO GIT

- **Commit:** *Registrado en bitácora*
- **Tag:** `checkpoint-odontologo-03-complete`
- **Estado Formal:** PENDIENTE DE VALIDACIÓN MANUAL POR EL PRODUCT OWNER.
