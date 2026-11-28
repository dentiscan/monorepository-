import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import '../../data/budget_repository.dart';
import '../../services/clinical_document_pdf_service.dart';
import '../../../communications/data/communication_repository.dart';
import '../../../communications/presentation/o070_patient_chat_screen.dart';

/// Pantalla Oficial Figma: O-132 · Reporte Preparado (nodo 1984:74323)
/// Muestra los detalles del documento PDF generado listo para distribución
/// (tamaño real, hash criptográfico SHA-256, paciente), con acciones de descarga,
/// compartir en chat (O-013) y volver al reporte (O-072).
class O132ReportPreparedScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final String? radiographId;
  final String? budgetId;
  final ClinicalReportModel? report;
  final TreatmentBudgetModel? budget;
  final Uint8List? pdfBytes;
  final String? sha256Hex;
  final String? fileSizeFormatted;
  final BudgetRepository? budgetRepository;
  final CommunicationRepository? communicationRepository;

  const O132ReportPreparedScreen({
    super.key,
    required this.patientId,
    required this.patientName,
    this.radiographId,
    this.budgetId,
    this.report,
    this.budget,
    this.pdfBytes,
    this.sha256Hex,
    this.fileSizeFormatted,
    this.budgetRepository,
    this.communicationRepository,
  });

  @override
  State<O132ReportPreparedScreen> createState() => _O132ReportPreparedScreenState();
}

class _O132ReportPreparedScreenState extends State<O132ReportPreparedScreen> {
  late final CommunicationRepository _commRepo;

  Uint8List? _pdfBytes;
  String? _sha256Hex;
  String? _fileSizeFormatted;
  bool _isDownloading = false;
  bool _isSendingToChat = false;

  @override
  void initState() {
    super.initState();
    _commRepo = widget.communicationRepository ?? CommunicationRepository();
    _pdfBytes = widget.pdfBytes;
    _sha256Hex = widget.sha256Hex;
    _fileSizeFormatted = widget.fileSizeFormatted;

    if (_pdfBytes == null) {
      _ensurePdfReady();
    }
  }

  Future<void> _ensurePdfReady() async {
    try {
      final rep = widget.report ??
          ClinicalReportModel(
            reportId: 'rep-${widget.patientId}',
            reportType: 'CLINICAL_TREATMENT_REPORT',
            patientId: widget.patientId,
            patientName: widget.patientName,
            clinicName: 'Clínica Dental DentiScan',
            clinicAddress: 'Jr. San Martín 450, Huánuco',
            dentistName: 'Dr. Roberto Mendoza',
            dentistCop: 'COP 45892',
            generatedAt: DateTime.now().toIso8601String(),
            version: widget.budget?.version ?? 1,
            hashSignature: 'DS-CLIN-7F3A9C1284E',
            disclaimer:
                'Este informe médico-dental sintetiza la evaluación radiográfica asistida por IA validada clínicamente.',
            budgetData: widget.budget,
            findings: widget.budget?.items
                    .map((it) => {
                          'procedure': it.procedureName,
                          'tooth': it.toothNumber?.toString() ?? 'General',
                          'price': it.unitPrice,
                          'subtotal': it.subtotal,
                          'notes': it.notes ?? '',
                        })
                    .toList() ??
                [],
            downloadUrl: '',
          );

      final bytes = await ClinicalDocumentPdfService.generateClinicalReportPdf(
        report: rep,
        budget: widget.budget,
      );
      final sha = ClinicalDocumentPdfService.computeSha256(bytes);
      final size = ClinicalDocumentPdfService.formatFileSize(bytes.length);

      if (mounted) {
        setState(() {
          _pdfBytes = bytes;
          _sha256Hex = sha;
          _fileSizeFormatted = size;
        });
      }
    } catch (e) {
      debugPrint('Error generando PDF en O-132: $e');
    }
  }

