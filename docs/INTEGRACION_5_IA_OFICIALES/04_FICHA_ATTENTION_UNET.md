# **DentiScan — Ficha de transferencia definitiva de Attention U-Net V31**

**Modelo bajo responsabilidad de este chat: Attention U-Net.**

He contrastado el nuevo prompt maestro de integración de las cinco IA con los archivos reales del paquete oficial de Attention U-Net. La especificación maestra es compatible, en términos generales, con nuestro modelo seleccionado. Sin embargo, existen condiciones importantes sobre los recortes ROI, el umbral, la transformación de coordenadas y la procedencia de las imágenes que Antigravity deberá respetar.

La integración deberá realizarse centralizadamente, como establece tu documento maestro, conservando el frontend, backend, base de datos y modelos provisionales que permitieron desarrollar DentiScan.&#x20;

PROMPT_MAESTRO_ANTIGRAVITY_INTEGRACION_5_IA_DENTISCAN_20261126(2).md



# **Attention U-Net V31**

EXP3.2 · SEED42 · Época 57

**Listo para transferencia técnica**

Entrenamiento

**Finalizado**

Evaluación científica

**Finalizada**

Checkpoint oficial

**Integridad verificada**

Integración conjunta

**Pendiente de implementación**

No es necesario generar otro checkpoint ni una nueva versión científica de Attention U-Net.

## **A. Identidad exacta y versionado**

| Propiedad                           | Valor oficial                                                |
| ----------------------------------- | ------------------------------------------------------------ |
| Nombre                              | Attention U-Net                                              |
| Model ID                            | `dentiscan-attention-unet-caries-seg`                        |
| Versión interna                     | `1.0.0-v31-exp3.2-seed42`                                    |
| Experimento de entrenamiento        | EXP3.2                                                       |
| Semilla seleccionada                | 42                                                           |
| Mejor época                         | 57                                                           |
| Épocas ejecutadas                   | 77                                                           |
| Entrega científica                  | V31                                                          |
| Contrato nativo                     | `attention_unet_v1.0`                                        |
| Adaptador                           | `AttentionUNetIntegrationAdapter`                            |
| Versión independiente del adaptador | No declarada separadamente                                   |
| Framework                           | PyTorch                                                      |
| Arquitectura                        | `AttentionUNet(in_channels=1, base_channels=16)`             |
| Parámetros                          | 1.833.613                                                    |
| Tarea                               | Segmentación semántica binaria de posibles lesiones cariosas |
| Entrada interna                     | 640 × 640 × 1                                                |
| Salida nativa                       | Un canal de logits                                           |
| Precisión                           | FP32                                                         |
| Umbral autorizado                   | `sigmoid(logits) > 0.50`                                     |

**Distinción importante:** V31 identifica la entrega científica y técnica congelada. Una futura modificación del adaptador para conectarlo con DentiScan no implica que exista un modelo entrenado nuevo.

SEED43 y SEED44 permanecen como confirmaciones experimentales. No deben sustituir a SEED42 ni ejecutarse conjuntamente como un ensemble.

## **B. Rutas físicas de los artefactos**

Repositorio de la aplicación:

```
C:\Project\Proyecto_de_tesis_TP1
```

Carpeta oficial de entrega registrada:

```
C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\Attention-UNet
```

Paquete que Antigravity debe reutilizar:

`DENTISCAN_ATTENTION_UNET_MODELO_FINAL_INTEGRACION.zip`

Estructura comprobada dentro del ZIP:

```
Attention-UNet/
├── models/
│   └── exp3_2_best.pt
├── config/
│   └── model_config.json
├── inference/
│   ├── attention_unet.py
│   ├── letterbox_transforms.py
│   ├── inference_attention_unet.py
│   └── postprocess_coordinates.py
├── integration/
│   ├── adapter.py
│   ├── input_schema.json
│   └── output_schema.json
├── evaluation/
│   ├── validation_metrics.json
│   ├── test_metrics.json
│   ├── scientific_report.md
│   └── english_summary_short_paper.md
├── examples/
├── tests/
│   └── test_attention_unet_package.py
├── requirements.txt
├── MODEL_CARD.md
├── README.md
└── MANIFEST_SHA256.txt
```

Se incluyen también los correspondientes archivos `__init__.py`.

No es necesario acceder a las carpetas de entrenamiento ni a Train, Validation o Test para realizar inferencia.

La existencia de estas rutas en tu disco C: deberá comprobarla Antigravity. Yo he inspeccionado los archivos ZIP compartidos en este chat, no tu sistema de archivos de Windows.

## **C. Checkpoint y verificación criptográfica**

## **exp3_2_best.pt**

Checkpoint oficial congelado

**22.118.451 bytes**

SHA-256 verificado

4b0eda99edd3193bb684ca3da3cebdef1a15866a6d5b25eff2637053e8bd8a3f

Copiar SHA-256

He vuelto a calcular la integridad del paquete real durante esta revisión:

| Comprobación                    | Resultado        |
| ------------------------------- | ---------------- |
| Tamaño del ZIP                  | 20.330.347 bytes |
| Entradas ZIP válidas            | 26/26            |
| CRC                             | Correcto         |
| Hashes y tamaños del manifiesto | 25/25 correctos  |
| Checkpoint incluido             | Sí               |
| SHA-256 del checkpoint          | Coincide         |
| Configuración oficial           | Presente         |
| Código de inferencia            | Presente         |
| Esquemas JSON                   | Presentes        |

SHA-256 del ZIP:

```
15f4ef32ef18f1a846819127f53cf5423dc302782c3c146ab0ab65894cdaaf45
```

SHA-256 de la arquitectura `attention_unet.py`:

```
965fa59745fd69b4477f85dd1ebf8bada779f84ca436e684d985a6617be0ad44
```

SHA-256 de `letterbox_transforms.py`:

