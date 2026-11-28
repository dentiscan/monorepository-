# DENTISCAN — INFORME TÉCNICO OFICIAL: EFFICIENTNET-B0 (V-A3)

## 1. Denominación y Estados Oficiales
- **Denominación Oficial:** **"EfficientNet-B0 — Modelo oficial seleccionado para la clasificación de severidad de lesiones cariosas de DentiScan."**
- **Estado de Selección:** `MODELO_OFICIAL_DENTISCAN`
- **Estado Técnico:** `ENTRENAMIENTO_FINALIZADO`
- **Estado de Implementación:** `LISTO_PARA_INTEGRACION_DENTISCAN`
- **Condición Operativa:** `PENDIENTE_INTEGRACION_CONJUNTA`
- **Certificación Clínica:** `NO CERTIFICADA`

---

## 2. Checkpoint Canónico Certificado
- **Archivo:** `best.pt`
- **Experimento:** Exp C (Horizonte Extendido de 200 épocas)
- **Época Óptima Guardada:** Época 76
- **Tamaño Exacto:** 48,648,331 bytes
- **SHA-256 Canónico:** `6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc`

### Justificación Técnica de Carga Segura:
El parámetro `weights_only=False` de PyTorch se utiliza de forma informada y controlada debido a que el checkpoint original incluye tipos de numpy en el diccionario del optimizador. La seguridad frente a deserialización queda garantizada mediante la verificación previa obligatoria del hash SHA-256 antes de llamar a `torch.load()`.

---

## 3. Resumen de Novedades de Seguridad e Interoperabilidad en la Versión A3
1. **Frontera de Confianza Cero y Rechazo de Autocertificación:** Se eliminó la capacidad del cliente de autoasignarse `provenance_status`. La verificación de procedencia exige la provisión de un `VerifiedRoiContext` emitido por el backend, vinculando el hash de la imagen y el identificador del ROI.
2. **Prohibición de Acceso Local en Interfaz Pública:** Se eliminó el parámetro `allow_local_path` de la firma de `predict()`. La interfaz pública acepta exclusivamente bytes en memoria (`bytes` o `io.BytesIO`), rechazando rutas locales (`ArbitraryPathAccessError`).
3. **Validación Exhaustiva de Metadatos:** Se exige que `roi_id` sea una cadena no vacía (rechazando tipos numéricos) y que `coordinate_space` sea estrictamente `"ABSOLUTE_PIXEL"` o `"NORMALIZED_0_1"`, eliminando conversiones permisivas.
4. **Conformidad con Draft-07 de JSON Schema:** Ambos esquemas (`input_metadata.schema.json` y `output.schema.json`) contienen literalmente la clave `$schema` y han sido validados exitosamente mediante `Draft7Validator.check_schema()`.
5. **Suite de Regresión Automatizada V-A3:** 20/20 pruebas PASS al 100% (0.353s, 0 errores, 0 fallos).
