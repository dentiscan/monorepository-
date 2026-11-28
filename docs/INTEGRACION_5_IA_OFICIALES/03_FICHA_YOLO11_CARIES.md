# **Ficha de transferencia definitiva — DentiScan / YOLO11-Caries**

**Modelo responsable de este chat:** DentiScan — YOLO11-Caries.

He revisado el paquete oficial A0/V11 y el prompt maestro de integración conjunta que adjuntaste. Esta ficha complementa ese prompt con las especificaciones verificadas del detector de caries. No sustituye las fichas de los otros cuatro modelos.

**LISTO_PARA_INTEGRACION_DENTISCAN**

Paquete técnico aceptado. La integración efectiva en FastAPI, Flutter y la base de datos continúa pendiente.

**Modelo**\
YOLO11s — detección

**Entrenamiento**\
V26.1

**Checkpoint**\
`best.pt`, época 51

**Paquete**\
A0/V11

**Integridad**

30/30 PASS

**Pruebas funcionales**\
26/26 PASS reportadas en PC

He verificado físicamente en el ZIP adjunto:

- **SHA-256 del paquete:** `e76bb8d9ddb826b267e1aacd538c56ba591cb54584035170612fe43100ff9f32`.
- **Checkpoint&#x20;**`modelo/best.pt`**:** 19.263.194 bytes.
- **SHA-256 del checkpoint:** `193e65bc076ccfd63f0cd4c5e990e57aabf0407f442ac4db472511ebae5d88af`.
- **Manifiesto:** los 30 archivos inventariados coinciden con sus hashes.
- **Contratos:** los esquemas JSON son válidos y las pruebas independientes de validación realizadas fueron satisfactorias.
- **Entrenamiento:** `results.csv` registra 81 épocas y las métricas documentadas de la época 51.

La ruta de Windows que consta en la entrega todavía debe comprobarla Antigravity en tu PC. Tampoco he ejecutado el checkpoint con Ultralytics en este entorno.

## **Documento técnico para entregar a Antigravity**

El siguiente documento está preparado para incorporarse al prompt maestro de integración de los cinco modelos, sin modificar el paquete oficial congelado.

# DENTISCAN — FICHA DE TRANSFERENCIA DEFINITIVA

## Modelo oficial: YOLO11-Caries

**Destino:** Coordinador de integración conjunta en Google Antigravity\
**Fecha de consolidación:** 26 de noviembre de 2026\
**Estado del modelo:** `LISTO_PARA_INTEGRACION_DENTISCAN`\
**Estado de implementación:** `PENDIENTE_INTEGRACION_CONJUNTA`

---

## A. Identidad exacta y versión oficial

| Propiedad                      | Valor                                      |
| ------------------------------ | ------------------------------------------ |
| Nombre                         | DentiScan — YOLO11-Caries                  |
| Función                        | Localización de posibles lesiones cariosas |
| Arquitectura                   | YOLO11s                                    |
| Framework                      | Ultralytics                                |
| Tarea                          | Object detection                           |
| Entrenamiento oficial          | V26.1                                      |
| Corrida seleccionada           | `exp_caries_yolo11s_1024_definitivo_v25_1` |
| Mejor época                    | 51                                         |
| Épocas ejecutadas              | 81 de 200                                  |
| Motivo de parada               | Early stopping, paciencia 30               |
| Checkpoint                     | `best.pt`                                  |
| Resolución                     | 1024                                       |
| Número de clases               | 1                                          |
| ID interno                     | 0                                          |
| Etiqueta del checkpoint        | `item`                                     |
| Etiqueta semántica contractual | `suspected_caries`                         |
| Paquete de entrega             | `VERSION_FINAL_A0_20261121`                |
| Revisión de entrega            | V11                                        |
| Contrato JSON                  | 1.0.0                                      |
| Evaluador histórico            | V27.7, congelado                           |

