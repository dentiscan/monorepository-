# **DentiScan — Ficha de transferencia definitiva de YOLO11-Findings**

**Fecha:** 26 de noviembre de 2026\
**Destinatario:** Google Antigravity — Coordinador de la integración conjunta de las cinco IA.\
**Modelo correspondiente a este chat:** YOLO11-Findings-V1, denominado oficialmente YOLO11-Findings dentro de DentiScan.

He contrastado el nuevo `PROMPT_MAESTRO_ANTIGRAVITY_INTEGRACION_5_IA_DENTISCAN_20261126` con el ZIP oficial A2, su código Python, manifiestos, catálogo de clases, contratos JSON y registros de pruebas.

**La sección 1.2 del prompt maestro identifica correctamente nuestro modelo.** No es necesario cambiar el checkpoint ni generar otra versión del entrenamiento. Sin embargo, debemos complementar el prompt maestro con varias condiciones específicas de seguridad, procedencia de ROI, persistencia y compatibilidad del contrato.

## **A. Identidad exacta y versión oficial**

# **YOLO11-Findings**

Modelo oficial de identificación de hallazgos odontológicos complementarios de DentiScan.

Arquitectura

**YOLO11s-seg**

Paquete oficial

**V29_A2_20261125**

Clases

# **35**

Fitness Validation

# **0,54447**

Resolución configurada

**640**

Contrato nativo

**JSON v1.1.0**

Estado de selección

MODELO_OFICIAL_DENTISCAN

Estado de entrenamiento

ENTRENAMIENTO_FINALIZADO

Estado técnico

LISTO_PARA_INTEGRACION_DENTISCAN

Estado de implementación acreditado

**PENDIENTE_INTEGRACION_CONJUNTA**

| Identificación                    | Valor                        |
| --------------------------------- | ---------------------------- |
| Modelo de investigación           | YOLO11-Findings-V1           |
| Identificador interno             | `yolo11_findings`            |
| Tarea                             | Segmentación de instancias   |
| Framework                         | PyTorch / Ultralytics        |
| Experimento seleccionado          | Candidato A, piloto Fase 2   |
| Ejecución de entrenamiento        | `phase2_ft_1795514106_27020` |
| Épocas ejecutadas en el piloto    | 15                           |
| Mejor época                       | 12                           |
| Versión de evaluación científica  | V29                          |
| Versión del paquete de aplicación | V29_A2_20261125              |
| Versión del adaptador             | V29_A2_20261125              |
| Versión del contrato              | 1.1.0                        |

Las revisiones A0, A1 y A2 utilizan el mismo checkpoint. A2 incorpora las correcciones definitivas de preparación técnica y las evidencias CPU/CUDA.

## **B. Rutas físicas y artefactos necesarios**

**Repositorio de DentiScan:**

```
C:\Project\Proyecto_de_tesis_TP1
```

**Carpeta oficial de entrega:**

**V29_A2_20261125**

C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\YOLO11-Findings\V29_A2_20261125

&#x20;Copiar ruta

Archivos principales comprobados dentro del ZIP:

```
V29_A2_20261125/
├── modelo/
│   ├── best.pt
│   └── METADATOS_CHECKPOINT.json
├── adaptador/
│   ├── __init__.py
│   ├── adaptador_yolo11_findings.py
│   ├── schema_validator.py
│   └── requirements_findings.txt
├── configuracion/
│   ├── configuracion_inferencia_v29_a2.json
│   ├── catalogo_35_clases.json
│   ├── etiquetas_es_referencia.json
│   └── politica_umbrales_exploratoria.json
├── contratos/
│   ├── contrato_entrada_v1_1.schema.json
│   ├── contrato_salida_v1_1.schema.json
│   ├── catalogo_errores.json
│   └── ejemplos JSON
├── documentacion/
├── evidencias/
├── scripts/
├── pruebas/
├── README_PRIMERO.md
├── MANIFIESTO_INSTALACION.json
└── MANIFEST_SHA256.txt
```

La entrega completa contiene 55 archivos. Antigravity deberá preservar las rutas relativas requeridas por el adaptador y trabajar con una copia de integración cuando sean necesarios cambios de código.

## **C. Checkpoint y verificación criptográfica**

Esta vez he recalculado directamente los hashes del ZIP A2 disponible en esta conversación.

Integridad ZIP

# **55/55**

Hashes SHA-256

# **54/54**

Archivos de carga útil

# **53/53**

Ejemplos JSON validados

# **4/4**

| Artefacto                   | Tamaño exacto    |
| --------------------------- | ---------------- |
| ZIP oficial A2              | 18.979.248 bytes |
| Entrega descomprimida       | 21.440.210 bytes |
| Checkpoint `modelo/best.pt` | 20.530.084 bytes |

**SHA-256 del checkpoint comprobado:**

`68ffd63c0e157ae8dceedb375a674d58f30789ee552b30fbe1ae92b77a522de5`

**SHA-256 del ZIP comprobado:**

`9617e2ac0f9247871b367866ce0fd71d3a47d917f66c18b00a59eee3912c6d92`

También he comprobado la sintaxis de los ocho scripts Python y los cuatro ejemplos JSON mediante Draft 2020-12.

**Alcance de la comprobación:** los archivos recibidos son íntegros. No tengo acceso directo al disco C: de tu PC ni he ejecutado nuevamente el modelo en tu RTX 4070. La instalación local y el funcionamiento dentro del repositorio principal deberán verificarse por Antigravity.

## **D. Firma exacta del adaptador oficial**

He extraído las siguientes firmas directamente del archivo `adaptador/adaptador_yolo11_findings.py` de A2.

### **Constructor**

```
class YOLO11FindingsAdapter:    def __init__(        self,        package_root: Optional[Union[str, Path]] = None,        checkpoint_path: Optional[Union[str, Path]] = None,        catalog_path: Optional[Union[str, Path]] = None,        config_path: Optional[Union[str, Path]] = None,        output_schema_path: Optional[Union[str, Path]] = None,        manifest_path: Optional[Union[str, Path]] = None,        expected_sha256: str = EXPECTED_WEIGHTS_SHA256,        expected_size_bytes: int = EXPECTED_WEIGHTS_SIZE_BYTES,        device: str = "cpu",        auto_load: bool = True,    ) -> None:
```

### **Método principal de inferencia**

