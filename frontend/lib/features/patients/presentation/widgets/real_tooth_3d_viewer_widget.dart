import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';
import '../../data/patient_3d_model.dart';
import 'tooth_3d_card_widget.dart';

/// Extension para mapear ToothSeverity3D a rutas de assets y etiquetas clínicas
extension ToothSeverity3DAssetX on ToothSeverity3D {
  String get folderName {
    switch (this) {
      case ToothSeverity3D.d1:
        return 'd1';
      case ToothSeverity3D.d2:
        return 'd2';
      case ToothSeverity3D.d3:
        return 'd3';
      case ToothSeverity3D.d4:
        return 'd4';
      case ToothSeverity3D.none:
        return 'd0';
    }
  }

  String get code {
    switch (this) {
      case ToothSeverity3D.d1:
        return 'D1';
      case ToothSeverity3D.d2:
        return 'D2';
      case ToothSeverity3D.d3:
        return 'D3';
      case ToothSeverity3D.d4:
        return 'D4';
      case ToothSeverity3D.none:
        return 'D0';
    }
  }

  String get clinicalFullLabel {
    switch (this) {
      case ToothSeverity3D.d1:
        return 'D1 · Leve';
      case ToothSeverity3D.d2:
        return 'D2 · Moderado';
      case ToothSeverity3D.d3:
        return 'D3 · Severo';
      case ToothSeverity3D.d4:
        return 'D4 · Crítico';
      case ToothSeverity3D.none:
        return 'D0 · Sin hallazgo activo';
    }
  }
}

/// Helper global para obtener la ruta del asset GLB oficial para un diente FDI y severidad
String getToothGlbAssetPath(int fdi, ToothSeverity3D severity) {
  final folder = severity.folderName;
  final quadrant = fdi ~/ 10;
  final pos = fdi % 10;
  final isSuperior = (quadrant == 1 || quadrant == 2);
  final arch = isSuperior ? 'superior' : 'inferior';

  String anatomyName;
  switch (pos) {
    case 1:
      anatomyName = 'incisivo_central';
      break;
    case 2:
      anatomyName = 'incisivo_lateral';
      break;
    case 3:
      anatomyName = 'canino';
      break;
    case 4:
      anatomyName = 'primer_premolar';
      break;
    case 5:
      anatomyName = 'segundo_premolar';
      break;
    case 6:
      anatomyName = 'primer_molar';
      break;
    case 7:
      anatomyName = 'segundo_molar';
      break;
    case 8:
      anatomyName = 'tercer_molar';
      break;
    default:
      anatomyName = 'primer_molar';
      break;
  }

  return 'assets/models/$folder/${anatomyName}_$arch.glb';
}

/// Visor 3D real para piezas dentales en P-020 utilizando archivos GLB locales de D0 a D4
class RealTooth3DViewerWidget extends StatefulWidget {
  final int fdi;
  final ToothSeverity3D severity;
  final ToothAnatomyType anatomy;
  final bool isSuperior;
  final Color severityColor;
  final List<Color> priorityColors;
  final bool isSelected;
  final bool isDark;
  final bool isTest;
  final bool initialAutoRotate;
  final bool showRotationToggle;

  const RealTooth3DViewerWidget({
    super.key,
    required this.fdi,
    required this.severity,
    required this.anatomy,
    required this.isSuperior,
    required this.severityColor,
    required this.priorityColors,
    this.isSelected = false,
    this.isDark = false,
    this.isTest = false,
    this.initialAutoRotate = true,
    this.showRotationToggle = false,
  });

  @override
  State<RealTooth3DViewerWidget> createState() => _RealTooth3DViewerWidgetState();
}

class _RealTooth3DViewerWidgetState extends State<RealTooth3DViewerWidget> {
  final bool _hasError = false;
  late bool _isAutoRotating;

  @override
  void initState() {
    super.initState();
    _isAutoRotating = widget.initialAutoRotate;
  }

  bool get _isInTestEnvironment {
    if (widget.isTest) return true;
    if (kIsWeb) return false;
    return Platform.environment.containsKey('FLUTTER_TEST');
  }