**Diferencia entre versiones:** V26.1 identifica el entrenamiento, V27.7 identifica el evaluador histórico y A0/V11 identifica el paquete técnico de integración. No deben confundirse ni sustituirse entre sí.

El checkpoint fue seleccionado según el fitness oficial de detección de Ultralytics. No se seleccionó por ser el archivo más reciente.

## B. Ubicación física de los artefactos

Repositorio de DentiScan:

`C:\Project\Proyecto_de_tesis_TP1`

Raíz oficial de entrega:

`C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION`

Carpeta de YOLO11-Caries:

`C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\YOLO11-Caries\VERSION_FINAL_A0_20261121`

Archivos imprescindibles:

```
VERSION_FINAL_A0_20261121/
├── modelo/
│   └── best.pt
├── adaptador/
│   ├── __init__.py
│   └── caries_adapter.py
├── configuracion/
│   ├── model_config.json
│   ├── input.schema.json
│   ├── output.schema.json
│   └── requirements.txt
├── documentacion/
│   ├── INTEGRACION_FASTAPI.md
│   ├── CONSUMO_FLUTTER.md
│   ├── PIPELINE_CINCO_MODELOS.md
│   ├── LIMITACIONES_CLINICAS.md
│   └── PROCEDENCIA_MODELO.md
├── evidencias/
├── pruebas/
├── scripts/
│   └── verificar_integridad.py
├── README_PRIMERO.md
└── MANIFIESTO_INSTALACION.json
```

El paquete también contiene ejemplos sintéticos y evidencia del entrenamiento.

**Regla:** reutilizar los archivos oficiales congelados. No reescribir el adaptador para cambiar el entrenamiento ni crear otro checkpoint.

## C. Checkpoint y SHA-256

Checkpoint: `modelo/best.pt`

Tamaño exacto: `19263194` bytes.

SHA-256:

`193e65bc076ccfd63f0cd4c5e990e57aabf0407f442ac4db472511ebae5d88af`

ZIP oficial A0/V11:

`DENTISCAN_CARIES_VERSION_FINAL_A0_20261121.zip`

SHA-256:

`e76bb8d9ddb826b267e1aacd538c56ba591cb54584035170612fe43100ff9f32`

**Verificación realizada por ChatGPT sobre el ZIP recibido:**

- Integridad interna ZIP: PASS.
- Checkpoint y tamaño: PASS.
- SHA-256 del checkpoint: PASS.
- Inventario del manifiesto: 30/30 PASS.
- Versiones de entrenamiento y métricas documentadas: coherentes.

**Verificación pendiente en el PC de Antigravity:** confirmar que la carpeta local de entrega todavía contiene exactamente esos mismos archivos y hashes.

Si el checkpoint local no coincide, bloquear su activación.

No reemplazarlo por `last.pt`, checkpoints anteriores ni pesos descargados.

## D. Firma exacta del adaptador

Archivo:

`adaptador/caries_adapter.py`

Clase:

`CariesInferenceAdapter`

Constructor:

```
CariesInferenceAdapter(
    model_path=None,
    device=None,
    verify_integrity=True
)
```

Método de inferencia:

```
predict(
    image_input,
    operating_point="canonical",
    confidence_threshold=None,
    nms_iou_threshold=None,
    request_id=None
) -> dict
```

Tipos admitidos en `image_input`:

- `numpy.ndarray`
- `PIL.Image.Image`
- `bytes`
- `io.BytesIO`
- `str`, como ruta local
- `pathlib.Path`

Las rutas locales deben proceder de almacenamiento interno autorizado. No aceptar rutas arbitrarias suministradas directamente por un cliente HTTP.

Ejemplo de uso:

```
from adaptador.caries_adapter import CariesInferenceAdapter

adapter = CariesInferenceAdapter(
    model_path=checkpoint_path,
    device="cpu",
    verify_integrity=True
)

result = adapter.predict(
    image_input=image_bytes,
    operating_point="canonical",
    request_id="analysis_000001"
)
```

