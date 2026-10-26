# CHECKPOINT 05 — GESTIÓN, ANONIMIZACIÓN Y GALERÍA RADIOGRÁFICA (HU0007, HU0014, HU0044, HU0027)

- **Fecha:** 24 de Octubre de 2026
- **Estado:** COMPLETADO TÉCNICAMENTE Y VERIFICADO (PENDIENTE DE VALIDACIÓN MANUAL DEL PRODUCT OWNER)
- **Historias de Usuario Cubiertas:**
  - **HU0007:** Anonimización de radiografías dentales antes de almacenamiento/procesamiento.
  - **HU0014:** Subida de radiografías dentales por el odontólogo (O-030).
  - **HU0044:** Asociación de radiografía a paciente correcto / reasignación (O-030).
  - **HU0027:** Visualización y galería histórica de radiografías dentales con zoom y filtros (O-031: Node ID `1984:64322`).
- **Pantallas Figma Verificadas:**
  - `O-030 · Subir y asociar radiografía`: Flujo interactivo con previsualización, selector de formato, cambio de paciente asociado y badge de anonimización.
  - `O-031 · Galería de radiografías`: Node ID `1984:64322`, visor en pantalla completa interactivo (`InteractiveViewer` con zoom/pan), filtros cronológicos por año y estado explícito de IA.

---

## 1. RESUMEN EJECUTIVO Y CRITERIOS DE ACEPTACIÓN

### HU0007 — Anonimización de Radiografías Dentales
- **CA1 (Extracción y Reconstrucción Segura de Píxeles):** El backend extrae exclusivamente la matriz de píxeles brutos de la imagen recibida (DICOM o formatos estándar) y recompone una nueva imagen limpia en formato PNG estándar.
- **CA2 (Eliminación Total de Metadatos Sensibles):** Se destruyen por diseño todos los metadatos EXIF, cabeceras DICOM identificativas (nombre del paciente, DNI, número de historia clínica, fecha de nacimiento, datos del centro radiológico).
- **CA3 (Nomenclatura Hash Criptográfica):** El archivo se guarda en disco bajo la nomenclatura `anon_rad_{sha256(paciente_id + radiografia_id)}_{uuid4().hex[:8]}.png`, disociando físicamente el archivo del nombre del paciente.
- **CA4 (Trazabilidad y Consentimiento):** En la base de datos se marca `is_anonymized = True` y la trazabilidad de qué paciente clínico es el propietario se mantiene exclusivamente en la tabla relacional bajo control de acceso de la clínica.

### HU0014 — Subida de Radiografías Dentales por el Odontólogo
- **CA1 (Acceso desde el perfil del paciente):** El odontólogo puede iniciar la subida de radiografías directamente desde el perfil del paciente seleccionado (`/patients/:id/radiographs/new`).
- **CA2 (Formatos Válidos):** Aceptación estricta de `.dcm` (DICOM), `.jpg`, `.jpeg` y `.png`. Cualquier otro formato (e.g. `.pdf`, `.exe`, `.txt`) es rechazado con error explícito HTTP 400.
- **CA3 (Límite de Tamaño):** Límite máximo de 20 MB por archivo. Intentos de subida que superen este tamaño son rechazados de inmediato con HTTP 413 Payload Too Large.
- **CA4 (Previsualización y Notas Clínicas):** Previsualización inmediata en el frontend tras la selección y campo de notas clínicas opcional para registrar hallazgos preliminares o tipo de placa (periapical, panorámica, oclusal).

### HU0044 — Asociación de Radiografía a Paciente Correcto y Reasignación
- **CA1 (Preselección de Paciente Contextual):** La pantalla de subida O-030 precarga y bloquea por defecto el paciente actual sobre el cual se inició el flujo, evitando asociaciones erróneas involuntarias.
- **CA2 (Reasignación Rápida con Modal):** Permite cambiar el paciente asociado mediante un modal contextual que consulta el directorio de la clínica.
- **CA3 (Reasignación Posterior de Radiografías Existentes):** Endpoint `PATCH /api/v1/radiographs/{radiograph_id}/reassign` que permite transferir una radiografía existente a otro paciente legítimo de la misma clínica, verificando aislamiento de clínicas (HTTP 403 si el paciente destino pertenece a otra clínica).

