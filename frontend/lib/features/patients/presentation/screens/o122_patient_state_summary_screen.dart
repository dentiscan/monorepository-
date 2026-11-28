import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../data/patient_record_repository.dart';

/// Pantalla Oficial O-122: Resumen del Estado del Paciente
/// Cumple con las especificaciones y diseño de Figma (Node ID: 1984:53142 / O-122 · Robert Fox 5)
class O122PatientStateSummaryScreen extends StatefulWidget {
  final String patientId;
  final PatientRecordRepository? repository;

  const O122PatientStateSummaryScreen({
    super.key,
    required this.patientId,
    this.repository,
  });

  @override
  State<O122PatientStateSummaryScreen> createState() =>
      _O122PatientStateSummaryScreenState();
}

class _O122PatientStateSummaryScreenState
    extends State<O122PatientStateSummaryScreen> {
  late final PatientRecordRepository _repository;
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _profile;
  List<dynamic> _radiographs = [];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? PatientRecordRepository();
    _loadSummaryData();
  }

  Future<void> _loadSummaryData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _repository.getPatientProfile(widget.patientId),
        _repository.getPatientRadiographs(widget.patientId),
      ]);

      if (mounted) {
        setState(() {
          _profile = results[0] as Map<String, dynamic>;
          _radiographs = results[1] as List<dynamic>;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  String _formatDate(dynamic dateVal) {
    if (dateVal == null) return 'Sin cita';
    try {
      final d = DateTime.parse(dateVal.toString());
      const months = [
        'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
        'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'
      ];
      final hour = d.hour.toString().padLeft(2, '0');
      final min = d.minute.toString().padLeft(2, '0');
      return '${d.day} ${months[d.month - 1]} ${d.year} - $hour:$min';
    } catch (_) {
      return dateVal.toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bg = isDark ? AppColors.figmaDarkBg : AppColors.lightBg;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;
    const primaryColor = AppColors.primaryBlue;

    if (_isLoading) {
      return Scaffold(
        backgroundColor: bg,
        body: const Center(
          child: CircularProgressIndicator(color: primaryColor),
        ),
      );
    }

    if (_errorMessage != null || _profile == null) {
      return Scaffold(
        backgroundColor: bg,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline_rounded, size: 54, color: AppColors.errorRed),
                const SizedBox(height: 16),
                Text(
                  _errorMessage ?? 'No fue posible cargar el estado del paciente.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: textPrimary),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _loadSummaryData,
                  style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
                  child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => context.canPop() ? context.pop() : context.go('/patients'),
                  child: const Text('Volver al directorio'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final p = _profile!;
    final fullName = p['full_name']?.toString() ?? 'Sin nombre';
    final currentBalance = (p['current_balance'] as num?)?.toDouble() ?? 0.0;
    final nextAppointment = p['next_appointment_date'];
    final recentEvents = (p['recent_events'] as List<dynamic>?) ?? [];
    final hasRadiographs = _radiographs.isNotEmpty;

    final caseNumber = widget.patientId.length >= 4
        ? widget.patientId.substring(0, 4).toUpperCase()
        : widget.patientId.toUpperCase();

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadSummaryData,
          color: primaryColor,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              // 1. Barra Superior O-122 (< Volver - Figma O-122)
              Align(
                alignment: Alignment.centerLeft,
                child: InkWell(
                  key: const Key('o122_back_button'),
                  onTap: () => context.canPop() ? context.pop() : context.go('/patients'),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.arrow_back_ios_rounded, size: 16, color: textPrimary),
                        const SizedBox(width: 4),
                        Text(
                          'Volver',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // 2. Encabezado del Paciente Figma O-122
              Text(
                fullName,
                key: const Key('o122_patient_name'),
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Caso #$caseNumber',
                key: const Key('o122_case_number'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: textSecondary,
                ),
              ),
              const SizedBox(height: 24),

              // 3. Tarjeta 1: Estado (Radiografía realizada)
              _buildSectionLabel('Estado', textSecondary),
              _buildCard(
                key: const Key('o122_status_card'),
                title: 'Radiografía realizada',
                trailingWidget: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: hasRadiographs ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    hasRadiographs ? 'Sí' : 'No',
                    style: TextStyle(
                      color: hasRadiographs ? const Color(0xFF16A34A) : const Color(0xFFD97706),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                cardBg: cardBg,
                surfaceBorder: surfaceBorder,
                textPrimary: textPrimary,
              ),
              const SizedBox(height: 16),

              // 4. Tarjeta 2: Balance
              _buildSectionLabel('Balance', textSecondary),
              _buildCard(
                key: const Key('o122_balance_card'),
                title: currentBalance > 0 ? 'S/. ${currentBalance.toStringAsFixed(2)}' : 'Sin deuda',
                trailingWidget: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: currentBalance > 0 ? const Color(0xFFFEE2E2) : const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    currentBalance > 0 ? 'Pendiente' : 'Al día',
                    style: TextStyle(
                      color: currentBalance > 0 ? const Color(0xFFDC2626) : const Color(0xFF16A34A),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                cardBg: cardBg,
                surfaceBorder: surfaceBorder,
                textPrimary: textPrimary,
              ),
              const SizedBox(height: 16),

              // 5. Tarjeta 3: Próxima visita
              _buildSectionLabel('Próxima visita', textSecondary),
              _buildCard(
                key: const Key('o122_next_visit_card'),
                title: nextAppointment != null ? _formatDate(nextAppointment) : 'Sin cita',
                trailingWidget: Icon(
                  nextAppointment != null ? Icons.event_available : Icons.event_busy_outlined,
                  color: textSecondary,
                  size: 20,
                ),
                cardBg: cardBg,
                surfaceBorder: surfaceBorder,
                textPrimary: textPrimary,
              ),
              const SizedBox(height: 16),

              // 6. Tarjeta 4: Historial
              _buildSectionLabel('Historial', textSecondary),
              _buildCard(
                key: const Key('o122_history_card'),
                title: recentEvents.isNotEmpty
                    ? '${recentEvents.length} eventos registrados'
                    : 'Sin registros todavía',
                trailingWidget: Icon(Icons.history_outlined, color: textSecondary, size: 20),
                cardBg: cardBg,
                surfaceBorder: surfaceBorder,
                textPrimary: textPrimary,
              ),
              const SizedBox(height: 32),

              // 7. Botones de Acción Figma O-122
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  key: const Key('o122_upload_xray_button'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.upload_file_outlined, size: 20),
                  label: const Text(
                    'Subir radiografía',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () => context.push('/patients/${widget.patientId}/radiographs'),
                ),
              ),
              const SizedBox(height: 12),

              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  key: const Key('o122_return_directory_button'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => context.go('/patients'),
                  child: const Text(
                    'Volver al directorio',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String label, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildCard({
    Key? key,
    required String title,
    required Widget trailingWidget,
    required Color cardBg,
    required Color surfaceBorder,
    required Color textPrimary,
  }) {
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: surfaceBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          trailingWidget,
        ],
      ),
    );
  }
}

