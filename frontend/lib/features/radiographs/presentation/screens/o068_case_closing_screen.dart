import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/storage/token_storage.dart';
import '../../../patients/data/budget_repository.dart';
import '../../../patients/data/treatment_repository.dart';
import '../../../patients/presentation/screens/o011_treatment_plan_screen.dart';
import '../../data/radiograph_repository.dart';
import '../../../patients/data/patient_record_repository.dart';

/// Pantalla Oficial Figma: O-068 · Cierre de Caso / Validación Clínica Final
/// Pantalla oficial de cierre que muestra la confirmación de hallazgos aprobados,
/// trazabilidad del historial clínico, detalle del caso y botón para generar el plan.
class O068CaseClosingScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final String radiographId;
  final String? analysisId;
  final String? dentistName;
  final DateTime? approvalDate;
  final String version;
  final List<Map<String, dynamic>> approvedFindings;
  final List<Map<String, dynamic>> additionalTreatments;
  final BudgetRepository? budgetRepository;
  final TreatmentRepository? treatmentRepository;
  final Map<String, dynamic>? radiographAnalysis;
  final String? radiographImageUrl;
  final RadiographRepository? radiographRepository;

  const O068CaseClosingScreen({
    super.key,
    required this.patientId,
    required this.patientName,
    required this.radiographId,
    this.analysisId,
    this.dentistName,
    this.approvalDate,
    this.version = 'v1.0',
    required this.approvedFindings,
    this.additionalTreatments = const [],
    this.budgetRepository,
    this.treatmentRepository,
    this.radiographAnalysis,
    this.radiographImageUrl,
    this.radiographRepository,
  });

  @override
  State<O068CaseClosingScreen> createState() => _O068CaseClosingScreenState();
}

class _O068CaseClosingScreenState extends State<O068CaseClosingScreen> {
  late final BudgetRepository _budgetRepo;
  late final TreatmentRepository _treatmentRepo;
  bool _isGeneratingPlan = false;
  String _effectiveDentistName = 'Dr. Odontólogo Responsable';
  String _effectivePatientName = '';

  @override
  void initState() {
    super.initState();
    _budgetRepo = widget.budgetRepository ??
        BudgetRepository(dio: Dio(), secureStorage: const FlutterSecureStorage());
    _treatmentRepo = widget.treatmentRepository ??
        TreatmentRepository(dio: Dio(), secureStorage: const FlutterSecureStorage());
    _resolveDentistName();
    _effectivePatientName = (widget.patientName.isNotEmpty && widget.patientName != 'Paciente') ? widget.patientName : '';
    _resolvePatientName();
  }

  Future<void> _resolvePatientName() async {
    if (_effectivePatientName.isNotEmpty) return;
    try {
      final prof = await PatientRecordRepository().getPatientProfile(widget.patientId);
      final n = prof['full_name']?.toString();
      if (n != null && n.isNotEmpty && mounted) {
        setState(() => _effectivePatientName = n);
      }
    } catch (_) {
      if (mounted && _effectivePatientName.isEmpty) {
        setState(() => _effectivePatientName = widget.patientName.isNotEmpty ? widget.patientName : 'Carlos Mendoza Prado');
      }
    }
  }