```
5500c088c5366eeb7ebdea3a0c2e77b2aa18af70a40167442b3f0c13cd132bcb
```

Antigravity deberá reproducir estas verificaciones antes de activar los pesos dentro del servicio de IA.

## **D. Firma exacta de ejecución del adaptador**

He comprobado directamente `integration/adapter.py` y he instanciado la clase con el checkpoint real.

La firma del constructor es:

```
AttentionUNetIntegrationAdapter(    checkpoint_path: Optional[str] = None,    config_path: Optional[str] = None,    device: str = "auto",    verify_sha256: bool = True,    validate_output: bool = True,) -> None
```

Métodos públicos:

```
process_request(    self,    payload: Dict[str, Any]) -> Dict[str, Any]unload(self) -> None
```

La clase de inferencia subyacente es `AttentionUNetPredictor`, ubicada en `inference/inference_attention_unet.py`.

Su método de predicción tiene esta firma:

```
predict(    self,    image_input: Union[str, Path, bytes, Image.Image, np.ndarray],    threshold: Optional[float] = None,    return_prob_map: bool = False,    panoramic_context: Optional[Dict[str, Any]] = None,    max_polygon_points: int = 64,) -> Dict[str, Any]
```

### **Ejecución recomendada**

```
from integration.adapter import AttentionUNetIntegrationAdapteradapter = AttentionUNetIntegrationAdapter(    device="cpu",    verify_sha256=True,    validate_output=True,)result = adapter.process_request(payload)
```

El ejemplo utiliza CPU para una primera comprobación controlada. Antigravity deberá seleccionar explícitamente el dispositivo definitivo de acuerdo con la disponibilidad de recursos de las cinco IA.

El constructor carga el checkpoint directamente. No existe un método público adicional `load_model()` en este adaptador.

Debe conservarse una instancia reutilizable del modelo y llamar a `unload()` únicamente cuando corresponda liberar recursos o cerrar el servicio.

**No cargar los pesos en cada solicitud de análisis.**

## **E. Preprocesamiento y postprocesamiento congelados**

| Parámetro                               | Valor obligatorio                                                |
| --------------------------------------- | ---------------------------------------------------------------- |
| Color                                   | Pillow grayscale `L`                                             |
| Resolución interna                      | 640 × 640                                                        |
| Canales                                 | 1                                                                |
| Tensor                                  | `[1, 1, 640, 640]`                                               |
| Tipo                                    | `float32`                                                        |
| Normalización                           | División entre 255                                               |
| Rango                                   | [0, 1]                                                           |
| Redimensionamiento                      | Bilineal                                                         |
| Relación de aspecto                     | Conservada                                                       |
| Padding                                 | Negro centrado                                                   |
| Orientación                             | `ImageOps.exif_transpose` para imágenes decodificadas con Pillow |
| Activación                              | Sigmoid                                                          |
| Umbral                                  | Estrictamente > 0,50                                             |
| AMP                                     | Desactivado                                                      |
| TTA                                     | Desactivado                                                      |
| Normalización ImageNet                  | No utilizada                                                     |
| Filtros morfológicos                    | No utilizados                                                    |
| Interpolación inversa de máscara        | Nearest-neighbor                                                 |
| Interpolación inversa de probabilidades | Bilineal                                                         |

El modelo acepta imágenes de diferentes dimensiones, pero esto no significa que tenga la misma eficacia sobre todas ellas.

El README oficial recomienda trabajar con recortes dentales o de lesiones procedentes de YOLO11-Tooth y YOLO11-Caries, debido al bajo rendimiento observado sobre panorámicas completas.

La estrategia concreta de recorte todavía deberá verificarse en el pipeline conjunto.

## **F. Contrato JSON nativo**

Los dos esquemas reales son:

- `integration/input_schema.json`
- `integration/output_schema.json`

Ambos utilizan JSON Schema Draft 2020-12.

### **F.1. Entrada**

El campo `image_id` es obligatorio. Debe proporcionarse exactamente una modalidad de imagen:

| Campo          | Formato                      |
| -------------- | ---------------------------- |
| `image_path`   | Ruta a un archivo autorizado |
| `image_base64` | Imagen codificada en Base64  |
| `image_array`  | Matriz numérica H×W o H×W×C  |

El adaptador admite `request_id`, `panoramic_context` y `options` como campos adicionales definidos en el esquema.

Este es un ejemplo basado en el archivo real `example_request_panoramic_crop.json`:

```
{
  "request_id": "demo-pano-crop-001",
  "image_id": "synthetic_tooth_roi_400x300",
  "image_path": "examples/synthetic_tooth_roi_400x300.png",
  "panoramic_context": {
    "panoramic_width": 2900,
    "panoramic_height": 1400,
    "roi_bbox_xyxy": [920, 410, 1320, 710],
    "source_model": "YOLO11-Tooth",
    "tooth_id": "FDI-36",
    "roi_id": "roi-01"
  },
  "options": {
    "threshold": 0.5,
    "return_prob_map": false,
    "include_mask_rle": true,
    "include_mask_png_base64": false,
    "max_polygon_points": 64
  }
}
```

Los valores de este ejemplo son sintéticos. No corresponden a un paciente real.

Los campos obligatorios de `panoramic_context`, cuando se proporciona, son:

`panoramic_width`, `panoramic_height` y `roi_bbox_xyxy`.

Los campos `source_model`, `tooth_id` y `roi_id` son opcionales y admiten valores nulos.

**Advertencia importante:** el adaptador valida la geometría declarada, pero no acredita por sí mismo la procedencia real del recorte ni comprueba que corresponda al diente FDI indicado. Esa responsabilidad pertenece al backend.

### **F.2. Opciones operativas**

