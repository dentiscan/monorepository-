# Guía de Integración Futura (FastAPI y Flutter) — YOLO11-Findings (`V29_A2_20261125`)

> **ESTADO:** `LISTO_PARA_INTEGRACION_DENTISCAN` tras cierre de pruebas CPU y CUDA RTX 4070, con `implementation_status = PENDIENTE_INTEGRACION_CONJUNTA`. **NO implementar todavía en `Proyecto_de_tesis_TP1`**.

1. **Instanciación en FastAPI (una instancia por dispositivo `ONE_INSTANCE_PER_DEVICE`):**
   - Utilizar `YOLO11FindingsAdapter(package_root=..., device="cuda:0")` para inferencia GPU arbitrada (por defecto FP16 con opción explícita `half=False` en FP32 sin herencia de sesiones previas) o una instancia separada en `device="cpu"` (`fp32`).
   - Invocar `adapter.unload()` al cierre del worker para liberar `AutoBackend` y cachés CUDA sin fugas (`0 MiB`).
2. **Consumo de contrato `v1.1.0` y mapeo `BoxFit.contain` en Flutter:**
   - Transformar `bbox_xyxy` y `mask_polygon` desde `original_image_pixels` con `scale = min(W/Iw, H/Ih)` y offsets centrados, consumiendo `configuracion/etiquetas_es_referencia.json` para títulos en español sin modificar `class_id` ni `class_name`.
   - Diferenciar `OK_WITH_DETECTIONS`, `OK_PARTIAL_DETECTIONS` (alerta al odontólogo sobre descartes geométricos en `provenance.discard_reasons`), `OK_NO_DETECTIONS` y excepciones fail-closed (`ALL_DETECTIONS_DISCARDED`, `BOX_MASK_ALIGNMENT_ERROR`, `DEVICE_MISMATCH`).
3. **Gobernanza y Privacidad:** Sin PII en `image_id` ni logs; revisión odontológica obligatoria.