El adaptador verifica tamaño y SHA-256 antes de cargar el checkpoint.

Si `device=None`, selecciona `cuda:0` cuando PyTorch informa CUDA disponible; de lo contrario utiliza CPU.

Antigravity deberá seleccionar explícitamente el dispositivo en función de la configuración real del servicio.

**Importante:** no cargar un nuevo adaptador para cada solicitud. Gestionar su ciclo de vida desde el servicio de inferencia existente.

## E. Preprocesamiento exacto

### Entrada principal

Radiografía panorámica completa, autorizada y anonimizada.

YOLO11-Caries no necesita previamente una caja o máscara de YOLO11-Tooth para ejecutarse.

### Formatos

El adaptador admite:

- Imágenes monocromáticas bidimensionales.
- Imágenes RGB de tres canales.
- Imágenes de cuatro canales, descartando el canal alfa.
- Arrays de tipo `uint8`.
- Arrays de tipo `uint16`.
- Arrays flotantes válidos en rangos admitidos.
- Imágenes codificadas que PIL pueda interpretar.

Las dimensiones mínimas aceptadas por el adaptador son 32 × 32 píxeles. Esto es una restricción técnica de entrada, no una resolución recomendada de radiografía panorámica.

### Orden de canales

El adaptador interpreta un ndarray de tres canales como RGB.

Antes de enviarlo a Ultralytics realiza:

```
arr_bgr = np.ascontiguousarray(
    arr_rgb[:, :, ::-1].astype(np.uint8)
)
```

Ultralytics interpreta esa entrada NumPy como BGR y realiza su transformación interna para la red.

**No invertir nuevamente los canales desde el backend.**

Si el servicio existente entrega imágenes OpenCV en BGR, deberá convertirlas a RGB antes de pasarlas al adaptador.

### Imágenes de 16 bits

El paquete oficial implementa:

```
norm_arr = (
    image_uint16 / 257.0
).round().astype(np.uint8)
```

Esta misma transformación se aplica a entradas NumPy, PIL y PNG de 16 bits.

La equivalencia entre dichas rutas fue verificada.

No obstante, esta conversión presupone una escala lineal de 16 bits completos. Si el equipo radiográfico produce datos de 10, 12 o 14 bits dentro de un contenedor de 16 bits, Antigravity debe verificar la política fotométrica del sistema y la correspondencia con el entrenamiento.

No inferir automáticamente la profundidad nominal del sensor a partir del máximo de píxeles.

No añadir CLAHE, ecualización, inversión de grises ni nuevas transformaciones sin evidencia de compatibilidad con el entrenamiento oficial.

### Resolución y geometría

- `imgsz=1024`.
- Letterboxing interno de Ultralytics.
- Transformación de salida a coordenadas de la imagen recibida.
- Sin segunda inversión de letterbox en el adaptador.
- Sin dependencia obligatoria de recortes dentales.

La orientación de la panorámica debe fijarse antes de construir el raster de referencia compartido.

El adaptador no implementa por sí solo toda la política clínica de orientación, lateralidad y EXIF.

## F. Contrato de entrada y salida

### Contrato de entrada

Archivo:

`configuracion/input.schema.json`

Versión:

`1.0.0`

Campos requeridos:

- `schema_version`
- `request_id`

Campos opcionales:

- `operating_point`
- `confidence_threshold`
- `nms_iou_threshold`
- `image_reference`
- `study_metadata`

La imagen puede transferirse separadamente mediante HTTP multipart u otro mecanismo controlado por el backend. El esquema JSON representa la solicitud lógica, no necesariamente los bytes de la imagen.

Ejemplo:

```
{
  "schema_version": "1.0.0",
  "request_id": "analysis_000001",
  "operating_point": "canonical",
  "study_metadata": {
    "modality": "PANORAMIC"
  }
}
```

