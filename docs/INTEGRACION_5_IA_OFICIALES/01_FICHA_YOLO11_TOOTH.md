# **DentiScan — Ficha de transferencia definitiva de YOLO11-Tooth**

MODELO_OFICIAL_DENTISCAN

Entrenamiento finalizado

Pendiente de integración conjunta

**Modelo responsable de este chat:** YOLO11-Tooth, encargado de detectar, segmentar y numerar las 32 piezas dentales permanentes mediante el sistema FDI en radiografías panorámicas.

He contrastado el paquete original V12, su código Python, el contrato JSON y el prompt maestro de integración de las cinco IA del 26 de noviembre de 2026. **La información técnica de YOLO11-Tooth es compatible con la estrategia general propuesta**, siempre que Antigravity respete su interfaz de inferencia, sus coordenadas y las limitaciones conocidas.

## **A. Identidad y versión oficial**

| Elemento              | Especificación                                         |
| --------------------- | ------------------------------------------------------ |
| Modelo                | **YOLO11-Tooth**                                       |
| Arquitectura          | YOLO11s-Seg                                            |
| Framework             | PyTorch + Ultralytics                                  |
| Función               | Detección, segmentación por instancia y numeración FDI |
| Número de clases      | 32                                                     |
| Entrenamiento         | `train_rtx4070_200ep_20261118_135300`                  |
| Épocas realizadas     | 76 de 200 configuradas                                 |
| Mejor checkpoint      | Época 36                                               |
| Finalización          | Early Stopping, paciencia 40                           |
| Resolución operativa  | `imgsz=640`                                            |
| Versión del adaptador | V12                                                    |
| Versión del paquete   | `V12_A0_20261119`                                      |
| Estado de integración | `PENDIENTE_INTEGRACION_CONJUNTA`                       |

La versión del entrenamiento, la época del checkpoint y la versión del paquete **no son el mismo identificador**. El checkpoint sigue siendo el de la época 36; no hay motivo para reemplazarlo por pesos posteriores.

## **B–C. Ubicación y autenticidad del checkpoint**

**Checkpoint oficial —&#x20;**`best.pt`

Tamaño documentado: 20.522.404 bytes

SHA-256 esperado

26c1b4b13c48539e4ee11cea5d7e0fb9b69ec175212590ab934195ae7aaad587

&#x20;Copiar hash

Ubicación del paquete oficial instalado en tu PC, según la verificación anterior de Antigravity:

```
C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\YOLO11-Tooth\V12_A0_20261119
```

Archivos necesarios:

| Archivo relativo                               | Responsabilidad              |
| ---------------------------------------------- | ---------------------------- |
| `modelo\best.pt`                               | Pesos seleccionados          |
| `adaptador\ADAPTADOR_INFERENCIA_V12.py`        | Ejecución de inferencia      |
| `adaptador\CONTRATO_INFERENCIA_V12.json`       | Esquema de respuesta         |
| `adaptador\dependencias_v12.txt`               | Dependencias mínimas         |
| `documentacion\MAPEO_INDICES_FDI.json`         | Orden y nomenclatura dental  |
| `documentacion\GUIA_INTEGRACION_DENTISCAN.md`  | Instrucciones de integración |
| `documentacion\OBSERVACIONES_ADAPTADOR_V12.md` | Limitaciones técnicas        |
| `MANIFIESTO_INSTALACION.json`                  | Inventario e integridad      |
| `scripts\COMPROBAR_ENTREGA_PC.ps1`             | Verificación de entrega      |

Antigravity informó anteriormente **29/29 archivos verificados** y carga exitosa del modelo. Esto es evidencia histórica de la instalación, no una nueva lectura del disco `C:`. Debe repetir la comprobación antes de activarlo.

## **D–F. Ejecución, preprocesamiento y contrato de inferencia**

La firma exacta que comprobé en el archivo Python original es:

```
def segment_teeth(    self,    image_path: str | Path,    conf_threshold: float = 0.25,    orientation: str = "unknown",    device: str = "cpu",    geometric_tolerance_px: float = 2.5) -> dict:
```

