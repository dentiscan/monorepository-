# CHECKPOINT 06 — CATÁLOGO CLÍNICO, ODONTOGRAMA Y ASIGNACIÓN DE TRATAMIENTOS (HU0031, HU0046, HU0023)

- **Fecha:** 24 de Octubre de 2026
- **Estado:** COMPLETADO TÉCNICAMENTE Y VERIFICADO (PENDIENTE DE VALIDACIÓN MANUAL DEL PRODUCT OWNER)
- **Historias de Usuario Cubiertas:**
  - **HU0031:** Actualización de precios y catálogo de procedimientos de la clínica (O-079: Node ID `1984:55964`, O-080: Node ID `1984:56036`, O-081: Node ID `1984:56051`).
  - **HU0046:** Odontograma interactivo completo con selección de caras y piezas dentales (O-046).
  - **HU0023:** Búsqueda en catálogo, asociación a piezas dentales, precio unitario y notas clínicas (O-046).
- **Pantallas Figma Verificadas:**
  - `O-079 · Catálogo de precios`: Node ID `1984:55964`. Listado clasificado por categorías, buscador reactivo y precios en Soles (PEN).
  - `O-080 · Nuevo procedimiento`: Node ID `1984:56036`. Modal interactivo para alta y edición de procedimientos con validación y nota de no retroactividad.
  - `O-081 · Eliminar procedimiento`: Node ID `1984:56051`. Diálogo de confirmación para desactivación segura sin alterar presupuestos pasados.
  - `O-046 · Odontograma interactivo y plan`: Mapeo de 32 piezas en nomenclatura FDI en cuadrantes 1 a 4 con selección múltiple y plan terapéutico activo.

---

## 1. RESUMEN EJECUTIVO Y CRITERIOS DE ACEPTACIÓN

### HU0031 — Actualización de Precios y Catálogo de Procedimientos
- **CA1 (Actualización exitosa):** El odontólogo puede actualizar en cualquier momento el precio de un procedimiento (ej. Resina Simple de S/. 90 a S/. 115) y los datos se guardan inmediatamente para futuras cotizaciones.
- **CA2 (Retroactividad estricta evitada):** Los procedimientos asignados previamente a pacientes y los presupuestos generados en fechas anteriores congelan el precio pactado originalmente (`price` inmutable en `patient_treatments`), protegiendo la confianza financiera y legal del consultorio.
- **CA3 (Adición de nuevo procedimiento):** El odontólogo puede registrar un nuevo servicio especificando nombre, categoría clínica (`OPERATORIA`, `ENDODONCIA`, `PREVENCION`, `ESTETICA`, `REHABILITACION`, `CIRUGIA`, `ORTODONCIA`, `GENERAL`), precio en Soles (PEN), duración estimada en minutos y descripción.
- **CA4 (Borrado / desactivación de ítem):** Al eliminar un procedimiento, se ejecuta una desactivación lógica (`is_active = False`) que lo retira de las opciones desplegables de selección para nuevos tratamientos, manteniendo la integridad referencial histórica.

### HU0046 — Odontograma Interactivo Completo con Selección de Piezas (FDI)
- **CA1 (Odontograma completo):** Muestra todas las 32 piezas permanentes humanas según el sistema internacional FDI divididas anatómicamente:
  - Maxilar Superior: Cuadrante 1 (18 al 11, derecho) y Cuadrante 2 (21 al 28, izquierdo).
  - Mandíbula Inferior: Cuadrante 4 (48 al 41, derecho) y Cuadrante 3 (31 al 38, izquierdo).
- **CA2 (Selección individual):** Al pulsar una pieza dental, queda resaltada visualmente con borde y resplandor cian característico (`#00B4D8`), indicando que está lista para asignarle un hallazgo o tratamiento.
- **CA3 (Selección múltiple de piezas):** Permite seleccionar dos o más piezas de manera continua (ej. piezas 16 y 26 simultáneamente para sellantes o resinas), actualizando el contador reactivo ("2 piezas seleccionadas") y multiplicando atómicamente el presupuesto estimado.
- **CA4 (Validación de pieza faltante):** Si el procedimiento exige una pieza dental obligatoria y se intenta confirmar sin selección, el sistema informa y bloquea la operación preventivamente.