```
def predict(    self,    image_source: Union[        str, Path, bytes, bytearray,        Image.Image, np.ndarray    ],    *,    image_id: Optional[str] = None,    confidence_threshold: Optional[float] = None,    iou_nms: Optional[float] = None,    imgsz: Optional[int] = None,    max_det: Optional[int] = None,    retina_masks: Optional[bool] = None,    agnostic_nms: Optional[bool] = None,    half: Optional[bool] = None,    device: Optional[str] = None,    geometric_tolerance_px: float = DEFAULT_GEOMETRIC_TOLERANCE_PX,) -> dict[str, Any]:
```

El valor de `DEFAULT_GEOMETRIC_TOLERANCE_PX` es **2,5 píxeles**.

### **Métodos públicos existentes**

| Método                                 | Función                                    |
| -------------------------------------- | ------------------------------------------ |
| `verify_integrity()`                   | Comprueba la integridad del checkpoint     |
| `load_model()`                         | Carga los pesos                            |
| `predict(image_source, ...)`           | Ejecuta la inferencia                      |
| `predict_image(image_path, **kwargs)`  | Inferencia desde archivo                   |
| `predict_array(image_array, **kwargs)` | Inferencia desde ndarray                   |
| `predict_bytes(image_bytes, **kwargs)` | Inferencia desde bytes                     |
| `get_model_info()`                     | Devuelve información del modelo            |
| `get_effective_config()`               | Consulta la configuración                  |
| `get_last_runtime_verification()`      | Consulta dispositivo y precisión efectivos |
| `is_loaded()`                          | Comprueba si el modelo está cargado        |
| `unload()`                             | Descarga el modelo y libera recursos       |

### **Ejemplo de utilización en el backend**

```
from pathlib import Pathfrom adaptador.adaptador_yolo11_findings import (    YOLO11FindingsAdapter,)package_root = Path(    r"C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC"    r"\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION"    r"\YOLO11-Findings\V29_A2_20261125")adapter = YOLO11FindingsAdapter(    package_root=package_root,    device="cpu",    auto_load=True,)result = adapter.predict_bytes(    image_bytes=radiograph_bytes,    image_id=radiograph_id,    confidence_threshold=0.30,    iou_nms=0.70,    imgsz=640,    half=False,)
```

Este es un ejemplo de conexión, no un endpoint existente. `radiograph_bytes` y `radiograph_id` deben proceder del servicio radiográfico autorizado.

Para CUDA se requiere una instancia vinculada a `cuda:0` y la reserva correspondiente. No debe modificarse el dispositivo de una instancia existente.

El adaptador actual procesa una imagen por llamada; **la inferencia por lotes no está expuesta ni verificada como interfaz pública**.

## **E. Especificación exacta de preprocesamiento**

YOLO11-Findings necesita la **panorámica completa anonimizada**, no un ROI de diente ni un recorte de lesión.

Esquema ilustrativo del procesamiento. No es una predicción real ni establece el tamaño efectivo del tensor para todas las proporciones de imagen.

| Propiedad                       | Configuración                          |
| ------------------------------- | -------------------------------------- |
| Entrada                         | Panorámica completa                    |
| Canales                         | RGB, 3 canales                         |
| Raster                          | `uint8`, rango 0–255                   |
| Normalización interna           | División entre 255                     |
| Redimensionamiento              | Letterbox de Ultralytics               |
| `imgsz`                         | 640                                    |
| Padding documentado             | Gris 114                               |
| Stride documentado              | 32                                     |
| Orientación                     | Sin volteos ni espejados automáticos   |
| Confianza                       | 0,30                                   |
| IoU NMS                         | 0,70                                   |
| `max_det`                       | 300                                    |
| `retina_masks`                  | False                                  |
| `agnostic_nms`                  | False                                  |
| Umbrales individuales por clase | Desactivados                           |
| CPU                             | FP32                                   |
| CUDA                            | FP16 predeterminado; FP32 configurable |

### **Particularidades comprobadas en el código**

El adaptador admite rutas, bytes, bytearray, PIL y ndarray.

Para entradas ndarray:

- Una imagen de dos dimensiones se replica en tres canales.
- Una imagen de cuatro canales pierde el cuarto canal.
- Los arrays flotantes finitos se convierten a `uint8`; si el máximo es menor o igual a 1, se escalan por 255.
- Los arrays enteros distintos de `uint8`, incluidos `uint16`, son rechazados.
- No realiza una conversión automática BGR → RGB para arrays OpenCV.

Por ello, recomiendo que el pipeline conjunto proporcione un raster RGB `uint8` inequívoco, obtenido mediante el procesamiento radiográfico existente.

**NO VERIFICADO:** el comportamiento exacto de la interpolación, tamaño efectivo de tensor y tratamiento de imágenes radiográficas de 16 bits dentro del nuevo entorno conjunto. Antigravity debe comprobarlo, evitando introducir conversiones que alteren el contraste clínico o la lateralidad.

## **F. Contratos oficiales de entrada y salida**

### **F.1. Contrato de entrada**

Archivo:

`contratos/contrato_entrada_v1_1.schema.json`

Ejemplo compatible con los campos obligatorios del esquema:

```
{
  "schema_version": "1.1.0",
  "image_id": "RADIOGRAPH_001",
  "image_format": "bytes",
  "expected_dimensions_px": {
    "width": 1280,
    "height": 640
  },
  "inference_options": {
    "imgsz": 640,
    "confidence_threshold": 0.30,
    "iou_nms": 0.70,
    "max_det": 300,
    "device": "cpu",
    "half": false,
    "retina_masks": false,
    "agnostic_nms": false
  }
}
```

Este JSON describe la solicitud. **No contiene los bytes de la imagen** ni constituye por sí mismo una petición HTTP completa.

El backend debe resolver la radiografía autorizada, validar los metadatos y comprobar sus dimensiones antes de llamar al adaptador. No aceptar rutas arbitrarias enviadas desde Flutter.

### **F.2. Contrato de salida**

Archivo:

`contratos/contrato_salida_v1_1.schema.json`

El resultado contiene obligatoriamente:

| Grupo             | Campos                                                                                   |
| ----------------- | ---------------------------------------------------------------------------------------- |
| Identificación    | `schema_version`, `model_id`, `model_version`, `weights_sha256`                          |
| Estados oficiales | `selection_status`, `technical_status`, `implementation_status`                          |
| Procesamiento     | `inference_status`, `inference_parameters`                                               |
| Imagen            | `image_id`, `image_width`, `image_height`, `coordinate_system`                           |
| Hallazgos         | `detections`                                                                             |
| Trazabilidad      | `threshold_policy`, `provenance`                                                         |
| Seguridad clínica | `review_required`, `clinical_certification`, `independent_test_available`, `limitations` |

