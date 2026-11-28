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
import 'p018_intraoral_detail_screen.dart';
import 'p059_share_evaluation_screen.dart';

/// P-021 · Evaluación Preliminar
/// Figma Node: 1984:1695
/// Pantalla oficial de resultados para el paciente: indicador circular de cribado
/// preventivo (sin porcentajes inventados), tarjeta de atención recomendada,
/// miniaturas de las 3 vistas fotográficas y acciones funcionales.
class P021IntraoralPreliminaryScreen extends StatefulWidget {
  final IntraoralEvaluationModel evaluation;
  final IntraoralRepository? repository;
  final Map<String, dynamic>? localPhotoPaths;
  final String origin;

  const P021IntraoralPreliminaryScreen({
    super.key,
    required this.evaluation,
    this.repository,
    this.localPhotoPaths,
    this.origin = 'scans',
  });

  @override
  State<P021IntraoralPreliminaryScreen> createState() => _P021IntraoralPreliminaryScreenState();
}

class _P021IntraoralPreliminaryScreenState extends State<P021IntraoralPreliminaryScreen> {
  late IntraoralEvaluationModel _evaluation;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _evaluation = widget.evaluation;
  }

  IntraoralRepository get _repo =>
      widget.repository ??
      IntraoralRepository(
        dio: Dio(),
        secureStorage: const FlutterSecureStorage(),
      );

  int _countFindingsForView(String viewKey) {
    return _evaluation.views[viewKey]?.findings.length ?? 0;
  }

  int get _totalTeethSegmented {
    int count = 0;
    for (final v in _evaluation.views.values) {
      count += v.toothSegmentations.length;
    }
    return count;
  }

  int get _teethWithCariesCount {
    final cariesExt = _evaluation.summary['caries_extension'];
    if (cariesExt is Map && cariesExt['teeth_with_caries_count'] != null) {
      return (cariesExt['teeth_with_caries_count'] as num).toInt();
    }
    int c = 0;
    for (final v in _evaluation.views.values) {
      for (final f in v.findings) {
        final l = f.label.toLowerCase();
        if (l == 'caries' || l == 'cavity' || l == 'crack') {
          c++;
          break;
        }
      }
    }
    return c;
  }

  Map<String, dynamic> get _cariesExtensionData {
    final raw = _evaluation.summary['caries_extension'];
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    final evaluable = _totalTeethSegmented;
    final withCaries = _teethWithCariesCount;
    if (evaluable > 0) {
      final pct = (withCaries / evaluable.toDouble()) * 100.0;
      String level = 'SIN_SOSPECHAS';
      String label = 'Sin sospechas detectadas';
      if (pct > 50) {
        level = 'ATENCION_MUY_ALTA';
        label = 'Atención muy alta';
      } else if (pct > 30) {
        level = 'ATENCION_ALTA';
        label = 'Atención alta';
      } else if (pct > 15) {
        level = 'ATENCION_MODERADA';
        label = 'Atención moderada';
      } else if (pct > 0) {
        level = 'ATENCION_BAJA';
        label = 'Atención baja';
      }
      return {
        'is_calculable': true,
        'percentage': pct,
        'teeth_evaluated_count': evaluable,
        'teeth_with_caries_count': withCaries,
        'attention_level': level,
        'attention_label': label,
        'explanation': '$withCaries de $evaluable piezas evaluables observadas con sospecha (${pct.toStringAsFixed(1)}%).',
      };
    }
    return {
      'is_calculable': false,
      'percentage': null,
      'teeth_evaluated_count': 0,
      'teeth_with_caries_count': 0,
      'attention_level': 'EVALUACION_INSUFICIENTE',
      'attention_label': 'Extensión no calculable',
      'explanation': 'No fue posible establecer de manera fiable el número de piezas evaluables. Se muestran los hallazgos preliminares detectados.',
    };
  }

  Map<String, List<IntraoralFindingModel>> get _groupedFindings {
    final groups = <String, List<IntraoralFindingModel>>{
      'posibles_caries': [],
      'placa_sarro': [],
      'inflamacion_gingival': [],
      'otras_observaciones': [],
    };
    for (final v in _evaluation.views.values) {
      for (final f in v.findings) {
        final l = f.label.toLowerCase();
        if (l == 'caries' || l == 'cavity' || l == 'crack' || l == 'caries visual') {
          groups['posibles_caries']!.add(f);
        } else if (l == 'plaque' || l == 'placa' || l == 'calculus' || l == 'cálculo' || l == 'calculo' || l == 'stain' || l == 'tinción' || l == 'tincion') {
          groups['placa_sarro']!.add(f);
        } else if (l == 'gingivitis' || l == 'ulcer' || l == 'úlcera' || l == 'ulcera') {
          groups['inflamacion_gingival']!.add(f);
        } else if (l != 'tooth' && l != 'normal') {
          groups['otras_observaciones']!.add(f);
        }
      }
    }
    return groups;
  }

  void _openDetailScreen(String viewKey) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => P018IntraoralDetailScreen(
          evaluation: _evaluation,
          repository: _repo,
          localPhotoPaths: widget.localPhotoPaths,
          initialView: viewKey,
        ),
      ),
    );
  }

  /// P-059 · Navegar a la pantalla formal de compartir evaluación
  void _openShareScreen() {
    try {
      context.push('/patient/evaluation/share', extra: {
        'evaluation': _evaluation,
        'repository': _repo,
        'localPhotoPaths': widget.localPhotoPaths,
        'origin': widget.origin,
      });
    } catch (_) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => P059ShareEvaluationScreen(
            evaluation: _evaluation,
            repository: _repo,
            localPhotoPaths: widget.localPhotoPaths,
            origin: widget.origin,
          ),
        ),
      );
    }
  }

  /// P-059 · Diálogo para compartir evaluación con la clínica
  void _showShareDialog() {
    if (_evaluation.reviewStatus == 'PENDING_REVIEW' || _evaluation.reviewStatus == 'REVIEWED') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Esta evaluación ya ha sido enviada a tu clínica odontológica.'),
          backgroundColor: AppColors.patientBluePrimary,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: !_isSending,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.send_rounded, color: AppColors.patientBluePrimary, size: 24),
              SizedBox(width: 10),
              Text('Enviar a mi Clínica', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Se remitirán tus 3 fotografías intraorales capturadas y el cribado preliminar de IA '
                'a tu odontólogo vinculado para su revisión profesional.',
                style: TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.4),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.verified_user_outlined, size: 18, color: Color(0xFF0284C7)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Tu doctor podrá confirmar hallazgos o programar una consulta.',
                        style: TextStyle(fontSize: 11, color: Color(0xFF475569)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: _isSending ? null : () => Navigator.pop(ctx),
              child: const Text('Cancelar', style: TextStyle(color: Color(0xFF64748B))),
            ),
            ElevatedButton(
              key: const Key('p059_confirm_share_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.patientBluePrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _isSending
                  ? null
                  : () async {
                      setDialogState(() => _isSending = true);
                      setState(() => _isSending = true);
                      try {
                        final ok = await _repo.shareEvaluationWithDentist(
                          _evaluation.patientId,
                          _evaluation.evaluationId,
                        );
                        if (dialogCtx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          setState(() {
                            _isSending = false;
                            if (ok) {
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
                            }
                          });
                          if (ok) {
                            _showSentSuccessDialog(); // P-060
                          } else {
                            _showSendErrorDialog(); // P-061
                          }
                        }
                      } catch (e) {
                        if (dialogCtx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          setState(() => _isSending = false);
                          _showSendErrorDialog(); // P-061
                        }
                      }
                    },
              child: _isSending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Text('Confirmar Envío'),
            ),
          ],
        ),
      ),
    );
  }

  /// P-060 · Confirmación de evaluación enviada
  void _showSentSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 28),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Evaluación Enviada',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                softWrap: true,
              ),
            ),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tus fotografías y el reporte preventivo han sido transmitidos a tu clínica.',
              style: TextStyle(fontSize: 14, color: Color(0xFF1E293B)),
            ),
            SizedBox(height: 8),
            Text(
              'Tu odontólogo se comunicará contigo mediante el chat de la aplicación.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          ],
        ),
        actions: [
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

  /// P-061 · Error de envío
  void _showSendErrorDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.error_outline_rounded, color: Color(0xFFEF4444), size: 26),
            SizedBox(width: 10),
            Text('No se pudo enviar', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          'Ocurrió un problema de conectividad al remitir la evaluación. '
          'Tus fotografías se encuentran seguras y puedes reintentar o guardar para después.',
          style: TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.35),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Guardar para después', style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            key: const Key('p061_retry_btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.patientBluePrimary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _showShareDialog();
            },
            child: const Text('Reintentar'),
          ),
        ],
      ),
    );
  }

  /// P-045 · Confirmar nueva evaluación
  void _showRetakeDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('¿Tomar nuevas fotos?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        content: const Text(
          'Tu evaluación actual se mantendrá en tu historial hasta que completes y confirmes la nueva captura.',
          style: TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.35),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar', style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            key: const Key('p045_confirm_retake_btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.patientBluePrimary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/patient/evaluation/capture-frontal');
            },
            child: const Text('Tomar nuevas fotos'),
          ),
        ],
      ),
    );
  }

  /// P-046 · Confirmar descarte («¿Salir sin guardar?»)
  void _showDiscardDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('¿Salir sin guardar?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        content: const Text(
          'Se descartarán los resultados preliminares no compartidos de esta sesión. Esta acción no se puede deshacer.',
          style: TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.35),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Seguir revisando', style: TextStyle(color: Color(0xFF64748B))),
          ),
          TextButton(
            key: const Key('p046_confirm_discard_btn'),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFEF4444)),
            onPressed: () {
              Navigator.pop(ctx);
              try {
                Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
              } catch (_) {}
              if (widget.origin == 'scans') {
                appRouter.go('/patient/dashboard?tab=1');
              } else {
                appRouter.go('/patient/dashboard');
              }
            },
            child: const Text('Descartar captura', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isPending = _evaluation.reviewStatus == 'PENDING_REVIEW';
    final isReviewed = _evaluation.reviewStatus == 'REVIEWED';

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          key: const Key('p021_back_btn'),
          icon: const Icon(Icons.arrow_back, color: Color(0xFF1E293B)),
          onPressed: _showDiscardDialog,
        ),
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Evaluación Preliminar',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
            ),
            Text(
              'Resultados de IA',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.normal),
            ),
          ],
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
            child: Text(
              isReviewed
                  ? 'Revisada'
                  : isPending
                      ? 'En Clínica'
                      : 'Cribado IA',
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
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Tarjeta Circular de Cribado Preventivo (Figma P-021)
            _buildCircularAssessmentCard(),
            const SizedBox(height: 14),

            // 2. Tarjeta «Atención Recomendada» (Ámbar / Naranja de Figma)
            _buildAttentionCard(),
            const SizedBox(height: 18),

            // 2b. Sección de Hallazgos Clínicos Agrupados (5 Modelos IA)
            _buildGroupedFindingsSection(),
            const SizedBox(height: 18),

            // 3. Sección «Vistas Capturadas» (3 Fotografías Reales)
            const Text(
              'VISTAS CAPTURADAS (3)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Color(0xFF475569),
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Toca una tarjeta para abrir el visor anatómico interactivo con zoom (P-018):',
              style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 10),
            _buildPhotoViewCard(
              viewKey: 'frontal',
              title: 'Vista Frontal',
              icon: Icons.center_focus_strong_rounded,
            ),
            const SizedBox(height: 8),
            _buildPhotoViewCard(
              viewKey: 'superior',
              title: 'Arcada Superior',
              icon: Icons.arrow_upward_rounded,
            ),
            const SizedBox(height: 8),
            _buildPhotoViewCard(
              viewKey: 'inferior',
              title: 'Arcada Inferior',
              icon: Icons.arrow_downward_rounded,
            ),
            const SizedBox(height: 24),

            // 4. Acciones Inferiores Principales
            ElevatedButton.icon(
              key: const Key('p021_send_clinic_btn'),
              icon: _isSending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded, size: 19),
              label: Text(
                isReviewed
                    ? 'Revisada por tu doctor'
                    : isPending
                        ? 'Enviada (Pendiente de confirmación)'
                        : 'Enviar a mi clínica',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: isReviewed ? const Color(0xFF16A34A) : AppColors.patientBluePrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                elevation: 1,
              ),
              onPressed: (_isSending || isReviewed) ? null : _openShareScreen,
            ),
            const SizedBox(height: 10),

            OutlinedButton.icon(
              key: const Key('p021_save_history_btn'),
              icon: const Icon(Icons.bookmark_added_outlined, size: 19),
              label: const Text('Guardar en Mi Historial', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF334155),
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Evaluación conservada en tu historial clínico para consultas futuras.'),
                    backgroundColor: AppColors.patientSuccess,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                try {
                  Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
                } catch (_) {}
                if (widget.origin == 'scans') {
                  appRouter.go('/patient/dashboard?tab=1');
                } else {
                  appRouter.go('/patient/dashboard');
                }
              },
            ),
            const SizedBox(height: 12),

            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                TextButton.icon(
                  key: const Key('p021_retake_photos_btn'),
                  icon: const Icon(Icons.camera_alt_outlined, size: 16, color: Color(0xFF0284C7)),
                  label: const Text('Volver a tomar fotos', style: TextStyle(color: Color(0xFF0284C7), fontSize: 13)),
                  onPressed: _showRetakeDialog,
                ),
                TextButton.icon(
                  key: const Key('p021_discard_btn'),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFEF4444)),
                  label: const Text('Descartar evaluación', style: TextStyle(color: Color(0xFFEF4444), fontSize: 13)),
                  onPressed: _showDiscardDialog,
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  /// Tarjeta Circular de Análisis de Extensión de Caries (Figma P-021)
  Widget _buildCircularAssessmentCard() {
    final extData = _cariesExtensionData;
    final bool isCalculable = extData['is_calculable'] == true;
    final double? pct = (extData['percentage'] as num?)?.toDouble();
    final String attentionLabel = isCalculable
        ? (extData['attention_label']?.toString() ?? 'Sin sospechas')
        : 'Extensión de caries no calculable';

    Color gaugeColor;
    if (!isCalculable) {
      gaugeColor = const Color(0xFF64748B);
    } else if (pct == null || pct == 0.0) {
      gaugeColor = const Color(0xFF10B981);
    } else if (pct <= 15.0) {
      gaugeColor = const Color(0xFF0284C7);
    } else if (pct <= 30.0) {
      gaugeColor = const Color(0xFFF59E0B);
    } else if (pct <= 50.0) {
      gaugeColor = const Color(0xFFF97316);
    } else {
      gaugeColor = const Color(0xFFEF4444);
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Anillo Circular Central
          SizedBox(
            width: 140,
            height: 140,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 140,
                  height: 140,
                  child: CircularProgressIndicator(
                    value: isCalculable && pct != null ? (pct / 100.0).clamp(0.05, 1.0) : 1.0,
                    strokeWidth: 10,
                    valueColor: AlwaysStoppedAnimation<Color>(gaugeColor),
                    backgroundColor: const Color(0xFFE2E8F0),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isCalculable && pct != null ? '${pct.toStringAsFixed(0)}%' : '--',
                      key: const Key('p021_caries_extension_value'),
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      isCalculable ? 'Extensión caries' : 'Extensión de caries\nno calculable',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'CRIBADO PREVENTIVO · EXTENSIÓN DE CARIES',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Color(0xFF334155),
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            attentionLabel,
            key: const Key('p021_attention_level_badge'),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: gaugeColor),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            extData['explanation']?.toString() ?? '',
            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          // Chips de desglose por vista
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              _buildViewCountBadge('Frontal', _countFindingsForView('frontal')),
              _buildViewCountBadge('Superior', _countFindingsForView('superior')),
              _buildViewCountBadge('Inferior', _countFindingsForView('inferior')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildViewCountBadge(String label, int count) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: $count',
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
      ),
    );
  }

  /// Tarjeta de Atención Recomendada (Ámbar de Figma P-021)
  Widget _buildAttentionCard() {
    final extData = _cariesExtensionData;
    final String attentionLabel = extData['attention_label']?.toString() ?? 'Atención requerida';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, color: Color(0xFFD97706), size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Atención Recomendada',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF92400E),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFDE68A),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        attentionLabel,
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${extData['explanation'] ?? ''} '
                  'Esta métrica orientativa de cribado preliminar (NO VALIDADA CLÍNICAMENTE) no sustituye la consulta con un cirujano dentista.',
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFFB45309), height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Sección de Hallazgos Clínicos Agrupados (5 Modelos IA)
  Widget _buildGroupedFindingsSection() {
    final groups = _groupedFindings;
    final caries = groups['posibles_caries'] ?? [];
    final placa = groups['placa_sarro'] ?? [];
    final gingival = groups['inflamacion_gingival'] ?? [];
    final otras = groups['otras_observaciones'] ?? [];

    final hasAnyFindings = caries.isNotEmpty || placa.isNotEmpty || gingival.isNotEmpty || otras.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'HALLAZGOS AGRUPADOS (5 MODELOS IA)',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: Color(0xFF475569),
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 8),
        if (!hasAnyFindings)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    color: Color(0xFFDCFCE7),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check_rounded, color: Color(0xFF16A34A), size: 28),
                ),
                const SizedBox(height: 12),
                const Text(
                  'No se identificaron hallazgos localizados en las fotografías analizadas',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Los modelos de IA de cribado no detectaron caries evidentes, sarro, placa ni lesiones activas en las imágenes proporcionadas. Mantén tus revisiones periódicas con tu odontólogo.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.4),
                ),
              ],
            ),
          )
        else ...[
          if (caries.isNotEmpty) ...[
            _buildFindingGroupCard(
              title: 'Posibles Caries',
              count: caries.length,
              icon: Icons.coronavirus_outlined,
              color: const Color(0xFFEF4444),
              bgColor: const Color(0xFFFEF2F2),
              borderColor: const Color(0xFFFECACA),
              findings: caries,
            ),
            const SizedBox(height: 8),
          ],
          if (placa.isNotEmpty) ...[
            _buildFindingGroupCard(
              title: 'Placa / Sarro',
              count: placa.length,
              icon: Icons.bubble_chart_outlined,
              color: const Color(0xFFF59E0B),
              bgColor: const Color(0xFFFFFBEB),
              borderColor: const Color(0xFFFDE68A),
              findings: placa,
            ),
            const SizedBox(height: 8),
          ],
          if (gingival.isNotEmpty) ...[
            _buildFindingGroupCard(
              title: 'Posible Inflamación Gingival',
              count: gingival.length,
              icon: Icons.health_and_safety_outlined,
              color: const Color(0xFFEC4899),
              bgColor: const Color(0xFFFDF2F8),
              borderColor: const Color(0xFFFBCFE8),
              findings: gingival,
            ),
            const SizedBox(height: 8),
          ],
          if (otras.isNotEmpty) ...[
            _buildFindingGroupCard(
              title: 'Otras Observaciones',
              count: otras.length,
              icon: Icons.visibility_outlined,
              color: const Color(0xFF0284C7),
              bgColor: const Color(0xFFF0F9FF),
              borderColor: const Color(0xFFBAE6FD),
              findings: otras,
            ),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }

  Widget _buildFindingGroupCard({
    required String title,
    required int count,
    required IconData icon,
    required Color color,
    required Color bgColor,
    required Color borderColor,
    required List<IntraoralFindingModel> findings,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            '$count',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
          ),
        ),
        children: findings.isEmpty
            ? [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Sin detecciones en este grupo.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                  ),
                ),
              ]
            : findings.map((f) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          f.labelEs.isNotEmpty ? f.labelEs : f.label,
                          style: const TextStyle(fontSize: 12.5, color: Color(0xFF1E293B)),
                        ),
                      ),
                      Text(
                        '${(f.confidence * 100).toStringAsFixed(0)}% conf.',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                );
              }).toList(),
      ),
    );
  }

  /// Tarjeta individual para cada una de las 3 fotografías capturadas
  Widget _buildPhotoViewCard({
    required String viewKey,
    required String title,
    required IconData icon,
  }) {
    final localPath = widget.localPhotoPaths?[viewKey];
    final viewResult = _evaluation.views[viewKey];
    final imageUrl = viewResult?.imageUrl ?? '';
    final fullUrl = ApiConfig.fullMediaUrl(imageUrl);
    final count = viewResult?.findings.length ?? 0;

    Widget thumbnailWidget;
    if (localPath != null && File(localPath).existsSync()) {
      thumbnailWidget = ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.file(
          File(localPath),
          width: 58,
          height: 58,
          fit: BoxFit.contain,
        ),
      );
    } else if (imageUrl.isNotEmpty && !imageUrl.contains('mock')) {
      thumbnailWidget = ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          fullUrl,
          headers: buildMediaAuthHeaders(fullUrl),
          width: 58,
          height: 58,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => _buildPlaceholderThumbnail(icon),
        ),
      );
    } else {
      thumbnailWidget = _buildPlaceholderThumbnail(icon);
    }

    return InkWell(
      key: Key('p021_view_card_$viewKey'),
      onTap: () => _openDetailScreen(viewKey),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          children: [
            thumbnailWidget,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 16, color: AppColors.patientBluePrimary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                          softWrap: true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Analizada (IA)',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
                        ),
                      ),
                      Text(
                        count == 0 ? 'Sin hallazgos' : '$count hallazgo(s)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: count == 0 ? const Color(0xFF64748B) : const Color(0xFFD97706),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholderThumbnail(IconData icon) {
    return Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(
        child: Icon(icon, color: Colors.white70, size: 26),
      ),
    );
  }
}

