import 'package:flutter/material.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/constants/app_colors.dart';
import '../../data/radiograph_repository.dart';
import 'o032_ai_panoramic_viewer_screen.dart';
import '../widgets/o059_analysis_interrupted_dialog.dart';

/// O-058 · Procesando radiografía con IA (Figma Node 1984:74141)
/// Pantalla oficial de progreso en tiempo real de los motores de Deep Learning panorámicos.
class O058ProcessingRadiographScreen extends StatefulWidget {
  final String radiographId;
  final String patientId;
  final String patientName;
  final String imageUrl;
  final RadiographRepository? repository;

  const O058ProcessingRadiographScreen({
    super.key,
    required this.radiographId,
    required this.patientId,
    required this.patientName,
    required this.imageUrl,
    this.repository,
  });

  @override
  State<O058ProcessingRadiographScreen> createState() => _O058ProcessingRadiographScreenState();
}

class _O058ProcessingRadiographScreenState extends State<O058ProcessingRadiographScreen> with SingleTickerProviderStateMixin {
  late final RadiographRepository _repository;
  late final AnimationController _radarController;

  String _currentStepName = 'Iniciando pipeline de visión computacional...';
  int _activeStepIndex = 0;
  bool _isFinished = false;
  String? _failedStage;
  String? _errorMessage;

  final List<Map<String, String>> _pipelineSteps = [
    {
      'title': 'Preparando archivo radiográfico...',
      'desc': 'Verificación de integridad estructural y formato clínico.',
    },
    {
      'title': 'Protección y desidentificación clínica validada',
      'desc': 'Metadatos PHI eliminados, SHA-256 generado y trazabilidad activa.',
    },
    {
      'title': 'Transfiriendo a motor de inferencia de IA...',
      'desc': 'Conexión segura al daemon de inferencia de Deep Learning.',
    },
    {
      'title': 'Preprocesamiento y normalización de matriz...',
      'desc': 'Windowing adaptativo, redimensionamiento y ajuste de contraste.',
    },
    {
      'title': 'Inferencia con red convolucional...',
      'desc': 'Detección de piezas FDI, segmentación U-Net y hallazgos con gobernanza clínica.',
    },
  ];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? RadiographRepository();
    _radarController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    _executeRealAiPipeline();
  }

  @override
  void dispose() {
    _radarController.dispose();
    super.dispose();
  }

  Future<void> _executeRealAiPipeline() async {
    setState(() {
      _activeStepIndex = 0;
      _currentStepName = 'Iniciando detección con YOLO11-Tooth...';
      _failedStage = null;
      _errorMessage = null;
    });

    try {
      // 1. Consultar estado actual del trabajo en el backend
      Map<String, dynamic>? jobStatus;
      try {
        jobStatus = await _repository.getRadiographJobStatus(widget.radiographId);
      } catch (_) {}

      if (jobStatus != null && jobStatus['is_completed'] == true) {
        if (mounted) {
          setState(() {
            _activeStepIndex = 4;
            _currentStepName = 'Inferencia completada con éxito.';
            _isFinished = true;
          });
        }
        final analysisData = await _repository.getRadiographAnalysis(widget.radiographId);
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (ctx) => O032AiPanoramicViewerScreen(
              radiographId: widget.radiographId,
              patientId: widget.patientId,
              patientName: widget.patientName,
              imageUrl: widget.imageUrl,
              initialAnalysis: analysisData,
              repository: _repository,
            ),
          ),
        );
        return;
      }

      // 2. Si está en progreso, simular visualmente las etapas
      await Future.delayed(const Duration(milliseconds: 300));
      if (mounted) setState(() => _activeStepIndex = 1);
      await Future.delayed(const Duration(milliseconds: 300));
      if (mounted) setState(() => _activeStepIndex = 2);

      // Invocación al pipeline de inferencia real
      final analysisData = ApiConfig.experimental5iaQaEnabled
          ? await _repository.analyzeRadiographExperimentalQa(widget.radiographId)
          : ApiConfig.cloudResearch5iaOptInEnabled
              ? await _repository.analyzeRadiographCloudResearch5ia(widget.radiographId)
              : await _repository.analyzeRadiograph(widget.radiographId);

      if (mounted) {
        _radarController.stop();
        setState(() {
          _activeStepIndex = 4;
          _currentStepName = 'Inferencia completada con éxito.';
          _isFinished = true;
        });

        await Future.delayed(const Duration(milliseconds: 400));
        if (!mounted) return;

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (ctx) => O032AiPanoramicViewerScreen(
              radiographId: widget.radiographId,
              patientId: widget.patientId,
              patientName: widget.patientName,
              imageUrl: widget.imageUrl,
              initialAnalysis: analysisData,
              repository: _repository,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        _radarController.stop();
        setState(() {
          _failedStage = _pipelineSteps[_activeStepIndex]['title'];
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });

        // O-059: Desplegar diálogo oficial de Análisis Interrumpido
        O059AnalysisInterruptedDialog.show(
          context: context,
          failedStage: _failedStage ?? 'Inferencia IA',
          errorMessage: _errorMessage,
          onRetry: () {
            _executeRealAiPipeline();
          },
          onReturn: () {
            Navigator.of(context).pop();
          },
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1E293B);
    final textSecondary = isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0.5,
        leading: IconButton(
          key: const Key('o058_back_btn'),
          icon: Icon(Icons.arrow_back, color: textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'O-058 · Procesando radiografía',
          style: TextStyle(color: textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Cabecera con Radar Animado
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  RotationTransition(
                    turns: _radarController,
                    child: Container(
                      width: 70,
                      height: 70,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SweepGradient(
                          colors: [
                            const Color(0xFF0284C7).withValues(alpha: 0.1),
                            const Color(0xFF0284C7),
                          ],
                        ),
                      ),
                      child: const Center(
                        child: Icon(Icons.auto_awesome, color: Colors.white, size: 28),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Analizando Placa Panorámica...',
                    style: TextStyle(color: textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Paciente: ${widget.patientName}',
                    style: TextStyle(color: textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _currentStepName,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFF0284C7), fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Pipeline de Modelos Deep Learning
            Expanded(
              child: ListView.separated(
                itemCount: _pipelineSteps.length,
                separatorBuilder: (ctx, i) => const SizedBox(height: 10),
                itemBuilder: (ctx, i) {
                  final step = _pipelineSteps[i];
                  final isDone = i < _activeStepIndex;
                  final isCurrent = i == _activeStepIndex && !_isFinished;

                  Color statusColor;
                  IconData icon;
                  if (isDone || _isFinished) {
                    statusColor = const Color(0xFF10B981);
                    icon = Icons.check_circle;
                  } else if (isCurrent) {
                    statusColor = const Color(0xFF0284C7);
                    icon = Icons.hourglass_top_rounded;
                  } else {
                    statusColor = isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
                    icon = Icons.radio_button_unchecked;
                  }

                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isCurrent
                            ? const Color(0xFF0284C7)
                            : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                        width: isCurrent ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(icon, color: statusColor, size: 22),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                step['title']!,
                                style: TextStyle(
                                  color: textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                step['desc']!,
                                style: TextStyle(color: textSecondary, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            // Regresar al Panel o Cancelar
            SizedBox(
              height: 44,
              child: OutlinedButton(
                key: const Key('o058_cancel_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textSecondary,
                  side: BorderSide(color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Regresar al Panel (O-005)'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