| Opción                    | Valor predeterminado | Política DentiScan      |
| ------------------------- | -------------------- | ----------------------- |
| `threshold`               | 0,5                  | Bloqueado en 0,5        |
| `return_prob_map`         | false                | Desactivado normalmente |
| `include_mask_rle`        | true                 | Mantener activado       |
| `include_mask_png_base64` | false                | Opcional                |
| `max_polygon_points`      | 64                   | Mantener inicialmente   |

El esquema nativo admite umbrales entre 0 y 1, excluyendo los extremos. Por tanto, el backend deberá impedir que una solicitud externa modifique el umbral oficial.

### **F.3. Salida real**

El adaptador devuelve los siguientes campos:

| Campo                       | Contenido                                              |
| --------------------------- | ------------------------------------------------------ |
| `schema_version`            | `attention_unet_v1.0`                                  |
| `request_id`                | Identificador de solicitud                             |
| `image_id`                  | Identificador de la imagen                             |
| `status`                    | Estado nativo de inferencia                            |
| `model_info`                | Identidad, versión, hash, semilla, época y dispositivo |
| `processing_time_ms`        | Tiempo de procesamiento                                |
| `original_dimensions`       | Ancho, alto y cantidad de píxeles                      |
| `letterbox_meta`            | Transformación geométrica aplicada                     |
| `segmentation`              | Evidencia de segmentación                              |
| `panoramic_context_applied` | Contexto panorámico utilizado                          |
| `error`                     | Código y mensaje de error                              |
| `clinical_guardrails`       | Restricciones clínicas                                 |

El bloque `segmentation` contiene:

```
empty_prediction
area_px
foreground_fraction
padding_pixels_discarded
component_count
components
score_summary_raw
mask_rle
mask_png_base64
probability_map_shape_hw
probability_map_npy_base64
```

Cada componente conectado incluye:

- Identificador local, área y proporción de área.
- Bounding box en formatos XYXY y XYWH.
- Bounding box normalizada y centroide.
- Polígono local y normalizado.
- Probabilidades estadísticas.
- Coordenadas panorámicas, si se proporciona contexto.

Los componentes se identifican mediante conectividad de ocho vecinos y se ordenan por área descendente.

El `component_id` es local a la predicción. No debe utilizarse como identificador clínico permanente ni como identificador global de lesión.

### **F.4. Estados nativos y estados agregados**

| Estado nativo de Attention U-Net | Estado agregado propuesto |
| -------------------------------- | ------------------------- |
| `OK`                             | `SUCCESS`                 |
| `EMPTY_PREDICTION`               | `EMPTY`                   |
| `ERROR`                          | `FAILED`                  |

Attention U-Net **no devuelve nativamente** `PARTIAL`, `NOT_RUN`, `UNAVAILABLE` ni `BLOCKED_INTEGRITY`.

Estos estados pertenecen al coordinador general y deberán mapearse sin modificar el contrato nativo innecesariamente.

Por ejemplo, si tres ROI se procesan correctamente y una falla, la orquestación puede registrar un resultado parcial del componente conservando los tres resultados auténticos.

Si no existe una ROI compatible, deberá registrarse como modelo no ejecutado o no disponible, según el motivo real.

En ningún caso se debe crear una máscara ficticia para completar el análisis.

## **G. Dependencias y requisitos de hardware**

### **Dependencias mínimas declaradas**

```
torch>=2.2.0
numpy>=1.26.0
scipy>=1.11.0
pillow>=10.0.0
jsonschema>=4.20.0
```

El paquete no necesita Ultralytics, Torchvision ni OpenCV para su inferencia propia.

Las versiones de Python y PyTorch consignadas en el manifiesto del entorno original deben verificarse antes de instalarse. No autorizo una actualización masiva del entorno compartido de las cinco IA únicamente basándose en esos comentarios.

### **Rendimiento registrado**

| Indicador                            | Resultado        |
| ------------------------------------ | ---------------- |
| GPU utilizada originalmente          | RTX 4070         |
| Evaluación TEST_342                  | 10,685 s         |
| Rendimiento por lotes                | 32,01 imágenes/s |
| Tiempo medio por imagen del lote     | 31,243 ms        |
| Inferencia individual CUDA reportada | 43,749 ms        |
| Inferencia individual CPU reportada  | 286,912 ms       |
| VRAM pico asignada en Test           | 3.783,03 MiB     |
| VRAM pico reservada en Test          | 5.156 MiB        |
| Tiempo de carga en backend actual    | NO VERIFICADO    |
| Consumo combinado de las cinco IA    | NO VERIFICADO    |
| Latencia completa de DentiScan       | NO VERIFICADO    |

Las mediciones proceden de las evaluaciones y pruebas incluidas en el paquete. No representan la latencia total de la aplicación.

Antigravity deberá medir los recursos realmente disponibles en el servidor de inferencia y evitar cargas duplicadas de checkpoints en distintos workers.

## **H. Interoperabilidad con los otros cuatro modelos**

Esta es la propuesta de conexión que considero compatible con las responsabilidades de Attention U-Net y con el nuevo prompt maestro.

Propuesta de orquestación condicionada a la comprobación de los cinco contratos. Las dos ramas ROI no tienen por qué utilizar el mismo recorte.

### **H.1. Dependencias concretas**

| Componente      | Información que puede aportar a Attention U-Net                           |
| --------------- | ------------------------------------------------------------------------- |
| YOLO11-Tooth    | FDI, caja y polígono de la pieza dental                                   |
| YOLO11-Caries   | Caja de la lesión sospechosa                                              |
| YOLO11-Findings | Hallazgos complementarios para comparación y consolidación                |
| EfficientNet-B0 | Clasificación independiente, cuando su ROI sea compatible                 |
| Backend         | Raster autorizado, ROI, dimensiones, procedencia e identidad de ejecución |

Attention U-Net puede ejecutarse matemáticamente sin los otros cuatro modelos. Sin embargo, en DentiScan se propone utilizar las detecciones anteriores para construir regiones de interés trazables.