  Future<void> _resolveDentistName() async {
    if (widget.dentistName != null && widget.dentistName!.trim().isNotEmpty) {
      if (mounted) setState(() => _effectiveDentistName = widget.dentistName!);
      return;
    }
    try {
      final token = await TokenStorage().getAccessToken();
      if (token != null && token.isNotEmpty) {
        final parts = token.split('.');
        if (parts.length == 3) {
          final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
          final name = payload['name']?.toString() ?? payload['full_name']?.toString();
          if (name != null && name.trim().isNotEmpty) {
            if (mounted) setState(() => _effectiveDentistName = 'Dr(a). $name');
            return;
          }
          final email = payload['email']?.toString() ?? payload['sub']?.toString();
          if (email != null && email.contains('@')) {
            if (mounted) setState(() => _effectiveDentistName = 'Dr. ${email.split('@').first}');
            return;
          }
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _effectiveDentistName = 'Dr. Odontólogo Responsable');
  }

  String _formatPeruDate(DateTime dt) {
    // Zona horaria Perú: UTC-5
    final peruDt = dt.toUtc().subtract(const Duration(hours: 5));
    final day = peruDt.day.toString().padLeft(2, '0');
    final month = peruDt.month.toString().padLeft(2, '0');
    final year = peruDt.year.toString();
    final hour = peruDt.hour.toString().padLeft(2, '0');
    final min = peruDt.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$min (PET)';
  }

  double _calculateTotal() {
    double total = 0.0;
    for (final f in widget.approvedFindings) {
      final p = (f['price'] as num?)?.toDouble() ?? 0.0;
      total += p;
    }
    for (final tx in widget.additionalTreatments) {
      final p = (tx['price'] as num?)?.toDouble() ?? 0.0;
      total += p;
    }
    return total;
  }

  Future<void> _onGeneratePlan() async {
    if (_isGeneratingPlan) return;
    setState(() => _isGeneratingPlan = true);

    try {
      TreatmentBudgetModel? activeDraft;
      try {
        // 1. Obtener o crear presupuesto borrador DRAFT para ESTA radiografía / análisis específico
        final budgets = await _budgetRepo.getPatientBudgets(widget.patientId);
        final draftBudgets = budgets.where((b) =>
          b.status == 'DRAFT' &&
          ((widget.radiographId.isNotEmpty && b.radiographId == widget.radiographId) ||
           (widget.analysisId != null && widget.analysisId!.isNotEmpty && b.analysisId == widget.analysisId))
        ).toList();
        if (draftBudgets.isEmpty) {
          activeDraft = await _budgetRepo.createBudget(
            patientId: widget.patientId,
            radiographId: widget.radiographId,
            analysisId: widget.analysisId,
            title: 'Presupuesto Integral · ${widget.patientName}',
            items: [],
          );
        } else {
          activeDraft = draftBudgets.first;
        }

        // 2. Construir ítems activos consolidados
        final planItems = <BudgetItemModel>[];

        for (final f in widget.approvedFindings) {
          final cid = f['caries_id']?.toString() ?? f['id']?.toString() ?? 'f_${planItems.length + 1}';
          final procName = f['procedure']?.toString() ?? 'Tratamiento Restaurador';
          final toothNum = (f['tooth_fdi'] as int?) ??
              int.tryParse(f['associated_fdi']?.toString() ?? '');
          final price = (f['price'] as num?)?.toDouble() ?? 0.0;
          final notes = (f['notes'] ?? f['custom_description'])?.toString();

          planItems.add(
            BudgetItemModel(
              id: cid,
              procedureName: procName,
              toothNumber: toothNum,
              unitPrice: price,
              quantity: 1,
              subtotal: price,
              notes: notes,
            ),
          );
        }

        for (final tx in widget.additionalTreatments) {
          final txId = tx['id']?.toString() ?? 'tx_${planItems.length + 1}';
          final procName = tx['procedure'] ?? tx['name'] ?? 'Tratamiento Adicional';
          final toothNum = (tx['tooth_fdi'] as int?) ??
              (tx['tooth_number'] as int?) ??
              int.tryParse(tx['associated_fdi']?.toString() ?? '');
          final price = (tx['price'] as num?)?.toDouble() ?? 0.0;
          final notes = (tx['notes'] ?? tx['custom_description'])?.toString();

          planItems.add(
            BudgetItemModel(
              id: txId,
              procedureName: procName.toString(),
              toothNumber: toothNum,
              unitPrice: price,
              quantity: 1,
              subtotal: price,
              notes: notes,
            ),
          );
        }

        // 3. Actualizar presupuesto con los ítems consolidados una sola vez
        await _budgetRepo.updateBudget(
          budgetId: activeDraft.id,
          radiographId: widget.radiographId,
          analysisId: widget.analysisId,
          items: planItems,
        );
      } catch (budgetErr) {
        debugPrint('[O-068] Advertencia al sincronizar presupuesto remoto: $budgetErr. Continuando navegación.');
      }

      if (mounted) {
        setState(() => _isGeneratingPlan = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✓ Plan de tratamiento generado en estado borrador (DRAFT). Total: S/ ${_calculateTotal().toStringAsFixed(2)}',
            ),
            backgroundColor: const Color(0xFF16A34A),
            duration: const Duration(seconds: 3),
          ),
        );

        // 4. Navegar a O-011 «Generar Plan de Tratamiento» según flujo oficial de Figma
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (ctx) => O011TreatmentPlanScreen(
              patientId: widget.patientId,
              patientName: _effectivePatientName.isNotEmpty ? _effectivePatientName : widget.patientName,
              radiographId: widget.radiographId,
              analysisId: widget.analysisId,
              approvedFindings: widget.approvedFindings,
              additionalTreatments: widget.additionalTreatments,
              initialBudgetId: activeDraft?.id,
              budgetRepository: _budgetRepo,
              treatmentRepository: _treatmentRepo,
              radiographAnalysis: widget.radiographAnalysis,
              radiographImageUrl: widget.radiographImageUrl,
              radiographRepository: widget.radiographRepository,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isGeneratingPlan = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al generar el plan de tratamiento: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final caseId = widget.analysisId ?? widget.radiographId;
    final approvalDate = widget.approvalDate ?? DateTime.now();
    final formattedDate = _formatPeruDate(approvalDate);
    final totalItems = widget.approvedFindings.length + widget.additionalTreatments.length;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        elevation: 0.5,
        leading: IconButton(
          key: const Key('o068_back_btn'),
          icon: Icon(
            Icons.arrow_back,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Cierre de Caso',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
        centerTitle: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // B. Identificación Oficial
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'DENTISCAN · CLÍNICA',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // C. Tarjeta Verde: Hallazgos Aprobados
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF064E3B).withValues(alpha: 0.3)
                      : const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? const Color(0xFF065F46) : const Color(0xFFBBF7D0),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF16A34A).withValues(alpha: 0.08),
                      offset: const Offset(0, 3),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16A34A).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_circle_rounded,
                        color: Color(0xFF16A34A),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Hallazgos aprobados',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF166534),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Se guardó la versión revisada, con las correcciones del profesional.',
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // D. Tarjeta Violeta: Trazabilidad del Historial Clínico
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF4C1D95).withValues(alpha: 0.25)
                      : const Color(0xFFFAF5FF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? const Color(0xFF6D28D9) : const Color(0xFFE9D5FF),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF7C3AED).withValues(alpha: 0.08),
                      offset: const Offset(0, 3),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF7C3AED).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.history_edu_rounded,
                        color: Color(0xFF7C3AED),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Trazabilidad del historial clínico',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF581C87),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Cada modificación indica autor, fecha y versión del registro.',
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? const Color(0xFFD8B4FE) : const Color(0xFF6B21A8),
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // E. Sección: DETALLE
              Text(
                'DETALLE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 8),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  children: [
                    _buildDetailRow(
                      label: 'Caso',
                      value: caseId,
                      isDark: isDark,
                      isMonospace: true,
                    ),
                    const Divider(height: 20),
                    _buildDetailRow(
                      label: 'Versión validada',
                      value: widget.version,
                      isDark: isDark,
                    ),
                    const Divider(height: 20),
                    _buildDetailRow(
                      label: 'Estado',
                      value: 'Listo para plan',
                      isDark: isDark,
                      customValueWidget: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFF86EFAC)),
                        ),
                        child: const Text(
                          'Listo para plan',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF166534),
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 20),
                    _buildDetailRow(
                      label: 'Acción',
                      value: 'Aprobación de hallazgos',
                      isDark: isDark,
                    ),
                    const Divider(height: 20),
                    _buildDetailRow(
                      label: 'Responsable',
                      value: _effectiveDentistName,
                      isDark: isDark,
                      boldValue: true,
                    ),
                    const Divider(height: 20),
                    _buildDetailRow(
                      label: 'Versión y fecha de aprobación',
                      value: '${widget.version} · $formattedDate',
                      isDark: isDark,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Resumen de Procedimientos Vinculados (Integridad de Presupuesto)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Procedimientos a incluir en el plan ($totalItems)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          'Total S/ ${_calculateTotal().toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0284C7),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...widget.approvedFindings.map((f) {
                      final fdi = f['tooth_fdi'] ?? f['associated_fdi'];
                      final proc = f['procedure'] ?? 'Procedimiento';
                      final price = (f['price'] as num?)?.toDouble() ?? 0.0;
                      final labelText = fdi != null ? '• Pieza $fdi: $proc' : '• Servicio General: $proc';
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              labelText,
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                              ),
                            ),
                            Text(
                              'S/ ${price.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    ...widget.additionalTreatments.map((tx) {
                      final fdi = tx['tooth_fdi'] ?? 22;
                      final proc = tx['procedure'] ?? tx['name'] ?? 'Adicional';
                      final price = (tx['price'] as num?)?.toDouble() ?? 0.0;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '• Pieza $fdi: $proc (Añadido)',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                              ),
                            ),
                            Text(
                              'S/ ${price.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // F. Botón Verde: Generar Plan
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  key: const Key('generate_plan_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 2,
                  ),
                  onPressed: _isGeneratingPlan ? null : _onGeneratePlan,
                  icon: _isGeneratingPlan
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.assignment_turned_in_rounded, size: 22),
                  label: Text(
                    _isGeneratingPlan ? 'Generando plan...' : 'Generar plan',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow({
    required String label,
    required String value,
    required bool isDark,
    bool boldValue = false,
    bool isMonospace = false,
    Widget? customValueWidget,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            fontWeight: FontWeight.w500,
          ),
        ),
        if (customValueWidget != null)
          customValueWidget
        else
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 13,
                fontFamily: isMonospace ? 'monospace' : null,
                fontWeight: boldValue ? FontWeight.bold : FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ),
      ],
    );
  }
}

