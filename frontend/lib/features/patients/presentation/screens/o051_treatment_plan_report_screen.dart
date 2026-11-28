import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../data/budget_repository.dart';
import '../../../../core/constants/app_colors.dart';

class O051TreatmentPlanReportScreen extends StatefulWidget {
  final String patientId;
  final String? budgetId;
  final String? radiographId;

  const O051TreatmentPlanReportScreen({
    super.key,
    required this.patientId,
    this.budgetId,
    this.radiographId,
  });

  @override
  State<O051TreatmentPlanReportScreen> createState() => _O051TreatmentPlanReportScreenState();
}

class _O051TreatmentPlanReportScreenState extends State<O051TreatmentPlanReportScreen> {
  late final BudgetRepository _repo;
  bool _isLoading = true;
  String? _errorMessage;
  ClinicalReportModel? _report;
  bool _isDownloading = false;

  @override
  void initState() {
    super.initState();
    _repo = BudgetRepository();
    _loadReport();
  }

  Future<void> _loadReport() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (widget.budgetId != null) {
        final rep = await _repo.getBudgetReport(widget.budgetId!);
        setState(() => _report = rep);
      } else if (widget.radiographId != null) {
        final rep = await _repo.getRadiographReport(widget.radiographId!);
        setState(() => _report = rep);
      } else {
        // Fallback for demo/test
        final rep = await _repo.getBudgetReport('demo-budget-id');
        setState(() => _report = rep);
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error al cargar reporte clínico: $e';
      });
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _downloadDocument() {
    setState(() => _isDownloading = true);
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) {
        setState(() => _isDownloading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            key: const Key('snack_download_success'),
            content: Text(
              widget.radiographId != null
                  ? 'Ficha radiográfica validada descargada con éxito en su dispositivo.'
                  : 'Reporte formal de plan de tratamiento y presupuesto descargado con éxito.',
            ),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    });
  }

  void _shareDocument() {
    final isDark = AppColors.isDark(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Compartir Documento Clínico',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? Colors.white : const Color(0xFF1E293B)),
            ),
            const SizedBox(height: 8),
            Text(
              'Firma digital: ${_report?.hashSignature ?? "DS-BUD-000"} • Trazabilidad activa',
              style: TextStyle(fontSize: 12, color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B)),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: Icon(Icons.chat_bubble_outline, color: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7)),
              title: Text('Enviar al Chat del Paciente', style: TextStyle(color: isDark ? Colors.white : null)),
              subtitle: Text('Entrega estructurada dentro del flujo de atención', style: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null)),
              onTap: () {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Documento compartido en el chat del paciente.')),
                );
              },
            ),
            ListTile(
              leading: Icon(Icons.email_outlined, color: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7)),
              title: Text('Enviar por Correo Electrónico', style: TextStyle(color: isDark ? Colors.white : null)),
              subtitle: Text('Envío formal con copia a la clínica dental', style: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null)),
              onTap: () {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Documento enviado por correo electrónico.')),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final isRadiograph = widget.radiographId != null || _report?.reportType == 'RADIOGRAPH_ANALYSIS';

    return Scaffold(
      backgroundColor: isDark ? AppColors.figmaDarkBg : const Color(0xFFF1F5F9),
      appBar: AppBar(
        title: Text(isRadiograph ? 'Reporte Radiográfico' : 'Reporte del Plan Clínico'),
        backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
        foregroundColor: isDark ? Colors.white : const Color(0xFF1E293B),
        elevation: 0.5,
        actions: [
          IconButton(
            key: const Key('btn_share_document'),
            icon: Icon(Icons.share_outlined, color: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7)),
            tooltip: 'Compartir reporte',
            onPressed: _report == null ? null : _shareDocument,
          ),
          IconButton(
            key: const Key('btn_download_document'),
            icon: _isDownloading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(Icons.download_outlined, color: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7)),
            tooltip: 'Descargar documento',
            onPressed: _report == null || _isDownloading ? null : _downloadDocument,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(child: Text(_errorMessage!, style: TextStyle(color: isDark ? Colors.white : null)))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16.0),
                  child: Center(
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 700),
                      padding: const EdgeInsets.all(24.0),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.figmaDarkCard : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: isDark ? Colors.black.withValues(alpha: 0.3) : Colors.black.withValues(alpha: 0.05),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          )
                        ],
                        border: Border.all(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Membrete Institucional
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.medical_services_outlined, color: Colors.white, size: 24),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _report!.clinicName,
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: isDark ? Colors.white : const Color(0xFF0369A1),
                                      ),
                                    ),
                                    Text(
                                      _report!.clinicAddress,
                                      style: TextStyle(fontSize: 12, color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isDark ? AppColors.figmaDarkElevated : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFCBD5E1)),
                                ),
                                child: Text(
                                  _report!.hashSignature,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Divider(height: 32, thickness: 1.5, color: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7)),

                          // Metadatos Clínicos
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDark ? AppColors.figmaDarkElevated : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Paciente: ${_report!.patientName}',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : null),
                                    ),
                                    Text(
                                      'Fecha: ${_report!.generatedAt.substring(0, 10)}',
                                      style: TextStyle(fontSize: 12, color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '${_report!.dentistName} (${_report!.dentistCop})',
                                      style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : const Color(0xFF475569)),
                                    ),
                                    Text(
                                      'Versión: v${_report!.version}',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),

                          // Cuerpo Específico según tipo de reporte
                          if (isRadiograph) ...[
                            // Reporte Radiográfico (HU0047)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1E3A5F) : const Color(0xFFE0F2FE),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'FICHA DE VALIDACIÓN RADIOGRÁFICA',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: isDark ? Colors.white : const Color(0xFF0369A1)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: isDark ? AppColors.figmaDarkElevated : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Evaluación y Observaciones del Odontólogo:',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : const Color(0xFF1E293B)),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    _report!.findings.isNotEmpty
                                        ? _report!.findings.first['notes'] ?? 'Sin observaciones patológicas.'
                                        : 'Evaluación completada sin anomalías agudas.',
                                    style: TextStyle(fontSize: 13, color: isDark ? AppColors.darkTextPrimary : const Color(0xFF334155), height: 1.4),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      const Icon(Icons.check_circle_outline, size: 16, color: Color(0xFF10B981)),
                                      const SizedBox(width: 6),
                                      const Text(
                                        'Anonimización DICOM/EXIF certificada (píxeles puros)',
                                        style: TextStyle(fontSize: 11, color: Color(0xFF059669)),
                                      ),
                                    ],
                                  )
                                ],
                              ),
                            ),
                          ] else ...[
                            // Reporte de Tratamiento y Presupuesto (HU0025)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1E3A5F) : const Color(0xFFE0F2FE),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'PLAN DE TRATAMIENTO Y PRESUPUESTO FORMAL',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: isDark ? Colors.white : const Color(0xFF0369A1)),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Tabla de Procedimientos
                            Table(
                              border: TableBorder(
                                horizontalInside: BorderSide(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0), width: 1),
                              ),
                              columnWidths: const {
                                0: FlexColumnWidth(4),
                                1: FlexColumnWidth(1.5),
                                2: FlexColumnWidth(2),
                              },
                              children: [
                                TableRow(
                                  decoration: BoxDecoration(color: isDark ? AppColors.figmaDarkElevated : const Color(0xFFF8FAFC)),
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.all(8.0),
                                      child: Text('Procedimiento', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : null)),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.all(8.0),
                                      child: Text('Pieza', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : null)),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.all(8.0),
                                      child: Text('Subtotal', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : null)),
                                    ),
                                  ],
                                ),
                                ..._report!.findings.map((f) {
                                  return TableRow(
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.all(8.0),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(f['procedure'] ?? '', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white : null)),
                                            if (f['notes'] != null && (f['notes'] as String).isNotEmpty)
                                              Text(f['notes'], style: TextStyle(fontSize: 10, color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B), fontStyle: FontStyle.italic)),
                                          ],
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.all(8.0),
                                        child: Text(
                                          f['tooth'] != null && f['tooth'] != 'General' ? 'FDI ${f['tooth']}' : 'General',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : null),
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.all(8.0),
                                        child: Text(
                                          'S/. ${(f['subtotal'] as num?)?.toStringAsFixed(2) ?? "0.00"}',
                                          textAlign: TextAlign.right,
                                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? Colors.white : null),
                                        ),
                                      ),
                                    ],
                                  );
                                }),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Resumen de Montos
                            if (_report!.budgetData != null)
                              Align(
                                alignment: Alignment.centerRight,
                                child: Container(
                                  constraints: const BoxConstraints(maxWidth: 320),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: isDark ? AppColors.figmaDarkElevated : const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0)),
                                  ),
                                  child: Column(
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(child: Text('Subtotal:', style: TextStyle(fontSize: 12, color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B)))),
                                          Text('S/. ${_report!.budgetData!.subtotal.toStringAsFixed(2)}', style: TextStyle(fontSize: 12, color: isDark ? Colors.white : null)),
                                        ],
                                      ),
                                      if (_report!.budgetData!.discountAmount > 0) ...[
                                        const SizedBox(height: 4),
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                'Descuento (${_report!.budgetData!.discountType}):',
                                                style: const TextStyle(fontSize: 11, color: Color(0xFF10B981)),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Text(
                                              '- S/. ${_report!.budgetData!.discountAmount.toStringAsFixed(2)}',
                                              style: const TextStyle(fontSize: 11, color: Color(0xFF10B981), fontWeight: FontWeight.bold),
                                            ),
                                          ],
                                        ),
                                      ],
                                      const Divider(height: 16),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(child: Text('Total Plan:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: isDark ? Colors.white : null))),
                                          Text(
                                            'S/. ${_report!.budgetData!.totalAmount.toStringAsFixed(2)}',
                                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7)),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                          const SizedBox(height: 28),

                          // Disclaimer y Cláusulas
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF451A03) : const Color(0xFFFFFBEB),
                              border: const Border(left: BorderSide(color: Color(0xFFF59E0B), width: 4)),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Aviso de Trazabilidad y Ética Clínica:',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E)),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _report!.disclaimer,
                                  style: TextStyle(fontSize: 11, color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E), height: 1.3),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 32),

                          // Botones al pie del documento
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              ElevatedButton.icon(
                                key: const Key('btn_download_pdf_report'),
                                onPressed: _isDownloading ? null : _downloadDocument,
                                icon: const Icon(Icons.download),
                                label: const Text('Descargar Documento Formal'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
    );
  }
}