### **H.2. Construcción del ROI**

Antigravity deberá evaluar tres posibilidades sin utilizar TEST_342 para seleccionar parámetros:

| Estrategia                                   | Evaluación necesaria                                                                     |
| -------------------------------------------- | ---------------------------------------------------------------------------------------- |
| Recorte de pieza dental                      | Conserva contexto anatómico, pero puede reducir el tamaño relativo de una lesión pequeña |
| Recorte focal de lesión                      | Puede ampliar la región sospechosa, pero podría perder información contextual            |
| Recorte que combina lesión y contexto dental | Requiere definir y comprobar límites y procedencia                                       |

No existe un margen de expansión de cajas científicamente validado para el pipeline completo. Por ello, no debe inventarse un porcentaje fijo y presentarlo como parte del entrenamiento oficial.

Es preferible conservar la imagen fuente del ROI, su hash y su transformación, y comprobar que la entrada resulta compatible con el dominio de entrenamiento antes de activar el componente.

### **H.3. Transformación de coordenadas**

Para una panorámica original de dimensiones \\(W_p \times H_p\\), se extrae un ROI:

\\[ B=[x_1,y_1,x_2,y_2] \\]

Si el ROI tiene dimensiones \\(W_r \times H_r\\), una coordenada local se transforma mediante:

\\[ x_p=x_1+x_r\frac{x_2-x_1}{W_r} \\]

\\[ y_p=y_1+y_r\frac{y_2-y_1}{H_r} \\]

**Ejemplo geométrico del contrato oficial**

PanorámicaROILetterbox

ROI original: [920, 410, 1320, 710]

Caja local verificada

**[237, 122, 257, 147]**

Caja panorámica resultante

**[1157, 532, 1177, 557]**

Este ejemplo ha sido comprobado con el adaptador real. La imagen es sintética y no acredita eficacia clínica.

La reproyección rectangular del paquete no admite por sí sola rotaciones, espejados o transformaciones arbitrarias. Si existen, Antigravity deberá conservar su transformación inversa completa.

**Debe evitarse la doble inversión de Letterbox.** El adaptador ya recupera la geometría del ROI antes de devolver la máscara.

### **H.4. Discrepancias y asociaciones ambiguas**

| Situación                                        | Comportamiento requerido                                                         |
| ------------------------------------------------ | -------------------------------------------------------------------------------- |
| Caries detecta, Attention devuelve máscara vacía | Conservar la detección de Caries y registrar discrepancia                        |
| Tooth no identifica un diente                    | FDI pendiente o nulo; no inventar una pieza                                      |
| Lesión entre dos dientes                         | Mantener asociaciones candidatas múltiples                                       |
| Findings y Caries detectan regiones similares    | Relacionar evidencias sin eliminar sus resultados originales                     |
| Varias ROI producen máscaras superpuestas        | Consolidar visualmente si corresponde, preservando las predicciones individuales |
| Attention genera varios componentes              | No asumir automáticamente que representan distintas lesiones clínicas            |
| Attention falla                                  | Preservar resultados de otros modelos y marcar el análisis parcial               |
| EfficientNet carece de una ROI válida            | Clasificación no disponible; no sustituirla por D0                               |

### **H.5. Compatibilidad crítica con EfficientNet-B0**

El prompt maestro identifica un posible bloqueo de procedencia para EfficientNet-B0 A3.2: sus recortes autorizados deben coincidir con su contrato y distribución de entrenamiento.&#x20;

PROMPT_MAESTRO_ANTIGRAVITY_INTEGRACION_5_IA_DENTISCAN_20261126(2).md



Attention U-Net puede entregar una máscara, coordenadas y un ROI asociado. Sin embargo:

- Una máscara generada por Attention U-Net no convierte automáticamente ese recorte en una entrada válida para EfficientNet.
- No se debe declarar `source_pipeline="SEGMENTATION_PIPELINE"` únicamente porque la imagen pasó por Attention U-Net.
- Debe comprobarse qué significa exactamente esa procedencia en el entrenamiento y el adaptador A3.2.
- No debe enmascararse la entrada de EfficientNet ni modificar su contraste basándose en suposiciones.

Por tanto, las ramas de segmentación y clasificación deben mantenerse diferenciadas hasta acreditar su compatibilidad.

No considero que un bloqueo de EfficientNet deba detener la implementación técnica de Attention U-Net, pero sí debe impedir declarar el pipeline oficial completo como aprobado.

## **I. Mapeo hacia el backend y la base de datos**

Attention U-Net debe incorporarse al servicio de inferencia existente, no crear un segundo pipeline independiente.

La separación lógica que debe conservar Antigravity es:

**Paciente**

Identidad clínica existente

**Estudio radiográfico**

Imagen original y raster anonimizado

**Ejecución del análisis**

Identificador independiente por análisis

**Ejecución de Attention U-Net**

Modelo, versión, checkpoint y ROI

**Predicción original**

Máscara, componentes y coordenadas

**Revisión odontológica**

Confirmación, corrección o rechazo

**Plan clínico versionado**

Asociado al análisis correspondiente

Relaciones lógicas propuestas, no nombres de tablas nuevas.

### **Información que debe persistirse**

| Grupo       | Datos                                                     |
| ----------- | --------------------------------------------------------- |
| Identidad   | Paciente, estudio, radiografía y ejecución del análisis   |
| Modelo      | Model ID, versión, hash del checkpoint y contrato         |
| Inferencia  | Dispositivo, umbral, estado, duración y fecha             |
| Procedencia | Detector de origen, ID de detección y ROI                 |
| Geometría   | Dimensiones, caja ROI, Letterbox y transformación inversa |
| Evidencia   | Máscara RLE o PNG, componentes y áreas                    |
| Asociación  | Lesiones candidatas y piezas FDI relacionadas             |
| Validación  | Estado de revisión y modificaciones odontológicas         |