El constructor del adaptador verifica el SHA-256 de `best.pt`, carga el esquema JSON, inicializa Ultralytics y compara `model.names` con las 32 clases FDI esperadas. No existe `infer(img_bgr, ...)`.

Preprocesamiento y ejecución confirmados en el código V12

| Propiedad                  | Especificación                                                      |
| -------------------------- | ------------------------------------------------------------------- |
| Entrada                    | Ruta local a radiografía panorámica                                 |
| Formatos previstos         | JPEG/PNG compatibles con PIL y Ultralytics                          |
| Resolución                 | `imgsz=640`                                                         |
| Canales y decodificación   | Gestionados internamente por Ultralytics al leer la imagen          |
| Normalización              | La propia del pipeline Ultralytics; no añadir normalización externa |
| Letterboxing               | Gestionado por Ultralytics                                          |
| Confianza inicial          | `0.25`                                                              |
| Orientación                | `unknown` o `standard_radiographic`                                 |
| Dispositivo predeterminado | `cpu`                                                               |
| CUDA                       | `cuda:0` cuando el worker haya demostrado compatibilidad            |
| Geometría                  | Cajas `xyxy` y polígonos de instancia                               |
| Coordenadas                | Píxeles de la imagen original procesada                             |

**No verificado:** equivalencia con archivos DICOM sin conversión previa, política de rasterización de imágenes de 16 bits y compatibilidad exacta de las versiones instaladas hoy en el backend.

### **Esquema real de salida**

El JSON V12 tiene dos propiedades raíz: `metadata` y `teeth_detections`.

| `metadata`                   | `teeth_detections[]`      |
| ---------------------------- | ------------------------- |
| `model_name`                 | `instance_id`             |
| `model_version`              | `fdi_code`                |
| `model_sha256`               | `fdi_quadrant`            |
| `image_id`                   | `anatomical_description`  |
| `image_width_px`             | `confidence`              |
| `image_height_px`            | `bounding_box_px`         |
| `coordinate_units`           | `polygon_contour_px`      |
| `orientation`                | `polygon_area_px2`        |
| `clinical_scope`             | `bbox_polygon_consistent` |
| `device_used`                | `fdi_quadrant_consistent` |
| `inference_time_ms`          |                           |
| `total_teeth_detected`       |                           |
| `discarded_detections_count` |                           |
| `duplicate_teeth_found`      |                           |

El esquema incluye además los indicadores de certificación para otras modalidades, independencia por paciente y tolerancia geométrica. Están documentados en el contrato original.

**Importante:** `polygon_contour_px` contiene vértices de contorno, no una máscara binaria de tamaño completo. El backend o Flutter deberán rasterizar el polígono si necesitan un overlay relleno.

### **Estados operativos**

El adaptador V12 no devuelve un campo universal `status`. Por eso, **Antigravity debe traducir su comportamiento al contrato agregado de DentiScan**, sin modificar el JSON original:

| Situación                            | Tratamiento de integración                                                   |
| ------------------------------------ | ---------------------------------------------------------------------------- |
| JSON válido con dientes              | `SUCCESS`                                                                    |
| JSON válido con lista vacía          | `EMPTY`                                                                      |
| Detecciones descartadas parcialmente | Conservar advertencias y recuentos; evaluar `PARTIAL` según contrato general |
| Checkpoint con hash incorrecto       | `BLOCKED_INTEGRITY`                                                          |
| Error de carga o imagen inválida     | `FAILED`                                                                     |
| Modelo no ejecutado                  | `NOT_RUN`                                                                    |

Una respuesta vacía no significa que el paciente no tenga dientes ni que no presente enfermedad.

## **G–H. Dependencias e interoperabilidad con las otras cuatro IA**

La entrega V12 establece estas dependencias mínimas:

`Python ≥ 3.10`, `torch ≥ 2.0`, `ultralytics ≥ 8.3`, `jsonschema ≥ 4.20`, `Pillow ≥ 10.0` y `numpy ≥ 1.24`.

El entorno histórico se ejecutó en una RTX 4070 de 12 GB. Sin embargo, **el consumo real conjunto de VRAM, los tiempos de carga y la latencia del servicio DentiScan permanecen sin verificar**.

**Dependencias funcionales de YOLO11-Tooth dentro del pipeline**