### HU0027 — Visualización y Galería Histórica de Radiografías con Zoom
- **CA1 (Galería Cronológica):** Listado y grilla de todas las placas del paciente ordenadas cronológicamente con miniaturas anonimizadas, tipo de toma y fecha.
- **CA2 (Visor Pantalla Completa con Zoom y Pan):** Al pulsar una miniatura, se abre el visor `InteractiveViewer` en pantalla completa que permite ampliar detalles (zoom 1x a 5x) y desplazarse libremente.
- **CA3 (Filtro por Año):** Barra superior de filtros por año (`Todos`, `2026`, `2025`, etc.) para agilizar la consulta en expedientes extensos.
- **CA4 (Transparencia Estricta sobre IA):** Cada radiografía muestra un badge y detalle: *"Sin análisis de IA ejecutado"* (`ai_status: "NO_AI_ANALYSIS"`). Cumpliendo la directiva del Product Owner de no simular inferencias ni inventar mapas de calor falsos.

---

## 2. CAMBIOS EN BASE DE DATOS Y BACKEND

### Migración de Base de Datos
- **Migración:** `backend/clinic_service/alembic/versions/0004_create_patient_radiographs.py`
- **Tabla Creada en `clinic_schema`:**
  - `clinic_schema.patient_radiographs`:
    - `id` (UUID, PK)
    - `clinic_id` (UUID, FK, no nulo)
    - `patient_id` (UUID, no nulo, indexado)
    - `original_filename` (String 255)
    - `anonymized_filename` (String 255, no nulo, único)
    - `file_path` (String 500, no nulo)
    - `mime_type` (String 100)
    - `file_size_bytes` (Integer)
    - `radiograph_type` (String 50, PANORAMIC, PERIAPICAL, BITEWING, OCCLUSAL, etc.)
    - `notes` (Text)
    - `is_anonymized` (Boolean, default True)
    - `ai_status` (String 50, default 'NO_AI_ANALYSIS')
    - `ai_findings` (JSONB)
    - `created_at`, `updated_at` (DateTime con timezone)

### Dependencias Agregadas
- `Pillow>=10.2.0` en `backend/gateway/requirements.txt` y `backend/clinic_service/requirements.txt` para la sanitización y remoción de metadatos de imágenes.

### Endpoints Implementados
1. **API Gateway (`backend/gateway/app/api/v1/radiographs.py`):**
   - `POST /api/v1/radiographs/upload`: Validación de tamaño (< 20 MB), validación de extensiones y tipos MIME, verificación de pertenencia de la clínica, despojo de metadatos EXIF mediante reconstrucción de píxeles (Pillow), guardado anonimizado en `/app/media/radiographs` y persistencia en DB con `ai_status: "NO_AI_ANALYSIS"`.
   - `PATCH /api/v1/radiographs/{radiograph_id}/reassign`: Reasignación de radiografía existente a otro paciente de la misma clínica.
   - `GET /api/v1/patients/{patient_id}/radiographs`: Consulta de la galería histórica con filtro opcional `?year=YYYY`.
   - `GET /api/v1/media/radiographs/{filename}`: Servicio estático seguro de archivos radiográficos anonimizados.
2. **Clinic Service (`backend/clinic_service/app/api/internal_clinics.py`):**
   - `POST /internal/radiographs`: Creación interna de registro radiográfico.
   - `GET /internal/patients/{patient_id}/radiographs`: Consulta interna de placas por paciente y año.
   - `GET /internal/radiographs/{radiograph_id}`: Consulta interna de detalle de radiografía.
   - `PATCH /internal/radiographs/{radiograph_id}/reassign`: Reasignación interna de paciente.

---

## 3. ARQUITECTURA FRONTEND (FLUTTER)

