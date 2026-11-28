# **DentiScan — Ficha definitiva de transferencia de EfficientNet-B0**

**Modelo responsable de este chat:** EfficientNet-B0, clasificador de severidad D0–D4.

**Selección oficial**

CONFIRMADA

**Entrenamiento**

FINALIZADO

**Paquete A3.2**

VERIFICADO

**Integración real en DentiScan**

PENDIENTE

He vuelto a inspeccionar el paquete **A3.2 auténtico** y sus archivos técnicos.

| Verificación independiente                | Resultado                          |
| ----------------------------------------- | ---------------------------------- |
| ZIP, 44.894.509 bytes                     | SHA-256 correcto                   |
| Manifiesto de integridad                  | 21/21 archivos correctos           |
| Checkpoint `best.pt`, 48.648.331 bytes    | SHA-256 correcto                   |
| Suite de regresión ejecutada nuevamente   | **35/35 PASS**                     |
| Inferencia con el checkpoint real en CPU  | Aprobada mediante la suite         |
| Código y esquemas del adaptador           | Inspeccionados                     |
| Backend, base de datos y Flutter de tu PC | No inspeccionados en esta revisión |

SHA-256 del checkpoint oficial

`6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc`

**Conclusión inicial:** EfficientNet-B0 está listo para iniciar su conexión técnica con DentiScan. El principal requisito pendiente no es el entrenamiento: es demostrar que los ROI generados por el pipeline conjunto son compatibles con los utilizados para entrenarlo y que su procedencia se verifica verdaderamente en FastAPI.

## **Documento de transferencia para Antigravity**

El siguiente documento corresponde **únicamente a EfficientNet-B0**. Está preparado para incorporarse al proceso maestro de integración de las cinco IA, sin alterar el paquete congelado A3.2.

# DENTISCAN — FICHA DE TRANSFERENCIA DEFINITIVA

## EfficientNet-B0 · Clasificación de severidad D0–D4

**Fecha:** 26 de noviembre de 2026\
**Destino:** Google Antigravity — Coordinador de integración de las cinco IA\
**Modelo oficial:** EfficientNet-B0\
**Paquete de integración:** A3.2_20261122\
**Estado:** LISTO_PARA_INTEGRACION_DENTISCAN\
**Estado de aplicación:** PENDIENTE_INTEGRACION_CONJUNTA

---

## A. Identidad y versión oficial

**Denominación:** EfficientNet-B0 — Modelo oficial seleccionado para la clasificación de severidad de lesiones cariosas de DentiScan.

**Función:** clasificar recortes de imagen dental en cinco categorías internas de severidad radiográfica.

| Propiedad                  | Especificación                       |
| -------------------------- | ------------------------------------ |
| Arquitectura               | EfficientNet-B0                      |
| Implementación             | `torchvision.models.efficientnet_b0` |
| Framework                  | PyTorch / Torchvision                |
| Entrenamiento seleccionado | Experimento C                        |
| Épocas ejecutadas          | 200                                  |
| Mejor checkpoint           | Época 76                             |
| Clases                     | 5                                    |
| Orden de clases            | D0, D1, D2, D3, D4                   |
| Entrada del clasificador   | Tensor RGB de 3×224×224              |
| Versión de entrega         | A3.2_20261122                        |
| Estado de entrenamiento    | ENTRENAMIENTO_FINALIZADO             |
| Estado de integración      | PENDIENTE_INTEGRACION_CONJUNTA       |

El checkpoint de Exp C fue seleccionado por su Macro-F1 de validación. No debe reemplazarse por V3, Exp B ni por pesos genéricos de ImageNet.

Las versiones anteriores A0, A1, A2, A3 y A3.1 permanecen como antecedentes históricos.

## B. Ubicación de los artefactos

**Repositorio de aplicación:**

`C:\Project\Proyecto_de_tesis_TP1`

**Carpeta oficial documentada para EfficientNet-B0:**

`C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\EfficientNet-B0\VERSION_A3_2_INTEGRACION_20261122`

**Paquete congelado:**

`DENTISCAN_EFFICIENTNET_B0_INTEGRACION_A3_2.zip`

Archivos principales contenidos y verificados:

- `modelo/best.pt`
- `adaptador/efficientnet_adapter.py`
- `configuracion/config_modelo.json`
- `configuracion/input_metadata.schema.json`
- `configuracion/output.schema.json`
- `MANIFIESTO_INSTALACION.json`
- `README_PRIMERO.md`
- `documentacion/CONTRATO_INTERFAZ_TECNICA.md`
- `documentacion/GUIA_INTEGRACION_FASTAPI_FLUTTER.md`
- `documentacion/RECTIFICACION_CIENTIFICA_A3_2.md`
- `documentacion/INFORME_LIMITACIONES_PENDIENTES.md`
- `pruebas/test_regresion_a3_2.py`
- `pruebas/test_execution_log.txt`
- `MANIFEST_SHA256.txt`

El paquete incluye 22 entradas, contando el manifiesto SHA-256, con 21 archivos de contenido verificados.

Antigravity debe verificar las rutas en el equipo Windows. Las rutas son las documentadas en la entrega, no una afirmación de acceso directo al equipo.

## C. Checkpoint y verificación SHA-256

**Checkpoint:** `modelo/best.pt`

**Tamaño:** 48.648.331 bytes.

**SHA-256 obligatorio:**

`6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc`

**SHA-256 del ZIP A3.2:**

`9177b14c50bc9e6061c0691be4ae70ce94ee97a89b01e5a10c2ce27f4883e12d`

Ambos hashes se recalcularon sobre los archivos recibidos y coincidieron. La prueba CRC del ZIP y las 21 comprobaciones del manifiesto también aprobaron.

**Regla de activación:** si el archivo local no coincide en hash o tamaño, bloquear su carga mediante `BLOCKED_INTEGRITY`. No reemplazarlo automáticamente con otro checkpoint.

## D. Adaptador: clases, métodos y firma

Archivo:

`adaptador/efficientnet_adapter.py`

Clase:

`EfficientNetB0SeverityAdapter`

Constructor verificado:

`__init__(model_path=None, device=None, enforce_sha256=True, strict_provenance_enforced=True)`

Método público:

`predict(image_bytes, metadata=None, trusted_context=None)`

Contexto de confianza:

`VerifiedRoiContext`

El contexto contiene `roi_id`, `roi_sha256`, `source_pipeline` y campos opcionales de identificación dental, estudio y geometría.

**Política obligatoria para integración:**

- `enforce_sha256=True`.
- `strict_provenance_enforced=True`.
- Checkpoint fijo, definido por configuración interna del servidor.
- Ningún cliente externo puede elegir el archivo de pesos.
- Ningún cliente Flutter puede construir un contexto autorizado.
- No habilitar valores de prueba de `source_pipeline` en el flujo de producción.

El adaptador carga los pesos en la arquitectura EfficientNet-B0 de cinco clases. La carga original utiliza `torch.load(..., weights_only=False)`, por lo que solo se permite el checkpoint local cuyo hash ha sido comprobado.

No utilizar deserialización de checkpoints enviados por usuarios.

## E. Preprocesamiento exacto

La entrada no es la panorámica completa: es una imagen ROI dental previamente autorizada.

| Etapa                         | Especificación                   |
| ----------------------------- | -------------------------------- |
| Entrada externa del adaptador | `bytes` o `io.BytesIO`           |
| Formatos                      | PNG, JPEG, TIFF, BMP             |
| Tamaño máximo                 | 10 MiB                           |
| Dimensiones permitidas        | 32–4096 píxeles por eje          |
| Decodificación                | PIL                              |
| Canales                       | RGB                              |
| Redimensionamiento            | Letterbox preservando proporción |
| Resolución final              | 224×224                          |
| Padding                       | Negro, valor 0                   |
| Interpolación                 | Bilineal                         |
| Conversión                    | ToTensor                         |
| Media ImageNet                | 0.485, 0.456, 0.406              |
| Desviación ImageNet           | 0.229, 0.224, 0.225              |

La implementación calcula el factor de escala a partir del lado mayor y centra el contenido con relleno negro.

No introducir cambios de contraste, CLAHE, rotaciones, aumentaciones, nuevas normalizaciones ni otros preprocesamientos que no correspondan a la inferencia congelada.