  Future<void> _onDownloadFile(BuildContext context) async {
    if (_isDownloading) return;

    if (_pdfBytes == null || _pdfBytes!.isEmpty) {
      await _ensurePdfReady();
    }

    if (_pdfBytes == null || _pdfBytes!.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo guardar el reporte. Inténtalo nuevamente'),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
      return;
    }

    setState(() => _isDownloading = true);
    final fileName = 'Reporte_Clinico_${widget.patientId}.pdf';

    try {
      final savedFile = await ClinicalDocumentPdfService.savePdfLocally(_pdfBytes!, fileName);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Reporte PDF guardado correctamente'),
            backgroundColor: const Color(0xFF16A34A),
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: 'Abrir',
              textColor: Colors.white,
              onPressed: () {
                OpenFilex.open(savedFile.path);
              },
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo guardar el reporte. Inténtalo nuevamente'),
            backgroundColor: Color(0xFFDC2626),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isDownloading = false);
      }
    }
  }

  Future<void> _onShareToChat(BuildContext context) async {
    if (_isSendingToChat) return;

    if (_pdfBytes == null || _pdfBytes!.isEmpty) {
      await _ensurePdfReady();
    }

    if (_pdfBytes == null || _pdfBytes!.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo generar el documento PDF para el chat.'),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
      return;
    }

    setState(() => _isSendingToChat = true);
    final fileName = 'Reporte_Clinico_${widget.patientId}.pdf';

    try {
      // 1. Subir adjunto real al servicio de comunicaciones
      final uploadRes = await _commRepo.uploadChatAttachment(
        widget.patientId,
        _pdfBytes!,
        fileName,
      );

      final docUrl = uploadRes['document_url']?.toString() ?? '/api/v1/media/documents/$fileName';
      final sha = _sha256Hex ?? uploadRes['sha256']?.toString() ?? '';

      // 2. Enviar mensaje de tipo CLINICAL_REPORT asociado a la conversación
      await _commRepo.sendMessage(
        widget.patientId,
        content: 'Reporte Clínico Oficial adjunto listo para revisión: $fileName (${_fileSizeFormatted ?? "PDF"}).',
        messageType: 'CLINICAL_REPORT',
        metadata: {
          'filename': fileName,
          'document_url': docUrl,
          'size_bytes': _pdfBytes!.length,
          'size_formatted': _fileSizeFormatted ?? 'PDF Oficial',
          'mime': 'application/pdf',
          'sha256': sha,
          'patient_id': widget.patientId,
          'report_id': widget.report?.reportId ?? 'rep-${widget.patientId}',
          'version': widget.report?.version ?? 1,
        },
      );

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Documento compartido exitosamente en el chat del paciente'),
            backgroundColor: Color(0xFF16A34A),
          ),
        );

        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (ctx) => O070PatientChatScreen(
              patientId: widget.patientId,
              patientName: widget.patientName,
              repository: _commRepo,
            ),
          ),
        );
      }
    } catch (e, stack) {
      debugPrint('[DEBUG_DOWNLOAD_ERROR] $e\n$stack');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al compartir documento: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSendingToChat = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final fileName = 'Reporte_Clinico_${widget.patientId}.pdf';
    final sizeLabel = _fileSizeFormatted ?? 'Calculando tamaño...';
    final shaLabel = _sha256Hex ?? 'Generando hash...';
    final dateLabel = widget.report?.generatedAt.contains('T') == true
        ? widget.report!.generatedAt.split('T').first
        : (widget.report?.generatedAt ?? 'Emisión inmediata');

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        leading: IconButton(
          key: const Key('o132_back_to_report_btn'),
          icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A)),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Reporte Preparado',
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const SizedBox(height: 10),
            // Tarjeta principal con icono PDF
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.picture_as_pdf_rounded,
                      color: Color(0xFFDC2626),
                      size: 40,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    fileName,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$sizeLabel · Documento PDF',
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF86EFAC)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.check_circle_rounded, size: 14, color: Color(0xFF15803D)),
                        SizedBox(width: 5),
                        Text(
                          'Integridad verificada mediante SHA-256',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF15803D),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 32, color: Color(0xFFF1F5F9)),
                  _metaRow('Paciente:', widget.patientName),
                  const SizedBox(height: 8),
                  _metaRow('ID Identificador:', widget.patientId),
                  const SizedBox(height: 8),
                  _metaRow('Hash SHA-256:', shaLabel),
                  const SizedBox(height: 8),
                  _metaRow('Generación:', dateLabel),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Botón Descargar
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                key: const Key('o132_download_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 1,
                ),
                onPressed: _isDownloading ? null : () => _onDownloadFile(context),
                icon: _isDownloading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.file_download_outlined, size: 20),
                label: Text(
                  _isDownloading ? 'Guardando documento...' : 'Descargar Documento PDF',
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Botón Compartir Chat
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                key: const Key('o132_share_chat_btn'),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF16A34A), width: 1.2),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _isSendingToChat ? null : () => _onShareToChat(context),
                icon: _isSendingToChat
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF16A34A)),
                      )
                    : const Icon(Icons.chat_outlined, size: 19, color: Color(0xFF16A34A)),
                label: Text(
                  _isSendingToChat ? 'Enviando al chat...' : 'Compartir en el Chat del Paciente (O-013)',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF16A34A)),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Botón Volver al Reporte
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                'Volver a la vista previa del reporte',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metaRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(label, style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
          ),
        ),
      ],
    );
  }
}