El esquema acepta la omisión de `operating_point` y el adaptador utiliza `canonical`.

Los umbrales personalizados solo son válidos cuando `operating_point="custom"` y ambos están presentes.

### Puntos operativos

| Modo               | Confianza        | NMS IoU          |
| ------------------ | ---------------- | ---------------- |
| `canonical`        | 0.30             | 0.45             |
| `screening`        | 0.25             | 0.50             |
| `high_sensitivity` | 0.20             | 0.50             |
| `high_precision`   | 0.45             | 0.40             |
| `custom`           | Ambos explícitos | Ambos explícitos |

Los modos predefinidos deben permanecer versionados, sin sobreescritura silenciosa.

Los nombres de sensibilidad y precisión describen su intención operativa; no son garantías de comportamiento clínico.

### Contrato de salida

Archivo:

`configuracion/output.schema.json`

Versión:

`1.0.0`

Campos principales:

```
contract_version
request_id
status
model_metadata
operating_point_used
image_metadata
inference_telemetry
summary
detections
warnings
clinical_governance
```

Cada detección contiene:

```
detection_id
class_id
class_label
confidence
bbox_xyxy_pixels
bbox_xyxy_normalized
area_pixels
associated_tooth_fdi
fdi_assignment_status
```

El adaptador utiliza:

`class_id = 0`

`class_label = "suspected_caries"`

La etiqueta interna `item` no debe interpretarse como una clase clínica adicional.

### Estados reales

El esquema de salida admite:

- `SUCCESS`
- `NO_DETECTIONS`
- `ERROR`

Sin embargo, el método actual `predict()` devuelve `SUCCESS` también cuando `detections=[]`.

Cuando ocurre una excepción, el adaptador la propaga; no produce automáticamente un documento JSON de error.

Por tanto, el traductor de FastAPI debe:

1. Distinguir éxito con detecciones.
2. Distinguir éxito con lista vacía.
3. Convertir errores de carga e inferencia a los estados adecuados.
4. Conservar la excepción técnica para registros internos seguros.
5. No declarar ausencia de caries ante un fallo de procesamiento.

Los estados `PARTIAL`, `UNAVAILABLE`, `NOT_RUN` y similares deben gestionarse en el contrato agregado del pipeline, no atribuirlos al método `predict()` si este no los genera.

### Coordenadas

`bbox_xyxy_pixels` corresponde a:

`[x1, y1, x2, y2]`

Las coordenadas están expresadas en píxeles de la imagen original recibida por el adaptador.

`bbox_xyxy_normalized` divide las coordenadas entre el ancho y alto originales.

Las áreas se expresan en píxeles cuadrados.

Al diseñar pruebas, considerar el redondeo de coordenadas y área. No exigir igualdad matemática exacta entre valores redondeados si existe una tolerancia documentada.

La salida inicial de YOLO11-Caries utiliza:

```
{
  "associated_tooth_fdi": null,
  "fdi_assignment_status": "UNASSIGNED_PENDING_TOOTH_MODEL"
}
```

La asignación dental se realiza después, utilizando el resultado real de YOLO11-Tooth.

## G. Dependencias y hardware

El manifiesto registra:

| Dependencia | Versión registrada |
| ----------- | ------------------ |
| Python      | 3.12.3             |
| Ultralytics | 8.4.215            |
| PyTorch     | 2.14.1+cu126       |
| NumPy       | 2.5.4              |
| Pillow      | 13.0.0             |
| jsonschema  | 4.26.0             |

El archivo `requirements.txt` establece `ultralytics==8.4.215` y restricciones de mínimo para otras librerías.

La existencia y compatibilidad de dichas versiones en el backend final debe comprobarse antes de instalar.

Hardware de referencia del entrenamiento:

- NVIDIA RTX 4070 de 12 GB.
- Intel Core i9-12900F.
- RAM de 48 GB.
- Windows 11.

