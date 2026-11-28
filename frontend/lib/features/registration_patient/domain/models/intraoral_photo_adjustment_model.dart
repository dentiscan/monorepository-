import 'dart:ui';

/// Modelo de metadatos y transformaciones geométricas del encuadre y ROI intraoral.
/// Conserva la correspondencia estricta entre la fotografía original,
/// las transformaciones de escala y desplazamiento aplicadas por el usuario,
/// y la Región de Interés (ROI) bucal de ancho completo confirmada para la IA.
class IntraoralPhotoAdjustment {
  final String originalPath;
  final String framedPath;
  final String roiPath;
  final String source; // 'CAMERA' o 'GALLERY'
  final int originalWidth;
  final int originalHeight;
  final double scale;
  final double offsetX;
  final double offsetY;
  final Rect roiRectOriginal; // Coordenadas en píxeles sobre la imagen original
  final Rect roiRectNormalized; // Coordenadas normalizadas 0.0 - 1.0
  final int roiWidth;
  final int roiHeight;

  const IntraoralPhotoAdjustment({
    required this.originalPath,
    required this.framedPath,
    required this.roiPath,
    required this.source,
    required this.originalWidth,
    required this.originalHeight,
    required this.scale,
    required this.offsetX,
    required this.offsetY,
    required this.roiRectOriginal,
    required this.roiRectNormalized,
    required this.roiWidth,
    required this.roiHeight,
  });

  Map<String, dynamic> toJson() {
    return {
      'original_path': originalPath,
      'framed_path': framedPath,
      'roi_path': roiPath,
      'source': source,
      'original_width': originalWidth,
      'original_height': originalHeight,
      'scale': scale,
      'offset_x': offsetX,
      'offset_y': offsetY,
      'roi_rect_original': {
        'left': roiRectOriginal.left,
        'top': roiRectOriginal.top,
        'right': roiRectOriginal.right,
        'bottom': roiRectOriginal.bottom,
      },
      'roi_rect_normalized': {
        'x_min': roiRectNormalized.left,
        'y_min': roiRectNormalized.top,
        'x_max': roiRectNormalized.right,
        'y_max': roiRectNormalized.bottom,
      },
      'roi_width': roiWidth,
      'roi_height': roiHeight,
    };
  }

  factory IntraoralPhotoAdjustment.fromJson(Map<String, dynamic> json) {
    final origRect = json['roi_rect_original'] as Map<String, dynamic>? ?? {};
    final normRect = json['roi_rect_normalized'] as Map<String, dynamic>? ?? {};

    return IntraoralPhotoAdjustment(
      originalPath: json['original_path'] as String? ?? '',
      framedPath: json['framed_path'] as String? ?? '',
      roiPath: json['roi_path'] as String? ?? '',
      source: json['source'] as String? ?? 'CAMERA',
      originalWidth: (json['original_width'] as num?)?.toInt() ?? 0,
      originalHeight: (json['original_height'] as num?)?.toInt() ?? 0,
      scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
      offsetX: (json['offset_x'] as num?)?.toDouble() ?? 0.0,
      offsetY: (json['offset_y'] as num?)?.toDouble() ?? 0.0,
      roiRectOriginal: Rect.fromLTRB(
        (origRect['left'] as num?)?.toDouble() ?? 0.0,
        (origRect['top'] as num?)?.toDouble() ?? 0.0,
        (origRect['right'] as num?)?.toDouble() ?? 0.0,
        (origRect['bottom'] as num?)?.toDouble() ?? 0.0,
      ),
      roiRectNormalized: Rect.fromLTRB(
        (normRect['x_min'] as num?)?.toDouble() ?? 0.0,
        (normRect['y_min'] as num?)?.toDouble() ?? 0.0,
        (normRect['x_max'] as num?)?.toDouble() ?? 1.0,
        (normRect['y_max'] as num?)?.toDouble() ?? 1.0,
      ),
      roiWidth: (json['roi_width'] as num?)?.toInt() ?? 0,
      roiHeight: (json['roi_height'] as num?)?.toInt() ?? 0,
    );
  }

  /// Calcula la caja normalizada para la vista según las proporciones canónicas fijas
  static Rect getCanonicalGuideProportions(int step) {
    final double yMinNorm = (step == 1) ? 0.28 : ((step == 2) ? 0.22 : 0.24);
    final double yMaxNorm = (step == 1) ? 0.74 : ((step == 2) ? 0.78 : 0.76);
    return Rect.fromLTRB(0.0, yMinNorm, 1.0, yMaxNorm);
  }
}