**Orientación EXIF:** la conversión a RGB del adaptador no constituye por sí sola una normalización integral de orientación. Antigravity debe verificar cómo se prepara el raster original y cómo se conserva la orientación usada durante la detección y el recorte.

## F. Contratos de entrada y salida

### Entrada

La API pública del futuro backend debe aceptar identificadores de estudio y ROI conforme al contrato agregado real de DentiScan.

El servidor debe recuperar los bytes autorizados del ROI y construir el contexto de confianza.

El adaptador admite metadatos opcionales con:

- `roi_id`: cadena no vacía.
- `tooth_id`: cadena FDI o null.
- `bbox`: cuatro coordenadas, si procede.
- `coordinate_space`: `ABSOLUTE_PIXEL` o `NORMALIZED_0_1`, obligatorio si hay bbox.

El esquema se encuentra en:

`configuracion/input_metadata.schema.json`

La imagen se transmite al adaptador como bytes, no como un campo JSON con rutas arbitrarias.

### Salida

El adaptador devuelve, entre otros:

- `prediction_id`
- `roi_id`
- `tooth_id`
- `severity_code`
- `severity_name`
- `severity_index`
- `softmax_probabilities`
- `confidence`
- `is_calibrated`
- `calibration_note`
- `clinical_notes`
- `disclaimer`
- `underestimation_warning`
- `provenance_verified`
- `provenance_status`
- `model_metadata`
- `provenance_context`, cuando existe contexto verificado
- `bbox_info`, cuando se validaron coordenadas adicionales

Esquema oficial:

`configuracion/output.schema.json`

### Significado de D0–D4

| Índice | Clase | Significado técnico                                               |
| ------ | ----- | ----------------------------------------------------------------- |
| 0      | D0    | Sin lesión cariosa evidente                                       |
| 1      | D1    | Lesión inicial de esmalte                                         |
| 2      | D2    | Lesión de esmalte más profunda, cercana al límite amelodentinario |
| 3      | D3    | Lesión que compromete dentina                                     |
| 4      | D4    | Lesión dentinaria profunda                                        |

La etiqueta textual histórica D4 incluye una referencia a lesión pulpar. No debe interpretarse ni presentarse como confirmación de pulpitis, necrosis o afectación pulpar.

### Salida matemática

El modelo genera cinco logits.

El adaptador aplica Softmax y selecciona la clase mediante `argmax`.

`confidence` corresponde al máximo Softmax, redondeado en la respuesta.

`is_calibrated` es `false`.

No existe un umbral clínico de aceptación de D0–D4 validado externamente en el paquete. No inventar uno.

## G. Dependencias y hardware

Dependencias utilizadas directamente:

- Python.
- PyTorch.
- Torchvision.
- NumPy.
- Pillow.
- jsonschema, utilizado para validar los metadatos.
- Bibliotecas estándar de Python para hashing, JSON, UUID y manejo de imágenes en memoria.

El backend necesitará sus dependencias existentes de FastAPI, autenticación, almacenamiento y acceso a base de datos.

**Versiones exactas de Python, PyTorch, Torchvision y CUDA del entorno de despliegue:** NO VERIFICADAS — REQUIEREN INSPECCIÓN DEL ENTORNO REAL.

**Dispositivos:** CPU y CUDA, según disponibilidad.

La carga e inferencia en CPU se comprobaron sobre el paquete recibido. La capacidad real, memoria consumida, concurrencia y tiempos de inferencia del servidor de DentiScan deben medirse en el equipo donde se ejecutará el servicio.

El adaptador proporciona inferencia por ROI individual. No debe presumirse una interfaz nativa de inferencia por lotes sin implementarla y probarla por separado.

El modelo debe cargarse una vez por proceso de inferencia cuando la arquitectura lo permita, evitando recargar 48,6 MB de checkpoint por solicitud.

## H. Integración con los otros cuatro modelos

**Papel exclusivo:** proporcionar una clasificación D0–D4 para un ROI dental válido.

Dependencias conceptuales:

**YOLO11-Tooth:** proporciona localización de dientes, geometría y posible identidad FDI. EfficientNet no obtiene por sí mismo el FDI.