Cada hallazgo contiene:

```
{
  "detection_id": 1,
  "class_id": 11,
  "class_name": "filling",
  "semantic_group": "restoration_or_prosthesis",
  "confidence": 0.6712,
  "bbox_xyxy": [320.0, 220.0, 356.0, 260.0],
  "mask_polygon": [
    [322.0, 222.0],
    [354.0, 222.0],
    [354.0, 258.0],
    [322.0, 258.0]
  ],
  "polygon_area_px2": 1152.0,
  "validation_support": {
    "has_val_gt_support": true,
    "val_gt_boxes": 5765,
    "val_gt_masks_real": 4978,
    "val_support_tier": "ALTO (>=200)",
    "clinical_probability_calibrated": false
  },
  "fdi_association_mode": "optional_spatial_association_with_tooth"
}
```

Ejemplo sintético de una detección, no resultado clínico. El contrato completo se encuentra en A2.

### **F.3. Precisiones importantes sobre el formato**

El adaptador entrega **polígonos derivados de las máscaras de instancia**, no una matriz binaria panorámica ni una máscara RLE equivalente a la salida de Attention U-Net.

Las coordenadas se expresan en `original_image_pixels`.

El código acota las geometrías al tamaño de la imagen, redondea coordenadas a dos decimales y scores a seis decimales. Los scores no se recalibran probabilísticamente, aunque se limitan al intervalo 0–1.

Los `detection_id` se asignan desde 1 después de ordenar las detecciones. Por tanto, **no son identificadores clínicos globales ni persistentes entre análisis**.

### **F.4. Estados de procesamiento**

| Resultado nativo           | Estado agregado propuesto |
| -------------------------- | ------------------------- |
| `OK_WITH_DETECTIONS`       | `SUCCESS`                 |
| `OK_NO_DETECTIONS`         | `EMPTY`                   |
| `OK_PARTIAL_DETECTIONS`    | `PARTIAL`                 |
| `ALL_DETECTIONS_DISCARDED` | `FAILED`                  |
| `BOX_MASK_ALIGNMENT_ERROR` | `FAILED`                  |
| `INTEGRITY_CHECK_FAILED`   | `BLOCKED_INTEGRITY`       |
| `DEVICE_UNAVAILABLE`       | `UNAVAILABLE`             |
| `MODEL_NOT_LOADED`         | `UNAVAILABLE`             |
| `INFERENCE_ERROR`          | `FAILED`                  |
| `SCHEMA_VALIDATION_ERROR`  | `FAILED`                  |

El mapeo debe ajustarse a los estados reales encontrados en DentiScan, sin perder sus diferencias semánticas.

### **F.5. Incompatibilidad de versionado que Antigravity debe atender**

El esquema nativo A2 exige actualmente:

```
{
  "implementation_status": "PENDIENTE_INTEGRACION_CONJUNTA"
}
```

Este valor está definido como constante en el esquema y en el código congelado.

**No debe reemplazarse directamente por&#x20;**`INTEGRACION_VERIFICADA`**&#x20;dentro del JSON nativo**, porque dejaría de cumplir el contrato v1.1.0.

La integración real debe registrar su propio estado de despliegue en el contrato agregado o registro de modelos del backend. Si posteriormente se necesita cambiar el contrato nativo, deberá hacerse en una copia versionada de integración, preservando A2.

## **G. Dependencias y requisitos de hardware**

Versiones registradas en el manifiesto y la configuración A2:

| Dependencia | Versión documentada |
| ----------- | ------------------- |
| Python      | 3.12.10             |
| PyTorch     | 2.14.1+cu126        |
| TorchVision | 0.29.1+cu126        |
| Ultralytics | 8.4.215             |
| NumPy       | 2.5.4               |
| Pillow      | 13.0.0              |
| OpenCV      | 5.1.0.95            |
| PyYAML      | 6.0.3               |

Estas versiones están documentadas en las evidencias de entrega. Su disponibilidad y compatibilidad con el entorno donde actualmente se ejecuta DentiScan deben comprobarse localmente.

El archivo `requirements_findings.txt` registra PyTorch y TorchVision sin el sufijo `+cu126`. Antigravity debe verificar las compilaciones CUDA reales, no confiar únicamente en la instalación automática desde ese archivo.

### **Hardware de referencia**

| Recurso              | Entorno de entrenamiento y pruebas |
| -------------------- | ---------------------------------- |
| GPU                  | NVIDIA RTX 4070                    |
| VRAM                 | 12 GB                              |
| CPU                  | Intel Core i9-12900F               |
| RAM                  | 48 GB                              |
| Sistema              | Windows 11                         |
| Inferencia CPU       | PASS reportado                     |
| Inferencia CUDA FP16 | PASS reportado                     |
| Inferencia CUDA FP32 | PASS reportado                     |

El peso del checkpoint no equivale al consumo de memoria del modelo cargado.

El pico de VRAM, RAM, latencia concurrente y rendimiento del pipeline completo de cinco modelos permanecen **NO VERIFICADOS en la aplicación integrada**.

## **H. Catálogo de clases e interoperabilidad con los otros modelos**

### **H.1. Catálogo completo verificado**

### **Catálogo oficial de YOLO11-Findings**

35 clases, IDs 0–34. Las agrupaciones en español son categorías de consulta; los valores exactos de semantic_group se encuentran en el catálogo oficial.Todas las clases (35)

| **ID** | **Clase original**            | **GT Val** |
| ------ | ----------------------------- | ---------- |
| 0      | abcess                        | 25         |
| 1      | ankylosed_teeth               | 0          |
| 2      | ankyolised_teeth              | 0          |
| 3      | ankyolised_tooth              | 0          |
| 4      | attrited_tooth                | 72         |
| 5      | bone_loss                     | 913        |
| 6      | broken_tooth                  | 0          |
| 7      | condyle                       | 91         |
| 8      | crown                         | 2,415      |
| 9      | crown_and_bridge              | 33         |
| 10     | erupting_tooth                | 0          |
| 11     | filling                       | 5,765      |
| 12     | fracture                      | 0          |
| 13     | furcation_involvement         | 42         |
| 14     | grossly_decayed_tooth         | 21         |
| 15     | hard_palate                   | 57         |
| 16     | impacted                      | 70         |
| 17     | impacted_tooth                | 3,633      |
| 18     | implant                       | 417        |
| 19     | inferior_alveolar_nerve_canal | 103        |
| 20     | inferior_border_of_mandible   | 40         |
| 21     | maxillary_sinus               | 73         |
| 22     | missing_teeth                 | 284        |
| 23     | periaphical_lesion            | 498        |
| 24     | periapical_lesion             | 757        |
| 25     | ramus_of_mandible             | 29         |
| 26     | residual_root                 | 167        |
| 27     | restoration                   | 346        |
| 28     | root_canal_beyond_apex        | 7          |
| 29     | root_canal_treated_tooth      | 93         |
| 30     | root_canal_treatment          | 2,088      |
| 31     | root_piece                    | 409        |
| 32     | root_stump                    | 51         |
| 33     | shortened_rct                 | 6          |
| 34     | vertical_bone_loss            | 73         |

