import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/utils/invitation_card_generator.dart';

/// Pantalla Oficial de Historial de Invitaciones (O-092 · Figma Node ID: 1984:53114)
/// Presenta la trazabilidad completa de códigos emitidos, soporte de resaltado y
/// despliegue automático del share sheet cuando proviene del botón "Compartir Invitación" de O-090.
class O092InvitationsHistoryScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? extraParams;

  const O092InvitationsHistoryScreen({
    super.key,
    this.extraParams,
  });

  @override
  ConsumerState<O092InvitationsHistoryScreen> createState() =>
      _O092InvitationsHistoryScreenState();
}

class _O092InvitationsHistoryScreenState
    extends ConsumerState<O092InvitationsHistoryScreen> {
  bool _hasTriggeredAutoShare = false;
  bool _isGeneratingNew = false;
  String? _highlightedCode;

  @override
  void initState() {
    super.initState();
    final extra = widget.extraParams;
    if (extra != null) {
      final inv = extra['invitation'] as Map<String, dynamic>?;
      if (inv != null) {
        _highlightedCode = inv['code']?.toString();
      }
    }

    Future.microtask(() {
      ref.read(patientsControllerProvider.notifier).loadHistory();
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndTriggerAutoShare();
    });
  }

  void _checkAndTriggerAutoShare() {
    if (_hasTriggeredAutoShare) return;
    final extra = widget.extraParams;
    if (extra != null && extra['autoShare'] == true) {
      _hasTriggeredAutoShare = true;
      final inv = extra['invitation'] as Map<String, dynamic>?;
      final code = inv?['code']?.toString() ?? 'INV';
      final clinicName = inv?['clinic_name']?.toString() ?? 'DentiScan Clínica Odontológica';
      final filePath = extra['cardFilePath']?.toString();

      if (filePath != null && filePath.isNotEmpty) {
        InvitationCardGenerator.shareInvitationCard(
          context: context,
          filePath: filePath,
          code: code,
          clinicName: clinicName,
        );
      } else if (inv != null) {
        // Generar archivo al vuelo si no se suministró la ruta previa
        final qrPayload = inv['qr_payload']?.toString().isNotEmpty == true
            ? inv['qr_payload'].toString()
            : 'dentiscan://invite/$code';
        InvitationCardGenerator.generateCardBytes(
          clinicName: clinicName,
          code: code,
          qrPayload: qrPayload,
          patientName: inv['patient_name']?.toString(),
        ).then((bytes) {
          return InvitationCardGenerator.saveCardToTempFile(bytes, code);
        }).then((newPath) {
          if (mounted) {
            InvitationCardGenerator.shareInvitationCard(
              context: context,
              filePath: newPath,
              code: code,
              clinicName: clinicName,
            );
          }
        }).catchError((_) {});
      }
    }
  }

  Future<void> _handleCreateNewCode() async {
    if (_isGeneratingNew) return;
    setState(() => _isGeneratingNew = true);
    try {
      final success = await ref
          .read(patientsControllerProvider.notifier)
          .createIndividualInvitation(null);
      if (success && mounted) {
        final newInv = ref.read(patientsControllerProvider).latestIndividualInvitation;
        context.push('/patients/new-invite', extra: {'invitation': newInv});
      }
    } finally {
      if (mounted) setState(() => _isGeneratingNew = false);
    }
  }

  String _formatDate(dynamic dateVal) {
    if (dateVal == null) return '';
    try {
      final dt = DateTime.parse(dateVal.toString()).toLocal();
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} '
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return dateVal.toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(patientsControllerProvider);
    final history = state.invitationsHistory;

    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.lightBg;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        title: Text(
          'Historial de invitaciones',
          style: TextStyle(
            color: textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: cardBg,
        elevation: 0,
        iconTheme: IconThemeData(color: textPrimary),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/patients');
            }
          },
        ),
        actions: [
          IconButton(
            key: const Key('history_new_code_appbar_button'),
            icon: _isGeneratingNew
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.add, color: AppColors.primaryBlue),
            tooltip: 'Nuevo código',
            onPressed: _isGeneratingNew ? null : _handleCreateNewCode,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Cabecera de sección Figma: "Trazabilidad de códigos emitidos"
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.history_edu_outlined, size: 20, color: AppColors.primaryBlue),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Trazabilidad de códigos emitidos',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Registro cronológico de códigos de vinculación, estados y canjes clínicos.',
                    style: TextStyle(
                      fontSize: 12,
                      color: textSecondary,
                    ),
                  ),
                ],
              ),
            ),

            // Lista con RefreshIndicator
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => ref.read(patientsControllerProvider.notifier).loadHistory(),
                child: history.isEmpty
                    ? _buildEmptyState(isDark, textPrimary, textSecondary)
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                        itemCount: history.length,
                        separatorBuilder: (_, index) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final item = history[index];
                          final code = item['code']?.toString() ?? '';
                          final isHighlighted = _highlightedCode != null && _highlightedCode == code;
                          return _buildInvitationCard(
                            item: item,
                            isHighlighted: isHighlighted,
                            isDark: isDark,
                            cardBg: cardBg,
                            surfaceBorder: surfaceBorder,
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                          );
                        },
                      ),
              ),
            ),

            // Botones inferiores de Navegación y Acción
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border(top: BorderSide(color: surfaceBorder)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      key: const Key('history_bottom_new_code_button'),
                      onPressed: _isGeneratingNew ? null : _handleCreateNewCode,
                      icon: _isGeneratingNew
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.add_circle_outline, size: 18, color: Colors.white),
                      label: const Text(
                        'Nuevo código',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBlue,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        elevation: 0,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 42,
                    child: OutlinedButton.icon(
                      key: const Key('history_back_to_patients_button'),
                      onPressed: () => context.go('/patients'),
                      icon: const Icon(Icons.arrow_back, size: 16),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textPrimary,
                        side: BorderSide(color: surfaceBorder),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      label: const Text(
                        'Volver a pacientes',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark, Color textPrimary, Color textSecondary) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E2D42) : AppColors.primaryBlueLight,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.mark_email_read_outlined,
                color: AppColors.primaryBlue,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Sin invitaciones registradas',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Genera una nueva invitación individual para que tus pacientes se vinculen.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _handleCreateNewCode,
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

  Widget _buildInvitationCard({
    required Map<String, dynamic> item,
    required bool isHighlighted,
    required bool isDark,
    required Color cardBg,
    required Color surfaceBorder,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final type = item['type']?.toString().toUpperCase() ?? 'INDIVIDUAL';
    final isShared = type == 'SHARED' || type == 'SHARED_CLINIC';
    final code = item['code']?.toString() ?? '';
    final patientName = item['patient_name']?.toString();
    final status = item['status']?.toString().toUpperCase() ?? 'ACTIVE';
    final createdAt = _formatDate(item['created_at']);
    final usedCount = item['used_count'] ?? 0;
    final maxUses = item['max_uses'] ?? 1;

    Color badgeBg;
    Color badgeColor;
    String badgeText;
    bool isUsed = status == 'USED';
    bool isActive = status == 'ACTIVE';

    switch (status) {
      case 'ACTIVE':
        badgeBg = isDark ? const Color(0xFF0F2E22) : AppColors.successGreenLight;
        badgeColor = isDark ? const Color(0xFF34D399) : AppColors.tealSuccess;
        badgeText = 'DISPONIBLE';
        break;
      case 'USED':
        badgeBg = isDark ? const Color(0xFF1E3A5F) : AppColors.primaryBlueLight;
        badgeColor = isDark ? const Color(0xFF60A5FA) : AppColors.primaryBlue;
        badgeText = 'UTILIZADO';
        break;
      case 'EXHAUSTED':
        badgeBg = isDark ? const Color(0xFF2E2211) : AppColors.warningAmberLight;
        badgeColor = isDark ? const Color(0xFFFBBF24) : AppColors.warningAmberDark;
        badgeText = 'AGOTADO';
        break;
      case 'EXPIRED':
      default:
        badgeBg = isDark ? const Color(0xFF2D1515) : AppColors.errorRedLight;
        badgeColor = isDark ? const Color(0xFFF87171) : AppColors.errorRedDark;
        badgeText = 'VENCIDO';
        break;
    }

    return InkWell(
      key: Key('invitation_card_$code'),
      borderRadius: BorderRadius.circular(16),
      onTap: () {
        if (isUsed) {
          // Si el código ya fue utilizado, abrir O-091
          context.push('/patients/qr', extra: {'invitation': item});
        } else if (isActive && !isShared) {
          // Si el código está disponible, abrir O-090 para ver el QR sin regenerar
          ref.read(patientsControllerProvider.notifier).setLatestIndividualInvitation(item);
          context.push('/patients/invite', extra: {'invitation': item});
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isHighlighted
              ? (isDark ? const Color(0xFF1E2D42) : const Color(0xFFEFF6FF))
              : cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isHighlighted
                ? AppColors.primaryBlue
                : surfaceBorder,
            width: isHighlighted ? 2.0 : 1.0,
          ),
          boxShadow: isHighlighted
              ? [
                  BoxShadow(
                    color: AppColors.primaryBlue.withValues(alpha: 0.2),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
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
                      size: 16,
                      color: AppColors.primaryBlue,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isShared ? 'Permanente Clínica' : 'Invitación Individual',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: textSecondary,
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
            const SizedBox(height: 8),

            // Código
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  code,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                    color: textPrimary,
                    fontFamily: 'monospace',
                    decoration: isUsed ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (isUsed)
                  const Row(
                    children: [
                      Text(
                        'Ver detalle',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.primaryBlue,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Icon(Icons.chevron_right, size: 16, color: AppColors.primaryBlue),
                    ],
                  )
                else if (isActive && !isShared)
                  const Row(
                    children: [
                      Text(
                        'Ver QR',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.tealSuccess,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Icon(Icons.chevron_right, size: 16, color: AppColors.tealSuccess),
                    ],
                  ),
              ],
            ),

            if (patientName != null && patientName.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Paciente: $patientName',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: textPrimary,
                ),
              ),
            ],

            const SizedBox(height: 6),
            Row(
              children: [
                if (createdAt.isNotEmpty)
                  Expanded(
                    child: Text(
                      'Emitido: $createdAt',
                      style: TextStyle(
                        fontSize: 11,
                        color: textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                const SizedBox(width: 8),
                Text(
                  isShared
                      ? 'Usos: $usedCount / $maxUses'
                      : (isUsed ? 'Canjeado por paciente' : 'Uso único (48h)'),
                  style: TextStyle(
                    fontSize: 11,
                    color: isUsed ? AppColors.primaryBlue : textSecondary,
                    fontWeight: isUsed ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
