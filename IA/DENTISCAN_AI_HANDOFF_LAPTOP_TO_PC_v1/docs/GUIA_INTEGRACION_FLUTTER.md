# GUÍA DE INTEGRACIÓN DE INFERENCIA EN FLUTTER (DENTISCAN MOBILE)

> **Destino:** PC Oficial (`C:\Project\Proyecto_de_tesis_TP1`)  
> **Componente:** Aplicación Móvil Oficial DentiScan (Flutter)

---

## 1. COORDENADAS DUALES Y RENDERIZADO SIN DESALINEACIONES

Una causa común de desalineación de cajas y máscaras en Flutter ocurre cuando el teléfono escala la imagen para ajustarla a la pantalla del dispositivo (Letterbox, BoxFit.contain, etc.).

Para resolver esto de forma definitiva, los contratos JSON de DentiScan devuelven:
1. **Coordenadas de píxel nativo (`box: [x1, y1, x2, y2]`):** Útiles para recortes y auditoría.
2. **Coordenadas normalizadas (`box_normalized: {x1_norm, y1_norm, x2_norm, y2_norm}`):** Valores entre `0.0` y `1.0`.
3. **Polígonos normalizados (`polygons_normalized: [[[x_norm, y_norm], ...], ...]`):** Vértices porcentuales exactos.

### Renderizado en Flutter con CustomPainter:
En Flutter, el `CustomPainter` multiplica directamente las coordenadas normalizadas por el tamaño del Canvas disponible:

```dart
class BoundingBoxPainter extends CustomPainter {
  final List<dynamic> findings;

  BoundingBoxPainter({required this.findings});

  @override
  void paint(Canvas canvas, Size size) {
    final paintBox = Paint()
      ..color = Colors.amber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    for (var f in findings) {
      final norm = f['box_normalized'];
      if (norm != null) {
        final rect = Rect.fromLTRB(
          norm['x1_norm'] * size.width,
          norm['y1_norm'] * size.height,
          norm['x2_norm'] * size.width,
          norm['y2_norm'] * size.height,
        );
        canvas.drawRect(rect, paintBox);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
```

---

## 2. PANTALLAS Y FLUJOS OFICIALES SEGÚN ROL

### A. Para el Paciente (Fotografía Intraoral):
- **Cámara Asistida:** Permite seleccionar la vista (`Frontal`, `Superior` o `Inferior`).
- **Feedback de Calidad:** Si la respuesta tiene `image_quality.quality_grade == "SUBOPTIMAL_LOW_RESOLUTION"`, la app sugiere al paciente: *"Por favor, acérquese más a la luz o limpie la cámara para un análisis más claro"*.
- **Visualización Preventiva:** Muestra recuadros de placa o manchas y añade el banner mandatorio: *"Esta es una evaluación orientativa de visión artificial. Visite a su dentista para un examen presencial."*

### B. Para el Odontólogo (Radiografía Panorámica):
- **Odontograma Interactivo:** Cada caja de `teeth` contiene su número FDI (`"16"`, `"46"`, etc.). Al pulsar un diente, se resaltan sus lesiones asociadas.
- **Visualización de Contorno:** Las máscaras de Attention U-Net (`polygons_normalized`) se pintan en color magenta semitransparente sobre la lesión.
- **Estado de Severidad:** Muestra el badge `En Evaluación / Pendiente de Ground Truth` (`MODEL_NOT_READY`), evitando que el sistema dicte tratamientos automáticos.
- **Validación del Profesional:** Botones de acción: `[Confirmar Lesión]`, `[Descartar Falsa Alarma]`, `[Guardar en Historial Clínico]`.
