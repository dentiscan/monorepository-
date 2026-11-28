import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/media_headers.dart';
import '../../../../core/router/app_router.dart';
import '../../data/intraoral_repository.dart';

class IntraoralAnnotationsPainter extends CustomPainter {
  final List<IntraoralFindingModel> findings;
  final List<IntraoralToothSegmentationModel> toothSegmentations;
  final bool showMasks;
  final bool showBoxes;
  final int? imageNaturalWidth;
  final int? imageNaturalHeight;

  IntraoralAnnotationsPainter({
    required this.findings,
    required this.toothSegmentations,
    this.showMasks = true,
    this.showBoxes = true,
    this.imageNaturalWidth,
    this.imageNaturalHeight,
  });

  Color _getColorForLabel(String label) {
    final l = label.toLowerCase();
    if (l.contains('caries') || l.contains('cavity')) {
      return const Color(0xFFEF4444); // Rojo brillante
    }
    if (l.contains('plaque') || l.contains('calculus') || l.contains('stain')) {
      return const Color(0xFFF59E0B); // Ámbar / Naranja
    }
    if (l.contains('filling')) {
      return const Color(0xFF3B82F6); // Azul
    }
    if (l.contains('gingivitis') || l.contains('ulcer')) {
      return const Color(0xFFEC4899); // Magenta
    }
    return const Color(0xFF10B981); // Verde
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // Corrección rigurosa de geometría BoxFit.contain
    final double imgW = (imageNaturalWidth != null && imageNaturalWidth! > 0)
        ? imageNaturalWidth!.toDouble()
        : size.width;
    final double imgH = (imageNaturalHeight != null && imageNaturalHeight! > 0)
        ? imageNaturalHeight!.toDouble()
        : size.height;

    final double scale = (size.width / imgW < size.height / imgH)
        ? (size.width / imgW)
        : (size.height / imgH);
    final double renderW = imgW * scale;
    final double renderH = imgH * scale;
    final double offsetX = (size.width - renderW) / 2.0;
    final double offsetY = (size.height - renderH) / 2.0;

    // 1. Dibujar máscaras / polígonos de segmentación de coronas dentales
    if (showMasks) {
      final maskPaint = Paint()
        ..color = const Color(0xFF10B981).withValues(alpha: 0.18)
        ..style = PaintingStyle.fill;

      final maskBorderPaint = Paint()
        ..color = const Color(0xFF10B981).withValues(alpha: 0.60)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;

      for (var seg in toothSegmentations) {
        if (seg.polygonsNormalized.isNotEmpty) {
          for (var poly in seg.polygonsNormalized) {
            if (poly is List && poly.length >= 3) {
              final path = Path();
              for (int i = 0; i < poly.length; i++) {
                final pt = poly[i];
                if (pt is List && pt.length >= 2) {
                  final x = offsetX + (pt[0] as num).toDouble() * renderW;
                  final y = offsetY + (pt[1] as num).toDouble() * renderH;
                  if (i == 0) {
                    path.moveTo(x, y);
                  } else {
                    path.lineTo(x, y);
                  }
                }
              }
              path.close();
              canvas.drawPath(path, maskPaint);
              canvas.drawPath(path, maskBorderPaint);
            }
          }
        }
      }
    }

    // 2. Dibujar cajas delimitadoras de hallazgos
    if (showBoxes) {
      for (var f in findings) {
        final norm = f.boxNormalized;
        if (norm.isEmpty) continue;

        final x1 = offsetX + ((norm['x1_norm'] as num?)?.toDouble() ?? 0.0) * renderW;
        final y1 = offsetY + ((norm['y1_norm'] as num?)?.toDouble() ?? 0.0) * renderH;
        final x2 = offsetX + ((norm['x2_norm'] as num?)?.toDouble() ?? 0.0) * renderW;
        final y2 = offsetY + ((norm['y2_norm'] as num?)?.toDouble() ?? 0.0) * renderH;

        final rect = Rect.fromLTRB(x1, y1, x2, y2);
        final color = _getColorForLabel(f.label);

        final boxPaint = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5;

        canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(6)), boxPaint);

        // Fondo y texto de la etiqueta
        final labelText = '${f.labelEs} ${(f.confidence * 100).toInt()}%';
        final textSpan = TextSpan(
          text: labelText,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        );
        final textPainter = TextPainter(
          text: textSpan,
          textDirection: TextDirection.ltr,
        )..layout();

        final badgeRect = Rect.fromLTWH(
          x1,
          y1 > 18 ? y1 - 18 : y1,
          textPainter.width + 8,
          textPainter.height + 4,
        );

        final bgPaint = Paint()..color = color.withValues(alpha: 0.90);
        canvas.drawRRect(RRect.fromRectAndRadius(badgeRect, const Radius.circular(4)), bgPaint);
        textPainter.paint(canvas, Offset(badgeRect.left + 4, badgeRect.top + 2));
      }
    }
  }

  @override
  bool shouldRepaint(covariant IntraoralAnnotationsPainter oldDelegate) => true;
}