### HU0023 — Búsqueda en Catálogo, Asociación a Piezas y Registro Clínico
- **CA1 (Búsqueda en catálogo):** Buscador reactivo y dropdown filtrable que consulta los procedimientos de la clínica con sus precios vigentes.
- **CA2 (Asociación a piezas):** Vinculación directa de las piezas seleccionadas en el odontograma al tratamiento elegido.
- **CA3 (Datos obligatorios y trazabilidad):** Registro simultáneo de procedimiento, piezas, precio unitario congelado, superficie dental (`O`, `M`, `D`, `V`, `P/L`, `GENERAL`) y notas clínicas del odontólogo. Se genera automáticamente un evento clínico `TREATMENT_PLAN` en la línea de tiempo del paciente (HU0053) y se actualiza el estado de las piezas dentales involucradas a `IN_TREATMENT` (HU0057).
- **CA4 (Edición y eliminación del tratamiento):** Vista dedicada "Plan de Tratamientos" que totaliza el presupuesto, permite editar notas o precios de tratamientos registrados y eliminarlos individualmente sin alterar el resto del expediente.

---

## 2. CAMBIOS EN BASE DE DATOS Y BACKEND

### Migración de Base de Datos
- **Migración:** `backend/clinic_service/alembic/versions/0005_create_clinic_procedures_and_patient_treatments.py`
- **Tablas Creadas en `clinic_schema`:**
  1. `clinic_schema.clinic_procedures`:
     - `id` (UUID, PK)
     - `clinic_id` (UUID, FK a `clinics.id`, ondelete='CASCADE', indexado)
     - `name` (String 150, no nulo)
     - `category` (String 50, default 'GENERAL')
     - `price` (Float, no nulo)
     - `currency` (String 3, default 'PEN')
     - `estimated_duration_minutes` (Integer, default 45)
     - `description` (Text, opcional)
     - `is_active` (Boolean, default True)
     - `created_at`, `updated_at` (DateTime con timezone)
  2. `clinic_schema.patient_treatments`:
     - `id` (UUID, PK)
     - `patient_id` (UUID, no nulo, indexado)
     - `clinic_id` (UUID, FK a `clinics.id`, ondelete='CASCADE', indexado)
     - `dentist_id` (UUID, opcional)
     - `procedure_id` (UUID, FK a `clinic_procedures.id`, ondelete='SET NULL', opcional)
     - `procedure_name` (String 150, no nulo, congelado históricamente)
     - `procedure_category` (String 50, default 'GENERAL')
     - `tooth_number` (Integer, opcional, FDI 11-48)
     - `tooth_surface` (String 20, default 'GENERAL')
     - `price` (Float, no nulo, congelado históricamente)
     - `status` (String 30, default 'PLANNED')
     - `clinical_notes` (Text, opcional)
     - `created_at`, `updated_at` (DateTime con timezone)

### Endpoints Implementados
1. **API Gateway (`backend/gateway/app/api/v1/procedures.py`):**
   - `GET /api/v1/procedures`: Listar catálogo con filtros (`?category=...&search=...&active_only=true`).
   - `POST /api/v1/procedures`: Alta de nuevo procedimiento con validación de costo (HU0031 CA3).
   - `PUT /api/v1/procedures/{procedure_id}`: Actualización de precio y datos de procedimiento (HU0031 CA1).
   - `DELETE /api/v1/procedures/{procedure_id}`: Desactivación lógica de procedimiento (HU0031 CA4).
   - `GET /api/v1/patients/{patient_id}/treatments`: Consulta de tratamientos del paciente (HU0023).
   - `POST /api/v1/patients/{patient_id}/treatments`: Asociación atómica de tratamiento a una o múltiples piezas (HU0046 CA2/CA3, HU0023 CA2/CA3) con actualización de `ToothState` y registro de evento en línea de tiempo (HU0053).
   - `PUT /api/v1/treatments/{treatment_id}`: Modificación de precio, estado o notas clínicas (HU0023 CA4).
   - `DELETE /api/v1/treatments/{treatment_id}`: Eliminación individual de ítem del plan (HU0023 CA4, HU0031 CA2).
2. **Clinic Service (`backend/clinic_service/app/api/internal_clinics.py`):**
   - Endpoints internos homólogos con soporte de auto-siembra (`DEFAULT_PROCEDURES`) para clínicas nuevas.

---

## 3. ARQUITECTURA FRONTEND (FLUTTER)

