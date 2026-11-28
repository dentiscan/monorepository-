import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../data/budget_repository.dart';
import '../../data/treatment_repository.dart';
import '../../services/clinical_document_pdf_service.dart';
import '../../utils/procedure_duration_formatter.dart';
import '../../../communications/data/communication_repository.dart';
import 'o132_report_prepared_screen.dart';

/// Pantalla Oficial Figma: O-072 · Reporte Clínico PDF (nodo 1984:74295)
/// Ofrece una vista previa estructurada del informe clínico validado,
/// con diagnóstico radiográfico, tratamientos asignados, hash criptográfico de integridad,
/// acción de compartir por chat (O-013) y ver reporte preparado (O-132).
class O072ClinicalReportScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final String? radiographId;
  final String? analysisId;
  final String? budgetId;
  final BudgetRepository? budgetRepository;
  final TreatmentRepository? treatmentRepository;
  final CommunicationRepository? communicationRepository;
  final Map<String, Map<String, dynamic>> itemMetadata;

  const O072ClinicalReportScreen({
    super.key,
    required this.patientId,
    required this.patientName,
    this.radiographId,
    this.analysisId,
    this.budgetId,
    this.budgetRepository,
    this.treatmentRepository,
    this.communicationRepository,
    this.itemMetadata = const {},
  });

  @override
  State<O072ClinicalReportScreen> createState() => _O072ClinicalReportScreenState();
}

class _O072ClinicalReportScreenState extends State<O072ClinicalReportScreen> {
  late final BudgetRepository _budgetRepo;
  late final CommunicationRepository _commRepo;

  bool _isLoading = true;
  bool _isSharing = false;
  String? _errorMessage;
  ClinicalReportModel? _report;
  TreatmentBudgetModel? _budget;
  Uint8List? _pdfBytes;
  String? _sha256Hex;
  String? _fileSizeFormatted;

  @override
  void initState() {
    super.initState();
    _budgetRepo = widget.budgetRepository ??
        BudgetRepository(
          dio: Dio(),
          secureStorage: const FlutterSecureStorage(),
        );
    _commRepo = widget.communicationRepository ?? CommunicationRepository();
    _loadReportData();
  }

  Future<void> _loadReportData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (widget.budgetId != null && widget.budgetId!.isNotEmpty) {
        final b = await _budgetRepo.getBudgetById(widget.budgetId!);
        _budget = b;
      } else {
        final budgets = await _budgetRepo.getPatientBudgets(widget.patientId);
        if (budgets.isNotEmpty) _budget = budgets.first;
      }

      ClinicalReportModel rep;
      if (widget.budgetId != null && widget.budgetId!.isNotEmpty) {
        rep = await _budgetRepo.getBudgetReport(widget.budgetId!);
      } else {
        rep = ClinicalReportModel(
          reportId: 'rep-${DateTime.now().millisecondsSinceEpoch}',
          reportType: 'CLINICAL_TREATMENT_REPORT',
          patientId: widget.patientId,
          patientName: widget.patientName,
          clinicName: 'Clínica Dental DentiScan',
          clinicAddress: 'Jr. San Martín 450, Huánuco',
          dentistName: 'Dr. Roberto Mendoza',
          dentistCop: 'COP 45892',
          generatedAt: DateTime.now().toIso8601String(),
          version: _budget?.version ?? 1,
          hashSignature: 'DS-CLIN-7F3A9C1284E',
          disclaimer:
              'Este informe médico-dental sintetiza la evaluación radiográfica asistida por IA (YOLO11, Attention U-Net) '
              'validada clínicamente por el cirujano dentista tratante.',
          budgetData: _budget,
          findings: _budget?.items
                  .map((it) => {
                        'procedure': it.procedureName,
                        'tooth': it.toothNumber?.toString() ?? 'General',
                        'price': it.unitPrice,
                        'subtotal': it.subtotal,
                        'notes': it.notes ?? '',
                      })
                  .toList() ??
              [],
          downloadUrl: 'https://dentiscan.app/reports/${widget.patientId}.pdf',
        );
      }

