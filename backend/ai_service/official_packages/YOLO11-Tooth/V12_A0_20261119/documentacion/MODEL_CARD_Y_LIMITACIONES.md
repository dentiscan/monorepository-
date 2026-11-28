# Model Card — DentiScan YOLO11-Tooth

## Identidad

- Arquitectura: Ultralytics YOLO11s-Seg; tarea instance segmentation, 32 clases FDI permanentes.
- Parámetros de inferencia del adaptador: `imgsz=640`, `conf_threshold=0.25`, `device='cpu'` por defecto, posible CUDA explícita.
- Entrenamiento principal: 76 épocas realizadas sobre máximo 200; mejor época 36; Early Stopping (paciencia 40); AdamW; `batch=4`; `imgsz=640`; AMP, semilla 42; `mask_ratio=4`.
- Checkpoint esperado: `modelo/best.pt`, SHA-256 `26c1b4b13c48539e4ee11cea5d7e0fb9b69ec175212590ab934195ae7aaad587`.
- No se incluye `last.pt` porque la aplicación no debe reanudar entrenamiento.

## Función

Localización de instancias dentales, contornos y etiquetas FDI en radiografías panorámicas. Los terceros molares pueden estar ausentes, impactados o parcialmente visibles. No inferir que una clase no detectada está ausente clínicamente.

## Fuera de alcance

- Diagnóstico de caries o severidad D0–D4.
- Tratamientos, exodoncias, cirugía, odontograma definitivo o decisión terapéutica automática.
- Validación de radiografías bitewing o periapicales.
- Certificación de orientación derecha/izquierda a partir de EXIF.
- Detección garantizada en niños, dentición mixta, implantes, aparatos o imágenes de otras modalidades sin validación adicional.

## Evidencia y límites

- Validation (Fase A0): 154 radiografías, 3.936 piezas GT; Dice medio para pares IoU ≥ 0,25 de 0,8956; exactitud FDI sobre pares de 0,9554; precisión FDI global de 0,8977; recall FDI global de 0,9522; predicciones extras 252. Resultados históricos, no garantía por paciente.
- Test histórico V5: 120 radiografías; Box mAP50 0,9741; Box mAP50-95 0,7363; Mask mAP50 0,9689; Mask mAP50-95 0,6357. Este Test no debe usarse para ajustar umbrales o nuevas configuraciones.
- No está certificada independencia por paciente ni generalización externa; la partición por imagen y deduplicación no equivale automáticamente a partición por paciente.
- Los intervalos de confianza bootstrap de Validation se agruparon por radiografía, no por paciente.
- En la Fase A0, 640 superó 896 para inferencia con el checkpoint actual. No implica que sea la resolución óptima universal.

## Riesgos e implicaciones

- Falsos positivos, clases FDI equivocadas, detecciones omitidas, máscaras imperfectas y errores de cuadrante (4 reportados en Validation).
- El adaptador V12 descarta algunas geometrías; la desduplicación por FDI puede ocultar instancias adicionales y modificar los conteos, por lo que sus métricas operativas pueden no coincidir con evaluaciones históricas sin filtrado.
- `confidence` no se ha demostrado como probabilidad calibrada.
- Toda predicción debe estar disponible para corrección o rechazo por un odontólogo con registro de auditoría.
- Confirmar legalidad, consentimiento, retención y acceso a datos médicos antes de un piloto en consultorios.

## Estado de liberación

**CANDIDATO PARA INTEGRACIÓN EXPERIMENTAL SUPERVISADA**, no aprobado para diagnóstico autónomo ni uso clínico no supervisado.