**YOLO11-Caries:** proporciona candidatos de posibles lesiones cariosas. Puede participar en la definición del ROI, si el contrato y el protocolo del entrenamiento lo permiten.

**YOLO11-Findings-V1:** aporta hallazgos complementarios y puede participar en la construcción del contexto de la región, cuando corresponda a su salida real.

**Attention U-Net:** segmenta regiones sospechosas. La máscara puede ser evidencia asociada a la misma lesión, pero EfficientNet-B0 A3.2 no consume directamente una máscara de segmentación como cuarto canal.

### BLOQUEO CRÍTICO DE INTEROPERABILIDAD

En el código A3.2, `VerifiedRoiContext` reconoce estos identificadores de procedencia:

- `YOLO11_FINDINGS_ROI`
- `SEGMENTATION_PIPELINE`
- `INTERNAL_TEST_HARNESS`
- `UNIT_TEST_PIPELINE`
- `INTERNAL_BENCHMARK_VALIDATION`

**No aparece `YOLO11_CARIES_ROI` en esa lista.**

Esto debe investigarse antes de activar la clasificación.

No declarar que un ROI de YOLO11-Caries fue generado por YOLO11-Findings para superar la validación.

Antigravity debe:

1. Identificar qué componente construye realmente el recorte.
2. Comprobar si el recorte corresponde a diente, lesión o región focal.
3. Revisar el protocolo real de recortes del entrenamiento Exp C.
4. Comparar tamaño anatómico, padding, orientación, regiones incluidas y procedencia.
5. Determinar si ese ROI es científicamente compatible.
6. Definir una capa de enlace legítima y versionada si hay incompatibilidad de contratos.

La versión A3.2 permanece congelada. Los cambios necesarios para el sistema conjunto deben hacerse en la capa de integración, conservando trazabilidad, o documentarse como modificación contractual autorizada.

Si la compatibilidad no puede demostrarse, EfficientNet debe permanecer `BLOCKED_PROVENANCE` o `UNAVAILABLE` dentro del pipeline, sin generar una clase D0–D4 ficticia.

## I. Mapeo hacia FastAPI y la base de datos

No diseñar una nueva base de datos.

Antigravity debe inspeccionar el esquema, ORM, migraciones y repositorios existentes antes de modificar persistencia.

Para cada clasificación deberán conservarse las relaciones con:

- Paciente y estudio radiográfico.
- Radiografía de origen.
- Ejecución independiente de análisis.
- ROI y hash de ROI.
- Fuente de detección.
- Pieza FDI, cuando haya asociación confiable.
- Predicción original D0–D4.
- Vector completo Softmax.
- Versión de adaptador A3.2.
- Hash del checkpoint.
- Estado técnico de ejecución.
- Advertencias.
- Estado de revisión profesional.

**Inmutabilidad lógica:** una corrección odontológica no debe sobrescribir la predicción cruda original.

Dos análisis deliberadamente nuevos sobre una misma radiografía deberán tener identificadores de ejecución distintos.

Un reintento técnico de la misma operación deberá respetar el mecanismo de idempotencia del backend.

La identificación del paciente y del estudio debe mantenerse en el ámbito del servidor autorizado, evitando exponer datos identificables en registros y paquetes.

## J. Integración con Flutter

Flutter consume respuestas del backend, nunca el checkpoint PyTorch.

Se reutilizan las pantallas existentes para:

- Procesamiento radiográfico.
- Visor y selección dental FDI.
- Visualización de hallazgos.
- Revisión y confirmación por odontólogo.
- Historial de análisis.
- Planes y presupuestos.

Los resultados deben diferenciar claramente:

- Clasificación sugerida por EfficientNet.
- Probabilidad técnica Softmax no calibrada.
- Estado pendiente de revisión.
- Resultado corregido o confirmado por el profesional.
- Resultado no disponible por ausencia o falta de autorización del ROI.

No generar tratamientos desde D0–D4.

La representación visual debe respetar los diseños existentes del archivo Figma `TP1-FIGMA`, página `EXPORTACIONES`, exclusivamente en modo lectura.

No rediseñar el dashboard ni el visor.

## K. Problemas conocidos y limitaciones