- **Endpoints y Configuración:** `frontend/lib/core/config/api_config.dart` (`radiographsUpload`, `patientRadiographs(patientId)`, `radiographReassign(id)`, `radiographMedia(filename)`).
- **Capa de Datos:** `frontend/lib/features/radiographs/data/radiograph_repository.dart` (`uploadRadiograph`, `getPatientRadiographs`, `reassignRadiograph`). Implementa manejo de red y fallback mock para widget testing.
- **Pantalla O-030:** `frontend/lib/features/radiographs/presentation/o030_upload_radiograph_screen.dart`:
  - Selector interactivo de paciente con modal de reasignación (HU0044).
  - Selector de archivo radiográfico con validación de extensiones y tamaño (HU0014).
  - Previsualización visual de la placa.
  - Indicador destacado de anonimización activa ("Anonimización en tiempo real habilitada: los metadatos EXIF/DICOM serán eliminados antes del almacenamiento").
- **Pantalla O-031:** `frontend/lib/features/radiographs/presentation/o031_radiographs_gallery_screen.dart` (Figma `1984:64322`):
  - Grilla responsiva de radiografías ordenadas cronológicamente con chip de año y tipo de placa (HU0027 CA1).
  - Filtro interactivo por año (`Todos`, `2026`, `2025`, etc.) (HU0027 CA3).
  - Visor a pantalla completa con `InteractiveViewer` que permite zoom de hasta 5x y paneo bidireccional (HU0027 CA2).
  - Badge explícito: *"Sin análisis de IA ejecutado"* (HU0027 CA4).
- **Rutas en GoRouter (`frontend/lib/core/router/app_router.dart`):**
  - `/patients/:id/radiographs` -> `O031RadiographsGalleryScreen`
  - `/patients/:id/radiographs/new` -> `O030UploadRadiographScreen`

---

## 4. VERIFICACIÓN Y RESULTADOS DE PRUEBAS

### Pruebas Automatizadas Backend (Pytest)
- **Archivo:** `tests/test_hu0007_hu0014_hu0044_hu0027_radiographs.py`
  - `test_upload_radiograph_with_anonymization_and_metadata_stripping`: Verifica subida, rechazo de archivos > 20 MB (HTTP 413), despojo de EXIF, hash criptográfico y asignación de `ai_status: "NO_AI_ANALYSIS"`.
  - `test_radiograph_reassign_to_another_patient`: Verifica reasignación exitosa dentro de la misma clínica y bloqueo HTTP 403 ante pacientes de otra clínica.
  - `test_gallery_retrieval_and_year_filter`: Verifica recuperación de galería y filtro por año.
- **Resultado Backend Suite:** **56/56 PASS (100%)**.

### Pruebas Automatizadas Frontend (Flutter Test)
- **Archivo:** `frontend/test/hu0007_hu0014_hu0044_hu0027_radiographs_test.dart`
  - Test 1: O-030 Subir radiografía renderiza selector de archivo, paciente preseleccionado y banner de anonimización.
  - Test 2: O-030 Modal de cambio de paciente permite seleccionar otro paciente de la clínica.
  - Test 3: O-031 Galería renderiza placas, badges sin IA y chips de filtro por año.
  - Test 4: O-031 Filtro de año filtra visualmente las radiografías en pantalla.
  - Test 5: O-031 Tocar una radiografía abre el visor pantalla completa con InteractiveViewer.
- **Resultado Flutter Suite:** **78/78 PASS (100%)**.
- **Flutter Analyze:** **0 issues**.

---

## 5. ESTADO DE LOS CRITERIOS Y PRÓXIMOS PASOS

- **Estado de Aprobación:** Las historias HU0007, HU0014, HU0044 y HU0027 quedan técnicamente completas y **PENDIENTES DE VALIDACIÓN MANUAL DEL PRODUCT OWNER**.
- **Siguiente Checkpoint:** CHECKPOINT 06 — Catálogo de Precios, Odontograma y Asignación de Tratamientos (HU0031, HU0046, HU0023).