El adaptador contempla CPU y CUDA.

No se dispone en esta ficha de benchmarks reproducidos del pipeline completo, p50/p95, latencia por modelo ni consumo máximo de VRAM en producción.

Antigravity debe medirlos en el entorno real del servicio y decidir si corresponde ejecución secuencial, carga diferida o aislamiento de workers.

## H. Relación con los otros cuatro modelos

### 1. YOLO11-Tooth

YOLO11-Caries no depende de Tooth para detectar.

Ambos pueden ejecutar inferencia sobre el mismo raster panorámico, si la infraestructura permite el uso simultáneo de recursos.

Tooth proporciona las piezas dentales, sus polígonos y códigos FDI.

El servicio de asociación espacial deberá utilizar:

- La misma imagen y orientación.
- Las coordenadas originales.
- Las cajas de caries.
- Las máscaras o polígonos de dientes.
- Las identidades FDI verificadas.
- Reglas geométricas deterministas.
- Gestión explícita de ambigüedades.

Resultados posibles:

- Lesión con un FDI.
- Lesión interproximal con más de un FDI.
- Lesión no asignable.
- Lesión pendiente de revisión.

El esquema de Caries permite `null`, entero o lista de enteros, pero Antigravity deberá validar los códigos reales contra el catálogo FDI de Tooth; un intervalo numérico de JSON Schema no equivale a un catálogo dental completo.

### 2. YOLO11-Findings-V1

Findings puede ejecutarse sobre la panorámica de referencia sin depender de las cajas de Caries.

No realizar supresión NMS global entre ambos modelos.

Mantener:

- `model_id` real de origen.
- Identificador de detección original.
- Clase y grupo semántico.
- Geometría.
- Confianza.
- Evidencia de coincidencia si existe.

Un hallazgo complementario próximo a una caja de caries no representa necesariamente la misma entidad clínica.

La deduplicación o vinculación debe justificarse por semántica y geometría, conservando los resultados originales.

### 3. Attention U-Net

YOLO11-Caries puede entregar cajas candidatas para construir ROI.

Sin embargo, el contrato oficial de Attention U-Net debe determinar:

- Tipo de ROI.
- Contexto anatómico requerido.
- Dimensiones y relación de aspecto.
- Padding.
- Normalización.
- Transformaciones espaciales.
- Reproyección de máscara.

No asumir que la ampliación histórica de cajas en un 15–20 % es un parámetro validado para la integración conjunta.

La salida binaria de Attention U-Net debe conservar su identidad y su relación con la caja de Caries.

Si la segmentación está vacía o falla, preservar la detección original de Caries y registrar la discrepancia.

### 4. EfficientNet-B0

YOLO11-Caries no genera D0–D4.

Su salida puede identificar regiones candidatas, pero eso no demuestra que dichos recortes cumplan el contrato de entrada del clasificador.

Antes de enviar una ROI a EfficientNet-B0 se debe comprobar:

- Procedencia auténtica.
- Geometría.
- Identidad del estudio.
- Relación con la pieza dental.
- Compatibilidad con el entrenamiento.
- Valor legítimo de `source_pipeline`.
- Contexto confiable creado por backend.

**Bloqueo crítico:** no etiquetar una ROI originada en YOLO11-Caries como `YOLO11_FINDINGS_ROI` si realmente no procede de Findings.

Si no existe un puente de procedencia y distribución validado, dejar EfficientNet-B0 sin clasificación habilitada para esa ROI y permitir que los demás componentes mantengan sus resultados auténticos.

El modelo oficial de caries debe seguir funcionando aunque la clasificación de severidad quede bloqueada.

## I. Mapeo hacia FastAPI y base de datos

Antigravity debe inspeccionar primero el ORM, migraciones, contratos y endpoints reales.

No crear tablas nuevas sin comprobar si ya existe una estructura compatible.

Cada ejecución de YOLO11-Caries debe quedar vinculada a:

