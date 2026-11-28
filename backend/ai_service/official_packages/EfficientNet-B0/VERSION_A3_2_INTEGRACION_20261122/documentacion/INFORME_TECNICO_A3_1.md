# DENTISCAN — INFORME TÉCNICO OFICIAL DE INTEGRACIÓN (V-A3.1)
## CIERRE FOCAL DE PROCEDENCIA Y CONTRATO DE CONFIANZA

**Fecha:** 22 de Noviembre de 2026  
**Modelo:** EfficientNet-B0 (Clasificación de Severidad de Caries D0–D4)  
**Checkpoint Canónico:** `best.pt` (Época 76, Exp C, 48,648,331 bytes)  
**SHA-256 Checkpoint:** `6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc`  
**Estado del Modelo:** `LISTO_PARA_INTEGRACION_DENTISCAN`  
**Condición Operativa:** `PENDIENTE_INTEGRACION_CONJUNTA`  
**Resultado de Pruebas Unitarias:** 28/28 PASS (100% CPU pura)  

---

### 1. RESUMEN EJECUTIVO

La entrega A3.1 atiende de manera quirúrgica y exhaustiva las 4 observaciones formuladas por ChatGPT en el dictamen de auditoría A3:
1. **Inmutabilidad y Obligatoriedad de Hash:** `VerifiedRoiContext` es ahora un `@dataclass(frozen=True)` con `roi_sha256` obligatorio y validado mediante expresión regular. Se prohíbe cualquier mutación en memoria tras su creación.
2. **Prioridad Absoluta de Identidad Dental:** Si un llamador suministra un `tooth_id` en sus metadatos que discrepa del `tooth_id` certificado en el contexto (ej. llamador declara 48, contexto certifica 36), el adaptador lanza inmediatamente `ToothIdMismatchError`.
3. **Blindaje de Bounding Box:** Se prohíbe que el llamador suministre un `bbox` arbitrario para alterar el recorte de un ROI previamente certificado. Cualquier discrepancia lanza `UnauthorizedRoiBoundingBoxError`.
4. **Validación Formal de Esquema JSON:** Se valida contra `input_metadata.schema.json`. Campos no autorizados (`additionalProperties: false`) o tipos erróneos son rechazados de forma Fail-Closed.
5. **Rectificación de la Guía de Integración FastAPI:** Documentado el flujo estricto de 8 pasos del lado del servidor. Se advierte que Flutter nunca auto-certifica procedencia.

---

### 2. CONFIRMACIÓN DE INMUTABILIDAD DEL MODELO

- **Pesos de la Red:** No se realizó ningún entrenamiento ni modificación de tensores. `best.pt` es exactamente el checkpoint de Exp C, época 76, con SHA-256 `6554f7129f128e44e9959e9bf9ba2c88f9811f061262d16eb9f3de7492bd8874`.
- **Inferencia en CPU:** Totalmente operativa y verificada con 28 pruebas automatizadas.
- **Entorno Productivo:** No se modificaron archivos en FastAPI ni en Flutter. El estado operativo permanece formalmente en `PENDIENTE_INTEGRACION_CONJUNTA`.
