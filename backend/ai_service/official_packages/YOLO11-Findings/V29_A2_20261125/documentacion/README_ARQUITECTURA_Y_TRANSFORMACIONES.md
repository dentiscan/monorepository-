# Arquitectura, Precisión CUDA y Transformaciones — YOLO11-Findings (`V29_A2_20261125`)

## 1. Arquitectura y Deserialización
- `YOLO11s-seg` (`task=segment`, `35` clases oficiales `0..34`), carga autónoma verificada en CPU y CUDA sin módulos personalizados de entrenamiento (`SRC`/`mixed_validator.py`).

## 2. Precisión FP16 / FP32 y Aislamiento Sin Herencia
1. **Envío explícito de `half`:** En todas las inferencias el adaptador envía explícitamente `half=bool(params["half_applied"])` a `YOLO.predict(...)` (`True` en `fp16` CUDA; `False` en `fp32` CUDA o CPU).
2. **No herencia de FP16 en solicitudes FP32 posteriores:** Cuando una misma instancia `cuda:0` cambia entre `half=True` (FP16) y `half=False` (FP32), reinicia `self._model.predictor = None` y mantiene los pesos base en `float32`, obligando a Ultralytics a reconstruir un nuevo `AutoBackend(fp16=False)`.
3. **Verificación real sobre `predictor.model` (`AutoBackend`):** Tras cada llamada, `_verify_runtime_device_and_precision()` inspecciona `predictor.model.fp16`, `next(predictor.model.parameters()).dtype`, `device` y `predictor.args.quantize` (fallando fail-closed ante cualquier discrepancia).
4. **Teardown fail-closed en `unload()`:** Libera `predictor.model`, mueve los pesos a CPU, limpia referencias y ejecuta `gc.collect()`, `torch.cuda.synchronize()`, limpieza de workspaces cuBLAS y `torch.cuda.empty_cache()`.

## 3. Precedencia, Ciclo de Vida y Estados (`v1.1.0`)
- Precedencia: argumento explícito (`!= None`) -> `configuracion/configuracion_inferencia_v29_a2.json`.
- Ciclo de vida `ONE_INSTANCE_PER_DEVICE` (`DEVICE_MISMATCH` ante cambios de dispositivo en una misma instancia).
- Alineación 1:1 obligatoria antes de `zip()` (`BOX_MASK_ALIGNMENT_ERROR`) y distinción estricta `OK_WITH_DETECTIONS`, `OK_PARTIAL_DETECTIONS`, `OK_NO_DETECTIONS` vs `ALL_DETECTIONS_DISCARDED`.