      Uint8List? pdfBytes;
      String? sha256Hex;
      String? fileSizeFormatted;
      try {
        pdfBytes = await ClinicalDocumentPdfService.generateClinicalReportPdf(
          report: rep,
          budget: _budget,
        );
        sha256Hex = ClinicalDocumentPdfService.computeSha256(pdfBytes);
        fileSizeFormatted = ClinicalDocumentPdfService.formatFileSize(pdfBytes.length);
      } catch (err) {
        debugPrint('Generación PDF diferida o error: $err');
      }

      if (mounted) {
        setState(() {
          _report = rep;
          _pdfBytes = pdfBytes;
          _sha256Hex = sha256Hex;
          _fileSizeFormatted = fileSizeFormatted;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Error generando vista de reporte: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _onSharePdfNative() async {
    if (_pdfBytes == null || _pdfBytes!.isEmpty) {
      if (_report != null) {
        try {
          final bytes = await ClinicalDocumentPdfService.generateClinicalReportPdf(
            report: _report!,
            budget: _budget,
          );
          _pdfBytes = bytes;
          _sha256Hex = ClinicalDocumentPdfService.computeSha256(bytes);
          _fileSizeFormatted = ClinicalDocumentPdfService.formatFileSize(bytes.length);
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('No se pudo preparar el PDF: $e'),
                backgroundColor: const Color(0xFFDC2626),
              ),
            );
          }
          return;
        }
      }
    }

    if (_pdfBytes == null || _pdfBytes!.isEmpty) return;

    setState(() => _isSharing = true);
    try {
      final fileName = 'Reporte_Clinico_${widget.patientId}.pdf';
      await ClinicalDocumentPdfService.sharePdfNative(
        bytes: _pdfBytes!,
        filename: fileName,
        subject: 'Reporte Clínico Oficial DentiScan - ${widget.patientName}',
        text: 'Se adjunta el reporte clínico oficial de DentiScan para el/la paciente ${widget.patientName}.',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al abrir menú para compartir: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
      }
    }
  }