1. **Procedencia del ROI:** requiere registro, autorización y verificación real en el backend; el objeto `VerifiedRoiContext` no prueba autenticidad por su sola existencia.
2. **Compatibilidad de ROI:** no se ha demostrado todavía que los recortes producidos por el pipeline conjunto sean equivalentes a los de entrenamiento de Exp C.
3. **Procedencia permitida:** A3.2 no reconoce explícitamente un identificador de YOLO11-Caries como fuente.
4. **Balanced Accuracy y clase D1:** sensibilidad limitada; Recall D1 de 40 % en VAL.
5. **Errores críticos:** 61 predicciones D3→D0 en VAL.
6. **Confianza:** los Softmax no están calibrados clínicamente.
7. **Validación externa:** no se acredita desempeño clínico independiente ni certificación sanitaria.
8. **Etiquetas:** D0–D4 son categorías internas, no equivalencias ICDAS clínicamente validadas.
9. **Estados vacíos:** el clasificador siempre produce una clase para una entrada válida. La ausencia de ROI debe resolverse antes de llamar al clasificador, no interpretarse como D0.
10. **Geometría:** EfficientNet no produce sus propias cajas sobre la panorámica; su identidad anatómica proviene del contexto verificado.

## L. Pruebas y condiciones de aceptación

### Pruebas ya verificadas

- ZIP y checksum global correctos.
- Manifiesto SHA-256: 21/21.
- Checkpoint auténtico: SHA-256 y tamaño correctos.
- Carga real del modelo.
- Suite A3.2: 35/35 PASS, reproducidas independientemente en CPU.
- Validación de entradas, formatos, procedencia declarativa y geometría dentro del alcance del adaptador.

### Pruebas pendientes de integración

| Prueba                                      | Condición requerida                                       |
| ------------------------------------------- | --------------------------------------------------------- |
| ROI oficial de YOLO11-Caries/Tooth/Findings | Procedencia auténtica y compatibilidad demostrada         |
| Base de datos                               | Registro y recuperación autorizada del ROI                |
| Hash persistido                             | Coincidencia de bytes reales con registro confiable       |
| Ejecución conjunta                          | Consumo correcto del ROI en el orden validado             |
| Persistencia                                | Predicción, versión y análisis relacionados correctamente |
| Flutter                                     | Resultado visible en el visor existente                   |
| Revisión odontológica                       | Confirmación, corrección y rechazo funcionando            |
| Estado parcial                              | Ausencia de ROI no produce D0                             |
| Rollback                                    | Recuperación del flujo anterior sin perder historial      |
| Rendimiento                                 | Mediciones reales CPU/GPU y concurrencia                  |
| Pruebas E2E                                 | Panorámica hasta resultado revisable                      |

No utilizar TEST sellado para seleccionar ROI, umbrales o hiperparámetros de integración.

## M. Activación y reversión

Conservar el proveedor provisional como respaldo identificado, sin hacerlo pasar por EfficientNet oficial.

Implantar un mecanismo de selección del clasificador dentro de la arquitectura existente, con estados verificables.

Orden de aceptación:

1. Inspección y respaldo del sistema actual.
2. Verificación física del A3.2.
3. Integración aislada del adaptador.
4. Construcción legítima de ROI y contexto.
5. Pruebas de persistencia.
6. Pruebas de contrato con Flutter.
7. Pruebas conjuntas con los otros cuatro modelos.
8. Pruebas de regresión y reversión.
9. Activación controlada en QA.
10. Habilitación posterior solo con autorización y evidencia suficiente.

No activar una versión oficial en producción sin las comprobaciones necesarias.

Cambiar de proveedor no debe reescribir análisis históricos.

## N. Estado definitivo del componente

**Estado de selección:** `MODELO_OFICIAL_DENTISCAN`

**Estado del entrenamiento:** `ENTRENAMIENTO_FINALIZADO`

**Estado del paquete individual:** `LISTO_PARA_INTEGRACION_DENTISCAN`

**Estado de implementación:** `PENDIENTE_INTEGRACION_CONJUNTA`

**Estado de validación clínica:** `NO CERTIFICADA`

**Checkpoint congelado:** Exp C, época 76.

**Paquete congelado:** A3.2_20261122.

Se autoriza su incorporación técnica a la fase conjunta, pero su activación operativa está condicionada a resolver las dependencias de ROI, backend, persistencia y pruebas extremo a extremo.