**Radiografía panorámica de referencia**

Imagen autorizada, orientación y dimensiones conservadas

**YOLO11-Tooth**

32 códigos FDI + cajas + polígonos

**Asociación anatómica**

Relaciona dientes con lesiones de Caries y hallazgos compatibles de Findings

**Consolidación de los cinco modelos**

Resultados trazables, incertidumbres y revisión profesional

YOLO11-Tooth **no necesita ejecutar primero Caries, Findings, Attention U-Net ni EfficientNet-B0**. Recibe la panorámica directamente y puede producir sus resultados de forma independiente.

Su información se utiliza después para asociar lesiones con piezas FDI. La correspondencia debe comprobarse espacialmente, usando el mismo raster de referencia. Una lesión interproximal puede tener una asociación ambigua o varios dientes candidatos.

Si YOLO11-Tooth no identifica una pieza, el sistema debe conservar la lesión de Caries sin asignarle artificialmente un FDI.

En particular, YOLO11-Tooth **no certifica la procedencia de los ROI de EfficientNet-B0**. El bloqueo sobre `VerifiedRoiContext` indicado en tu prompt maestro debe resolverse en la integración conjunta, sin inventar ni alterar `source_pipeline`.

## **I–J. Base de datos y representación Flutter**

La transferencia debe exigir que Antigravity inspeccione las tablas, modelos ORM y migraciones actuales. No tenemos aquí una verificación directa de su estructura vigente.

| Datos que deben preservarse                 | Propósito                                                |
| ------------------------------------------- | -------------------------------------------------------- |
| `analysis_run_id` existente o equivalente   | Distinguir cada ejecución                                |
| Identidad y versión de YOLO11-Tooth         | Identificar el productor real                            |
| SHA-256 del checkpoint                      | Trazabilidad reproducible                                |
| FDI predicho, confianza y geometría         | Conservar la predicción original                         |
| Dimensiones, orientación y transformaciones | Reconstruir coordenadas                                  |
| Estado de inferencia                        | Distinguir éxito, vacío y fallo                          |
| Corrección del odontólogo                   | Auditoría clínica independiente                          |
| Relación con lesiones, estudio e historial  | Evitar asociaciones entre pacientes o análisis distintos |

El `image_id` aleatorio generado por el adaptador **no debe utilizarse como identificador principal del estudio ni del análisis clínico**.

Para Flutter, el visor `PanoramicOverlayPainter` identificado en una revisión anterior debe conservar su funcionalidad de `BoxFit.contain`, zoom, desplazamiento y selección FDI. Los contornos de dientes deben mostrarse como una capa diferenciada de las máscaras de posibles caries de Attention U-Net.

## **K. Problemas conocidos y limitaciones**

La revisión del código V12 permite confirmar estas observaciones:

| Riesgo                                                                  | Acción requerida                         |
| ----------------------------------------------------------------------- | ---------------------------------------- |
| Contador de duplicados incompleto en una rama                           | Corregir en copia de integración         |
| Vértices no finitos filtrados individualmente                           | Evaluar rechazo del polígono completo    |
| Cajas fuera de límites recortadas sin tolerancia máxima                 | Validar geometría y rechazos             |
| EXIF no garantiza lateralidad FDI                                       | Controlar orientación anatómica          |
| Duplicados por FDI eliminados según confianza                           | Conservar trazabilidad de los descartes  |
| Ejemplo sintético con área incorrecta                                   | No utilizarlo como referencia geométrica |
| Dependencias sin versiones bloqueadas                                   | Crear entorno reproducible               |
| Esquema JSON insuficiente para validar todas las relaciones geométricas | Aplicar pruebas semánticas adicionales   |

Cualquier corrección debe realizarse **fuera de la entrega histórica congelada**, en código de integración versionado.

## **L–N. Evidencias, condiciones de aceptación y activación**

Los resultados previamente reconciliados de Validation fueron:

Dice medio emparejado

# **0,8956**

154 radiografías · Validation A0

Exactitud FDI emparejada

# **95,54 %**

3.748 correctos de 3.923 pares

La precisión FDI considerando todas las predicciones fue **89,77 %**. El Test histórico V5 registró Box mAP50 de 0,9741 y Mask mAP50 de 0,9689, sin constituir una validación clínica externa.

