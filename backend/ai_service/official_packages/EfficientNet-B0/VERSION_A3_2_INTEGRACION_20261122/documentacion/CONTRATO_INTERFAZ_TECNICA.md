# DENTISCAN — CONTRATO DE INTERFAZ TÉCNICA E INTEGRACIÓN (V-A3)

## 1. Modelo de Confianza Cero y Separación de Interfaces
Para blindar el sistema contra orígenes no confiables y evitar la falsificación de procedencia, el adaptador EfficientNet-B0 Versión A3 implementa una frontera de confianza estricta:

```
[ Dispositivo Móvil / Flutter ]
       │
       │ 1. HTTP POST (multipart/form-data con autenticación JWT de sesión)
       │    - image: [Bytes de radiografía o estudio dental]
       │    - metadata: {"tooth_notes": "...", "patient_ref": "..."}
       │    (El cliente externo NUNCA envía "provenance_status")
       ▼
[ Backend FastAPI (Servidor Central DentiScan) ]
       │
       │ 2. Autenticación, validación de permisos de usuario y registro de estudio.
       │ 3. Invocación del detector de hallazgos (YOLO11-Findings) para recortar el diente.
       │ 4. Generación obligatoria del contexto de confianza interno:
       │    trusted_context = VerifiedRoiContext(
       │        roi_id="ROI_STUDY45_TOOTH16",
       │        source_pipeline="YOLO11_FINDINGS_ROI",
       │        image_sha256=hashlib.sha256(roi_crop_bytes).hexdigest(),
       │        verified_by="DENTISCAN_FASTAPI_BACKEND"
       │    )
       ▼
[ Adaptador de Severidad A3 (EfficientNetB0SeverityAdapter) ]
       │
       │ 5. Invocación estricta: adapter.predict(roi_crop_bytes, trusted_context=trusted_context)
       │    ├── a. Rechazo absoluto de rutas locales en interfaz pública (solo bytes en memoria).
       │    ├── b. Verificación de hash SHA-256 entre bytes y trusted_context.
       │    ├── c. Rechazo de intentos de autodeclaración del cliente (ClientSelfCertificationError).
       │    ├── d. Verificación de formato en crudo (PNG, JPEG, TIFF, BMP; rechaza GIF/WebP).
       │    ├── e. Validación matemática estricta de bbox (ABSOLUTE_PIXEL o NORMALIZED_0_1).
       │    └── f. Inferencia canónica Exp C (LetterboxResize 224x224, fill=0).
       ▼
[ Respuesta JSON Conforme a Draft-07 hacia Flutter ]
```

---

## 2. Reglas de Validación de la Interfaz Pública `predict()`
1. **Entrada de Imagen en Memoria:**
   - La firma pública es `predict(image_bytes: Union[bytes, io.BytesIO], metadata=None, trusted_context=None)`.
   - Se eliminó el parámetro `allow_local_path`. Cualquier intento de pasar rutas del sistema de archivos (`str`, `Path`) es rechazado con `ArbitraryPathAccessError`.
2. **Rechazo de Autocertificación del Cliente:**
   - Si `metadata` contiene la clave `provenance_status`, se lanza de inmediato `ClientSelfCertificationError`. Ningún cliente externo puede autodeclarar que su imagen proviene de un flujo verificado.
3. **Validación de Identificador (`roi_id`):**
   - Debe ser estrictamente un `str` no vacío. Valores numéricos (enteros, flotantes) generan `MetadataValidationError`.
4. **Validación de Bounding Box y Espacio de Coordenadas:**
   - Si se proporciona `bbox`, el campo `coordinate_space` es **obligatorio** y debe ser estrictamente `"ABSOLUTE_PIXEL"` o `"NORMALIZED_0_1"`. Cualquier valor no reconocido genera `BoundingBoxValidationError`.
   - Se validan finitud (`math.isnan`, `math.isinf`), no-negatividad, orden (`x2 > x1, y2 > y1`) y límites físicos de la imagen (eliminando cualquier tolerancia permisiva).
5. **Formatos Estrictamente Soportados:**
   - `PNG`, `JPEG`, `TIFF`, `BMP` (≤ 10 MB, resolución entre 32×32 y 4096×4096 px).
   - Formatos como `GIF`, `WEBP` son rechazados en crudo previo a la conversión RGB con `UnsupportedImageFormatError`.