Reutilizar las entidades y tablas existentes. Los nombres concretos de columnas y relaciones están **NO VERIFICADOS**, ya que requieren inspeccionar el repositorio y la base de datos actuales.

Si una máscara tiene un tamaño considerable, puede almacenarse en el sistema de archivos u objetos autorizado, conservando su referencia y hash en la base de datos.

### **Reanálisis frente a reintento**

| Operación                               | Comportamiento                                             |
| --------------------------------------- | ---------------------------------------------------------- |
| Nuevo análisis de la misma radiografía  | Nueva ejecución independiente                              |
| Reintento técnico de la misma solicitud | Mantener identidad mediante idempotencia                   |
| Corrección del odontólogo               | Conservar la predicción original y registrar la corrección |
| Cambio de modelo provisional a oficial  | Afectar futuras ejecuciones, no modificar las anteriores   |
| Reversión al modelo provisional         | Registrar versión y procedencia reales                     |

Los análisis históricos, tratamientos, presupuestos y planes de tratamiento deben permanecer intactos.

## **J. Representación de Attention U-Net en Flutter**

El resultado debe visualizarse mediante una máscara magenta semitransparente en el visor radiográfico existente.

Attention U-Net

Representación ilustrativa, no predicción clínica real ni rediseño del visor actual.

Requisitos obligatorios:

- Utilizar la máscara binaria oficial, no reconstruirla mediante los polígonos aproximados.
- Respetar la codificación RLE `row_major_start_zero`, diferente de la convención COCO column-major.
- Comprobar que la suma de `counts` coincide con el número de píxeles.
- Reproyectar la máscara al raster panorámico correspondiente.
- Mantener su alineación durante zoom, desplazamiento y escalamiento.
- Permitir mostrar u ocultar la capa conforme a los controles existentes.
- Diferenciar evidencia de IA de hallazgo confirmado por el odontólogo.
- No interpretar una máscara vacía como ausencia clínica de caries.

Antigravity debe consultar el archivo **TP1-FIGMA → EXPORTACIONES**, exclusivamente en modo lectura y visualización.

No he inspeccionado ni modificado Figma durante esta revisión.

## **K. Problemas conocidos y limitaciones**

### **K.1. Resultados científicos oficiales**

Macro Dice — TEST_342

# **50,40 %**

342 imágenes

Macro IoU — TEST_342

# **39,18 %**

F1 global por píxel

# **66,09 %**

Macro Dice multisemilla — Val

# **47,59 %**

± 0,44 puntos porcentuales

**Rendimiento según área anotada en Test**

Menor a 500 px

**24.18 %**

Macro Dice · 48 imágenes

Entre 500 y menos de 2000 px

**27.47 %**

Macro Dice · 70 imágenes

Mayor o igual a 2000 px

**63.18 %**

Macro Dice · 224 imágenes

**Rendimiento por resolución y dominio**

Originales 640 × 640

**60.64 %**

Panorámicas en lienzos 1280 × 1280

**27.90 %**

La diferencia de rendimiento entre resoluciones también está condicionada por las distintas fuentes y tipos de imágenes. No puede atribuirse exclusivamente a la resolución.

Otras limitaciones:

- 38 de las 342 imágenes Test obtuvieron Dice igual a cero.
- Todas las imágenes Test contienen anotaciones positivas.
- No está acreditada la independencia por paciente.
- No existe validación clínica externa suficiente.
- El modelo no clasifica profundidad ni severidad D0–D4.
- Las probabilidades de segmentación no constituyen probabilidades clínicas calibradas.

### **K.2. Observaciones técnicas encontradas en el código real**

| Observación                                                                | Solución requerida durante integración                                              |
| -------------------------------------------------------------------------- | ----------------------------------------------------------------------------------- |
| Umbral modificable mediante solicitud                                      | Bloquearlo externamente en 0,50                                                     |
| `source_model` y `tooth_id` no acreditan procedencia                       | Construirlos desde evidencias verificadas por el backend                            |
| Rutas locales admitidas como entrada                                       | Restringir a archivos autorizados                                                   |
| El mapa de probabilidades y la máscara utilizan diferentes interpolaciones | Utilizar la máscara binaria oficial                                                 |
| El esquema no limita suficientemente dimensiones y tamaño de las imágenes  | Aplicar límites en la capa de servicio                                              |
| La decodificación RLE no comprueba por sí sola todas las invariantes       | Validar dimensiones, orden, longitudes y suma                                       |
| El constructor puede lanzar excepciones antes de procesar solicitudes      | Capturar fallos de inicialización en el coordinador                                 |
| Algunos errores de serialización y validación de salida pueden propagarse  | Añadir manejo de excepciones en el servicio                                         |
| Corrección EXIF durante decodificación                                     | Unificar orientación antes de generar ROI                                           |
| Procesamiento de imágenes de 16 bits                                       | Verificar conversión clínica existente; no truncar intensidades indiscriminadamente |
| `device="auto"` selecciona CUDA si está disponible                         | Establecer una política explícita de recursos                                       |

Estas observaciones no requieren reentrenamiento. Pueden resolverse mediante una capa de integración versionada, preservando el paquete V31 original.

## **L. Pruebas ejecutadas y criterios de aceptación**

### **L.1. Verificación independiente realizada en esta revisión**

He cargado nuevamente los pesos reales utilizando PyTorch `2.10.0+cpu` y ejecutado el adaptador oficial.

SHA-256 del checkpoint correcto

Carga estricta del modelo

1.833.613 parámetros comprobados

Época 57 comprobada

Inferencia sobre imagen sintética no cuadrada

Máscara RLE y PNG idénticas

Dimensiones originales recuperadas

Reproyección panorámica comprobada

Entrada Base64 corrupta rechazada

