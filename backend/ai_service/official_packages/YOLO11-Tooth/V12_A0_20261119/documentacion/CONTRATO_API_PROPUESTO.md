# Contrato API sugerido para DentiScan (NO implementado aquí)

La entrega contiene un **adaptador Python local**, no un servidor HTTP. El siguiente contrato es una propuesta que el equipo DentiScan debe implementar y ajustar a su arquitectura y controles de acceso.

## Endpoint propuesto

`POST /api/v1/ia/tooth-segmentation`

- Entrada: `multipart/form-data` con campo `image` (imagen radiográfica panorámica autorizada). El backend **autenticado** inyecta contexto de estudio mediante identificadores internos; no aceptar identidad clínica arbitraria desde clientes no autorizados.
- Opcionales controlados por backend: `conf_threshold=0.25`, `orientation='unknown'`. No permitir a Flutter cambiar `device`, hashes, rutas ni clase del modelo.
- Salida HTTP 200: **el objeto JSON V12 definido en** `adaptador/CONTRATO_INFERENCIA_V12.json`. El ejemplo de desarrollo está en `adaptador/ejemplo_respuesta_sintetica_v12.json`.
- Errores sugeridos: 400 tipo o archivo inválido; 401/403 autorización; 413 tamaño excedido; 422 dimensiones/EXIF no interpretables; 503 modelo ausente/checkpoint o esquema inválido; 504 timeout. No exponer stack traces, rutas locales o contenido médico en los mensajes.

Ejemplo conceptual:

```json
{
  "metadata": {
    "model_name": "DentiScan-YOLO11-Tooth-Seg",
    "model_version": "V12-Production-Ready",
    "coordinate_units": "original_image_pixels",
    "orientation": "unknown",
    "image_width_px": 2048,
    "image_height_px": 1024,
    "total_teeth_detected": 1
  },
  "teeth_detections": [
    {
      "fdi_code": "11",
      "confidence": 0.9452,
      "bounding_box_px": {"x_min": 1020.5, "y_min": 450.0, "x_max": 1080.2, "y_max": 590.8},
      "polygon_contour_px": [[1035,452], [1075,455], [1078,585], [1025,588]]
    }
  ]
}
```

Este ejemplo está **abreviado para explicar la estructura** y NO es válido contra el esquema formal; usar el archivo completo `adaptador/ejemplo_respuesta_sintetica_v12.json` para desarrollar con el esquema y verificar geometría independientemente.

## Implementación de backend pendiente

- Autenticación/autorización por rol y estudio; consentimiento y privacidad apropiados.
- Servicio dedicado Python (por ejemplo FastAPI) que inicializa el modelo una vez, ejecuta inferencia, evita sobrecarga y devuelve JSON V12.
- Transporte cifrado, validación de tipo y tamaño de archivos, cifrado y retención según política clínica, cancelación y timeouts.
- Almacenamiento de resultados provisionales y confirmados por el odontólogo con auditoría sin datos sensibles en logs generales.
- Flutter muestra contornos y FDI como **sugerencias** hasta confirmación.
