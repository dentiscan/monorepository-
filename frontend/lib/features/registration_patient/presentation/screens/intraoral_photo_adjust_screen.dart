import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/constants/app_colors.dart';
import '../../domain/models/intraoral_photo_adjustment_model.dart';
import '../utils/intraoral_image_transformer.dart';
import 'p005_frontal_capture_screen.dart';

/// Pantalla modal de ajuste manual de fotografía intraoral proveniente de galería.
/// Permite al paciente mover (pan) y ampliar (pinch-to-zoom / botones +/-) la fotografía
/// bajo la guía anatómica fija de ancho completo, garantizando que la IA reciba exactamente
/// la región dental deseada y que las coordenadas de YOLO y segmentación se preserven con total precisión.
class IntraoralPhotoAdjustScreen extends StatefulWidget {
  final File initialImageFile;
  final int step; // 1: Frontal, 2: Superior, 3: Inferior
  final IntraoralPhotoAdjustment? initialAdjustment;
  final ui.Image? preloadedImage;
  const IntraoralPhotoAdjustScreen({
    super.key,
    required this.initialImageFile,
    required this.step,
    this.initialAdjustment,
    this.preloadedImage,
  });
  @override
  State<IntraoralPhotoAdjustScreen> createState() =>
      _IntraoralPhotoAdjustScreenState();
}

