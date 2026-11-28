import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../data/intraoral_repository.dart';
import 'p071_synced_screen.dart';

/// P-047 · Guardado Local sin Conexión
/// Figma Node: 1984:1750
/// Muestra confirmación de almacenamiento seguro en dispositivo privado ante falta de red.
/// Permite reintentar la sincronización cuando regrese la conexión.
class P047LocalSavedScreen extends StatefulWidget {
  final IntraoralEvaluationModel evaluation;
  final IntraoralRepository repository;
  final Map<String, dynamic>? localPhotoPaths;
  final String origin;

  const P047LocalSavedScreen({
    super.key,
    required this.evaluation,
    required this.repository,
    this.localPhotoPaths,
    this.origin = 'scans',
  });

  @override
  State<P047LocalSavedScreen> createState() => _P047LocalSavedScreenState();
}

class _P047LocalSavedScreenState extends State<P047LocalSavedScreen> {
  bool _isSyncing = false;

  Future<void> _handleSyncNow() async {
    setState(() => _isSyncing = true);
    try {
      final ok = await widget.repository.shareEvaluationWithDentist(
        widget.evaluation.patientId,
        widget.evaluation.evaluationId,
      );
      if (mounted) {
        setState(() => _isSyncing = false);
        if (ok) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => P071SyncedScreen(
                evaluation: widget.evaluation,
                repository: widget.repository,
                localPhotoPaths: widget.localPhotoPaths,
                origin: widget.origin,
              ),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Aún no hay conexión disponible. Se mantendrá guardado localmente.'),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSyncing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Aún no hay conexión disponible. Se mantendrá guardado localmente.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Guardado Local', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Color(0xFF1E293B)),
          onPressed: () {
            if (widget.origin == 'scans') {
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
                  color: const Color(0xFFEFF6FF),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFBFDBFE), width: 3),
                ),
                child: const Icon(
                  Icons.cloud_off_rounded,
                  color: AppColors.patientBluePrimary,
                  size: 46,
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Evaluación Guardada en tu Dispositivo',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Tus 3 fotografías intraorales y resultados de IA están guardados de forma segura en tu almacenamiento privado.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Color(0xFF475569),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.lock_outline_rounded, color: Color(0xFF0284C7), size: 22),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Cuando recuperes la conexión a Internet, podrás sincronizar la evaluación con tu clínica odontológica.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF334155), height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            ElevatedButton.icon(
              key: const Key('p047_sync_now_btn'),
              icon: _isSyncing
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.sync_rounded, size: 20),
              label: Text(_isSyncing ? 'Sincronizando...' : 'Sincronizar ahora'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.patientBluePrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              onPressed: _isSyncing ? null : _handleSyncNow,
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              key: const Key('p047_go_home_btn'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF334155),
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () {
                if (widget.origin == 'scans') {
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