Para habilitar YOLO11-Tooth dentro de DentiScan, Antigravity deberá demostrar con pruebas reales: integridad del peso, carga y mapeo FDI, inferencia válida, corrección geométrica, compatibilidad del contrato agregado, persistencia sin sobrescrituras, controles de seguridad, visualización Flutter, desempeño en el servidor, pruebas de regresión y reversión.

La activación debe quedar controlada mediante configuración o *feature flag*. El modelo provisional anterior se conserva como respaldo identificado y **no puede hacerse pasar por el modelo oficial**.

**Estado: LISTO_PARA_INTEGRACION_DENTISCAN**

Significa que el modelo tiene un paquete técnico de integración preparado y una verificación histórica satisfactoria.

**No significa que ya esté integrado o activado.** El estado sigue siendo `PENDIENTE_INTEGRACION_CONJUNTA`.

## **O. Entrega directa para Antigravity**

**No es necesario crear otra versión de YOLO11-Tooth.** La ficha y el prompt especializado del 26 de noviembre ya existen; he vuelto a verificar que el kit contiene ambos documentos y que el adaptador Python y el esquema incluidos en la entrega coinciden byte por byte con el ZIP original V12.

**Documentos de transferencia**

Descargar ficha técnica oficial de YOLO11-Tooth

Descargar prompt especializado de integración

Descargar ambos documentos en ZIP

Puedes acompañarlos con esta instrucción de coordinación, sin ordenar otra integración independiente:

DENTISCAN — TRANSFERENCIA FINAL YOLO11-TOOTH AL COORDINADOR DE CINCO IA

Incorpora la ficha técnica oficial de YOLO11-Tooth y su prompt especializado del 26/11/2026 como documentación de referencia dentro de la tarea maestra de integración conjunta.

Utiliza exclusivamente el paquete oficial congelado:

C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\YOLO11-Tooth\V12_A0_20261119

Checkpoint:\
modelo\best.pt

SHA-256:\
26c1b4b13c48539e4ee11cea5d7e0fb9b69ec175212590ab934195ae7aaad587

Adaptador:\
DentiScanToothAdapterV12.segment_teeth(image_path, conf_threshold=0.25, orientation="unknown", device="cpu", geometric_tolerance_px=2.5)

Reglas obligatorias:

1. Verifica nuevamente los 29 archivos y el checkpoint en el PC.
2. Respeta las 32 clases FDI y su orden exacto.
3. Utiliza panorámica completa, imgsz=640 y el preprocesamiento Ultralytics.
4. Conserva las coordenadas originales y registra sus transformaciones.
5. No confundas polígonos dentales con máscaras de caries.
6. Corrige los problemas conocidos del adaptador únicamente en copia de integración versionada.
7. Reutiliza el pipeline FastAPI, la persistencia clínica, el visor y el odontograma existentes.
8. Conserva el proveedor provisional como respaldo identificado.
9. No modifiques checkpoints, datasets ni entregas de los otros modelos.
10. Coordina las dependencias con las otras cuatro fichas oficiales y el prompt maestro.
11. No atribuyas FDI cuando la asociación lesión-diente sea incierta.
12. No conviertas predicciones en diagnósticos ni tratamientos automáticos.
13. Prueba integridad, API, base de datos, Flutter, rendimiento y rollback antes de activar el proveedor oficial.
14. Registra los bloqueos y resultados reales; no declares PASS sin pruebas.

Esta transferencia no autoriza una implementación separada que compita con la tarea maestra. Antigravity es el único coordinador de cambios compartidos del repositorio.

Estado de YOLO11-Tooth: LISTO_PARA_INTEGRACION_DENTISCAN, pendiente de activación conjunta verificada.

**Conclusión:** la transferencia de YOLO11-Tooth está preparada. El checkpoint seleccionado, el adaptador V12, el esquema de 32 clases FDI, las métricas y las limitaciones quedan identificados. Antigravity puede utilizar estos artefactos dentro de la implementación conjunta, verificando primero el repositorio y la base de datos reales, sin repetir entrenamientos ni rehacer DentiScan.