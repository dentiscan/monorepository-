import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';

/// Pantalla de Historial de Invitaciones (O-092 · 1984:53114)
class O092InvitationsHistoryScreen extends ConsumerStatefulWidget {
  const O092InvitationsHistoryScreen({super.key});

  @override
  ConsumerState<O092InvitationsHistoryScreen> createState() =>
      _O092InvitationsHistoryScreenState();
}

class _O092InvitationsHistoryScreenState
    extends ConsumerState<O092InvitationsHistoryScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(patientsControllerProvider.notifier).loadHistory();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(patientsControllerProvider);
    final history = state.invitationsHistory;

    return Scaffold(
      backgroundColor: AppColors.lightBg,
      appBar: AppBar(
        title: const Text(
          'Historial de Invitaciones',
          style: TextStyle(
            color: AppColors.lightTextPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.lightTextPrimary),
        actions: [
          IconButton(
            icon: const Icon(Icons.add, color: AppColors.primaryBlue),
            tooltip: 'Nueva invitación',
            onPressed: () => context.push('/patients/invite'),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(patientsControllerProvider.notifier).loadHistory(),
          child: history.isEmpty
              ? _buildEmptyState()
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: history.length,
                  separatorBuilder: (_, index) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = history[index];
                    return _buildInvitationCard(item);
                  },
                ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: AppColors.primaryBlueLight,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.mark_email_read_outlined,
                color: AppColors.primaryBlue,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Sin invitaciones registradas',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.lightTextPrimary,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Genera una invitación individual para que tus pacientes se vinculen a tu clínica.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: AppColors.lightTextSecondary,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => context.push('/patients/invite'),
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text('Generar Invitación', style: TextStyle(color: Colors.white)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInvitationCard(Map<String, dynamic> item) {
    final type = item['type']?.toString() ?? 'INDIVIDUAL';
    final isShared = type == 'SHARED_CLINIC';
    final code = item['code']?.toString() ?? '';
    final patientName = item['patient_name']?.toString();
    final status = item['status']?.toString().toUpperCase() ?? 'ACTIVE';
    final usedCount = item['used_count'] ?? 0;
    final maxUses = item['max_uses'] ?? 1;

    Color badgeBg;
    Color badgeColor;
    String badgeText;

    switch (status) {
      case 'ACTIVE':
        badgeBg = AppColors.successGreenLight;
        badgeColor = AppColors.tealSuccess;
        badgeText = 'ACTIVA';
        break;
      case 'USED':
        badgeBg = AppColors.primaryBlueLight;
        badgeColor = AppColors.primaryBlue;
        badgeText = 'UTILIZADA';
        break;
      case 'EXHAUSTED':
        badgeBg = AppColors.warningAmberLight;
        badgeColor = AppColors.warningAmberDark;
        badgeText = 'AGOTADA';
        break;
      case 'EXPIRED':
      default:
        badgeBg = AppColors.errorRedLight;
        badgeColor = AppColors.errorRedDark;
        badgeText = 'VENCIDA';
        break;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.lightBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    isShared ? Icons.business : Icons.person_outline,
                    size: 18,
                    color: AppColors.primaryBlue,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isShared ? 'Código de Clínica (Permanente)' : 'Invitación Individual',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.lightTextSecondary,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            code,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
              color: AppColors.lightTextPrimary,
            ),
          ),
          if (patientName != null && patientName.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Paciente: $patientName',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.lightTextPrimary,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isShared
                    ? 'Usos: $usedCount / $maxUses vinculaciones'
                    : 'Uso único (48 horas)',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.lightTextSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