GT Val: número de cajas anotadas de referencia. No representa pacientes ni detecciones correctas. Copiar catálogo completo ordenado

Las clases sin positivos de Validation son los IDs **1, 2, 3, 6, 10 y 12**.

También existen clases con soporte particularmente reducido, como `shortened_rct`, con seis cajas, y `root_canal_beyond_apex`, con siete.

No deben fusionarse las etiquetas similares ni corregirse sus nombres originales en el checkpoint.

### **H.2. Posición de Findings dentro del pipeline**

Propuesta lógica de interoperabilidad. Las flechas hacia los modelos ROI están condicionadas a sus contratos reales, no constituyen una autorización de recorte ni de ejecución simultánea en GPU.

| Otro modelo     | Relación con Findings                                              |
| --------------- | ------------------------------------------------------------------ |
| YOLO11-Tooth    | Proporciona referencias anatómicas y FDI para asociación posterior |
| YOLO11-Caries   | Fuente primaria de localización de posibles caries                 |
| Attention U-Net | Segmentación especializada de regiones sospechosas                 |
| EfficientNet-B0 | Clasificación de severidad cuando exista un ROI compatible         |

Findings puede ejecutarse independientemente de las otras cuatro IA. No necesita que Tooth o Caries terminen previamente para efectuar su inferencia.

Si Tooth falla, Findings puede entregar hallazgos sin asociación FDI. Si Findings falla, no deben descartarse las predicciones auténticas de los demás modelos.

### **H.3. Asociación dental y prevención de duplicidades**

La asociación debe realizarse utilizando las cajas y polígonos de Tooth y Findings en el mismo espacio de coordenadas.

Se deben admitir cuatro resultados: asociación única, múltiple, ambigua o ausente.

Las seis estructuras anatómicas del catálogo no requieren FDI obligatorio. Un puente dental puede involucrar varias piezas. Un implante puede corresponder a una región edéntula donde Tooth no genere una detección.

La clase `grossly_decayed_tooth` no equivale a una lesión de severidad D3 o D4. Cuando coincide espacialmente con una candidata de YOLO11-Caries, deben conservarse ambas evidencias y evitar duplicar automáticamente el hallazgo clínico.

### **H.4. Atención especial a EfficientNet-B0**

He identificado como especialmente relevante el bloqueo de procedencia descrito en la sección 1.5 del prompt maestro.

**El adaptador A2 de Findings no proporciona un constructor oficial de ROI para EfficientNet-B0 ni genera un&#x20;**`VerifiedRoiContext`**.**

Que una detección provenga de Findings no basta para certificar que el recorte cumple el protocolo de entrenamiento de EfficientNet.

Antigravity deberá investigar el significado real de `YOLO11_FINDINGS_ROI` en los artefactos de entrenamiento de EfficientNet. No debe asignar este identificador a cualquier recorte generado mediante la caja de Findings o Caries.

Si no se demuestra compatibilidad, la clasificación oficial de severidad deberá permanecer bloqueada o no disponible, sin impedir que Findings entregue sus resultados legítimos.

## **I. Mapeo hacia FastAPI y la base de datos**

No recomiendo diseñar una nueva base de datos. Propongo los siguientes requisitos de persistencia, que deberán mapearse a las entidades existentes.

| Dato de Findings         | Destino lógico                    |
| ------------------------ | --------------------------------- |
| `image_id`               | Radiografía autorizada            |
| `model_id`               | Identificador del componente      |
| `model_version`          | Versión del artefacto             |
| `weights_sha256`         | Identidad del checkpoint          |
| `schema_version`         | Versión del contrato              |
| `inference_parameters`   | Configuración de la ejecución     |
| `inference_status`       | Estado de ejecución               |
| `detections`             | Predicciones originales           |
| `class_id`, `class_name` | Clase original del hallazgo       |
| `semantic_group`         | Categorización semántica          |
| `confidence`             | Score emitido por el adaptador    |
| `bbox_xyxy`              | Caja en píxeles originales        |
| `mask_polygon`           | Contorno de segmentación          |
| `validation_support`     | Información de soporte científico |
| `provenance`             | Trazabilidad y descartes          |
| Asociación FDI           | Relación posterior con Tooth      |
| Revisión odontológica    | Entidad clínica separada          |

### **Separación de evidencias**

**Paciente → Estudio → Radiografía**

**Ejecución independiente del análisis**

analysis_run_id

**Predicción original**

Modelo, versión, geometría y score. Evidencia inmutable.

**Revisión odontológica**

Confirmación, corrección o rechazo con autor y fecha.

**Resultado clínico aprobado**

**Planes y presupuestos versionados**

Cada nueva solicitud de análisis debe tener una identidad independiente, aunque se utilice la misma radiografía. Los reintentos técnicos de una misma solicitud deben ser idempotentes.

Como los `detection_id` pueden repetirse entre inferencias, su identidad persistente deberá incluir la ejecución del análisis y el componente que los generó, o utilizar una clave interna equivalente.

Los hallazgos históricos producidos con las IA provisionales deben conservar sus versiones originales. No deben migrarse retrospectivamente a la identidad del checkpoint A2.

## **J. Requisitos para Flutter**

Flutter únicamente debe consumir el contrato público de FastAPI. Los pesos de PyTorch permanecerán en el servicio de IA.

Para el visor radiográfico, los polígonos de Findings ya se encuentran expresados en píxeles del raster original. No deben transformarse nuevamente mediante inverse letterbox.

### **Ejemplo geométrico para BoxFit.contain**

### **Visualización de cajas y polígonos**

Demostración sintética de alineación del overlay; no es una radiografía real.