class P006IntraoralEvaluationResultsScreen extends StatefulWidget {
  final IntraoralEvaluationModel evaluation;
  final IntraoralRepository? repository;
  final Map<String, dynamic>? localPhotoPaths; // optional local files { 'frontal': path, ... }
  final String? initialView;

  const P006IntraoralEvaluationResultsScreen({
    super.key,
    required this.evaluation,
    this.repository,
    this.localPhotoPaths,
    this.initialView,
  });

  @override
  State<P006IntraoralEvaluationResultsScreen> createState() => _P006IntraoralEvaluationResultsScreenState();
}

class _P006IntraoralEvaluationResultsScreenState extends State<P006IntraoralEvaluationResultsScreen> {
  late IntraoralEvaluationModel _evaluation;
  String _activeView = 'frontal';
  final TransformationController _transformController = TransformationController();
  bool _isSharing = false;
  bool _showMasks = true;
  bool _showBoxes = true;

  @override
  void initState() {
    super.initState();
    _evaluation = widget.evaluation;
    if (widget.initialView != null) {
      _activeView = widget.initialView!;
    }
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _zoomIn() {
    final currentScale = _transformController.value.getMaxScaleOnAxis();
    if (currentScale < 4.0) {
      _transformController.value = Matrix4.identity()..scale(currentScale * 1.25);
    }
  }

  void _zoomOut() {
    final currentScale = _transformController.value.getMaxScaleOnAxis();
    if (currentScale > 0.8) {
      _transformController.value = Matrix4.identity()..scale(currentScale / 1.25);
    }
  }

  void _resetZoom() {
    _transformController.value = Matrix4.identity();
  }

  Future<void> _shareWithDentist() async {
    if (_evaluation.reviewStatus == 'PENDING_REVIEW' || _evaluation.reviewStatus == 'REVIEWED') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Esta evaluación ya ha sido remitida a su odontólogo.'),
          backgroundColor: AppColors.patientBluePrimary,
        ),
      );
      return;
    }

    setState(() => _isSharing = true);
    try {
      final repo = widget.repository ??
          IntraoralRepository(
            dio: Dio(),
            secureStorage: const FlutterSecureStorage(),
          );
      final ok = await repo.shareEvaluationWithDentist(_evaluation.patientId, _evaluation.evaluationId);
      if (ok && mounted) {
        setState(() {
          _isSharing = false;
          _evaluation = IntraoralEvaluationModel(
            evaluationId: _evaluation.evaluationId,
            patientId: _evaluation.patientId,
            clinicId: _evaluation.clinicId,
            createdAt: _evaluation.createdAt,
            status: _evaluation.status,
            reviewStatus: 'PENDING_REVIEW',
            dentistNotes: _evaluation.dentistNotes,
            reviewedAt: _evaluation.reviewedAt,
            patientNotes: _evaluation.patientNotes,
            views: _evaluation.views,
            summary: _evaluation.summary,
            clinicalGovernance: _evaluation.clinicalGovernance,
          );
        });

        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.check_circle, color: AppColors.patientSuccess, size: 28),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Evaluación Enviada',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    softWrap: true,
                  ),
                ),
              ],
            ),
            content: const Text(
              'Tu odontólogo ha recibido tus 3 fotografías intraorales y observaciones preventivas. '
              'Te contactará a través del chat clínico para confirmar o programar tu próxima cita.',
              style: TextStyle(fontSize: 14),
            ),
            actions: [
              TextButton(
                key: const Key('intraoral_sent_ok_btn'),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Entendido'),
              ),
              TextButton(
                key: const Key('p060_go_scans_btn'),
                onPressed: () {
                  Navigator.pop(ctx);
                  try {
                    Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
                  } catch (_) {}
                  appRouter.go('/patient/dashboard?tab=1');
                },
                child: const Text('Ir a Mis escaneos', style: TextStyle(color: Color(0xFF64748B))),
              ),
              ElevatedButton(
                key: const Key('p060_back_home_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.patientBluePrimary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  try {
                    Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
                  } catch (_) {}
                  appRouter.go('/patient/dashboard');
                },
                child: const Text('Volver al inicio'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSharing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No se pudo enviar: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Widget _buildImageViewport(IntraoralViewResultModel? viewResult) {
    final localPath = widget.localPhotoPaths?[_activeView];
    final imageUrl = viewResult?.imageUrl ?? '';
    final fullUrl = ApiConfig.fullMediaUrl(imageUrl);

    Widget imageWidget;
    if (localPath != null && File(localPath).existsSync()) {
      imageWidget = Image.file(
        File(localPath),
        fit: BoxFit.contain,
        width: double.infinity,
        height: 380,
      );
    } else if (imageUrl.isNotEmpty && !imageUrl.contains('mock')) {
      imageWidget = Image.network(
        fullUrl,
        headers: buildMediaAuthHeaders(fullUrl),
        fit: BoxFit.contain,
        width: double.infinity,
        height: 380,
        errorBuilder: (_, __, ___) => _buildFallbackVisual(),
      );
    } else {
      imageWidget = _buildFallbackVisual();
    }

    final findings = viewResult?.findings ?? [];
    final teeth = viewResult?.toothSegmentations ?? [];
    final imgW = viewResult?.imageWidth;
    final imgH = viewResult?.imageHeight;

    return Container(
      height: 380,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Visor con Zoom Interactivo
          InteractiveViewer(
            transformationController: _transformController,
            minScale: 0.8,
            maxScale: 4.0,
            boundaryMargin: const EdgeInsets.all(40),
            child: Center(
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  imageWidget,
                  Positioned.fill(
                    child: CustomPaint(
                      painter: IntraoralAnnotationsPainter(
                        findings: findings,
                        toothSegmentations: teeth,
                        showMasks: _showMasks,
                        showBoxes: _showBoxes,
                        imageNaturalWidth: imgW,
                        imageNaturalHeight: imgH,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Controles de Capas (Máscaras y Recuadros)
          Positioned(
            top: 10,
            right: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white24),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    key: const Key('intraoral_toggle_masks_btn'),
                    onTap: () => setState(() => _showMasks = !_showMasks),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: _showMasks ? const Color(0xFF10B981) : Colors.transparent,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Máscaras',
                        style: TextStyle(
                          color: _showMasks ? Colors.white : Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    key: const Key('intraoral_toggle_boxes_btn'),
                    onTap: () => setState(() => _showBoxes = !_showBoxes),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: _showBoxes ? const Color(0xFFEF4444) : Colors.transparent,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Cajas',
                        style: TextStyle(
                          color: _showBoxes ? Colors.white : Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Controles flotantes de Zoom
          Positioned(
            right: 12,
            bottom: 12,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildZoomButton(
                  key: const Key('intraoral_zoom_in_btn'),
                  icon: Icons.add,
                  onTap: _zoomIn,
                ),
                const SizedBox(height: 6),
                _buildZoomButton(
                  key: const Key('intraoral_zoom_out_btn'),
                  icon: Icons.remove,
                  onTap: _zoomOut,
                ),
                const SizedBox(height: 6),
                _buildZoomButton(
                  key: const Key('intraoral_zoom_reset_btn'),
                  icon: Icons.refresh_rounded,
                  onTap: _resetZoom,
                ),
              ],
            ),
          ),

          // Badges de Conteo de Hallazgos
          Positioned(
            left: 12,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.70),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${findings.length} hallazgo(s) detectado(s)',
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFallbackVisual() {
    return Container(
      color: const Color(0xFF1E293B),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.camera_alt_outlined, size: 56, color: Colors.white.withValues(alpha: 0.4)),
            const SizedBox(height: 8),
            Text(
              'Fotografía ${_activeView.toUpperCase()}',
              style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'Anotaciones y cribado procesados con 5 modelos IA',
              style: TextStyle(color: Colors.white38, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildZoomButton({required Key key, required IconData icon, required VoidCallback onTap}) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0284C7).withValues(alpha: 0.85),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: IconButton(
        key: key,
        icon: Icon(icon, color: Colors.white, size: 20),
        onPressed: onTap,
        constraints: const BoxConstraints.tightFor(width: 38, height: 38),
        padding: EdgeInsets.zero,
      ),
    );
  }

  Widget _buildViewSelector() {
    return Row(
      children: [
        _buildViewTab('frontal', 'Frontal', Icons.center_focus_strong_rounded),
        const SizedBox(width: 8),
        _buildViewTab('superior', 'Arcada Superior', Icons.arrow_upward_rounded),
        const SizedBox(width: 8),
        _buildViewTab('inferior', 'Arcada Inferior', Icons.arrow_downward_rounded),
      ],
    );
  }

  Widget _buildViewTab(String viewKey, String label, IconData icon) {
    final isSelected = _activeView == viewKey;
    return Expanded(
      child: InkWell(
        key: Key('intraoral_tab_$viewKey'),
        onTap: () {
          setState(() {
            _activeView = viewKey;
            _resetZoom();
          });
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.patientBluePrimary : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? AppColors.patientBluePrimary : const Color(0xFFCBD5E1),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: isSelected ? Colors.white : const Color(0xFF64748B)),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : const Color(0xFF334155),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeResult = _evaluation.views[_activeView];
    final triage = activeResult?.triage ?? {};
    final topTriage = triage['top_prediction_es'] ?? triage['top_prediction'] ?? 'Normal';
    final conf = ((triage['confidence'] as num?)?.toDouble() ?? 0.0) * 100;

    final isReviewed = _evaluation.reviewStatus == 'REVIEWED';
    final isPending = _evaluation.reviewStatus == 'PENDING_REVIEW';

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'Evaluación Dental IA',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          key: const Key('intraoral_back_button'),
          icon: const Icon(Icons.arrow_back, color: Color(0xFF1E293B)),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/patient/dashboard');
            }
          },
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 14),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isReviewed
                  ? const Color(0xFFDCFCE7)
                  : isPending
                      ? const Color(0xFFFEF3C7)
                      : const Color(0xFFE0F2FE),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isReviewed
                      ? Icons.verified
                      : isPending
                          ? Icons.hourglass_top_rounded
                          : Icons.science_outlined,
                  size: 14,
                  color: isReviewed
                      ? const Color(0xFF16A34A)
                      : isPending
                          ? const Color(0xFFD97706)
                          : AppColors.patientBluePrimary,
                ),
                const SizedBox(width: 4),
                Text(
                  isReviewed
                      ? 'Revisada'
                      : isPending
                          ? 'En Odontólogo'
                          : 'Borrador IA',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isReviewed
                        ? const Color(0xFF16A34A)
                        : isPending
                            ? const Color(0xFFD97706)
                            : AppColors.patientBluePrimary,
                  ),
                ),
              ],
            ),
          )
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Banner de Gobernanza Bioética
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.shield_outlined, color: Color(0xFF2563EB), size: 22),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Evaluación preliminar preventiva de visión artificial sobre fotografía intraoral. '
                      'Bajo ninguna circunstancia constituye diagnóstico odontológico definitivo ni reemplaza la consulta presencial.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF1E3A8A),
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 2. Selector de 3 Vistas
            _buildViewSelector(),
            const SizedBox(height: 12),

            // 3. Visor de Imagen con Anotaciones y Zoom
            _buildImageViewport(activeResult),
            const SizedBox(height: 14),

            // 4. Tarjeta de Triaje Global de la Vista Activa
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Expanded(
                        child: Text(
                          'Cribado de Imagen',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                          softWrap: true,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Confianza: ${conf.toStringAsFixed(1)}%',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(Icons.insights_rounded, size: 20, color: AppColors.patientBluePrimary),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Resultado orientativo: $topTriage',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A), height: 1.35),
                          softWrap: true,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 4.1 Hallazgos Detectados en esta Vista
            if (activeResult != null && activeResult.findings.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Hallazgos Detectados en esta Fotografia',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                    ),
                    const SizedBox(height: 8),
                    ...activeResult.findings.map((f) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF4444),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              f.labelEs,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF334155)),
                              softWrap: true,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${(f.confidence * 100).toStringAsFixed(0)}%',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                            ),
                          ),
                        ],
                      ),
                    )),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // 5. Notas Clínicas del Odontólogo (si ya fue revisada)
            if (_evaluation.dentistNotes != null && _evaluation.dentistNotes!.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(Icons.medical_services_outlined, size: 20, color: Color(0xFF16A34A)),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Observaciones de tu Odontólogo',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF166534)),
                            softWrap: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _evaluation.dentistNotes!,
                      style: const TextStyle(fontSize: 13, color: Color(0xFF14532D), height: 1.35),
                      softWrap: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],

            // 6. Botones de Acción
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('intraoral_save_history_btn'),
                    icon: const Icon(Icons.bookmark_added_outlined, size: 18),
                    label: const Text('En mi Historial'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF334155),
                      side: const BorderSide(color: Color(0xFF94A3B8)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Evaluación guardada en tu historial clínico para consultas futuras.'),
                          backgroundColor: AppColors.patientSuccess,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    key: const Key('intraoral_send_to_dentist_btn'),
                    icon: _isSharing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
                    label: Text(isReviewed
                        ? 'Revisado'
                        : isPending
                            ? 'Reenviar'
                            : 'Enviar al Odontólogo'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isReviewed ? const Color(0xFF16A34A) : AppColors.patientBluePrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _isSharing ? null : _shareWithDentist,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
