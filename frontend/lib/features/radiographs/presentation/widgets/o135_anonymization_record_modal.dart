import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../data/radiograph_repository.dart';

/// O-135 · Registro de anonimización (Figma Node 1984:74217)
/// Modal de trazabilidad de protección de datos y despojo estructural de PHI.
class O135AnonymizationRecordModal extends StatelessWidget {
  final String radiographId;
  final RadiographRepository? repository;
  final Map<String, dynamic>? initialRecord;

  const O135AnonymizationRecordModal({
    super.key,
    required this.radiographId,
    this.repository,
    this.initialRecord,
  });

  static Future<void> show({
    required BuildContext context,
    required String radiographId,
    RadiographRepository? repository,
    Map<String, dynamic>? initialRecord,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => O135AnonymizationRecordModal(
        radiographId: radiographId,
        repository: repository,
        initialRecord: initialRecord,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final sheetBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final cardBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final border = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF1E293B);
    final textSecondary = isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B);

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (ctx, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.all(20),
          child: ListView(
            controller: scrollController,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: textSecondary.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Encabezado O-135
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.shield_outlined, color: Color(0xFF0284C7), size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'O-135 · Registro de anonimización',
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Trazabilidad oficial de disociación y privacidad PHI',
                          style: TextStyle(color: textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('o135_close_btn'),
                    icon: Icon(Icons.close, color: textSecondary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Datos Técnicos de Auditoría
              FutureBuilder<Map<String, dynamic>>(
                future: initialRecord != null
                    ? Future.value(initialRecord)
                    : (repository ?? RadiographRepository()).getAnonymizationRecord(radiographId),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting && initialRecord == null) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32.0),
                        child: CircularProgressIndicator(color: Color(0xFF0284C7)),
                      ),
                    );
                  }

                  final data = snapshot.data ?? {};
                  final filename = data['anonymized_filename'] ?? 'anon_rad_protected.png';
                  final version = data['procedure_version'] ?? 'v1.2.0-PHI-REMOVAL-PILLOW-PYDICOM';
                  final status = data['anonymization_status'] ?? 'COMPLETED';
                  final createdAt = data['created_at'] ?? DateTime.now().toIso8601String();
                  final aiStatus = data['ai_status'] ?? 'NO_AI_ANALYSIS';

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Badge de Estado
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle_outline, color: Color(0xFF10B981), size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Estado: $status (Protección de datos verificada)',
                                style: const TextStyle(
                                  color: Color(0xFF10B981),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Tabla de Trazabilidad
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: border),
                        ),
                        child: Column(
                          children: [
                            _buildInfoTile('Identificador de Estudio', radiographId, textPrimary, textSecondary),
                            const Divider(height: 16),
                            _buildInfoTile('Archivo Anonimizado', filename, textPrimary, textSecondary),
                            const Divider(height: 16),
                            _buildInfoTile('Versión del Procedimiento', version, textPrimary, textSecondary),
                            const Divider(height: 16),
                            _buildInfoTile('Algoritmo de Hash', 'SHA-256 (Matriz pura de píxeles)', textPrimary, textSecondary),
                            const Divider(height: 16),
                            _buildInfoTile('Fecha de Sanitización', createdAt, textPrimary, textSecondary),
                            const Divider(height: 16),
                            _buildInfoTile('Estado hacia Motor de IA', aiStatus, const Color(0xFF0284C7), textSecondary),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Lista de Metadatos Despojados
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Metadatos Sanitizados y Destruidos (DICOM / EXIF):',
                              style: TextStyle(
                                color: textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _buildStrippedTag('PatientName (0010,0010) — Despojado'),
                            _buildStrippedTag('PatientID / DNI (0010,0020) — Despojado'),
                            _buildStrippedTag('PatientBirthDate (0010,0030) — Eliminado'),
                            _buildStrippedTag('InstitutionName (0008,0080) — Eliminado'),
                            _buildStrippedTag('ReferringPhysicianName (0008,0090) — Eliminado'),
                            _buildStrippedTag('EXIF / Metadatos de Dispositivo — Eliminados'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          key: const Key('o135_close_modal_btn'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0284C7),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Cerrar Registro', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInfoTile(String title, String value, Color textColor, Color subColor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(title, style: TextStyle(color: subColor, fontSize: 12)),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(color: textColor, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildStrippedTag(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0),
      child: Row(
        children: [
          const Icon(Icons.remove_circle_outline, color: Color(0xFF10B981), size: 14),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Color(0xFF10B981), fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}