class _IntraoralPhotoAdjustScreenState
    extends State<IntraoralPhotoAdjustScreen> {
  late File _currentImageFile;
  ui.Image? _loadedUiImage;
  bool _isLoadingImage = true;
  bool _isProcessingConfirm = false;
  String? _errorMessage;
  // Parámetros de transformación geométrica
  double _scale = 1.0;
  double _minScale = 1.0;
  final double _maxScale = 5.0;
  Offset _offset = Offset.zero;
  // Seguimiento de gestos
  Offset _startOffset = Offset.zero;
  double _startScale = 1.0;
  Offset _scaleFocalPoint = Offset.zero;
  // Tamaño del viewport central
  Size _viewportSize = const Size(360, 480);
  @override
  void initState() {
    super.initState();
    _currentImageFile = widget.initialImageFile;
    if (widget.preloadedImage != null) {
      _applyLoadedImage(widget.preloadedImage!);
    } else {
      _loadImage();
    }
  }

  void _applyLoadedImage(ui.Image uiImage) {
    final guideProps = IntraoralPhotoAdjustment.getCanonicalGuideProportions(
      widget.step,
    );
    final calculatedMinScale = IntraoralImageTransformer.calculateMinScale(
      imageWidth: uiImage.width,
      imageHeight: uiImage.height,
      viewportSize: _viewportSize,
      guideProportions: guideProps,
    );
    double initialScale = calculatedMinScale;
    Offset initialOffset = Offset.zero;
    if (widget.initialAdjustment != null &&
        widget.initialAdjustment!.originalPath == _currentImageFile.path) {
      initialScale = math.max(
        calculatedMinScale,
        widget.initialAdjustment!.scale,
      );
      initialOffset = Offset(
        widget.initialAdjustment!.offsetX,
        widget.initialAdjustment!.offsetY,
      );
    }
    final clampedInitialOffset = IntraoralImageTransformer.clampOffset(
      offset: initialOffset,
      scale: initialScale,
      imageWidth: uiImage.width,
      imageHeight: uiImage.height,
      viewportSize: _viewportSize,
      guideProportions: guideProps,
    );
    setState(() {
      _loadedUiImage = uiImage;
      _minScale = calculatedMinScale;
      _scale = initialScale;
      _offset = clampedInitialOffset;
      _isLoadingImage = false;
    });
  }

  Future<void> _loadImage() async {
    setState(() {
      _isLoadingImage = true;
      _errorMessage = null;
    });
    try {
      final uiImage = await IntraoralImageTransformer.loadUiImage(
        _currentImageFile,
      );
      if (!mounted) return;
      _applyLoadedImage(uiImage);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingImage = false;
        _errorMessage =
            'No se pudo leer la fotografía seleccionada. Comprueba que el archivo no esté dañado.';
      });
    }
  }

  void _onResetTransform() {
    if (_loadedUiImage == null) return;
    final guideProps = IntraoralPhotoAdjustment.getCanonicalGuideProportions(
      widget.step,
    );
    final clampedZero = IntraoralImageTransformer.clampOffset(
      offset: Offset.zero,
      scale: _minScale,
      imageWidth: _loadedUiImage!.width,
      imageHeight: _loadedUiImage!.height,
      viewportSize: _viewportSize,
      guideProportions: guideProps,
    );
    setState(() {
      _scale = _minScale;
      _offset = clampedZero;
    });
  }

  void _zoomIn() {
    _applyScaleDelta(0.25);
  }

  void _zoomOut() {
    _applyScaleDelta(-0.25);
  }

  void _applyScaleDelta(double delta) {
    if (_loadedUiImage == null) return;
    final newScale = (_scale + delta).clamp(_minScale, _maxScale);
    final guideProps = IntraoralPhotoAdjustment.getCanonicalGuideProportions(
      widget.step,
    );
    final clampedOffset = IntraoralImageTransformer.clampOffset(
      offset: _offset,
      scale: newScale,
      imageWidth: _loadedUiImage!.width,
      imageHeight: _loadedUiImage!.height,
      viewportSize: _viewportSize,
      guideProportions: guideProps,
    );
    setState(() {
      _scale = newScale;
      _offset = clampedOffset;
    });
  }

  Future<void> _changePhoto() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked != null) {
        setState(() {
          _currentImageFile = File(picked.path);
        });
        await _loadImage();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo acceder a la galería: $e')),
      );
    }
  }

  Future<void> _confirmAdjustment() async {
    if (_loadedUiImage == null || _isProcessingConfirm) return;
    setState(() {
      _isProcessingConfirm = true;
    });
    try {
      final result = await IntraoralImageTransformer.processConfirmedAdjustment(
        originalFile: _currentImageFile,
        step: widget.step,
        userScale: _scale,
        userOffset: _offset,
        viewportSize: _viewportSize,
        source: 'GALLERY',
        preloadedImage: _loadedUiImage,
      );
      if (mounted) {
        Navigator.pop(context, result);
      }
    } catch (e, stack) {
      debugPrint('DEBUG_CONFIRM_ERROR: $e\n$stack');
      if (mounted) {
        setState(() {
          _isProcessingConfirm = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al procesar el encuadre: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  String get _stepTitle {
    switch (widget.step) {
      case 1:
        return 'Paso 1 de 3 • Captura Frontal';
      case 2:
        return 'Paso 2 de 3 • Arcada Superior';
      case 3:
        return 'Paso 3 de 3 • Arcada Inferior';
      default:
        return 'Evaluación Dental';
    }
  }

  String get _stepInstruction {
    switch (widget.step) {
      case 1:
        return 'Mueve y amplía la fotografía hasta colocar tus dientes dentro de la guía';
      case 2:
        return 'Ajusta la fotografía para que la arcada superior quede dentro de la zona de análisis';
      case 3:
        return 'Ajusta la fotografía para que la arcada inferior quede dentro de la zona de análisis';
      default:
        return 'Ajusta la imagen dentro de la guía anatómica';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            // 1. Barra Superior con Título y Botón Restablecer
            _buildHeader(),
            // 2. Banner de Instrucción Anatómica
            _buildInstructionBanner(),
            // 3. Viewport Interactivo con Fotografía y Guía Fija
            Expanded(child: Center(child: _buildInteractiveViewport())),
            // 4. Barra Inferior de Acciones
            _buildBottomActionBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            key: const Key('p005_adjust_back_btn'),
            icon: const Icon(Icons.arrow_back, color: Colors.white, size: 26),
            onPressed: () => Navigator.pop(context, null),
            tooltip: 'Cancelar ajuste',
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Ajustar Fotografía',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  _stepTitle,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          TextButton.icon(
            key: const Key('p005_adjust_reset_btn'),
            icon: const Icon(
              Icons.restart_alt,
              color: Colors.amberAccent,
              size: 18,
            ),
            label: const Text(
              'Restablecer',
              style: TextStyle(
                color: Colors.amberAccent,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            onPressed: _onResetTransform,
          ),
        ],
      ),
    );
  }

  Widget _buildInstructionBanner() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Row(
        children: [
          const Icon(Icons.tune_rounded, color: Color(0xFF38BDF8), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _stepInstruction,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInteractiveViewport() {
    if (_isLoadingImage) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                color: AppColors.patientBluePrimary,
                strokeWidth: 2.5,
              ),
            ),
            SizedBox(height: 14),
            Text(
              'Cargando fotografía...',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        ),
      );
    }
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: Colors.redAccent,
                size: 48,
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Elegir otra fotografía'),
                onPressed: _changePhoto,
              ),
            ],
          ),
        ),
      );
    }
    final guideProps = IntraoralPhotoAdjustment.getCanonicalGuideProportions(
      widget.step,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final double vpW = math.max(300.0, constraints.maxWidth - 32);
        final double vpH = math.min(480.0, math.max(300.0, constraints.maxHeight - 20));
        final currentVpSize = Size(vpW, vpH);
        _viewportSize = currentVpSize;
        return Stack(
          alignment: Alignment.center,
          children: [
            // 1. Contenedor del Viewport
            Container(
              width: vpW,
              height: vpH,
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFF0284C7), width: 2.5),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // A. Imagen transformada con gestos de arrastre y escala
                    GestureDetector(
                      onScaleStart: (details) {
                        _startOffset = _offset;
                        _startScale = _scale;
                        _scaleFocalPoint = details.localFocalPoint;
                      },
                      onScaleUpdate: (details) {
                        if (_loadedUiImage == null) return;
                        final newScale = (_startScale * details.scale).clamp(
                          _minScale,
                          _maxScale,
                        );
                        final dragDelta =
                            details.localFocalPoint - _scaleFocalPoint;
                        final candidateOffset = _startOffset + dragDelta;
                        final clampedOffset =
                            IntraoralImageTransformer.clampOffset(
                              offset: candidateOffset,
                              scale: newScale,
                              imageWidth: _loadedUiImage!.width,
                              imageHeight: _loadedUiImage!.height,
                              viewportSize: currentVpSize,
                              guideProportions: guideProps,
                            );
                        setState(() {
                          _scale = newScale;
                          _offset = clampedOffset;
                        });
                      },
                      child: Container(
                        color: const Color(0xFF0F172A),
                        child: CustomPaint(
                          painter: _TransformedImagePainter(
                            image: _loadedUiImage!,
                            scale: _scale,
                            offset: _offset,
                          ),
                        ),
                      ),
                    ),
                    // B. Guía Anatómica Fija Superpuesta (Líneas rojas y arcos)
                    IgnorePointer(
                      child: CustomPaint(
                        painter: IntraoralGuideOverlayPainter(
                          step: widget.step,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // 2. Controles Flotantes de Zoom a la Derecha
            Positioned(
              right: 24,
              bottom: 24,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FloatingActionButton.small(
                    key: const Key('p005_zoom_in_btn'),
                    heroTag: 'zoom_in_btn',
                    backgroundColor: Colors.black.withValues(alpha: 0.75),
                    foregroundColor: Colors.white,
                    onPressed: _zoomIn,
                    tooltip: 'Ampliar (+)',
                    child: const Icon(Icons.add, size: 20),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    key: const Key('p005_zoom_level_chip'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Text(
                      '${_scale.toStringAsFixed(1)}x',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FloatingActionButton.small(
                    key: const Key('p005_zoom_out_btn'),
                    heroTag: 'zoom_out_btn',
                    backgroundColor: Colors.black.withValues(alpha: 0.75),
                    foregroundColor: Colors.white,
                    onPressed: _zoomOut,
                    tooltip: 'Reducir (-)',
                    child: const Icon(Icons.remove, size: 20),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBottomActionBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      color: Colors.black,
      child: Row(
        children: [
          // Botón Cambiar Fotografía
          Expanded(
            flex: 2,
            child: OutlinedButton.icon(
              key: const Key('p005_adjust_change_btn'),
              icon: const Icon(Icons.photo_library_outlined, size: 18),
              label: const Text('Cambiar'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white38),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _isProcessingConfirm ? null : _changePhoto,
            ),
          ),
          const SizedBox(width: 14),
          // Botón Confirmar Fotografía
          Expanded(
            flex: 3,
            child: ElevatedButton.icon(
              key: const Key('p005_adjust_confirm_btn'),
              icon: _isProcessingConfirm
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.check_rounded, size: 20),
              label: Text(
                _isProcessingConfirm ? 'Encuadrando...' : 'Confirmar Enfoque',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.patientSuccess,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _isProcessingConfirm ? null : _confirmAdjustment,
            ),
          ),
        ],
      ),
    );
  }
}

/// Painter de la imagen transformada con escala y desplazamiento de píxel perfecto
class _TransformedImagePainter extends CustomPainter {
  final ui.Image image;
  final double scale;
  final Offset offset;
  _TransformedImagePainter({
    required this.image,
    required this.scale,
    required this.offset,
  });
  @override
  void paint(Canvas canvas, Size size) {
    final double imgW = image.width.toDouble();
    final double imgH = image.height.toDouble();
    final double scaledW = imgW * scale;
    final double scaledH = imgH * scale;
    final double left = (size.width - scaledW) / 2.0 + offset.dx;
    final double top = (size.height - scaledH) / 2.0 + offset.dy;
    final dstRect = Rect.fromLTWH(left, top, scaledW, scaledH);
    final srcRect = Rect.fromLTWH(0, 0, imgW, imgH);
    canvas.drawImageRect(
      image,
      srcRect,
      dstRect,
      Paint()..filterQuality = ui.FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(covariant _TransformedImagePainter oldDelegate) {
    return oldDelegate.scale != scale ||
        oldDelegate.offset != offset ||
        oldDelegate.image != image;
  }
}