```
patient_id
study_id
radiograph_id
analysis_run_id
model_run_id
model_id
model_training_version
package_version
checkpoint_sha256
contract_version
operating_point
image_reference
image_width
image_height
processing_status
detections
created_at
```

Estos son campos conceptuales; se deberán adaptar a las entidades reales del proyecto.

Cada detección necesita conservar:

- ID de detección.
- Clase original.
- Confianza.
- Caja original.
- Modelo y ejecución de procedencia.
- Asociación FDI derivada.
- Revisión profesional independiente.

La ejecución del modelo y la decisión clínica son entidades lógicas diferentes.

Reglas obligatorias:

1. Una ejecución nueva de análisis no sobrescribe la anterior.
2. Un reintento técnico idempotente no crea duplicados.
3. Una corrección odontológica no modifica destructivamente la predicción de origen.
4. Un resultado de modelo legacy conserva su identidad legacy.
5. Los planes clínicos y sus versiones continúan asociados al análisis correcto.
6. Una predicción pendiente no crea tratamientos automáticos.

No registrar una salida de IA provisional como resultado oficial V26.1.

## J. Representación en Flutter

Flutter debe recibir el resultado del backend, no cargar `best.pt`.

El visor radiográfico debe:

- Usar el raster de referencia correcto.
- Superponer cajas en coordenadas originales o normalizadas.
- Aplicar una sola transformación hacia el área visible.
- Respetar `BoxFit.contain`, zoom, desplazamiento y orientación.
- Mostrar identificación FDI únicamente cuando esté disponible.
- Mantener lesiones no asignadas o ambiguas.
- Distinguir detección de IA y revisión profesional.
- Mostrar estados de ejecución vacía, error y parcial.
- Conservar análisis anteriores navegables.

El score YOLO no debe etiquetarse como probabilidad clínica calibrada de caries.

Un recuadro no equivale a diagnóstico confirmado.

Reutilizar las pantallas existentes del proyecto.

Fuente de diseño: Figma `TP1-FIGMA`, página `EXPORTACIONES`, solamente lectura.

## K. Problemas conocidos y limitaciones

### Limitaciones científicas

Resultados de Validation de la época 51:

| Métrica         | Valor   |
| --------------- | ------- |
| Precision (Box) | 0.67702 |
| Recall (Box)    | 0.55225 |
| mAP\@50         | 0.60309 |
| mAP\@50–95      | 0.33561 |

Distribución histórica:

- Train: 10.537 imágenes.
- Validation: 1.318 imágenes.
- Test independiente: `TEST_NO_DISPONIBLE`.

La independencia por paciente no está certificada.

Las métricas de Validation no garantizan sensibilidad clínica en radiografías de consultorios peruanos.

La salida del detector localiza regiones sospechosas, pero no clasifica severidad, profundidad de lesión ni diagnóstico definitivo.

### Limitaciones técnicas importantes

- El paquete conserva una política específica de conversión de 16 bits; comprobar adecuación a los equipos y raster de entrada reales.
- El adaptador no constituye un lector DICOM especializado.
- No normaliza toda la orientación EXIF o lateralidad por sí mismo.
- No realiza asignación FDI definitiva.
- No conserva un estado agregado `PARTIAL` dentro de su salida nativa.
- Puede devolver `SUCCESS` con cero detecciones.
- No incorpora una calibración clínica independiente de la confianza.
- No garantiza la compatibilidad semántica de ROI con EfficientNet-B0.

### Comprobaciones defensivas adicionales

El código del adaptador lee `boxes.cls`, pero el mapeo de salida utiliza la clase constante 0.

Al integrarlo, verificar que el checkpoint cargado realmente mantiene la única clase oficial y que una salida inesperada de clase no se normalice silenciosamente.

Validar también cajas degeneradas, valores no finitos, coordenadas invertidas e identificadores de detección en la capa de integración.

