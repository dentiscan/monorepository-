import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../data/intraoral_repository.dart';
import 'p018_intraoral_detail_screen.dart';
import 'p059_share_evaluation_screen.dart';

/// P-071 · Evaluación Sincronizada
/// Figma Node: 1984:1890
/// Muestra confirmación de que la evaluación ha sido sincronizada exitosamente con la nube.
/// Ofrece opciones inmediatas de «Ver evaluación» (P-018) o «Enviar a clínica» (P-059).
class P071SyncedScreen extends StatelessWidget {
  final IntraoralEvaluationModel evaluation;
  final IntraoralRepository repository;
  final Map<String, dynamic>? localPhotoPaths;
  final String origin;

  const P071SyncedScreen({
    super.key,
    required this.evaluation,
    required this.repository,
    this.localPhotoPaths,
    this.origin = 'scans',
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Evaluación Sincronizada', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Color(0xFF1E293B)),
          onPressed: () {
            if (origin == 'scans') {
              context.go('/patient/dashboard?tab=1');
            } else {
              context.go('/patient/dashboard');
            }
          },
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Spacer(),
            Center(
              child: Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF86EFAC), width: 3),
                ),
                child: const Icon(
                  Icons.cloud_done_rounded,
                  color: Color(0xFF16A34A),
                  size: 48,
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              '¡Evaluación Sincronizada con Éxito!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Tus 3 fotografías intraorales y el cribado de los 5 modelos de IA están actualizados en tu expediente digital.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Color(0xFF475569),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.check_circle_outline_rounded, color: Color(0xFF16A34A), size: 22),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Tus datos están listos para ser compartidos con tu clínica o consultados en el visor anatómico interactivo.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF334155), height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            ElevatedButton.icon(
              key: const Key('p071_view_eval_btn'),
              icon: const Icon(Icons.remove_red_eye_outlined, size: 20),
              label: const Text('Ver evaluación interactiva (P-018)'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.patientBluePrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => P018IntraoralDetailScreen(
                      evaluation: evaluation,
                      repository: repository,
                      localPhotoPaths: localPhotoPaths,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              key: const Key('p071_send_clinic_btn'),
              icon: const Icon(Icons.send_rounded, size: 20),
              label: const Text('Enviar a mi clínica (P-059)'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => P059ShareEvaluationScreen(
                      evaluation: evaluation,
                      repository: repository,
                      localPhotoPaths: localPhotoPaths,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              key: const Key('p071_go_home_btn'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF334155),
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () {
                if (origin == 'scans') {
                  context.go('/patient/dashboard?tab=1');
                } else {
                  context.go('/patient/dashboard');
                }
              },
              child: const Text('Volver al inicio', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

