# Evidencias y métricas: mantener splits separados

**No confundir mAP, Dice, exactitud FDI y confianza individual**. La aplicación no debe mostrar las métricas agregadas como probabilidad de que una pieza concreta esté correctamente numerada.

## Validation — Fase A0, checkpoint época 36, inferencia 640

- Radiografías: 154; dientes GT: 3.936.
- Predicciones: 4.175; emparejados por IoU espacial ≥ 0,25: 3.923; no emparejados GT: 13; predicciones extras: 252.
- FDI correctos entre emparejados: 3.748; FDI incorrectos entre emparejados: 175.
- Dice medio entre pares 0,8956408 (~0,8956), Dice mediano ~0,9048; Dice penalizado omisiones ~0,8927.
- Exactitud FDI entre pares: 3.748/3.923 = 95,54%.
- Precisión FDI global: 3.748/4.175 = 89,77%.
- Recall FDI global: 3.748/3.936 = 95,22%.
- 4 confusiones inter-cuadrante identificadas en la matriz. Existen diferencias entre informes preliminares de intervalos bootstrap; consultar archivos originales.
- Inferencia a 896 sin reentrenar: Dice emparejado ~0,8763 y exactitud emparejada ~89,29%, inferior a 640 en ese estudio.
- Las estadísticas dependen de un criterio de emparejamiento espacial IoU ≥ 0,25, con sus limitaciones; no confundirlo con Dice global de imagen ni con validación clínica externa.

Evidencias en `evidencias/validacion_A0/`, procedentes de `YOLO11_TOOTH_FASE_A0_RECONCILIACION.zip`.

## Test histórico V5 — SOLO referencia publicada, NO optimización

- Número de radiografías: 120.
- `box_precision` 0.9461296895855997; `box_recall` 0.9491108051758808; `box_map50` 0.9741211792330442; `box_map50_95` 0.7363380525033134.
- `mask_precision` 0.943181852254747; `mask_recall` 0.9461134108730036; `mask_map50` 0.9688690109976751; `mask_map50_95` 0.6357451110200858.
- Estos resultados fueron calculados previamente. **No reabrir Test para ajustar parámetros, ni derivar reglas de negocio de estos porcentajes**.

Evidencias originales en `evidencias/test_historico_solo_referencia/`, procedentes de `YOLO11_TOOTH_EVALUACION_FINAL_TEST_V5.zip`.

## Notas de trazabilidad

El checkpoint se copia **directamente del PC** con un instalador que verifica el SHA-256. No está incluido en este ZIP generado por ChatGPT.

El método de Fase A0 requiere revisión independiente antes de afirmar exactitud clínica por paciente. El conjunto Test previo sirve como referencia histórica; para validar generalización clínica externa se requiere otra cohorte y revisión odontológica.