## O. Instrucciones concretas para Antigravity

Antigravity es el único coordinador autorizado de cambios compartidos.

### Acciones obligatorias

1. Inspeccionar el repositorio DentiScan existente antes de editar.
2. Identificar el clasificador provisional y todos sus consumidores.
3. Recalcular el SHA-256 de A3.2 y `best.pt`.
4. Comprobar arquitectura, clases y compatibilidad de dependencias.
5. Ejecutar las 35 pruebas del paquete original.
6. Comparar el protocolo de recortes del manifiesto Exp C con los ROI reales del nuevo pipeline.
7. Revisar el catálogo efectivo de `source_pipeline`.
8. Implementar la validación del ROI en la capa de servidor y almacenamiento, no en Flutter.
9. Integrar el clasificador mediante una interfaz compatible con el backend existente.
10. Mantener persistencia de predicciones originales y validaciones humanas.
11. Mantener el proveedor provisional como respaldo explícito.
12. Ejecutar pruebas de inferencia, contratos, seguridad, regresión y extremo a extremo.
13. Verificar recursos reales de CPU/GPU y memoria.
14. Documentar resultados y cualquier bloqueo con pruebas reproducibles.

### Errores expresamente prohibidos

- Reentrenar EfficientNet-B0.
- Modificar `best.pt`.
- Sustituirlo por V3, Exp B u otro checkpoint.
- Cambiar el orden D0–D4.
- Modificar preprocesamiento sin justificación y autorización.
- Falsificar `source_pipeline`.
- Construir un contexto de confianza únicamente con datos declarados por Flutter.
- Clasificar panorámicas completas como ROI.
- Considerar ausencia de clasificación como D0.
- Convertir automáticamente una predicción en diagnóstico confirmado.
- Asignar tratamientos sin odontólogo.
- Borrar modelos provisionales o análisis antiguos.
- Cambiar diseños en Figma.
- Declarar integración exitosa sin una ejecución auténtica del pipeline.

### Evidencia final que debe producir Antigravity

Entregar un informe que distinga:

- **VERIFICADO FÍSICAMENTE:** pesos, versiones, rutas, dependencias.
- **IMPLEMENTADO Y PROBADO:** API, adaptador, persistencia y Flutter.
- **PENDIENTE:** compatibilidad, evaluación, dependencias o validación no completadas.
- **BLOQUEADO:** problemas con evidencia y causa.
- **REVERSIBLE:** mecanismos probados para restaurar el comportamiento anterior.

**Criterio de aceptación:** EfficientNet-B0 pasa a `INTEGRADO_EN_DENTISCAN` únicamente cuando su checkpoint oficial recibe un ROI autorizado y compatible, produce una clasificación auténtica, el backend guarda su resultado, Flutter lo muestra correctamente y las pruebas de integración aprueban.

El estado `INTEGRACION_VERIFICADA` requiere además pruebas extremo a extremo dentro del pipeline conjunto de cinco IA.

---

**DECISIÓN FINAL DE TRANSFERENCIA**

EfficientNet-B0 se transfiere a Antigravity como componente oficial entrenado, congelado y técnicamente preparado en la versión A3.2. No requiere nuevo entrenamiento.

Su integración debe respetar los contratos reales, los datos existentes y la supervisión odontológica.

**La procedencia y representatividad del ROI constituyen la condición crítica para habilitarlo en DentiScan.**

## **Recomendación de coordinación**

El prompt maestro que compartiste ya contempla este punto de EfficientNet-B0. Esta ficha le aporta la información exacta que debe consultar en el paquete A3.2.

**No es necesario crear A3.3 ni otro checkpoint.** Antigravity debe utilizar A3.2 como componente congelado, resolver las incompatibilidades en la integración coordinada y dejar registrada cualquier dependencia que todavía no pueda verificar.

El estado que debemos conservar hasta contar con las pruebas del backend y Flutter es `LISTO_PARA_INTEGRACION_DENTISCAN`**&#x20;+&#x20;**`PENDIENTE_INTEGRACION_CONJUNTA`, nunca `INTEGRADO_EN_DENTISCAN` de forma anticipada.