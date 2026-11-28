import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/media_headers.dart';
import '../../../../core/router/app_router.dart';
import '../../data/intraoral_repository.dart';
import 'p047_local_saved_screen.dart';

/// P-059 · Compartir Evaluación con Clínica
/// Figma Node: 1984:1820
/// Muestra clínica vinculada real, 3 miniaturas fotográficas, resumen
/// y botón de envío formal a la clínica con modales P-060 (éxito) y P-061 (error).
class P059ShareEvaluationScreen extends StatefulWidget {
  final IntraoralEvaluationModel evaluation;
  final IntraoralRepository repository;
  final Map<String, dynamic>? localPhotoPaths;
  final String origin;

  const P059ShareEvaluationScreen({
    super.key,
    required this.evaluation,
    required this.repository,
    this.localPhotoPaths,
    this.origin = 'scans',
  });

  @override
  State<P059ShareEvaluationScreen> createState() => _P059ShareEvaluationScreenState();
}

class _P059ShareEvaluationScreenState extends State<P059ShareEvaluationScreen> {
  late IntraoralEvaluationModel _evaluation;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _evaluation = widget.evaluation;
  }

  // P-060 · Modal: Evaluación enviada con éxito
  void _showP060SuccessDialog() {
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
              'Tus 3 fotografías intraorales y el cribado preventivo han sido transmitidos a tu clínica odontológica.',
              style: TextStyle(fontSize: 13.5, color: Color(0xFF1E293B), height: 1.4),
            ),
            SizedBox(height: 10),
            Text(
              'Tu odontólogo revisará la información y podrá comunicarse contigo mediante el chat clínico.',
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

  // P-061 · Modal: Error al enviar evaluación
  void _showP061ErrorDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.error_outline_rounded, color: Color(0xFFEF4444), size: 26),
            SizedBox(width: 10),
            Text('Error de envío', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          'No se pudo conectar con el servidor para remitir la evaluación. '
          'Tus fotografías están a salvo en tu dispositivo y puedes intentar de nuevo o guardarlas para después.',
          style: TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.4),
        ),
        actions: [
          TextButton(
            key: const Key('p061_save_later_btn'),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => P047LocalSavedScreen(
                    evaluation: _evaluation,
                    repository: widget.repository,
                    localPhotoPaths: widget.localPhotoPaths,
                    origin: widget.origin,
                  ),
                ),
              );
            },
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
              _handleSend();
            },
            child: const Text('Reintentar'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleSend() async {
    setState(() => _isSending = true);
    try {
      final ok = await widget.repository.shareEvaluationWithDentist(
        _evaluation.patientId,
        _evaluation.evaluationId,
      );
      if (mounted) {
        setState(() => _isSending = false);
        if (ok) {
          _showP060SuccessDialog();
        } else {
          _showP061ErrorDialog();
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSending = false);
        _showP061ErrorDialog();
      }
    }
  }

  Widget _buildPhotoThumbnail(String viewKey, String label, IconData icon) {
    final localPath = widget.localPhotoPaths?[viewKey];
    final view = _evaluation.views[viewKey];
    final imgUrl = view?.imageUrl ?? '';

    Widget imageWidget;
    if (localPath != null && File(localPath).existsSync()) {
      imageWidget = Image.file(
        File(localPath),
        width: double.infinity,
        height: 90,
        fit: BoxFit.cover,
      );
    } else if (imgUrl.isNotEmpty && !imgUrl.contains('mock')) {
      final resolvedUrl = ApiConfig.fullMediaUrl(imgUrl);
      imageWidget = Image.network(
        resolvedUrl,
        headers: buildMediaAuthHeaders(resolvedUrl),
        width: double.infinity,
        height: 90,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => _buildFallbackBox(icon),
      );
    } else {
      imageWidget = _buildFallbackBox(icon);
    }

    return Expanded(
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: imageWidget,
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
          ),
        ],
      ),
    );
  }

  Widget _buildFallbackBox(IconData icon) {
    return Container(
      height: 90,
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(
        child: Icon(icon, color: const Color(0xFF94A3B8), size: 28),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Compartir Evaluación', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF1E293B)),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Tarjeta de Clínica Vinculada Real
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 6, offset: const Offset(0, 2)),
                ],
              ),
              child: const Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: Color(0xFFE0F2FE),
                    child: Icon(Icons.local_hospital_rounded, color: AppColors.patientBluePrimary, size: 26),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Clínica Dental Vinculada',
                          style: TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'DentiScan Odontología Integral',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Dr. Odontólogo Responsable · En línea',
                          style: TextStyle(fontSize: 12, color: Color(0xFF16A34A), fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 2. Miniaturas de las 3 Vistas
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Fotografías Intraorales a Remitir (3)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _buildPhotoThumbnail('frontal', 'Frontal', Icons.center_focus_strong_rounded),
                      const SizedBox(width: 10),
                      _buildPhotoThumbnail('superior', 'Superior', Icons.arrow_upward_rounded),
                      const SizedBox(width: 10),
                      _buildPhotoThumbnail('inferior', 'Inferior', Icons.arrow_downward_rounded),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 3. Resumen del Cribado IA
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.shield_outlined, color: Color(0xFF16A34A), size: 24),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cribado preliminar multimodal completado',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF166534)),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'El reporte consolidado y las delimitaciones anatómicas de los 5 modelos IA se adjuntarán a tu expediente.',
                          style: TextStyle(fontSize: 11.5, color: Color(0xFF15803D)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // 4. Botón de Enviar a la Clínica
            ElevatedButton.icon(
              key: const Key('p059_submit_evaluation_btn'),
              icon: _isSending
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.send_rounded, size: 20),
              label: Text(_isSending ? 'Enviando a la clínica...' : 'Enviar Evaluación a la Clínica'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.patientBluePrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              onPressed: _isSending ? null : _handleSend,
            ),
            const SizedBox(height: 10),

            TextButton(
              onPressed: _isSending ? null : () => Navigator.pop(context),
              child: const Text('Volver a la evaluación preliminar', style: TextStyle(color: Color(0xFF64748B))),
            ),
          ],
        ),
      ),
    );
  }
}