No modificar el checkpoint para resolver estos controles.

## L. Pruebas y criterios de aceptación

### Pruebas del paquete

Según el manifiesto de la entrega oficial:

- `test_adapter.py`: 14/14 PASS.
- `test_contrato.py`: 7/7 PASS.
- `test_integridad.py`: 5/5 PASS.
- Total: 26/26 PASS, ejecutadas y reportadas por Antigravity.

ChatGPT verificó directamente la integridad del ZIP, el checkpoint y manifiesto, y escenarios del contrato JSON.

No se realizó aquí una carga funcional completa con Ultralytics.

### Pruebas pendientes dentro de DentiScan

Antigravity debe ejecutar y documentar:

1. Carga real del checkpoint oficial desde el servicio.
2. Inferencia autorizada con la panorámica que consume actualmente el backend.
3. Comparación de preprocesamiento con la entrada del entrenamiento.
4. Validación de coordenadas frente a la imagen original.
5. Cero, una y múltiples detecciones.
6. Entrada inválida, corrupta y sin permisos.
7. Identidad y hash correcto de los pesos.
8. Asociación FDI sin asignaciones inventadas.
9. Compatibilidad con las salidas de Findings.
10. Construcción de ROI para Attention según su contrato.
11. Rechazo de ROI sin procedencia válida para EfficientNet.
12. Persistencia de predicciones y sus versiones.
13. Nuevas ejecuciones sin sobrescritura.
14. Corrección, confirmación y rechazo por odontólogo.
15. Visualización Flutter con zoom y desplazamiento.
16. Pruebas de latencia, memoria y concurrencia.
17. Regresión de flujos históricos.
18. Reversión funcional a proveedor anterior, conservando identidad.

No utilizar Test reservado para ajustar umbrales.

## M. Activación y reversión

La selección oficial de YOLO11-Caries no obliga a activarlo de inmediato en todos los usuarios.

Procedimiento:

**Preparación:** copiar o referenciar de forma controlada el paquete verificado, sin modificar los originales.

**Conexión:** integrar el adaptador en el servicio existente, manteniendo la interfaz pública compatible.

**QA:** ejecutar inferencia y persistencia en el entorno de pruebas.

**Activación:** seleccionar el proveedor oficial mediante configuración explícita y auditable.

**Reversión:** restaurar la selección anterior si falla la integración, sin borrar los resultados oficiales ya registrados.

Cada análisis debe conservar qué versión realmente lo produjo.

No presentar resultados de modelos anteriores como si fueran producidos por YOLO11-Caries V26.1.

La reversión afecta nuevas ejecuciones, no reescribe resultados históricos.

## N. Estado definitivo del modelo

| Dimensión                  | Estado                             |
| -------------------------- | ---------------------------------- |
| Selección                  | `MODELO_OFICIAL_DENTISCAN`         |
| Entrenamiento              | `FINALIZADO`                       |
| Checkpoint                 | `VERIFICADO`                       |
| Paquete de entrega         | `LISTO_PARA_INTEGRACION_DENTISCAN` |
| Integración backend        | `PENDIENTE_INTEGRACION_CONJUNTA`   |
| Integración Flutter        | `PENDIENTE_INTEGRACION_CONJUNTA`   |
| Persistencia con cinco IA  | `NO_VERIFICADA`                    |
| Test independiente         | `TEST_NO_DISPONIBLE`               |
| Validación clínica externa | Pendiente                          |
| Diagnóstico autónomo       | No autorizado                      |

**Dictamen:** YOLO11-Caries está preparado técnicamente como componente oficial seleccionado de DentiScan. Su funcionamiento dentro del pipeline unificado todavía debe implementarse y verificarse.

## O. Instrucciones finales para Antigravity

Antigravity deberá incorporar esta ficha al expediente maestro de integración conjunta de los cinco modelos.

**Instrucciones específicas:**

