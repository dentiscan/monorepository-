# DENTISCAN — RECTIFICACIÓN CIENTÍFICA Y CRIPTOGRÁFICA A3.2
## CONCILIACIÓN DE HASHES, INMUTABILIDAD DE CHECKPOINT Y LÍMITES CLÍNICOS

**Fecha:** 22 de Noviembre de 2026  
**Módulo:** EfficientNet-B0 (Clasificador de Severidad)

---

### 1. RECTIFICACIÓN CRIPTOGRÁFICA DEL CHECKPOINT `best.pt`

En la comunicación textual de la entrega anterior A3.1 se transcribió por error una cadena de hash incorrecta (`6554f7129f128e44e9959e9bf9ba2c88f9811f061262d16eb9f3de7492bd8874`).

Se certifica mediante inspección criptográfica directa en disco que el archivo físico `modelo/best.pt`:
- **Tamaño Exacto:** 48,648,331 bytes.
- **Hash SHA-256 Real:** `6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc`.
- **Época:** 76 (Experimento C, Horizonte Extendido).
- **Métricas:** Macro-F1 = 0.787404, Accuracy = 0.874007.

El archivo físico es **idéntico byte por byte** al verificado en A0, A1, A2 y A3. No hubo alteración ni modificación de pesos.

---

### 2. DELIMITACIÓN CLÍNICA Y DE AUDITORÍA

1. **Hash como Prueba de Integridad de Bytes:** El hash SHA-256 demuestra que los bytes de la imagen no fueron alterados durante el tránsito respecto al valor esperado. No acredita por sí mismo la pertinencia clínica del recorte, la cual depende de que el backend valide el estudio del paciente en la base de datos de auditoría.
2. **Clasificación Probabilística D0–D4:** Las predicciones emitidas son puntuaciones técnicas de aprendizaje profundo sin calibración isotónica. La clase D4 indica profundidad radiográfica hacia la cámara pulpar, pero no constituye diagnóstico autónomo de pulpitis o necrosis; el diagnóstico requiere pruebas clínicas presenciales de vitalidad pulpar y percusión realizadas por el odontólogo.
3. **Aislamiento de la Cohorte Test:** Los 342 casos de Test permanecen congelados y aislados, sin haber sido leídos por el modelo.