Zoom

1.0×

Cajas

Polígonos

Imagen y geometrías deben compartir las mismas transformaciones de escala, zoom y desplazamiento.

La transformación base para un visor centrado con BoxFit.contain es:

\\[ s=\min\left(\frac{W_v}{W_i},\frac{H_v}{H_i}\right) \\]

\\[ x_v=sx_i+\frac{W_v-sW_i}{2} \\]

\\[ y_v=sy_i+\frac{H_v-sH_i}{2} \\]

Antigravity debe contrastarla con las transformaciones ya implementadas en el visor real.

Debe reutilizar los diseños de `TP1-FIGMA`, página `EXPORTACIONES`, exclusivamente en modo lectura.

**No he inspeccionado ni modificado Figma en esta revisión.** Tampoco se proponen nuevos diseños de pantallas.

## **K. Resultados científicos y problemas conocidos**

### **Métricas oficiales V29**

Cajas

Máscaras

0%25%50%75%100%PrecisionRecallmAP50mAP50-95

| Información del dataset  | Train   | Validation |
| ------------------------ | ------- | ---------- |
| Imágenes                 | 35.922  | 2.524      |
| Cajas anotadas           | 293.185 | 18.578     |
| Máscaras reales          | 268.487 | 16.417     |
| Instancias con solo caja | 24.698  | 2.161      |

El modelo fue entrenado mediante supervisión mixta de cajas y máscaras.

No existe Test independiente acreditado para Findings. Las métricas corresponden a Validation interna y la independencia completa por paciente no ha sido acreditada.

### **Problemas técnicos conocidos que deben resolverse al integrar**

| Prioridad | Observación                                                          |
| --------- | -------------------------------------------------------------------- |
| Crítica   | Proteger la liberación del árbitro ante excepciones de `unload()`    |
| Crítica   | No falsear la procedencia de ROI destinado a EfficientNet            |
| Alta      | Serializar llamadas sobre una misma instancia del predictor          |
| Alta      | Verificar inferencias FP16 consecutivas                              |
| Alta      | Mantener estados nativos separados del estado de implementación real |
| Alta      | Validar conversiones radiográficas de 16 bits y orientación          |
| Media     | Verificar consumo de memoria y latencia conjunta                     |
| Media     | Preservar correctamente identidades de detecciones entre ejecuciones |

La auditoría del código confirma que A2 aún contiene una ruta de limpieza donde `unload()` podría lanzar una excepción antes de invalidar el token local del árbitro. Además, si CUDA deja de estar disponible, el método puede omitir la comprobación de memoria.

Esto **no invalida los pesos seleccionados**, pero debe resolverse antes de activar la ejecución CUDA integrada.

El código también ejecuta `model.model.float()` antes de cada predicción. Aunque las transiciones FP16/FP32 están respaldadas por las pruebas reportadas, debe comprobarse que dos llamadas FP16 consecutivas no produzcan una discrepancia entre los pesos y el predictor interno.

## **L. Pruebas ejecutadas y condiciones de aceptación**

| Prueba                                 | Estado                        |
| -------------------------------------- | ----------------------------- |
| Integridad ZIP                         | 55/55 verificado directamente |
| Manifiesto SHA-256                     | 54/54 verificado directamente |
| Manifiesto de carga útil               | 53/53 verificado directamente |
| Sintaxis Python                        | 8/8 verificado directamente   |
| Ejemplos JSON Draft 2020-12            | 4/4 verificado directamente   |
| Suite CPU del adaptador                | 17/17 PASS reportados         |
| Inferencia aislada CUDA                | PASS reportado                |
| FP16 → FP32                            | PASS reportado                |
| FP32 → FP16                            | PASS reportado                |
| FP16 → FP16                            | Pendiente                     |
| Fallos de limpieza CUDA en integración | Pendiente                     |
| Inferencia en FastAPI real             | No verificada                 |
| Persistencia en BD real                | No verificada                 |
| Overlay Flutter real                   | No verificado                 |
| Integración de cinco modelos           | No verificada                 |
| Test independiente de Findings         | No disponible                 |

### **Rendimiento registrado**

Primera inferencia CUDA FP16

# **3,97 s**

Inferencia FP32 posterior

# **198,83 ms**

Pruebas reportadas en A2 sobre imágenes sintéticas. La primera inferencia incluye costes de inicialización; no son tiempos directamente comparables entre precisiones.

La evidencia de A2 es suficiente para aceptar el paquete como base oficial de integración, pero no para declarar que el pipeline conjunto funciona.

## **M. Estrategia de activación y reversión**

1

**Inventariar el sistema provisional**

Identificar los proveedores activos, pesos, adaptadores, endpoints y tablas existentes.

2

**Registrar el proveedor oficial A2**

Verificar integridad, dependencias y compatibilidad sin eliminar el proveedor anterior.

3

**Integrar en QA**

Probar el adaptador, traducción del contrato, persistencia, visor y coordinación de los cinco componentes.

4

**Activación controlada**

Habilitar el proveedor oficial después de superar sus controles de aceptación.

5

**Rollback si existe una regresión**

Restaurar la selección anterior, conservando la procedencia de cada análisis ya ejecutado.

No utilizar un proveedor provisional de manera silenciosa cuando el oficial falle.

La selección del proveedor debe afectar a futuras ejecuciones, no alterar las predicciones históricas.

## **N. Dictamen real de transferencia**

**LISTO_PARA_INTEGRACION_DENTISCAN**

Paquete A2 aprobado como base técnica.

**PENDIENTE_INTEGRACION_CONJUNTA**

La implementación y las pruebas dentro de la aplicación aún deben acreditarse.

No existe un bloqueo de integridad del checkpoint recibido. Existen condiciones operativas que deben superarse durante la integración.

No recomiendo volver a entrenar ni generar una nueva revisión A3 únicamente para preparar esta transferencia.

# **O. Complemento definitivo para el prompt maestro de Antigravity**

He revisado el prompt maestro que compartiste. Su planteamiento general ya contempla la sustitución controlada de las IA provisionales, la conservación de la base de datos, la integración coordinada y las pruebas en `emulator-5554`.

Por ello, **no debemos sustituirlo por otro prompt general**. Recomiendo adjuntar el siguiente complemento especializado para Findings.

# ANEXO TÉCNICO DEFINITIVO — YOLO11-FINDINGS — INTEGRACIÓN CONJUNTA DENTISCAN

Fecha: 26/11/2026.