Contexto panorámico inválido rechazado

Dos modalidades de entrada simultáneas rechazadas

Manejo de predicción vacía comprobado

### **Resultado de la inferencia ejecutada**

| Propiedad                                                       | Resultado observado               |
| --------------------------------------------------------------- | --------------------------------- |
| Imagen de prueba                                                | `synthetic_tooth_roi_400x300.png` |
| Dispositivo                                                     | CPU                               |
| Estado                                                          | `OK`                              |
| Dimensiones restauradas                                         | 400 × 300                         |
| Área positiva                                                   | 629 píxeles                       |
| Componentes conectados                                          | 5                                 |
| Máscara RLE y PNG                                               | Idénticas                         |
| Diferencia al reumbralizar el mapa de probabilidades restaurado | 25 píxeles                        |
| Reproyección panorámica                                         | Correcta                          |

La prueba de predicción vacía utilizó un umbral elevado exclusivamente como diagnóstico funcional local. Esto permitió verificar también que el umbral es modificable en el adaptador original. **El umbral oficial sigue siendo 0,50 y no debe modificarse en la aplicación.**

No se utilizó TEST_342 en estas comprobaciones.

### **L.2. Pruebas pendientes dentro de DentiScan**

**Checklist de integración**

0/17

AU-01

&#x20;— Verificar pesos y dependencias en el entorno del backend

AU-02

&#x20;— Identificar el modelo provisional actualmente utilizado

AU-03

&#x20;— Comprobar que el umbral externo está bloqueado

AU-04

&#x20;— Validar ROI reales procedentes de Tooth y Caries

AU-05

&#x20;— Comprobar orientación, EXIF y lateralidad

AU-06

&#x20;— Validar integridad y procedencia de cada recorte

AU-07

&#x20;— Comprobar coordenadas y máscaras panorámicas

AU-08

&#x20;— Integrar contrato agregado FastAPI

AU-09

&#x20;— Verificar persistencia y reanálisis independiente

AU-10

&#x20;— Comprobar superposición magenta en Flutter

AU-11

&#x20;— Probar zoom y desplazamiento del visor

AU-12

&#x20;— Comprobar análisis parciales y discrepancias

AU-13

&#x20;— Verificar concurrencia y recursos de las cinco IA

AU-14

&#x20;— Probar revisión odontológica obligatoria

AU-15

&#x20;— Comprobar regresión y conservación de datos históricos

AU-16

&#x20;— Ensayar rollback

AU-17

&#x20;— Verificar aplicación en emulator-5554

Lista interactiva para controlar las futuras comprobaciones. Marcar una tarea no equivale a aportar evidencia de aprobación.Copiar checklist

Antigravity deberá registrar los comandos, logs y resultados reales de estas pruebas. Ningún resultado debe marcarse como aprobado si no fue ejecutado.

## **M. Estrategia de activación y reversión**

La sustitución del modelo provisional debe ser controlada y reversible.

**1. Modelo provisional existente**

Conservar pesos, adaptador y configuración identificados.

**2. Incorporar Attention U-Net V31**

Verificar integridad y compatibilidad sin activar públicamente.

**3. Pruebas en QA**

Inferencia, ROI, persistencia, API, Flutter y regresión.

**Pruebas aprobadas**

Habilitación controlada del proveedor oficial.

**Pruebas fallidas**

Desactivar el proveedor afectado o ejecutar rollback identificado.

No debe producirse un retorno silencioso al modelo provisional presentando sus resultados como oficiales.

La reversión debe afectar solamente a futuras inferencias, sin sobrescribir los registros históricos.

## **N. Estado real de Attention U-Net**

| Área                                        | Dictamen                                 |
| ------------------------------------------- | ---------------------------------------- |
| Entrenamiento oficial                       | Completado                               |
| Selección del checkpoint                    | Completada                               |
| Evaluación científica Test                  | Completada                               |
| Integridad del paquete                      | Verificada                               |
| Inferencia CPU independiente                | Verificada                               |
| Inferencia CUDA                             | Aprobada según evidencia del PC original |
| Compatibilidad de ROI con detectores reales | Pendiente                                |
| Compatibilidad FastAPI                      | Pendiente                                |
| Persistencia en base de datos               | Pendiente                                |
| Visualización Flutter                       | Pendiente                                |
| Pipeline de cinco IA                        | Pendiente                                |
| Validación clínica externa                  | No acreditada                            |

**Dictamen: READY_FOR_INTEGRATION_QA.**

No existe un bloqueo de integridad detectado en el paquete recibido. Los bloqueos potenciales corresponden a la implementación conjunta, no al entrenamiento individual de Attention U-Net.

# **O. Instrucción definitiva para Antigravity**

He preparado este bloque para complementar específicamente la sección 1.4 del prompt maestro que compartiste.

No necesitas enviarle otro prompt independiente de 26 apartados ni iniciar un segundo trabajo sobre el repositorio. Este bloque debe incorporarse al único trabajo de integración centralizada.

# DENTISCAN — HANDOFF OFICIAL ATTENTION U-NET V31

## 1. Alcance

Este documento complementa el PROMPT MAESTRO DE INTEGRACIÓN CONJUNTA DE LAS CINCO IA OFICIALES DE DENTISCAN.

No iniciar otro entrenamiento, modificar pesos, repetir TEST_342 ni crear un pipeline separado.

Integrar Attention U-Net como componente del único servicio de IA coordinado dentro de:

`C:\Project\Proyecto_de_tesis_TP1`

Conservar los modelos provisionales y todas las funcionalidades existentes.

## 2. Artefacto oficial autorizado

Carpeta registrada:

`C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\Attention-UNet`

Paquete:

`DENTISCAN_ATTENTION_UNET_MODELO_FINAL_INTEGRACION.zip`

SHA-256 del ZIP:

