# DENTISCAN — YOLO11-CARIES
## GUÍA DE CONSUMO Y RENDERIZADO VISUAL EN FLUTTER
### Modelo: DentiScan — YOLO11-Caries | Rol: Modelo oficial de detección de posibles lesiones cariosas
### Versión de Entrenamiento: V26.1 | Checkpoint: best.pt, época 51
### Estado de Selección: MODELO_OFICIAL_DENTISCAN | Estado de Entrega: LISTO_PARA_INTEGRACION_DENTISCAN
### Estado de Implementación: PENDIENTE_INTEGRACION_CONJUNTA

> [!IMPORTANT]
> **GUÍA DE INTEGRACIÓN PARA EL FRONTEND FLUTTER DE DENTISCAN.**
> Este documento especifica cómo interpretar la respuesta JSON del modelo oficial YOLO11-Caries y superponer fielmente las cajas delimitadoras sobre las radiografías dentales en la aplicación Flutter de DentiScan.

---

### 1. Interpretación de Coordenadas y Dimensiones

La respuesta JSON provee dos representaciones geométricas complementarias para cada detección:
1. **`bbox_xyxy_pixels`:** `[x1, y1, x2, y2]` referenciado a los píxeles absolutos de la imagen original (`image_metadata.original_width_px`, `image_metadata.original_height_px`).
2. **`bbox_xyxy_normalized`:** `[x1_norm, y1_norm, x2_norm, y2_norm]` con valores en el intervalo $[0.0, 1.0]$.

> [!TIP]
> **Recomendación para Flutter:** Es preferible utilizar `bbox_xyxy_normalized` junto con las dimensiones efectivas de renderizado de la imagen para calcular la posición de los recuadros sin depender de factores de escala absolutos.

---

### 2. Conversión Geométrica con `BoxFit.contain` (Letterboxing / Pillarboxing)

Cuando una radiografía panorámica (típicamente con relación de aspecto $2:1$) se muestra en pantalla dentro de un contenedor mediante `BoxFit.contain`, el visor gráfico introduce bandas negras o espacios libres laterales o superiores/inferiores.

El cálculo exacto para ubicar una caja en el `Canvas` de Flutter es:

```dart
// Modelo de cálculo geométrico para CustomPainter en Flutter
Rect calculateRenderBox({
  required List<double> normalizedBox, // [x1_n, y1_n, x2_n, y2_n]
  required Size widgetSize,            // Tamaño del widget visual
  required double imageNaturalWidth,   // original_width_px
  required double imageNaturalHeight,  // original_height_px
}) {
  final double imageAspect = imageNaturalWidth / imageNaturalHeight;
  final double widgetAspect = widgetSize.width / widgetSize.height;

  double renderWidth = 0.0;
  double renderHeight = 0.0;
  double offsetX = 0.0;
  double offsetY = 0.0;

  if (widgetAspect > imageAspect) {
    // Espacios laterales (Pillarboxing)
    renderHeight = widgetSize.height;
    renderWidth = renderHeight * imageAspect;
    offsetX = (widgetSize.width - renderWidth) / 2.0;
    offsetY = 0.0;
  } else {
    // Espacios superior e inferior (Letterboxing)
    renderWidth = widgetSize.width;
    renderHeight = renderWidth / imageAspect;
    offsetX = 0.0;
    offsetY = (widgetSize.height - renderHeight) / 2.0;
  }

  final double x1 = offsetX + (normalizedBox[0] * renderWidth);
  final double y1 = offsetY + (normalizedBox[1] * renderHeight);
  final double x2 = offsetX + (normalizedBox[2] * renderWidth);
  final double y2 = offsetY + (normalizedBox[3] * renderHeight);

  return Rect.fromLTRB(x1, y1, x2, y2);
}
```

---

### 3. Presentación Ética de Puntuaciones de Confianza

> [!CAUTION]
> **PROHIBIDO ETIQUETAR COMO PROBABILIDAD CLÍNICA:**
> La confianza generada por YOLO (`confidence: 0.78`) es un puntaje heurístico de activación del detector ($0.0$ a $1.0$). **No debe mostrarse al usuario como "Probabilidad de Caries: 78%"**, ya que los modelos de detección profunda no están calibrados isotónicamente como probabilidades diagnósticas.

**Etiquetado recomendado en la interfaz:**
- Correcto: `"Puntaje de Detección: 0.78"` o `"Confianza del Detector: 78%"`.
- Correcto: Código visual de colores (ej. Ámbar / Rojo suave para regiones de alerta).
- Incorrecto: `"Caries confirmada al 78%"` o `"Diagnóstico definitivo de lesión"`.

---

### 4. Banner Clínico Obligatorio y Manejo de Cero Detecciones

Toda vista de resultados de caries en Flutter debe incorporar dos componentes informativos esenciales:

1. **Banner de Revisión Profesional Permanente:**
   ```dart
   // Indicador visual superior
   Container(
     color: Colors.amber.shade100,
     padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
     child: Row(
       children: [
         const Icon(Icons.warning_amber_rounded, color: Colors.amber.shade900),
         const SizedBox(width: 8),
         Expanded(
           child: Text(
             "Modelo oficial de soporte a la detección de caries. Requiere supervisión clínica obligatoria por un profesional odontólogo.",
             style: TextStyle(fontSize: 12, color: Colors.amber.shade900, fontWeight: FontWeight.bold),
           ),
         ),
       ],
     ),
   );
   ```

2. **Manejo de Lista Vacía (`total_detections == 0`):**
   - Cuando `summary.has_suspected_caries == false`, no se deben dibujar cajas.
   - En el panel lateral, el mensaje debe indicar con rigor:
     * *"No se identificaron regiones sospechosas con el umbral operativo actual (Confianza $\ge 0.30$). Esto no descarta la presencia de lesiones cariosas incipientes, interproximales u oclusales que requieren inspección clínica y pruebas térmicas/radiográficas adicionales."*