- **Endpoints y Configuración:** `frontend/lib/core/config/api_config.dart` (`procedures`, `procedure(id)`, `patientTreatments(patientId)`, `treatment(id)`).
- **Capa de Datos:** `frontend/lib/features/patients/data/treatment_repository.dart` con soporte de red Dio y persistencia en memoria segura durante pruebas (`FLUTTER_TEST`).
- **Pantalla O-079:** `frontend/lib/features/patients/presentation/screens/o079_pricing_catalog_screen.dart` (Figma `1984:55964`):
  - Buscador reactivo en tiempo real y chips de categorías.
  - Tarjetas de procedimientos con precios en Soles destacados en verde, duración y descripción.
  - Botones de acción rápida: Edición (O-080) y Desactivación (O-081).
  - FloatingActionButton flotante para "+ Nuevo Procedimiento".
- **Modal O-080:** `frontend/lib/features/patients/presentation/screens/o080_procedure_modal.dart` (Figma `1984:56036`):
  - Formulario con validación de nombre, categoría, precio numérico, duración y especificaciones clínicas.
  - Nota informativa visual de no retroactividad sobre presupuestos existentes.
- **Diálogo O-081:** `frontend/lib/features/patients/presentation/screens/o081_delete_procedure_dialog.dart` (Figma `1984:56051`):
  - Diálogo de confirmación con advertencia de impacto no retroactivo.
- **Pantalla O-046:** `frontend/lib/features/patients/presentation/screens/o046_odontogram_screen.dart`:
  - Visualización anatómica de las 32 piezas en cuadrantes FDI maxilar y mandibular.
  - Selección individual y múltiple interactiva con conteo de piezas.
  - Modal contextual de asignación de tratamiento con selector de procedimientos del catálogo, selector de caras (Oclusal, Mesial, Distal, Vestibular, Palatina/Lingual), cálculo dinámico de presupuesto total y notas clínicas.
  - Pestaña de Plan de Tratamientos con totalizador y control de ítems registrados.
- **Rutas en GoRouter (`frontend/lib/core/router/app_router.dart`):**
  - `/procedures/pricing` -> `O079PricingCatalogScreen`
  - `/patients/:id/odontogram` -> `O046OdontogramScreen`
- **Accesos Rápidos en Perfil Clínico:** Botones directos a `Odontograma` y `Radiografías` integrados en la grilla de acciones de `O022PatientClinicalProfileScreen`.

---

## 4. VERIFICACIÓN Y RESULTADOS DE PRUEBAS

### Pruebas Automatizadas Backend (Pytest)
- **Archivo:** `tests/test_hu0031_hu0046_hu0023_procedures_odontogram.py`
  - `test_hu0031_procedures_catalog_crud_and_non_retroactivity`: Verifica auto-siembra, actualización de precio, preservación estricta de precio histórico en tratamientos pasados (HU0031 CA2), alta de nuevos ítems y desactivación lógica del catálogo activo.
  - `test_hu0046_odontogram_multiple_teeth_selection_and_status`: Verifica asociación múltiple a piezas [16, 26] y transición de estado dental en FDI a `IN_TREATMENT`.
  - `test_hu0023_treatment_management_and_timeline`: Verifica búsqueda en catálogo por categoría, asociación con notas, emisión de evento en la línea de tiempo clínica, edición y eliminación de tratamientos.
- **Resultado Backend Suite:** **59/59 PASS (100%)**.

### Pruebas Automatizadas Frontend (Flutter Test)
- **Archivo:** `frontend/test/hu0031_hu0046_hu0023_procedures_odontogram_test.dart`
  - Test 1: O-079 renderiza búsqueda, chips de categorías, ítems y botón flotante.
  - Test 2: O-080 abre modal de nuevo procedimiento y lo incorpora al catálogo.
  - Test 3: O-081 muestra confirmación con advertencia de no retroactividad y desactiva el ítem.
  - Test 4: O-046 renderiza 32 piezas FDI y permite selección múltiple interactiva.
  - Test 5: O-046 Asigna tratamiento al plan y lo visualiza en la pestaña del Plan de Tratamientos.
- **Resultado Flutter Suite:** **83/83 PASS (100%)**.
- **Flutter Analyze:** **0 issues**.

---

## 5. ESTADO DE LOS CRITERIOS Y PRÓXIMOS PASOS

- **Estado de Aprobación:** Las historias HU0031, HU0046 y HU0023 quedan técnicamente implementadas y **PENDIENTES DE VALIDACIÓN MANUAL DEL PRODUCT OWNER**.
- **Siguiente Checkpoint:** CHECKPOINT 07 — Presupuestos, Planes de Tratamiento y Reportes Formales (HU0024, HU0048, HU0025, HU0047).
