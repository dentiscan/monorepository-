import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/network/media_headers.dart';
import 'package:frontend/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart';
import 'package:frontend/features/radiographs/utils/dental_spanish_nomenclature.dart';

/// Visor Ampliado Focalizado según Figma (Modo Horizontal Landscape)
/// Experiencia inspirada en O-163 pero centrada exclusivamente en la inspección
/// y selección focalizada de la pieza FDI elegida para el tratamiento.
class O046FocusedAiViewerScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final String? analysisId;
  final String? imageUrl;
  final int selectedToothFdi;
  final Map<String, dynamic>? radiographAnalysis;
  final Map<String, Map<String, dynamic>>? reviewedActions;

  const O046FocusedAiViewerScreen({
    super.key,
    required this.patientId,
    this.patientName = 'Paciente',
    this.analysisId,
    this.imageUrl,
    required this.selectedToothFdi,
    this.radiographAnalysis,
    this.reviewedActions,
  });

  @override
  State<O046FocusedAiViewerScreen> createState() => _O046FocusedAiViewerScreenState();
}

class _O046FocusedAiViewerScreenState extends State<O046FocusedAiViewerScreen> with SingleTickerProviderStateMixin {
  late final TransformationController _transformCtrl;
  late final AnimationController _zoomAnimCtrl;
  Animation<Matrix4>? _zoomAnimation;
  Size? _lastViewerSize;
  bool _hasCenteredInitially = false;

  @override
  void initState() {
    super.initState();
    _transformCtrl = TransformationController();
    _zoomAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );

    // Bloquear a pantalla horizontal landscape
    try {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } catch (_) {}
  }

  @override
  void dispose() {
    _zoomAnimation?.removeListener(_onZoomAnimUpdate);
    _zoomAnimCtrl.stop();
    _zoomAnimCtrl.dispose();
    _transformCtrl.dispose();
    // Restaurar a vertical al salir
    try {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    } catch (_) {}
    super.dispose();
  }

  void _animateToMatrix(Matrix4 targetMatrix) {
    _zoomAnimation?.removeListener(_onZoomAnimUpdate);
    _zoomAnimCtrl.reset();
    _zoomAnimation = Matrix4Tween(
      begin: _transformCtrl.value,
      end: targetMatrix,
    ).animate(CurvedAnimation(parent: _zoomAnimCtrl, curve: Curves.easeOutCubic));
    _zoomAnimation!.addListener(_onZoomAnimUpdate);
    _zoomAnimCtrl.forward();
  }

  void _onZoomAnimUpdate() {
    if (mounted && _zoomAnimation != null) {
      _transformCtrl.value = _zoomAnimation!.value;
    }
  }

  void _zoomIn() {
    final matrix = _transformCtrl.value;
    final currentScale = matrix.getMaxScaleOnAxis();
    if (currentScale >= 5.8) return;

    final targetScale = (currentScale * 1.5).clamp(0.8, 6.0);
    final ratio = targetScale / currentScale;

    final viewSize = _lastViewerSize ?? const Size(800, 400);
    final px = viewSize.width / 2.0;
    final py = viewSize.height / 2.0;

    final tx = matrix.storage[12];
    final ty = matrix.storage[13];

    final newTx = ratio * tx + (1.0 - ratio) * px;
    final newTy = ratio * ty + (1.0 - ratio) * py;

    final targetMatrix = Matrix4.identity()
      ..storage[0] = targetScale
      ..storage[5] = targetScale
      ..storage[10] = 1.0
      ..storage[12] = newTx
      ..storage[13] = newTy
      ..storage[15] = 1.0;

    _animateToMatrix(targetMatrix);
  }

  void _zoomOut() {
    final matrix = _transformCtrl.value;
    final currentScale = matrix.getMaxScaleOnAxis();
    if (currentScale <= 0.85) return;

    final targetScale = (currentScale / 1.5).clamp(0.8, 6.0);
    if (targetScale <= 1.05) {
      _resetZoom();
      return;
    }

    final ratio = targetScale / currentScale;
    final viewSize = _lastViewerSize ?? const Size(800, 400);
    final px = viewSize.width / 2.0;
    final py = viewSize.height / 2.0;

    final tx = matrix.storage[12];
    final ty = matrix.storage[13];

    final newTx = ratio * tx + (1.0 - ratio) * px;
    final newTy = ratio * ty + (1.0 - ratio) * py;

    final targetMatrix = Matrix4.identity()
      ..storage[0] = targetScale
      ..storage[5] = targetScale
      ..storage[10] = 1.0
      ..storage[12] = newTx
      ..storage[13] = newTy
      ..storage[15] = 1.0;

    _animateToMatrix(targetMatrix);
  }

  void _resetZoom() {
    _animateToMatrix(Matrix4.identity());
  }

  void _handleDoubleTap(Offset localPos, Size containerSize) {
    final matrix = _transformCtrl.value;
    final currentScale = matrix.getMaxScaleOnAxis();

    final px = localPos.dx * currentScale + matrix.storage[12];
    final py = localPos.dy * currentScale + matrix.storage[13];

    double targetScale;
    if (currentScale < 2.0) {
      targetScale = 3.0;
    } else if (currentScale < 4.0) {
      targetScale = 4.8;
    } else {
      _resetZoom();
      return;
    }

    final ratio = targetScale / currentScale;
    final tx = matrix.storage[12];
    final ty = matrix.storage[13];

    final newTx = ratio * tx + (1.0 - ratio) * px;
    final newTy = ratio * ty + (1.0 - ratio) * py;

    final targetMatrix = Matrix4.identity()
      ..storage[0] = targetScale
      ..storage[5] = targetScale
      ..storage[10] = 1.0
      ..storage[12] = newTx
      ..storage[13] = newTy
      ..storage[15] = 1.0;

    _animateToMatrix(targetMatrix);
  }

  void _centerOnSelectedTooth(Size viewSize) {
    if (_hasCenteredInitially) return;
    _hasCenteredInitially = true;

    final teeth = List<dynamic>.from(
      widget.radiographAnalysis?['teeth'] ??
      widget.radiographAnalysis?['teeth_detections'] ?? []
    );

    Map<String, dynamic>? selectedTooth;
    for (var t in teeth) {
      final raw = t['fdi'] ?? t['tooth_fdi'] ?? t['label'];
      if (raw != null && int.tryParse(raw.toString()) == widget.selectedToothFdi) {
        selectedTooth = Map<String, dynamic>.from(t);
        break;
      }
    }

    if (selectedTooth != null && selectedTooth['box_normalized'] != null) {
      final norm = selectedTooth['box_normalized'] as Map;
      final cxNorm = ((norm['x1_norm'] as num) + (norm['x2_norm'] as num)) / 2.0;
      final cyNorm = ((norm['y1_norm'] as num) + (norm['y2_norm'] as num)) / 2.0;

      final meta = widget.radiographAnalysis?['image_metadata'];
      final imgW = (meta?['width'] as num?)?.toDouble() ?? 2048.0;
      final imgH = (meta?['height'] as num?)?.toDouble() ?? 1024.0;

      final double scaleFactor = (viewSize.width / imgW < viewSize.height / imgH)
          ? (viewSize.width / imgW)
          : (viewSize.height / imgH);
      final double dispW = imgW * scaleFactor;
      final double dispH = imgH * scaleFactor;
      final double offsetX = (viewSize.width - dispW) / 2.0;
      final double offsetY = (viewSize.height - dispH) / 2.0;

      final double toothScreenX = offsetX + cxNorm * dispW;
      final double toothScreenY = offsetY + cyNorm * dispH;

      const double initialZoom = 2.4;
      final double targetTx = (viewSize.width / 2.0) - (toothScreenX * initialZoom);
      final double targetTy = (viewSize.height / 2.0) - (toothScreenY * initialZoom);

      final initialMatrix = Matrix4.identity()
        ..storage[0] = initialZoom
        ..storage[5] = initialZoom
        ..storage[10] = 1.0
        ..storage[12] = targetTx
        ..storage[13] = targetTy
        ..storage[15] = 1.0;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _transformCtrl.value = initialMatrix;
        }
      });
    }
  }

  Map<String, dynamic>? _getSelectedToothData() {
    final teeth = List<dynamic>.from(
      widget.radiographAnalysis?['teeth'] ??
      widget.radiographAnalysis?['teeth_detections'] ?? []
    );
    for (var t in teeth) {
      final raw = t['fdi'] ?? t['tooth_fdi'] ?? t['label'];
      if (raw != null && int.tryParse(raw.toString()) == widget.selectedToothFdi) {
        return Map<String, dynamic>.from(t);
      }
    }
    return null;
  }

  Map<String, dynamic>? _getActiveCariesForTooth() {
    final rawCaries = List<dynamic>.from(
      widget.radiographAnalysis?['caries_suspicions'] ??
      widget.radiographAnalysis?['caries_detections'] ??
      widget.radiographAnalysis?['caries'] ??
      widget.radiographAnalysis?['caries_findings'] ?? []
    );
    for (var c in rawCaries) {
      final rawFdi = c['associated_fdi'] ?? c['tooth_fdi'] ?? c['fdi'];
      if (rawFdi != null && int.tryParse(rawFdi.toString()) == widget.selectedToothFdi) {
        final cid = c['caries_id']?.toString() ?? 'c';
        final rev = widget.reviewedActions?[cid];
        if (rev != null && rev['action'] == 'DISCARDED') {
          continue; // Descartado no es activo
        }
        return Map<String, dynamic>.from(c);
      }
    }
    return null;
  }

  Widget _buildRadiographImage() {
    String? fullUrl = widget.imageUrl ?? widget.radiographAnalysis?['image_url'] ?? widget.radiographAnalysis?['raw_image_url'];
    if (fullUrl == null || fullUrl.isEmpty) {
      return Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.1,
            colors: [Color(0xFF263238), Color(0xFF10171D), Color(0xFF06090C)],
          ),
        ),
        child: CustomPaint(painter: RadiographPlatePainter()),
      );
    }

    if (fullUrl.startsWith('assets/')) {
      return Image.asset(fullUrl, fit: BoxFit.contain);
    }
    fullUrl = ApiConfig.fullMediaUrl(fullUrl);

    return Image.network(
      fullUrl,
      headers: buildMediaAuthHeaders(fullUrl),
      fit: BoxFit.contain,
      errorBuilder: (ctx, error, stack) {
        return Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.center,
              radius: 1.1,
              colors: [Color(0xFF263238), Color(0xFF10171D), Color(0xFF06090C)],
            ),
          ),
          child: CustomPaint(painter: RadiographPlatePainter()),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final toothData = _getSelectedToothData();
    final activeCaries = _getActiveCariesForTooth();
    final toothName = DentalSpanishNomenclature.getToothName(widget.selectedToothFdi);

    final meta = widget.radiographAnalysis?['image_metadata'];
    final double aspectRatio = ((meta?['aspect_ratio'] as num?)?.toDouble() ?? 2.0).clamp(0.5, 3.5);
    final double imgW = (meta?['width'] as num?)?.toDouble() ?? 2048.0;
    final double imgH = (meta?['height'] as num?)?.toDouble() ?? 1024.0;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          try {
            SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
          } catch (_) {}
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            children: [
              // 1. Visor Interactivo con Zoom y Centrado Focalizado
              LayoutBuilder(
                builder: (ctx, constraints) {
                  _lastViewerSize = constraints.biggest;
                  _centerOnSelectedTooth(constraints.biggest);

                  return Center(
                    child: InteractiveViewer(
                      key: const Key('focused_panoramic_interactive_viewer'),
                      transformationController: _transformCtrl,
                      minScale: 0.8,
                      maxScale: 6.0,
                      boundaryMargin: const EdgeInsets.all(80),
                      child: AspectRatio(
                        aspectRatio: aspectRatio,
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onDoubleTapDown: (details) => _handleDoubleTap(details.localPosition, constraints.biggest),
                          onDoubleTap: () {},
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _buildRadiographImage(),
                              // CustomPaint Overlay enfocado exclusivamente en la pieza seleccionada
                              CustomPaint(
                                painter: FocusedToothOverlayPainter(
                                  selectedToothFdi: widget.selectedToothFdi,
                                  selectedToothData: toothData,
                                  activeCariesData: activeCaries,
                                  imageWidth: imgW,
                                  imageHeight: imgH,
                                  transformationController: _transformCtrl,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),

              // 2. Barra Superior Flotante: Volver y Título de Pieza Focalizada
              Positioned(
                top: 12,
                left: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xCC0F172A),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.white24, width: 0.8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: const Key('focused_viewer_back_btn'),
                        icon: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                        tooltip: 'Volver al Odontograma',
                        onPressed: () {
                          try {
                            SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
                          } catch (_) {}
                          Navigator.pop(context);
                        },
                      ),
                      Container(width: 1, height: 18, color: Colors.white24),
                      const SizedBox(width: 10),
                      Text(
                        'Pieza ${widget.selectedToothFdi} · $toothName',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0284C7).withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFF0284C7), width: 0.8),
                        ),
                        child: const Text(
                          'Selección Focalizada',
                          style: TextStyle(color: Color(0xFF38BDF8), fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 3. Controles Flotantes de Zoom (+ / - / Restablecer)
              Positioned(
                right: 14,
                top: 14,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xCC0F172A),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white24, width: 0.8),
                      ),
                      child: Column(
                        children: [
                          IconButton(
                            key: const Key('focused_zoom_in_btn'),
                            icon: const Icon(Icons.add, color: Colors.white, size: 20),
                            tooltip: 'Acercar',
                            onPressed: _zoomIn,
                          ),
                          Container(width: 24, height: 1, color: Colors.white12),
                          IconButton(
                            key: const Key('focused_zoom_out_btn'),
                            icon: const Icon(Icons.remove, color: Colors.white, size: 20),
                            tooltip: 'Alejar',
                            onPressed: _zoomOut,
                          ),
                          Container(width: 24, height: 1, color: Colors.white12),
                          IconButton(
                            key: const Key('focused_zoom_reset_btn'),
                            icon: const Icon(Icons.filter_center_focus, color: Colors.white, size: 20),
                            tooltip: 'Restablecer Vista',
                            onPressed: _resetZoom,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 4. Tarjeta Flotante Compacta de Información Contextual (Inferior Izquierda)
              Positioned(
                left: 14,
                bottom: 14,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 380),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xDD0F172A),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF0284C7).withValues(alpha: 0.5), width: 1.2),
                    boxShadow: const [
                      BoxShadow(color: Colors.black54, blurRadius: 10, offset: Offset(0, 3)),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0284C7),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'FDI ${widget.selectedToothFdi}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              toothName,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (activeCaries != null) ...[
                        Row(
                          children: [
                            const Icon(Icons.warning_amber_rounded, color: Color(0xFFF59E0B), size: 14),
                            const SizedBox(width: 4),
                            const Expanded(
                              child: Text(
                                'Sospecha de Caries Activa',
                                style: TextStyle(color: Color(0xFFFBBF24), fontSize: 11, fontWeight: FontWeight.bold),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (activeCaries['confidence'] != null)
                              Text(
                                'Conf. IA: ${DentalSpanishNomenclature.formatConfidence(_parseConfidence(activeCaries['confidence']))}',
                                style: const TextStyle(color: Colors.white70, fontSize: 11),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Requiere confirmación odontológica y plan de tratamiento.',
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 10),
                        ),
                      ] else ...[
                        Row(
                          children: [
                            const Icon(Icons.check_circle_outline, color: Color(0xFF10B981), size: 14),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                toothData != null
                                    ? 'Pieza identificada por YOLO11-Tooth'
                                    : 'Pieza seleccionada manualmente (no detectada por IA)',
                                style: const TextStyle(color: Colors.white70, fontSize: 11),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  double _parseConfidence(dynamic val) {
    if (val == null) return 0.0;
    if (val is num) return val.toDouble();
    return double.tryParse(val.toString()) ?? 0.0;
  }
}

/// Pintor Exclusivo para el Modo Visor Focalizado
/// Dibuja ÚNICAMENTE el contorno y etiqueta de la pieza seleccionada y,
/// si corresponde, los marcadores activos de caries o máscara U-Net de esa misma pieza.
class FocusedToothOverlayPainter extends CustomPainter {
  final int selectedToothFdi;
  final Map<String, dynamic>? selectedToothData;
  final Map<String, dynamic>? activeCariesData;
  final double imageWidth;
  final double imageHeight;
  final TransformationController transformationController;

  FocusedToothOverlayPainter({
    required this.selectedToothFdi,
    this.selectedToothData,
    this.activeCariesData,
    this.imageWidth = 0.0,
    this.imageHeight = 0.0,
    required this.transformationController,
  }) : super(repaint: transformationController);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    double dispW = w;
    double dispH = h;
    double offsetX = 0.0;
    double offsetY = 0.0;

    if (imageWidth > 0 && imageHeight > 0) {
      final double scale = (w / imageWidth < h / imageHeight) ? (w / imageWidth) : (h / imageHeight);
      dispW = imageWidth * scale;
      dispH = imageHeight * scale;
      offsetX = (w - dispW) / 2.0;
      offsetY = (h - dispH) / 2.0;
    }

    double toX(double normX) => offsetX + normX * dispW;
    double toY(double normY) => offsetY + normY * dispH;

    final matrix = transformationController.value;
    final zoom = matrix.getMaxScaleOnAxis().clamp(0.8, 6.0);

    // 1. Dibujar Máscara Attention U-Net si la pieza seleccionada tiene caries con segmentación
    if (activeCariesData != null) {
      final seg = activeCariesData!['segmentation_mask'];
      if (seg != null) {
        final polyList = (seg['polygons_normalized'] ?? seg['polygons_pixel']) as List<dynamic>?;
        final isPixel = seg['polygons_normalized'] == null && seg['polygons_pixel'] != null;
        if (polyList != null) {
          final maskFill = Paint()
            ..color = const Color(0xFFEC4899).withValues(alpha: 0.35)
            ..style = PaintingStyle.fill;
          final maskBorder = Paint()
            ..color = const Color(0xFFEC4899)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0 / zoom;

          for (var poly in polyList) {
            if (poly is List && poly.isNotEmpty) {
              final path = Path();
              for (int i = 0; i < poly.length; i++) {
                final pt = poly[i];
                double px = 0.0, py = 0.0;
                if (pt is Map) {
                  px = toX((pt['x_norm'] as num).toDouble());
                  py = toY((pt['y_norm'] as num).toDouble());
                } else if (pt is List && pt.length >= 2) {
                  final rawX = (pt[0] as num).toDouble();
                  final rawY = (pt[1] as num).toDouble();
                  if (isPixel && imageWidth > 0 && imageHeight > 0) {
                    px = toX(rawX / imageWidth);
                    py = toY(rawY / imageHeight);
                  } else {
                    px = toX(rawX);
                    py = toY(rawY);
                  }
                }
                if (i == 0) {
                  path.moveTo(px, py);
                } else {
                  path.lineTo(px, py);
                }
              }
              path.close();
              canvas.drawPath(path, maskFill);
              canvas.drawPath(path, maskBorder);
            }
          }
        }
      }

      // 2. Bounding Box de Caries de la pieza seleccionada (Ámbar / Rojo)
      Map<String, dynamic>? cariesNorm = activeCariesData!['box_normalized'];
      if (cariesNorm == null && activeCariesData!['box'] != null && imageWidth > 0 && imageHeight > 0) {
        final b = activeCariesData!['box'] as List<dynamic>;
        cariesNorm = {
          'x1_norm': (b[0] as num).toDouble() / imageWidth,
          'y1_norm': (b[1] as num).toDouble() / imageHeight,
          'x2_norm': (b[2] as num).toDouble() / imageWidth,
          'y2_norm': (b[3] as num).toDouble() / imageHeight,
        };
      }
      if (cariesNorm != null) {
        final cariesRect = Rect.fromLTRB(
          toX((cariesNorm['x1_norm'] as num).toDouble()),
          toY((cariesNorm['y1_norm'] as num).toDouble()),
          toX((cariesNorm['x2_norm'] as num).toDouble()),
          toY((cariesNorm['y2_norm'] as num).toDouble()),
        );
        final cariesPaint = Paint()
          ..color = const Color(0xFFF59E0B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2 / zoom;
        canvas.drawRect(cariesRect, cariesPaint);
      }
    }

    // 3. Bounding Box y Etiqueta de la Pieza FDI Seleccionada
    if (selectedToothData != null && selectedToothData!['box_normalized'] != null) {
      final norm = selectedToothData!['box_normalized'] as Map;
      final toothRect = Rect.fromLTRB(
        toX((norm['x1_norm'] as num).toDouble()),
        toY((norm['y1_norm'] as num).toDouble()),
        toX((norm['x2_norm'] as num).toDouble()),
        toY((norm['y2_norm'] as num).toDouble()),
      );

      // Resaltado Azul (#0284C7 / #38BDF8)
      final toothBorderPaint = Paint()
        ..color = const Color(0xFF0284C7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8 / zoom;
      final toothFillPaint = Paint()
        ..color = const Color(0xFF0284C7).withValues(alpha: 0.18)
        ..style = PaintingStyle.fill;

      canvas.drawRect(toothRect, toothFillPaint);
      canvas.drawRect(toothRect, toothBorderPaint);

      // Etiqueta Inteligente Adaptativa
      final isUpper = DentalSpanishNomenclature.isUpperArch(selectedToothFdi);
      final labelY = isUpper
          ? (toothRect.top - 20.0 / zoom)
          : (toothRect.bottom + 8.0 / zoom);
      final labelX = toothRect.center.dx;

      final pillPaint = Paint()
        ..color = const Color(0xFF0284C7)
        ..style = PaintingStyle.fill;
      final pillBorder = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 / zoom;

      final textSpan = TextSpan(
        text: 'Pieza $selectedToothFdi · ${DentalSpanishNomenclature.getCompactToothName(selectedToothFdi)}',
        style: TextStyle(
          color: Colors.white,
          fontSize: (11.0 / zoom).clamp(8.0, 16.0),
          fontWeight: FontWeight.bold,
        ),
      );
      final textPainter = TextPainter(
        text: textSpan,
        textDirection: TextDirection.ltr,
      )..layout();

      final pillW = textPainter.width + 12.0 / zoom;
      final pillH = textPainter.height + 6.0 / zoom;
      final pillRect = Rect.fromCenter(center: Offset(labelX, labelY), width: pillW, height: pillH);
      final pillRRect = RRect.fromRectAndRadius(pillRect, Radius.circular(6.0 / zoom));

      canvas.drawRRect(pillRRect, pillPaint);
      canvas.drawRRect(pillRRect, pillBorder);
      textPainter.paint(
        canvas,
        Offset(labelX - textPainter.width / 2.0, labelY - textPainter.height / 2.0),
      );
    }
  }

  @override
  bool shouldRepaint(covariant FocusedToothOverlayPainter oldDelegate) => true;
}