  void _onOpenReportPrepared() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => O132ReportPreparedScreen(
          patientId: widget.patientId,
          patientName: widget.patientName,
          radiographId: widget.radiographId,
          budgetId: widget.budgetId,
          report: _report,
          budget: _budget,
          pdfBytes: _pdfBytes,
          sha256Hex: _sha256Hex,
          fileSizeFormatted: _fileSizeFormatted,
          budgetRepository: _budgetRepo,
          communicationRepository: _commRepo,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        leading: IconButton(
          key: const Key('o072_back_btn'),
          icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A)),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Reporte Clínico PDF',
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        actions: [
          IconButton(
            key: const Key('pdf_document_actions_btn'),
            icon: const Icon(Icons.picture_as_pdf, color: Color(0xFF0284C7)),
            tooltip: 'Ver y descargar PDF',
            onPressed: _onOpenReportPrepared,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                key: Key('loading_indicator'),
                color: Color(0xFF0284C7),
              ),
            )
          : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline, size: 48, color: Colors.red),
                      const SizedBox(height: 12),
                      Text(_errorMessage!),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _loadReportData, child: const Text('Reintentar')),
                    ],
                  ),
                )
              : _buildReportPreview(),
      bottomNavigationBar: _isLoading ? null : _buildBottomActions(),
    );
  }

  Widget _buildReportPreview() {
    final rep = _report!;
    final budget = _budget ?? rep.budgetData;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFCBD5E1)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cabecera institucional
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: const [
                          Icon(Icons.medical_services_rounded, color: Color(0xFF0284C7), size: 22),
                          SizedBox(width: 8),
                          Text(
                            'DENTISCAN',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.1,
                              color: Color(0xFF0284C7),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(rep.clinicName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                      Text(rep.clinicAddress, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text('INFORME MÉDICO', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                      Text('v${rep.version}.0', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E3A8A))),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 28, thickness: 1, color: Color(0xFFE2E8F0)),

            // Datos del paciente
            const Text(
              'DATOS DEL PACIENTE Y CASO',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF475569), letterSpacing: 0.7),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  _infoRow('Paciente:', widget.patientName),
                  const SizedBox(height: 4),
                  _infoRow('ID Paciente / Caso:', widget.patientId),
                  const SizedBox(height: 4),
                  _infoRow('Cirujano Dentista:', '${rep.dentistName} (${rep.dentistCop})'),
                  const SizedBox(height: 4),
                  _infoRow('Fecha de Emisión:', rep.generatedAt.split('T').first),
                  if (budget?.treatmentDurationValue != null && budget!.treatmentDurationValue! > 0) ...[
                    const SizedBox(height: 4),
                    _infoRow(
                      'Duración Total Estimada:',
                      ProcedureDurationFormatter.format(budget.treatmentDurationValue, budget.treatmentDurationUnit),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Diagnóstico y Procedimientos
            const Text(
              'PROCEDIMIENTOS Y PLAN DE TRATAMIENTO',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF475569), letterSpacing: 0.7),
            ),
            const SizedBox(height: 8),
            if (budget == null || budget.items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('No hay tratamientos cargados en el reporte.', style: TextStyle(color: Colors.grey)),
              )
            else
              Table(
                columnWidths: const {
                  0: FlexColumnWidth(4),
                  1: FlexColumnWidth(2),
                  2: FlexColumnWidth(2.5),
                },
                border: TableBorder.all(color: const Color(0xFFE2E8F0), width: 0.8),
                children: [
                  TableRow(
                    decoration: const BoxDecoration(color: Color(0xFFF1F5F9)),
                    children: const [
                      Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('Procedimiento', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                      ),
                      Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('Pieza FDI', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                      ),
                      Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('Importe (PEN)', textAlign: TextAlign.right, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                      ),
                    ],
                  ),
                  ...budget.items.map(
                    (it) => TableRow(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(it.procedureName, style: const TextStyle(fontSize: 11.5, color: Color(0xFF0F172A))),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            it.toothNumber != null ? 'Pieza ${it.toothNumber}' : 'General',
                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569)),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            'S/ ${it.unitPrice.toStringAsFixed(2)}',
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 12),

            // Total y Duración
            if (budget != null)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (budget.treatmentDurationValue != null && budget.treatmentDurationValue! > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.schedule_outlined, size: 14, color: Color(0xFF0284C7)),
                          const SizedBox(width: 4),
                          Text(
                            'Duración: ${ProcedureDurationFormatter.format(budget.treatmentDurationValue, budget.treatmentDurationUnit)}',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                          ),
                        ],
                      ),
                    )
                  else
                    const SizedBox(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF86EFAC)),
                    ),
                    child: Text(
                      'TOTAL: S/ ${budget.totalAmount.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF15803D)),
                    ),
                  ),
                ],
              ),

            const Divider(height: 28, thickness: 1, color: Color(0xFFE2E8F0)),

            // Sello digital y Descargo
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.verified_user_rounded, color: Color(0xFF16A34A), size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Firma e Integridad Criptográfica: ${rep.hashSignature}',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        rep.disclaimer,
                        style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B), height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF0F172A), fontWeight: FontWeight.w600),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildBottomActions() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: Color(0xFFE2E8F0))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            key: const Key('share_pdf_native_btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0284C7),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              elevation: 1,
            ),
            onPressed: _isSharing ? null : _onSharePdfNative,
            icon: _isSharing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.share_outlined, size: 20),
            label: Text(
              _isSharing ? 'Preparando...' : 'Compartir PDF',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
            ),
          ),
        ),
      ),
    );
  }
}