Este documento complementa el PROMPT MAESTRO PARA ANTIGRAVITY — INTEGRACIÓN CONJUNTA DE LAS CINCO IA OFICIALES DE DENTISCAN.

No sustituye el mandato maestro. Su función es precisar los requisitos específicos de YOLO11-Findings.

## 1. Identidad oficial e integridad

Componente: YOLO11-Findings — Modelo oficial de identificación de hallazgos odontológicos complementarios de DentiScan.

Identificador: yolo11_findings.

Modelo de investigación: YOLO11-Findings-V1.

Arquitectura: YOLO11s-seg.

Tarea: segmentación de instancias.

Paquete oficial y versión del adaptador: V29_A2_20261125.

Contrato nativo: 1.1.0.

Checkpoint: Candidato A, piloto Fase 2, ejecución phase2_ft_1795514106_27020, mejor época 12 de 15.

Carpeta oficial:

`C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\YOLO11-Findings\V29_A2_20261125`

Checkpoint relativo: `modelo/best.pt`.

Tamaño: 20.530.084 bytes.

SHA-256 obligatorio:

`68ffd63c0e157ae8dceedb375a674d58f30789ee552b30fbe1ae92b77a522de5`

ZIP de origen:

`DENTISCAN_YOLO11_FINDINGS_V29_A2_20261125.zip`

SHA-256:

`9617e2ac0f9247871b367866ce0fd71d3a47d917f66c18b00a59eee3912c6d92`

ChatGPT ha comprobado directamente el ZIP recibido: 55/55 entradas, 54/54 hashes, 53/53 archivos de carga útil, 8/8 scripts Python válidos por AST y 4/4 ejemplos JSON conformes con Draft 2020-12.

Esto no sustituye la comprobación del archivo físico del equipo de implementación.

Mantener A0, A1 y A2 congelados. No modificar pesos ni evidencias. Cualquier adaptación al backend se realizará mediante una copia versionada de integración.

## 2. Artefactos reales

Utilizar:

- `modelo/best.pt`
- `modelo/METADATOS_CHECKPOINT.json`
- `adaptador/adaptador_yolo11_findings.py`
- `adaptador/schema_validator.py`
- `adaptador/requirements_findings.txt`
- `configuracion/configuracion_inferencia_v29_a2.json`
- `configuracion/catalogo_35_clases.json`
- `configuracion/etiquetas_es_referencia.json`
- `configuracion/politica_umbrales_exploratoria.json`
- `contratos/contrato_entrada_v1_1.schema.json`
- `contratos/contrato_salida_v1_1.schema.json`
- `contratos/catalogo_errores.json`
- `MANIFIESTO_INSTALACION.json`
- `MANIFEST_SHA256.txt`

Consultar las guías, pruebas y evidencias que acompañan la entrega.

No copiar datasets completos al backend ni checkpoints al APK.

## 3. Adaptador oficial

Clase: `YOLO11FindingsAdapter`.

Constructor: admite package_root, checkpoint_path, catalog_path, config_path, output_schema_path, manifest_path, expected_sha256, expected_size_bytes, device y auto_load.

Método principal:

```
predict(
    image_source,
    *,
    image_id=None,
    confidence_threshold=None,
    iou_nms=None,
    imgsz=None,
    max_det=None,
    retina_masks=None,
    agnostic_nms=None,
    half=None,
    device=None,
    geometric_tolerance_px=2.5,
)
```

Métodos auxiliares reales:

verify_integrity(), load_model(), predict_image(), predict_array(), predict_bytes(), get_model_info(), get_effective_config(), get_last_runtime_verification(), is_loaded() y unload().

No inventar métodos públicos.

Ejemplo:

```
adapter = YOLO11FindingsAdapter(
    package_root=verified_package_path,
    device="cpu",
    auto_load=True,
)

result = adapter.predict_bytes(
    image_bytes=authorized_radiograph_bytes,
    image_id=opaque_image_id,
    confidence_threshold=0.30,
    iou_nms=0.70,
    imgsz=640,
    half=False,
)
```

Una instancia por dispositivo. Serializar las llamadas. No cargar los pesos en cada petición.

El adaptador no expone una API de inferencia por lotes verificada.

## 4. Configuración y entrada

Utilizar la panorámica completa anonimizada.

Findings no necesita ROI, FDI ni detecciones previas de Caries.

Configuración oficial:

- RGB.
- 3 canales.
- Raster uint8.
- Normalización interna por 255.
- imgsz=640.
- Letterbox de Ultralytics.
- Padding gris 114 documentado.
- Confidence threshold=0.30.
- IoU NMS=0.70.
- max_det=300.
- retina_masks=False.
- agnostic_nms=False.
- CPU FP32.
- CUDA FP16 predeterminado, FP32 configurable.
- Tolerancia geométrica=2.5 píxeles.
- Sin calibración probabilística clínica.
- Sin umbrales individuales por clase.

No normalizar ni redimensionar dos veces.

No enviar ndarray BGR como RGB.

Los ndarray uint16 no están soportados por la implementación actual. Verificar la conversión radiográfica autorizada antes de inferencia.

Registrar el raster de referencia, dimensiones, orientación y transformaciones. No alterar lateralidad.

Comprobar los parámetros efectivos del motor y la resolución real del tensor.

No habilitar cambios arbitrarios de umbral desde Flutter.

## 5. Dependencias

Versiones documentadas en A2:

Python 3.12.10; torch 2.14.1+cu126; torchvision 0.29.1+cu126; ultralytics 8.4.215; numpy 2.5.4; pillow 13.0.0; opencv-python 5.1.0.95; PyYAML 6.0.3.

Verificar localmente las versiones instaladas, compilaciones CUDA y compatibilidad con los otros cuatro modelos.

No actualizar dependencias globales indiscriminadamente.

No incorporar módulos personalizados de entrenamiento si la inferencia autónoma no los necesita.

## 6. Catálogo inmutable de 35 clases

```
0 abcess
1 ankylosed_teeth
2 ankyolised_teeth
3 ankyolised_tooth
4 attrited_tooth
5 bone_loss
6 broken_tooth
7 condyle
8 crown
9 crown_and_bridge
10 erupting_tooth
11 filling
12 fracture
13 furcation_involvement
14 grossly_decayed_tooth
15 hard_palate
16 impacted
17 impacted_tooth
18 implant
19 inferior_alveolar_nerve_canal
20 inferior_border_of_mandible
21 maxillary_sinus
22 missing_teeth
23 periaphical_lesion
24 periapical_lesion
25 ramus_of_mandible
26 residual_root
27 restoration
28 root_canal_beyond_apex
29 root_canal_treated_tooth
30 root_canal_treatment
31 root_piece
32 root_stump
33 shortened_rct
34 vertical_bone_loss
```