`15f4ef32ef18f1a846819127f53cf5423dc302782c3c146ab0ab65894cdaaf45`

Tamaño: 20.330.347 bytes.

Contenido: 26 archivos, incluidos 25 archivos registrados en MANIFEST_SHA256.txt.

Checkpoint:

`models/exp3_2_best.pt`

Tamaño: 22.118.451 bytes.

SHA-256:

`4b0eda99edd3193bb684ca3da3cebdef1a15866a6d5b25eff2637053e8bd8a3f`

La copia recibida por ChatGPT ha superado la comprobación de CRC, los 25 hashes y tamaños del manifiesto y la carga real en CPU. Repetir la verificación sobre los archivos locales antes de activarlos.

## 3. Identidad congelada

- Model ID: dentiscan-attention-unet-caries-seg.
- Versión: 1.0.0-v31-exp3.2-seed42.
- Experimento: EXP3.2.
- Seed: 42.
- Best epoch: 57.
- Épocas ejecutadas: 77.
- Arquitectura: AttentionUNet(in_channels=1, base_channels=16).
- Parámetros: 1.833.613.
- Contrato: attention_unet_v1.0.
- Tarea: segmentación semántica binaria de posibles lesiones cariosas.

No sustituir por SEED43, SEED44 ni otros experimentos.

## 4. Interfaz oficial

Reutilizar:

`integration/adapter.py`

Clase:

`AttentionUNetIntegrationAdapter`

Constructor:

```
AttentionUNetIntegrationAdapter(
    checkpoint_path=None,
    config_path=None,
    device="auto",
    verify_sha256=True,
    validate_output=True
)
```

Método:

`process_request(payload: Dict[str, Any]) -> Dict[str, Any]`

Liberación:

`unload()`

El constructor carga los pesos. No inventar un método load_model() inexistente.

Mantener una instancia reutilizable y controlar la concurrencia.

Verificar el hash antes de deserializar el checkpoint. No aceptar pesos de usuarios.

## 5. Dependencias

- torch>=2.2.0
- numpy>=1.26.0
- scipy>=1.11.0
- pillow>=10.0.0
- jsonschema>=4.20.0

Comprobar compatibilidad con las demás IA. No actualizar indiscriminadamente el entorno compartido.

## 6. Protocolo obligatorio

- Grayscale PIL L.
- Letterbox 640x640.
- Un canal.
- Float32.
- Normalización por división entre 255.
- Interpolación bilineal.
- Padding negro centrado.
- model.eval().
- Inferencia FP32.
- Sigmoid.
- probability > 0.50.
- Sin AMP.
- Sin TTA.
- Sin CLAHE adicional.
- Sin normalización ImageNet.
- Sin filtros morfológicos adicionales.

Asegurar que el contexto de ejecución compartido no active automáticamente autocast para este modelo.

Bloquear el umbral en la capa de servicio porque el adaptador original admite valores diferentes.

## 7. Entrada y procedencia

Utilizar los esquemas reales:

`integration/input_schema.json`

`integration/output_schema.json`

Proporcionar exactamente una modalidad entre image_path, image_base64 e image_array.

El backend debe construir el ROI desde un raster panorámico autorizado, anonimizado y con orientación unificada.

El contexto opcional contiene:

- panoramic_width.
- panoramic_height.
- roi_bbox_xyxy.
- source_model.
- tooth_id.
- roi_id.

La procedencia debe construirse desde las detecciones auténticas de los modelos anteriores, nunca desde metadatos arbitrarios de Flutter.

Verificar las dimensiones del ROI y su correspondencia real con la caja panorámica.

No asumir que pasar la validación JSON acredita compatibilidad científica del recorte.

## 8. Salida y geometría

Mantener:

- segmentation.mask_rle.
- segmentation.mask_png_base64, cuando corresponda.
- segmentation.components.
- segmentation.area_px.
- segmentation.score_summary_raw.
- original_dimensions.
- letterbox_meta.
- panoramic_context_applied.
- model_info.
- clinical_guardrails.

El adaptador devuelve la máscara en coordenadas del ROI original, no necesariamente en coordenadas de toda la panorámica.

Usar el código oficial para eliminar padding y recuperar la máscara binaria mediante NEAREST.

El RLE utiliza row_major_start_zero.

Validar que la suma de counts sea exactamente alto por ancho.

No utilizar el mapa de probabilidades bilineal para reconstruir la máscara oficial. Se comprobó una diferencia de 25 píxeles en una prueba sintética al volver a umbralizar el mapa restaurado.

No aplicar dos veces la inversión de Letterbox.

Si el ROI fue rotado o reflejado, aplicar la transformación inversa correspondiente o bloquear la reproyección hasta resolverla.

## 9. Coordinación con los demás modelos

YOLO11-Tooth aporta FDI y geometría dental.

YOLO11-Caries aporta lesiones candidatas.

YOLO11-Findings aporta hallazgos complementarios.

Attention U-Net recibe una ROI compatible y produce evidencia de segmentación.

EfficientNet-B0 debe recibir su propia ROI conforme al contrato A3.2.

No asumir que la máscara de Attention U-Net es una entrada obligatoria de EfficientNet.

No declarar source_pipeline=SEGMENTATION_PIPELINE sin comprobar que el recorte cumple realmente el protocolo de origen exigido por EfficientNet.

Si la clasificación está bloqueada por procedencia, conservar las predicciones válidas de los otros modelos y registrar el estado parcial.

No inventar D0, FDI, máscara ni diagnóstico.

## 10. Estados y discrepancias

Estados nativos:

- OK.
- EMPTY_PREDICTION.
- ERROR.

Mapear a los estados agregados del sistema sin perder significado.

PARTIAL, UNAVAILABLE, NOT_RUN y BLOCKED_INTEGRITY pertenecen al coordinador general.

