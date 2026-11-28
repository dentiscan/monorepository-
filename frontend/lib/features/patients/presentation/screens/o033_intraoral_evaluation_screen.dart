import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/errors/app_error_handler.dart';
import '../../../../core/network/media_headers.dart';
import '../../data/intraoral_repository.dart';
import 'p006_intraoral_evaluation_results_screen.dart';

/// O-033 · Evaluación Preliminar IA (Figma Node ID: 1984:73321)
/// Vista especializada para el odontólogo que presenta los resultados
/// de la evaluación fotográfica intraoral preliminar (3 vistas: frontal,
/// superior e inferior) con advertencias clínicas y gobernanza médica.
class O033IntraoralEvaluationScreen extends StatefulWidget {
  final String patientId;
  final String evaluationId;
  final Map<String, dynamic>? initialData;
  final IntraoralRepository? repository;

  const O033IntraoralEvaluationScreen({
    super.key,
    required this.patientId,
    required this.evaluationId,
    this.initialData,
    this.repository,
  });

  @override
  State<O033IntraoralEvaluationScreen> createState() => _O033IntraoralEvaluationScreenState();
}

class _O033IntraoralEvaluationScreenState extends State<O033IntraoralEvaluationScreen> {
  late final IntraoralRepository _repository;
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _data;
  String _selectedView = 'frontal'; // 'frontal' | 'superior' | 'inferior'

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ??
        IntraoralRepository(
          dio: Dio(),
          secureStorage: const FlutterSecureStorage(),
        );
    if (widget.initialData != null && widget.initialData!.isNotEmpty) {
      _data = widget.initialData;
      _isLoading = false;
    } else {
      _loadData();
    }
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final detail = await _repository.getEvaluationDetail(widget.patientId, widget.evaluationId);
      if (mounted) {
        setState(() {
          _data = detail.toJson();
          _isLoading = false;
        });
      }
    } catch (e) {
      // Si el ID específico arroja 404 (ej. referencia histórica desfasada), cargar la evaluación real más reciente del paciente
      try {
        final evals = await _repository.getPatientEvaluations(widget.patientId);
        if (evals.isNotEmpty && mounted) {
          setState(() {
            _data = evals.first.toJson();
            _isLoading = false;
          });
          return;
        }
      } catch (_) {}

      if (mounted) {
        setState(() {
          _errorMessage = AppErrorHandler.getUserFriendlyMessage(e);
          _isLoading = false;
        });
      }
    }
  }

  String _cleanUrl(String? url) {
    if (url == null || url.isEmpty) return '';
    return ApiConfig.fullMediaUrl(url);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bg = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);

    final patientShortId = widget.patientId.length >= 6
        ? widget.patientId.substring(0, 6).toUpperCase()
        : widget.patientId.toUpperCase();

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: textPrimary),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/patients/${widget.patientId}');
            }
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Evaluación Preliminar IA',
              style: TextStyle(color: textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              'Caso #CC-$patientShortId • ID: ${widget.evaluationId.length > 8 ? widget.evaluationId.substring(0, 8) : widget.evaluationId}',
              style: TextStyle(color: textSecondary, fontSize: 11),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: textSecondary),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0284C7)))
          : _errorMessage != null
              ? _buildErrorView(textPrimary, textSecondary)
              : _buildContentView(bg, cardBg, surfaceBorder, textPrimary, textSecondary),
    );
  }

  Widget _buildErrorView(Color textPrimary, Color textSecondary) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.redAccent, size: 48),
            const SizedBox(height: 12),
            Text(
              'Error al cargar evaluación',
              style: TextStyle(color: textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              _errorMessage ?? 'Error desconocido',
              textAlign: TextAlign.center,
              style: TextStyle(color: textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadData,
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0284C7)),
              child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContentView(
    Color bg,
    Color cardBg,
    Color surfaceBorder,
    Color textPrimary,
    Color textSecondary,
  ) {
    final views = _data?['views'] as Map<String, dynamic>? ?? {};
    final currentViewData = views[_selectedView] as Map<String, dynamic>? ?? {};
    final rawFindings = (currentViewData['findings'] as List<dynamic>?) ?? [];
    final triage = currentViewData['triage_classification'] as Map<String, dynamic>? ?? {};
    final topPred = triage['top_prediction_es'] ?? triage['top_prediction'] ?? 'Normal';
    final conf = (triage['confidence'] as num?)?.toDouble() ?? 0.0;
    final confPct = (conf * 100).toStringAsFixed(1);

    final findingsList = rawFindings.map((f) {
      if (f is IntraoralFindingModel) return f;
      return IntraoralFindingModel.fromJson(Map<String, dynamic>.from(f as Map));
    }).toList();

    final imageUrl = _cleanUrl(currentViewData['image_url']?.toString());

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Selector de 3 Vistas
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: surfaceBorder),
          ),
          child: Row(
            children: [
              _buildViewTab('frontal', 'Vista Frontal', _selectedView == 'frontal'),
              _buildViewTab('superior', 'Arcada Superior', _selectedView == 'superior'),
              _buildViewTab('inferior', 'Arcada Inferior', _selectedView == 'inferior'),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. Visor Fotográfico con Anotaciones IA
        Container(
          height: 240,
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: surfaceBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (imageUrl.isNotEmpty)
                Image.network(
                  ApiConfig.fullMediaUrl(imageUrl),
                  headers: buildMediaAuthHeaders(ApiConfig.fullMediaUrl(imageUrl)),
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => _buildPlaceholderPhoto(),
                )
              else
                _buildPlaceholderPhoto(),
              CustomPaint(
                painter: IntraoralAnnotationsPainter(
                  findings: findingsList,
                  toothSegmentations: const [],
                  showBoxes: true,
                  showMasks: true,
                ),
              ),
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF0284C7)),
                  ),
                  child: Text(
                    '${findingsList.length} hallazgos detectados',
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 3. Tarjeta de Triaje y Riesgo IA
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: surfaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'TRIAGE PRELIMINAR IA',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: textSecondary,
                      letterSpacing: 0.5,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Confianza: $confPct%',
                      style: const TextStyle(
                        color: Color(0xFF0284C7),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                topPred,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 12),

              Text(
                'Hallazgos Identificados en esta Vista:',
                style: TextStyle(color: textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              if (findingsList.isEmpty)
                Text(
                  'No se detectaron anomalías visibles en esta toma.',
                  style: TextStyle(color: textSecondary, fontSize: 13, fontStyle: FontStyle.italic),
                )
              else
                Column(
                  children: findingsList.map((f) {
                    final label = f.labelEs.isNotEmpty ? f.labelEs : f.label;
                    final conf = (f.confidence * 100).toStringAsFixed(1);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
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
                              label,
                              style: TextStyle(color: textPrimary, fontSize: 13, fontWeight: FontWeight.w500),
                            ),
                          ),
                          Text(
                            '$conf%',
                            style: TextStyle(color: textSecondary, fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 4. Advertencia Clínica de Gobernanza Médica
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF59E0B).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.3)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.warning_amber_rounded, color: Color(0xFFF59E0B), size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Aviso de Cribado Preliminar',
                      style: TextStyle(
                        color: Color(0xFFF59E0B),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Esta evaluación fotográfica es un cribado automatizado de apoyo. No constituye diagnóstico definitivo, no detecta caries interproximales ocultas y requiere confirmación presencial con examen radiográfico por el odontólogo.',
                      style: TextStyle(
                        color: textSecondary,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // 5. Botón de Retorno a la Consulta Clínica
        OutlinedButton.icon(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.push('/patients/${widget.patientId}/timeline');
            }
          },
          icon: const Icon(Icons.arrow_back, color: Color(0xFF007A8C)),
          label: const Text(
            'Volver a la Línea de Tiempo (O-032)',
            style: TextStyle(color: Color(0xFF007A8C), fontWeight: FontWeight.bold, fontSize: 14),
          ),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: Color(0xFF007A8C)),
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ],
    );
  }

  Widget _buildViewTab(String key, String label, bool isSelected) {
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedView = key),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF0284C7) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isSelected ? Colors.white : Colors.grey,
              fontSize: 11,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceholderPhoto() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: const [
          Icon(Icons.photo_camera_back_outlined, color: Colors.white38, size: 48),
          SizedBox(height: 8),
          Text(
            'Fotografía Intraoral',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