1. Inspeccionar el repositorio actual de DentiScan antes de editar.
2. Identificar el modelo anterior que cumplía la función de detección de caries.
3. Verificar el checkpoint oficial A0/V11 físicamente.
4. Reutilizar `CariesInferenceAdapter` y los contratos reales.
5. Mantener la panorámica original como sistema espacial compartido.
6. Crear únicamente las adaptaciones necesarias entre este contrato y el backend existente.
7. Integrar la salida de caries en el mismo análisis panorámico que Tooth y Findings.
8. Asociar FDI exclusivamente a partir de información dental verificable.
9. Preparar la entrega de ROI a Attention U-Net según su contrato.
10. Verificar la procedencia requerida por EfficientNet antes de habilitar severidad.
11. Conservar predicciones originales y revisiones clínicas en estructuras separadas.
12. Utilizar las pantallas ya implementadas en Flutter.
13. Medir rendimiento real del pipeline, sin inventar latencias.
14. Ejecutar pruebas de extremo a extremo y regresión.
15. Preparar una reversión auditable.
16. Documentar cualquier bloqueo sin ocultarlo mediante datos simulados.

**Errores que deben evitarse:**

- Sustituir `best.pt` por otro checkpoint.
- Aplicar doble inversión de canales RGB/BGR.
- Reproyectar dos veces las cajas YOLO.
- Utilizar clases FDI generadas por Caries.
- Convertir una detección vacía en confirmación de ausencia de enfermedad.
- Duplicar hallazgos clínicos sin justificación.
- Enviar ROI de Caries a EfficientNet falsificando `source_pipeline`.
- Eliminar IA legacy antes de verificar el reemplazo.
- Sobrescribir análisis o planes históricos.
- Mostrar una detección como diagnóstico aprobado.
- Declarar que los cinco modelos funcionan cuando alguno sigue bloqueado.

### Resultado exigido

Entregar a la coordinación central de DentiScan:

- Identidad y hash de YOLO11-Caries verificados.
- Integración real con el servicio existente.
- Contrato nativo y traductor al contrato agregado.
- Evidencia de inferencia.
- Asociación dental trazable.
- Persistencia y versionado.
- Visualización Flutter.
- Pruebas y benchmarks reales.
- Estado operativo verdadero.
- Procedimiento de reversión.

**No crear una nueva versión del entrenamiento. No modificar los pesos congelados. No iniciar una evaluación Test para calibración.**

**Fin de la ficha específica de YOLO11-Caries para la integración conjunta.**

## **Decisión de coordinación**

Esta ficha puede entregarse directamente a Antigravity junto con el PROMPT_MAESTRO_ANTIGRAVITY_INTEGRACION_5_IA_DENTISCAN_20261126 que adjuntaste.

La distinción clave es la siguiente:

- **YOLO11-Caries está listo como paquete oficial:** verificado.
- **YOLO11-Caries está integrado en DentiScan:** todavía no verificado.
- **YOLO11-Caries puede proporcionar cajas para el procesamiento compartido:** sí, mediante su adaptador.
- **EfficientNet-B0 puede clasificar automáticamente cualquier caja de Caries:** no; necesita demostrar compatibilidad y procedencia de ROI.
- **La aplicación debe conservar los modelos antiguos:** sí, como respaldo identificado y para preservar la trazabilidad histórica.

Mi recomendación es que Antigravity trate la integración como **una sola modificación coordinada del pipeline actual**, con contratos especializados para cada IA, en lugar de cinco sustituciones independientes del backend.

**Conclusión:** doy por completada la transferencia técnica de **DentiScan — YOLO11-Caries V26.1 / A0-V11**. No necesitas volver a entrenar este modelo ni generar otro paquete. La tarea pendiente corresponde a Antigravity: conectarlo, probarlo y activarlo conjuntamente con los demás modelos oficiales, preservando los flujos actuales de la aplicación y la base de datos.