Si Caries detecta una lesión y Attention U-Net devuelve una máscara vacía, conservar la detección original y documentar la discrepancia.

Si no existe FDI fiable, mantener una asociación pendiente o nula.

No eliminar predicciones auténticas debido a desacuerdos entre modelos.

No utilizar NMS global entre evidencias de modelos diferentes.

## 11. Seguridad del adaptador

Implementar en la capa de servicio:

- Control de acceso a imágenes autorizadas.
- Restricción de rutas.
- Límites de archivos, dimensiones y recursos.
- Validación de entradas numéricas finitas.
- Validación de la geometría de salida.
- Manejo de errores de inicialización.
- Manejo de excepciones de serialización y validación de salida.
- Política explícita de CPU/CUDA.
- Control de concurrencia y memoria.
- Registro seguro de errores sin exponer datos clínicos.

Preservar los archivos congelados del paquete. Si es necesaria una corrección del adaptador, trabajar sobre una copia de integración versionada y documentar el cambio.

## 12. Persistencia y Flutter

Reutilizar la base de datos, entidades y API existentes.

Conservar por cada análisis:

- Identidad independiente de ejecución.
- Estudio y radiografía.
- Versiones y hashes de modelos.
- ROI y procedencia.
- Máscara original.
- Coordenadas.
- Estados de inferencia.
- Evidencia de IA.
- Correcciones y validación odontológica separadas.

Un nuevo análisis de la misma radiografía crea una nueva ejecución. Un reintento técnico idempotente no debe duplicarla.

No alterar análisis históricos, planes, presupuestos ni tratamientos.

Mostrar la máscara oficial como overlay magenta semitransparente, correctamente alineado con la panorámica original.

Consultar TP1-FIGMA, página EXPORTACIONES, exclusivamente en modo lectura.

No rediseñar las pantallas existentes.

Realizar las pruebas Android únicamente en emulator-5554, tal como establece el prompt maestro.

## 13. Evidencia científica congelada

Val537:

- Macro Dice: 0.479082.
- Macro IoU: 0.368837.

TEST_342:

- Macro Dice: 0.503987.
- Macro IoU: 0.391838.
- Precisión por píxel: 0.653011.
- Recall por píxel: 0.669072.
- F1 global por píxel: 0.660944.
- 38 imágenes con Dice=0.

Validación multisemilla:

- Macro Dice medio: 0.475935.
- Desviación estándar: 0.004378.

Limitaciones: bajo rendimiento sobre regiones pequeñas y panorámicas completas, independencia por paciente no acreditada y ausencia de validación clínica externa.

No convertir estas métricas en una certificación clínica.

## 14. Activación condicionada

Estado actual: READY_FOR_INTEGRATION_QA.

Habilitar el componente cuando se verifiquen:

1. Integridad de pesos y código.
2. Compatibilidad de dependencias.
3. Procedencia y geometría de ROI.
4. Inferencia y postprocesamiento.
5. Contrato agregado.
6. Persistencia.
7. Visualización Flutter.
8. Supervisión odontológica.
9. Regresión y rollback.
10. Compatibilidad de recursos con las otras IA.

No declarar integración clínica aprobada.

No activar públicamente el pipeline oficial de cinco modelos si alguno permanece bloqueado o pendiente.

## 15. Entrega

Reutilizar el paquete oficial V31. No generar otra versión del modelo entrenado.

Incluir las evidencias de esta integración dentro del informe maestro conjunto.

Para las entregas destinadas a revisión de ChatGPT, respetar:

`C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\NUEVO formato de envio`

Utilizar el versionado correlativo vigente de la entrega de integración conjunta sin sobrescribir versiones anteriores.

Identificar cambios, pruebas, hashes, resultados reales, limitaciones y bloqueos.

No empaquetar secretos ni información identificable de pacientes.

DIRECTIVA FINAL:

Incorporar Attention U-Net V31 al pipeline conjunto bajo las condiciones anteriores. Mantener intacto el checkpoint oficial. No reentrenar. No repetir Test. No sustituir otros modelos de forma independiente. No reconstruir DentiScan. No ocultar fallos. Preservar el sistema existente y la supervisión odontológica.

## **Dictamen respecto al prompt maestro que compartiste**

He contrastado específicamente las disposiciones del documento maestro sobre Attention U-Net, geometría, persistencia, activación conjunta y compatibilidad de EfficientNet.&#x20;

PROMPT_MAESTRO_ANTIGRAVITY_INTEGRACION_5_IA_DENTISCAN_20261126(2).md

PROMPT_MAESTRO_ANTIGRAVITY_INTEGRACION_5_IA_DENTISCAN_20261126(2).md



| Apartado                         | Decisión                                  |
| -------------------------------- | ----------------------------------------- |
| Identidad de Attention U-Net     | Correcta                                  |
| Checkpoint oficial               | Correcto                                  |
| Hashes documentados              | Verificados en el ZIP recibido            |
| Preprocesamiento                 | Correcto                                  |
| Umbral                           | Correcto, requiere bloqueo en backend     |
| Orquestación propuesta           | Compatible, condicionada a verificar ROI  |
| Máscara y coordenadas            | Compatible con las precauciones descritas |
| Procedencia EfficientNet         | Debe verificarse antes de activar         |
| Conservación de IA provisionales | Correcta                                  |
| Base de datos existente          | Conservar                                 |
| Integración centralizada         | Aprobada                                  |
| Nuevos entrenamientos            | No autorizados                            |

**Por parte de Attention U-Net, la transferencia técnica está completa.** No necesitamos generar una nueva entrega científica.

Puedes reunir esta ficha con las otras cuatro fichas especializadas y continuar con el prompt maestro en un único chat de Antigravity. La prioridad ahora es conseguir que las cinco IA funcionen de manera coordinada dentro de DentiScan, sin perder los avances existentes en la aplicación ni en la base de datos.