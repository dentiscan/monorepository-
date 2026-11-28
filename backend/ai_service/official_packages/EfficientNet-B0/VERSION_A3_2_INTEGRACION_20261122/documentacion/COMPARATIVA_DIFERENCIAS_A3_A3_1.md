# DENTISCAN — COMPARATIVA DE DIFERENCIAS TÉCNICAS A3 → A3.1
## BLINDAJE DE PROCEDENCIA, IDENTIDAD DENTAL Y ESQUEMAS

**Fecha:** 22 de Noviembre de 2026  
**Módulo:** EfficientNet-B0 — Adaptador de Severidad de Caries  
**Versión Previa:** A3 (`VERSION_A3_INTEGRACION_20261122`)  
**Versión Actual:** A3.1 (`VERSION_A3_1_INTEGRACION_20261122`)  

---

### TABLA COMPARATIVA DE CONTROLES IMPLEMENTADOS

| Control / Dimensión | Versión A3 | Versión A3.1 (Actual) | Impacto de Seguridad |
|:---|:---|:---|:---|
| **Estructura de `VerifiedRoiContext`** | Clase mutable ordinaria. Atributos modificables en tiempo de ejecución. | `@dataclass(frozen=True)` estrictamente inmutable. | Elimina alteración accidental o maliciosa del contexto en memoria. |
| **Obligatoriedad de `roi_sha256`** | Opcional (`Optional[str] = None`). | **Obligatorio** con validación regex `^[a-fA-F0-9]{64}$`. | Garantiza vinculación criptográfica verificable de los bytes del ROI. |
| **Prioridad de `tooth_id`** | El metadato del llamador tenía prioridad sobre el contexto (`meta.get("tooth_id") or ctx.tooth_id`). | **Prioridad absoluta al contexto verificado**. Discrepancias del llamador lanzan `ToothIdMismatchError`. | Previene que el cliente asigne una severidad a una pieza dental errónea. |
| **Protección de Bounding Box** | El llamador podía enviar cualquier `bbox` re-recortando la imagen libremente. | Si existe contexto certificado, el `bbox` del llamador debe coincidir exactamente con el autorizado (`crop_bbox` o `study_bbox`). Si discrepa, lanza `UnauthorizedRoiBoundingBoxError`. | Impide que un llamador reclasifique una región no autorizada bajo un ROI aprobado. |
| **Validación de Esquema JSON** | Parcial (solo algunas validaciones manuales de tipos). | **Validación formal contra `input_metadata.schema.json`** (con `jsonschema` y fallback estricto incorporado). Campos extra rechazados. | Contrato de interfaz 100% blindado y predecible. |
| **Guía de Integración FastAPI** | Calculaba hash sobre bytes enviados por el cliente. | **Flujo estricto de 8 pasos en servidor**: autenticación, consulta a BD confiable de auditoría, obtención de bytes de storage interno y contraste de hash. | Zero-Trust verificado: Flutter nunca auto-certifica procedencia. |
| **Suite de Pruebas Unitarias** | 20 pruebas unitarias (0.353s CPU). | **28 pruebas unitarias (+8 pruebas de seguridad específicas)**. | Cobertura total de los nuevos vectores de ataque y validación de contrato. |
| **Checkpoint `best.pt`** | Época 76 (48,648,331 bytes, SHA-256 `6554f712...`). | **IDÉNTICO e INMUTABLE** (48,648,331 bytes, SHA-256 `6554f712...`). | Cero reentrenamiento; pesos 100% preservados. |
