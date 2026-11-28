# DENTISCAN — INFORME DE LIMITACIONES Y DEPENDENCIAS PENDIENTES (V-A3)

> [!NOTE]
> Este documento identifica de forma explícita y transparente qué aspectos de seguridad y validación han quedado resueltos dentro del alcance del clasificador EfficientNet-B0 y cuáles corresponden exclusivamente a la fase de integración conjunta (`PENDIENTE_INTEGRACION_CONJUNTA`).

---

### 1. Validaciones Resueltas a Nivel del Adaptador (A3)
- **Frontera de Inferencia Cerrada:** La interfaz pública solo acepta bytes en memoria, eliminando riesgos de Path Traversal o lectura arbitraria de archivos.
- **Rechazo de Autocertificación:** Si un cliente envía `provenance_status`, la petición falla inmediatamente con `ClientSelfCertificationError`.
- **Contratos de Coordenadas Seguros:** No se permiten fallbacks silenciosos para espacios de coordenadas desconocidos ni coordenadas no finitas (`NaN`, `Inf`).
- **Esquemas JSON Validados:** Cumplimiento formal con Draft-07 verificado por `Draft7Validator`.

---

### 2. Dependencias Pendientes de la Integración Conjunta (FastAPI / Base de Datos / Orquestador)
Las siguientes capacidades **no están implementadas actualmente** en el repositorio ni en el paquete del modelo, pues dependen intrínsecamente del backend y la base de datos de producción:

1. **Almacenamiento y Consulta de Hashing de ROI en Base de Datos:**
   - La comprobación de pertenencia de un `roi_id` a un paciente/estudio específico y la verificación del hash contra registros persistentes requiere la integración con los modelos de datos SQLAlchemy/PostgreSQL de DentiScan.
2. **Generación Automatizada de `VerifiedRoiContext` por el Orquestador:**
   - El detector de piezas dentales (YOLO11-Tooth) y el detector de lesiones (YOLO11-Findings) deben conectarse en pipeline para alimentar directamente a EfficientNet-B0 con el recorte en memoria y el contexto de confianza.
3. **Mecanismo de Autenticación JWT en Endpoints Públicos:**
   - La comprobación de identidad del profesional odontólogo y roles de usuario debe implementarse en la capa de transporte HTTP de FastAPI.

---

### 3. Declaración de Estado
- **Estado Técnico del Módulo:** `LISTO_PARA_INTEGRACION_DENTISCAN`
- **Condición Operativa:** `PENDIENTE_INTEGRACION_CONJUNTA`  
  *No se ha modificado ningún archivo de backend FastAPI ni de la aplicación móvil Flutter en esta fase.*
