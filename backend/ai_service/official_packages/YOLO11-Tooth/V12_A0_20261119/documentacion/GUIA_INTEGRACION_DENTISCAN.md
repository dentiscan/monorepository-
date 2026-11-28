# Guía de integración DentiScan — YOLO11-Tooth

## 1. Propósito y límites

El modelo identifica y segmenta las **32 posiciones FDI de dentición permanente** en una radiografía panorámica. Es un componente de la cadena IA de DentiScan para ofrecer al odontólogo dientes segmentados y numerados. **No identifica caries, severidad ni tratamientos**; esas tareas corresponden a otros modelos y a la decisión clínica profesional.

Las clases son las numeraciones FDI: 11–18, 21–28, 31–38 y 41–48. Números enteros de índice 0–31 se corresponden exactamente con `documentacion/MAPEO_INDICES_FDI.json`. **El número FDI representa el lado del paciente, no el lado visible de pantalla**.

## 2. Arquitectura

`Flutter (paciente/odontólogo) → Backend DentiScan autenticado → servicio IA Python → YOLO11-Tooth best.pt → JSON V12 → Backend → Flutter`.

Roles:
- **YOLO11-Tooth:** segmentar pieza dental + identificar FDI. Devuelve coordenadas y contorno en píxeles originales.
- **YOLO11-Findings-V1:** hallazgos odontológicos (servicio independiente).
- **YOLO11-Caries:** localizar posibles lesiones cariosas (servicio independiente).
- **EfficientNet-B0:** estimación de severidad D0–D4 (servicio independiente).
- **Attention U-Net:** segmentación de lesión cariosa (servicio independiente).

No hay implementación de esos otros servicios dentro de esta entrega. El backend es responsable de preservar el contexto de la imagen original y asociar cada resultado al estudio correcto; **no unir salidas de modelos solamente por el código FDI** sin validar correspondencia espacial, orientación y calidad.

## 3. Preparación de servicio Python

1. Instalar dependencias de `adaptador/dependencias_v12.txt` en un entorno virtual propio del backend de IA. Este archivo expresa mínimos; para reproducibilidad fijar versiones verificadas por el proyecto.
2. Comprobar integridad del modelo: SHA-256 `26c1b4b13c48539e4ee11cea5d7e0fb9b69ec175212590ab934195ae7aaad587`.
3. Cargar **una sola instancia** de `DentiScanToothAdapterV12` por proceso GPU (o gestionar explícitamente memoria/concurrencia).
4. Definir explícitamente `device='cuda:0'` si el servicio cuenta con RTX 4070 disponible, o `device='cpu'` para el fallback. **El valor por defecto del adaptador es CPU**.
5. Enviar exclusivamente imágenes panorámicas autorizadas y con orientación controlada. El adaptador puede bloquear discrepancias de dimensiones por EXIF; no desactivar esa protección para forzar resultados.

Ejemplo de Python (ejecutar desde la carpeta raíz de entrega):

```python
from pathlib import Path
import sys

root = Path(r"C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\YOLO11-Tooth\V12_A0_20261119")
sys.path.insert(0, str(root / 'adaptador'))
from ADAPTADOR_INFERENCIA_V12 import DentiScanToothAdapterV12

adapter = DentiScanToothAdapterV12(
    checkpoint_path=root / 'modelo' / 'best.pt',
    schema_path=root / 'adaptador' / 'CONTRATO_INFERENCIA_V12.json',
)
resultado = adapter.segment_teeth(
    image_path=r'C:\ruta\a\imagen_panoramica_AUTORIZADA.jpg',
    conf_threshold=0.25,
    orientation='unknown',
    device='cpu',  # cambiar a cuda:0 solo si el servidor tiene GPU disponible
)
```

El ejemplo muestra **cómo llamar al adaptador**, no representa una API ya implementada.

## 4. Contrato de respuesta

El módulo retorna:

- `metadata`: versión/modelo/hash; identificador pseudonimizado de la solicitud; dimensiones originales (`image_width_px`, `image_height_px`), orientación declarada, tiempo, dispositivo, descartes, total dientes y duplicados.
- `teeth_detections`: una entrada por pieza FDI **después de filtrado y desduplicación**, con `fdi_code`, `fdi_quadrant`, `anatomical_description`, `confidence`, `bounding_box_px`, `polygon_contour_px`, `polygon_area_px2`, `instance_id`.

**Importante:** `confidence` es puntuación del modelo, **no probabilidad clínica calibrada**. `total_teeth_detected=0` significa cero detecciones emitidas, no necesariamente ausencia anatómica de dientes. `duplicate_teeth_found` indica redundancias filtradas, no error dental clínico confirmado.

## 5. Coordenadas y dibujo Flutter

`coordinate_units='original_image_pixels'` significa píxeles del raster original que procesó el modelo. `bbox` usa `{x_min, y_min, x_max, y_max}` y `polygon_contour_px` es una lista de pares `[x, y]`.

Si se muestra la imagen usando `BoxFit.contain` dentro de un lienzo `W×H`, con imagen `Iw×Ih`, el mapeo ideal es:

```text
scale = min(W/Iw, H/Ih)
offsetX = (W - Iw*scale)/2
offsetY = (H - Ih*scale)/2
x_screen = offsetX + x_model*scale
y_screen = offsetY + y_model*scale
```

En Flutter debe implementarse respecto del mismo widget/tamaño de lienzo que dibuja la radiografía. No asumir que los puntos ya están en coordenadas del widget. Si se aplica zoom, panorámica, giro, EXIF normalizado o transformaciones adicionales, se debe aplicar la **misma matriz de transformación** a imagen y máscaras. Validar posicionamiento con imágenes de referencia autorizadas.

## 6. Contrato operativo

- Origen: radiografía panorámica, control de acceso por profesional y paciente según permisos.
- Errores de integridad de pesos, esquema ausente, imagen no existente y orientación/dimensiones incompatibles deben bloquear la operación. El backend debe convertirlos a errores HTTP apropiados y evitar mensajes que expongan rutas internas.
- Aislar el servicio para que no compita con otros modelos sobre la misma RTX 4070 sin una cola o límites explícitos de memoria.
- No guardar la imagen, la ruta del archivo, las máscaras ni un payload que contenga información del estudio en logs públicos.
- El backend debe vincular los resultados al estudio clínico por ID autorizado **fuera del `image_id` generado por el adaptador**.
- La validación del odontólogo es obligatoria antes de mostrar anotaciones como confirmadas y antes de asociarlas a decisiones clínicas.