Conservar etiquetas literalmente, incluyendo grafías históricas.

Utilizar el mapa español independiente únicamente para presentación.

Las clases 1, 2, 3, 6, 10 y 12 carecen de positivos en Validation.

Diferenciar estructuras anatómicas, restauraciones, tratamientos, condiciones dentales y posibles patologías mediante semantic_group.

Las estructuras anatómicas no requieren asociación FDI obligatoria.

## 7. Contrato de datos y geometrías

El adaptador produce contrato JSON 1.1.0.

El esquema de entrada describe metadatos y opciones; la imagen real se suministra separadamente al método Python.

El resultado contiene identificación, versión, hash, parámetros, estado, dimensiones, detecciones, procedencia, política de umbrales y limitaciones.

Cada detección incluye:

- detection_id
- class_id
- class_name
- semantic_group
- confidence
- bbox_xyxy
- mask_polygon
- polygon_area_px2
- validation_support
- fdi_association_mode

Sistema de coordenadas: original_image_pixels.

No aplicar nuevamente inverse letterbox.

mask_polygon es un contorno derivado de la segmentación de instancia. No asumir que es una máscara binaria RLE ni una máscara de Attention U-Net.

No inventar segmentaciones a partir de cajas.

El adaptador acota y redondea scores a seis decimales y geometrías a dos decimales. No realiza calibración probabilística clínica.

Los detection_id son locales a la inferencia. Crear identidad persistente con relación a análisis, ejecución del modelo y detección.

Conservar los JSON nativos como evidencia inmutable.

## 8. Estados y compatibilidad del contrato

Mapear sin pérdida semántica:

OK_WITH_DETECTIONS → éxito.

OK_NO_DETECTIONS → vacío válido.

OK_PARTIAL_DETECTIONS → resultado parcial.

ALL_DETECTIONS_DISCARDED → error.

BOX_MASK_ALIGNMENT_ERROR → error.

INTEGRITY_CHECK_FAILED → bloqueo de integridad.

Consultar el catálogo completo de errores.

No convertir excepciones en ausencia de hallazgos.

ATENCIÓN: el esquema nativo A2 fija implementation_status=PENDIENTE_INTEGRACION_CONJUNTA.

No introducir INTEGRADO_EN_DENTISCAN o INTEGRACION_VERIFICADA dentro del payload nativo congelado porque incumpliría su esquema.

Registrar el estado de integración real en el contrato agregado, registro de despliegue o entidad correspondiente del backend.

Versionar legítimamente cualquier cambio futuro del contrato nativo.

## 9. Interoperabilidad

Findings puede ejecutarse sobre la panorámica independientemente de Tooth y Caries.

La asociación FDI debe realizarse después, mediante geometrías originales y reglas verificadas.

Permitir asociación ausente, única, múltiple o ambigua.

No inventar piezas FDI.

No interpretar toda detección como enfermedad.

YOLO11-Caries constituye el detector primario de posibles lesiones cariosas.

grossly_decayed_tooth no equivale a D3, D4 ni a una lesión focal confirmada.

Cuando Findings y Caries aporten evidencia relacionada, conservar ambas predicciones originales y vincularlas sin duplicar indebidamente el hallazgo clínico.

No aplicar NMS global entre modelos distintos.

Si Tooth falla, conservar Findings sin asociación dental. Si Findings falla, conservar resultados auténticos de los demás modelos y marcar el análisis parcial cuando corresponda.

## 10. Procedencia de ROI para Attention U-Net y EfficientNet-B0

Findings A2 no contiene un constructor oficial de ROI para EfficientNet-B0 ni genera VerifiedRoiContext.

No interpretar cualquier bbox o mask_polygon de Findings como un ROI de severidad válido.

Inspeccionar los manifiestos y contratos reales de entrenamiento de EfficientNet-B0.

No utilizar source_pipeline=YOLO11_FINDINGS_ROI simplemente porque una caja provenga de Findings.

Comprobar la compatibilidad semántica, geométrica y de distribución de los recortes.

No asignar el identificador YOLO11_FINDINGS_ROI a recortes generados por Caries para eludir la validación.

Si no existe evidencia de compatibilidad, mantener la severidad bloqueada o no disponible. Conservar las predicciones legítimas de Findings y de los otros modelos.

No falsear D0, D1, D2, D3 ni D4.

## 11. Seguridad GPU obligatoria

Utilizar el árbitro global canónico:

`ORQUESTADOR_DENTISCAN/locks`

No crear reservas alternativas.

Antes de inicializar el adaptador CUDA, adquirir la reserva correspondiente al proceso y verificar disponibilidad.

Mantener la reserva durante toda la residencia y utilización CUDA del modelo.

Si el servicio utiliza modelos persistentes, coordinar su ciclo de vida con el árbitro. No declarar FREE mientras una instancia que requiere exclusividad permanezca activa en GPU.

Reutilizar el guard fail-closed de V29 sobre la copia de integración.

Se ha identificado que el script CUDA de A2 puede salir sin invalidar gpu_ctx.token si adapter.unload() lanza una excepción inesperada.

También debe detectarse la pérdida de disponibilidad de CUDA después de haber comenzado una ejecución CUDA.

Corregir o envolver estas rutas antes de habilitar el componente integrado.

Ante fallo de limpieza:

- Retener la reserva física.
- Preservar la excepción original.
- Registrar la incidencia.
- No declarar FREE incorrectamente.
- Aplicar únicamente los procedimientos autorizados de recuperación.

Comprobar FP16 → FP16, FP16 → FP32, FP32 → FP16 y FP32 → FP32.

El método predict llama model.model.float() antes de cada ejecución; verificar que no desincronice la precisión del predictor en llamadas consecutivas FP16.

Serializar solicitudes y operaciones de load/unload.

No ejecutar nuevos entrenamientos.

No interrumpir procesos GPU existentes.

## 12. Persistencia y compatibilidad con DentiScan existente

Inspeccionar primero las IA provisionales, el pipeline actual, los endpoints, ORM, migraciones, visor y consumidores Flutter.

No crear otra base de datos.

Mapear las salidas nativas hacia el sistema real.

Registrar por ejecución de Findings:

- Paciente y estudio mediante relaciones existentes.
- Radiografía.
- analysis_run_id.
- Identificador de ejecución del modelo.
- Identidad y versión del modelo.
- Versión del adaptador y contrato.
- SHA-256.
- Hash y dimensiones del raster utilizado.
- Parámetros efectivos.
- Dispositivo.
- Predicciones originales.
- Clases, scores, geometrías y advertencias.
- Asociaciones FDI.
- Resultados parciales y motivos de descarte.

Separar predicción original de corrección odontológica.

Cada reanálisis solicitado debe tener su propia identidad. Los reintentos de la misma solicitud deben ser idempotentes.

No sobrescribir predicciones anteriores ni planes clínicos.

No adjudicar la identidad del modelo oficial a resultados históricos generados con IA provisionales.

Aplicar migraciones aditivas únicamente si están justificadas, respaldadas y probadas.

No ejecutar operaciones destructivas sobre la base de datos.

## 13. Flutter y Figma

Flutter debe consumir el backend, no cargar PyTorch.

Representar las cajas y polígonos en el mismo espacio de transformación utilizado para el raster original.

Comprobar escala, offsets, zoom, pan y lateralidad.

No aplicar una segunda transformación inversa de letterbox.

Mantener las pantallas existentes y los flujos de revisión odontológica.

Consultar TP1-FIGMA, página EXPORTACIONES, exclusivamente en lectura.

No modificar Figma.

Realizar las pruebas Android únicamente en emulator-5554 conforme al prompt maestro.

## 14. Evidencia científica y limitaciones

Train: 35.922 imágenes.

Validation: 2.524 imágenes.

Supervisión mixta de cajas y máscaras.

Métricas homogéneas V29:

Cajas:

- Precision: 0.55208.
- Recall: 0.54217.
- mAP50: 0.50324.
- mAP50-95: 0.31079.

Máscaras:

- Precision: 0.48348.
- Recall: 0.50196.
- mAP50: 0.43804.
- mAP50-95: 0.23368.

Fitness combinado: 0.54447.

Baseline homogéneo: 0.49537.

Mejora relativa: 9.91%.

No existe Test independiente acreditado para Findings.

Las 342 imágenes de Attention U-Net no son Test válido para Findings.

No está acreditada la independencia completa por paciente.

Seis clases sin positivos en Validation.

El umbral 0.30 es exploratorio, no clínicamente certificado.

Mantener review_required=true, clinical_certification=false e independent_test_available=false en el contrato nativo.

No generar tratamientos ni diagnósticos definitivos automáticamente.

## 15. Pruebas y criterios de activación

Además de las pruebas del prompt maestro, comprobar:

1. Integridad del checkpoint local y de los artefactos.
2. Carga real y 35 clases exactas.
3. Inferencia CPU y CUDA en el entorno de servicio.
4. Configuración y dispositivo efectivos.
5. Imágenes rectangulares y diferentes dimensiones.
6. RGB/BGR, orientación y conversión autorizada de 16 bits.
7. Alineación de cajas, clases, scores y máscaras.
8. Predicción vacía, parcial y descarte total.
9. Validación Draft 2020-12 y reglas semánticas adicionales.
10. Asociación FDI ausente, única, múltiple y ambigua.
11. No duplicación clínica de hallazgos Caries/Findings.
12. Rechazo de procedencia ROI falsa.
13. Serialización de solicitudes.
14. FP16 consecutivo y transiciones de precisión.
15. Teardown fail-closed e inyección de fallos.
16. Persistencia de análisis independientes.
17. Conservación de datos y proveedores históricos.
18. Visualización Flutter con geometría correcta.
19. Regresión de flujos existentes.
20. Rollback y recuperación del proveedor anterior.

Registrar evidencias reales y benchmarks del entorno integrado.

No volver a evaluar Test para modificar parámetros.

No presentar una prueba sintética como validación clínica.

## 16. Estados oficiales

Estados de origen:

MODELO_OFICIAL_DENTISCAN.

ENTRENAMIENTO_FINALIZADO.

LISTO_PARA_INTEGRACION_DENTISCAN.

PENDIENTE_INTEGRACION_CONJUNTA.

Actualizar el estado de implementación en el sistema agregado únicamente cuando las pruebas lo respalden.

No declarar INTEGRADO_EN_DENTISCAN por el simple hecho de copiar los pesos.

No declarar INTEGRACION_VERIFICADA hasta comprobar la conexión real con el pipeline, FastAPI, base de datos y Flutter.

## 17. Resultado exigido

Incorporar YOLO11-Findings V29_A2_20261125 al único pipeline oficial de las cinco IA de DentiScan, reutilizando las funcionalidades existentes.

Resolver los controles de seguridad del adaptador en una copia de integración, sin modificar el checkpoint ni la entrega congelada.

Conservar las IA provisionales identificadas como respaldo.

Integrar únicamente componentes y funciones que puedan verificarse realmente.

Si existe un bloqueo, documentarlo y preservar el resto del sistema operativo.

No generar V30, A3 ni otra versión de entrenamiento por esta tarea.

El informe de Findings deberá incorporarse a la entrega maestra conjunta de Antigravity, incluyendo archivos modificados, hashes, pruebas, compatibilidad de contratos, persistencia, seguridad GPU, benchmarks, limitaciones y procedimiento de rollback.

No ejecutar cambios independientes y concurrentes sobre los servicios compartidos desde otros agentes.

**YOLO11-Findings queda transferido como componente oficial preparado para la integración conjunta, con checkpoint auténtico, contrato nativo definido y condiciones de aceptación explícitas.**

## **Mi conclusión sobre el prompt maestro que compartiste**

Considero que debemos **conservar el prompt maestro del 26/11/2026 como instrucción central de Antigravity**, acompañado de las cinco fichas especializadas.

Los puntos adicionales más importantes de Findings son:

1. La firma exacta del adaptador.
2. El estado de implementación fijo dentro del contrato nativo A2.
3. La seguridad fail-closed al descargar el modelo.
4. La comprobación FP16 consecutiva.
5. La prohibición de atribuir una procedencia ROI falsa a EfficientNet.
6. La separación entre estructuras anatómicas y posibles patologías.
7. La identidad de cada detección y ejecución en la base de datos.

**YOLO11-Findings no necesita ningún entrenamiento adicional ni otro paquete de entrega.** La versión A2 es la base oficial que Antigravity debe incorporar.

Con esta ficha, queda completada la transferencia técnica correspondiente a este chat.