  @override
  Widget build(BuildContext context) {
    final glbPath = getToothGlbAssetPath(widget.fdi, widget.severity);

    // 1. Manejo de error discreto
    if (_hasError) {
      return Container(
        key: Key('tooth_3d_error_${widget.fdi}'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.red.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.red.withValues(alpha: 0.4)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.broken_image_outlined, color: Colors.red, size: 24),
            const SizedBox(height: 4),
            const Text(
              'Modelo 3D no disponible',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                color: Colors.red,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${widget.severity.code} · Pieza ${widget.fdi}',
              style: TextStyle(
                fontSize: 9,
                color: widget.isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ],
        ),
      );
    }

    // 2. Entorno de pruebas automatizadas (widget tests)
    if (_isInTestEnvironment) {
      return Container(
        key: Key('real_tooth_3d_model_${widget.fdi}'),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.view_in_ar_rounded,
                size: widget.isSelected ? 54 : 32,
                color: widget.severityColor,
              ),
              const SizedBox(height: 2),
              Text(
                'GLB: ${widget.severity.code}',
                key: Key('real_tooth_3d_badge_${widget.fdi}'),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: widget.severityColor,
                ),
              ),
              Text(
                glbPath,
                key: Key('real_tooth_3d_asset_${widget.fdi}'),
                style: const TextStyle(fontSize: 8, color: Colors.transparent),
              ),
              if (widget.showRotationToggle) ...[
                const SizedBox(height: 4),
                InkWell(
                  key: Key('real_tooth_3d_toggle_rotation_${widget.fdi}'),
                  onTap: () {
                    setState(() {
                      _isAutoRotating = !_isAutoRotating;
                    });
                  },
                  child: Text(
                    _isAutoRotating ? 'Pausar 3D' : 'Rotar 3D',
                    key: Key('real_tooth_3d_rotation_state_${widget.fdi}'),
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                      color: widget.severityColor,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    // 3. Tarjeta Principal Seleccionada: Renderizado 3D Interactivo Completo con ModelViewer
    if (widget.isSelected) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          key: Key('real_tooth_3d_model_${widget.fdi}'),
          children: [
            // Visor 3D nativo WebGL mediante model_viewer_plus
            ModelViewer(
              key: ValueKey('glb_${widget.fdi}_${widget.severity.name}_rot_$_isAutoRotating'),
              src: glbPath,
              alt: 'Modelo Dental 3D Real FDI ${widget.fdi} · ${widget.severity.clinicalFullLabel}',
              autoRotate: _isAutoRotating,
              autoRotateDelay: 0,
              rotationPerSecond: '24deg',
              cameraControls: true,
              disableZoom: false,
              shadowIntensity: 0.85,
              shadowSoftness: 0.5,
              exposure: 1.1,
              backgroundColor: Colors.transparent,
              loading: Loading.eager,
              reveal: Reveal.auto,
              cameraOrbit: '0deg 75deg 105%',
              fieldOfView: '30deg',
            ),

            // Badge discreto interactivo de orientación 3D / Control de rotación
            Positioned(
              right: 6,
              top: 6,
              child: widget.showRotationToggle
                  ? Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: Key('real_tooth_3d_toggle_rotation_${widget.fdi}'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          setState(() {
                            _isAutoRotating = !_isAutoRotating;
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _isAutoRotating
                                    ? Icons.pause_circle_outline_rounded
                                    : Icons.play_circle_outline_rounded,
                                color: Colors.white,
                                size: 14,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _isAutoRotating ? 'Pausar 3D' : 'Rotar 3D',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.35),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.rotate_90_degrees_ccw_rounded,
                        color: Colors.white70,
                        size: 14,
                      ),
                    ),
            ),
          ],
        ),
      );
    }

    // 4. Tarjetas Laterales (Efecto de Profundidad en el Carrusel):
    // Para optimizar rendimiento de memoria y fluidez del carrusel en Android,
    // las tarjetas en segundo plano muestran una representación con perspectiva y profundidad,
    // que pasa inmediatamente a ModelViewer interactivo cuando el usuario la selecciona.
    return SizedBox(
      key: Key('real_tooth_3d_lateral_${widget.fdi}'),
      width: 100,
      height: 105,
      child: CustomPaint(
        painter: StylizedTooth3DPainter(
          anatomy: widget.anatomy,
          isSuperior: widget.isSuperior,
          severityColor: widget.severityColor,
          hasFindings: widget.severity != ToothSeverity3D.none,
          priorityColors: widget.priorityColors,
          isSelected: false,
          isDark: widget.isDark,
        ),
      ),
    );
  }
}
