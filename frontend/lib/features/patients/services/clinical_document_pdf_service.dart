import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../data/budget_repository.dart';
import '../utils/procedure_duration_formatter.dart';

/// Servicio Documental Clínico DentiScan:
/// Generación de PDF institucional real, validación criptográfica SHA-256,
/// almacenamiento local accesible y compartido nativo del sistema operativo.
class ClinicalDocumentPdfService {
  /// Genera un documento PDF binario real y validado (%PDF-) a partir de los datos clínicos.
  static Future<Uint8List> generateClinicalReportPdf({
    required ClinicalReportModel report,
    TreatmentBudgetModel? budget,
  }) async {
    final pdf = pw.Document(
      title: 'Reporte Clínico DentiScan - ${report.reportId}',
      author: report.dentistName,
      subject: 'Informe Médico-Dental y Plan de Tratamiento',
      creator: 'DentiScan Sistema Odontológico Asistido por IA',
    );

    final effectiveBudget = budget ?? report.budgetData;
    final items = effectiveBudget?.items ?? [];
    final totalAmount = effectiveBudget?.totalAmount ?? 0.0;
    final emissionDate = report.generatedAt.contains('T')
        ? report.generatedAt.split('T').first
        : report.generatedAt;

    final durVal = effectiveBudget?.treatmentDurationValue;
    final durUnit = effectiveBudget?.treatmentDurationUnit;
    final formattedTotalDuration = (durVal != null && durVal > 0)
        ? ProcedureDurationFormatter.format(durVal, durUnit)
        : null;

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // ============================================================
              // CABECERA INSTITUCIONAL
              // ============================================================
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'DENTISCAN',
                        style: pw.TextStyle(
                          fontSize: 22,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColor.fromHex('#0284C7'),
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        report.clinicName,
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColor.fromHex('#334155'),
                        ),
                      ),
                      pw.Text(
                        report.clinicAddress,
                        style: pw.TextStyle(
                          fontSize: 10,
                          color: PdfColor.fromHex('#64748B'),
                        ),
                      ),
                    ],
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: pw.BoxDecoration(
                      color: PdfColor.fromHex('#EFF6FF'),
                      borderRadius: pw.BorderRadius.circular(6),
                      border: pw.Border.all(color: PdfColor.fromHex('#BFDBFE')),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(
                          'INFORME MÉDICO OFICIAL',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColor.fromHex('#1E40AF'),
                          ),
                        ),
                        pw.Text(
                          'v${report.version}.0',
                          style: pw.TextStyle(
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColor.fromHex('#1E3A8A'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 12),
              pw.Divider(thickness: 1, color: PdfColor.fromHex('#CBD5E1')),
              pw.SizedBox(height: 10),

              // ============================================================
              // DATOS DEL PACIENTE Y CASO
              // ============================================================
              pw.Text(
                'DATOS DEL PACIENTE Y CASO',
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('#475569'),
                  letterSpacing: 0.5,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('#F8FAFC'),
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(color: PdfColor.fromHex('#E2E8F0')),
                ),
                child: pw.Column(
                  children: [
                    _buildPdfMetaRow('Paciente:', report.patientName),
                    pw.SizedBox(height: 4),
                    _buildPdfMetaRow('ID Paciente / Caso:', report.patientId),
                    pw.SizedBox(height: 4),
                    _buildPdfMetaRow('Cirujano Dentista:', '${report.dentistName} (${report.dentistCop})'),
                    pw.SizedBox(height: 4),
                    _buildPdfMetaRow('Fecha de Emisión:', emissionDate),
                    if (formattedTotalDuration != null) ...[
                      pw.SizedBox(height: 4),
                      _buildPdfMetaRow('Duración Total Estimada del Tratamiento:', formattedTotalDuration),
                    ],
                  ],
                ),
              ),
              pw.SizedBox(height: 16),

              // ============================================================
              // TABLA DE PROCEDIMIENTOS Y PLAN DE TRATAMIENTO
              // ============================================================
              pw.Text(
                'PROCEDIMIENTOS Y PLAN DE TRATAMIENTO APROBADO',
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('#475569'),
                  letterSpacing: 0.5,
                ),
              ),
              pw.SizedBox(height: 6),

              if (items.isEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 16),
                  child: pw.Text(
                    'No hay tratamientos registrados en este reporte.',
                    style: pw.TextStyle(fontSize: 10, color: PdfColor.fromHex('#94A3B8')),
                  ),
                )
              else
                pw.Table(
                  border: pw.TableBorder.all(color: PdfColor.fromHex('#E2E8F0'), width: 0.8),
                  columnWidths: const {
                    0: pw.FlexColumnWidth(5),
                    1: pw.FlexColumnWidth(2),
                    2: pw.FlexColumnWidth(2),
                    3: pw.FlexColumnWidth(2.5),
                  },
                  children: [
                    pw.TableRow(
                      decoration: pw.BoxDecoration(color: PdfColor.fromHex('#F1F5F9')),
                      children: [
                        _buildTableHeaderCell('Procedimiento'),
                        _buildTableHeaderCell('Pieza FDI', align: pw.TextAlign.center),
                        _buildTableHeaderCell('Cant.', align: pw.TextAlign.center),
                        _buildTableHeaderCell('Importe (PEN)', align: pw.TextAlign.right),
                      ],
                    ),
                    ...items.map((it) {
                      final toothLabel = it.toothNumber != null ? 'Pieza ${it.toothNumber}' : 'General';
                      return pw.TableRow(
                        children: [
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  it.procedureName,
                                  style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#0F172A')),
                                ),
                                if (it.notes != null && it.notes!.isNotEmpty)
                                  pw.Text(
                                    it.notes!,
                                    style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#64748B')),
                                  ),
                              ],
                            ),
                          ),
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text(
                              toothLabel,
                              textAlign: pw.TextAlign.center,
                              style: pw.TextStyle(fontSize: 9, color: PdfColor.fromHex('#475569')),
                            ),
                          ),
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text(
                              '${it.quantity}',
                              textAlign: pw.TextAlign.center,
                              style: pw.TextStyle(fontSize: 9, color: PdfColor.fromHex('#475569')),
                            ),
                          ),
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text(
                              'S/ ${it.subtotal.toStringAsFixed(2)}',
                              textAlign: pw.TextAlign.right,
                              style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#0284C7')),
                            ),
                          ),
                        ],
                      );
                    }),
                  ],
                ),

              pw.SizedBox(height: 10),

              // ============================================================
              // TOTAL Y DURACIÓN DEL PRESUPUESTO
              // ============================================================
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  if (formattedTotalDuration != null)
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: pw.BoxDecoration(
                        color: PdfColor.fromHex('#EFF6FF'),
                        borderRadius: pw.BorderRadius.circular(6),
                        border: pw.Border.all(color: PdfColor.fromHex('#BFDBFE')),
                      ),
                      child: pw.Row(
                        mainAxisSize: pw.MainAxisSize.min,
                        children: [
                          pw.Text(
                            'Duración Total: ',
                            style: pw.TextStyle(
                              fontSize: 9.5,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColor.fromHex('#1E40AF'),
                            ),
                          ),
                          pw.Text(
                            formattedTotalDuration,
                            style: pw.TextStyle(
                              fontSize: 9.5,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColor.fromHex('#0284C7'),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    pw.SizedBox(),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: pw.BoxDecoration(
                      color: PdfColor.fromHex('#F0FDF4'),
                      borderRadius: pw.BorderRadius.circular(6),
                      border: pw.Border.all(color: PdfColor.fromHex('#86EFAC')),
                    ),
                    child: pw.Text(
                      'TOTAL ESTIMADO: S/ ${totalAmount.toStringAsFixed(2)} PEN',
                      style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromHex('#15803D'),
                      ),
                    ),
                  ),
                ],
              ),

              pw.Spacer(),

              // ============================================================
              // SELLO DE INTEGRIDAD Y DESCARGO LEGAL
              // ============================================================
              pw.Divider(thickness: 1, color: PdfColor.fromHex('#CBD5E1')),
              pw.SizedBox(height: 8),
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(
                    width: 14,
                    height: 14,
                    decoration: pw.BoxDecoration(
                      color: PdfColor.fromHex('#16A34A'),
                      shape: pw.BoxShape.circle,
                    ),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'Integridad Criptográfica del Documento: ${report.hashSignature}',
                          style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#1E293B')),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          report.disclaimer,
                          style: pw.TextStyle(fontSize: 7.5, color: PdfColor.fromHex('#64748B'), lineSpacing: 1.2),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 8),
              pw.Center(
                child: pw.Text(
                  'Emitido mediante el sistema DentiScan - Documento Clínico Oficial Odontológico',
                  style: pw.TextStyle(fontSize: 7, color: PdfColor.fromHex('#94A3B8')),
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _buildTableHeaderCell(String text, {pw.TextAlign align = pw.TextAlign.left}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(6),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: pw.FontWeight.bold,
          color: PdfColor.fromHex('#334155'),
        ),
      ),
    );
  }

  static pw.Widget _buildPdfMetaRow(String label, String value) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(fontSize: 9, color: PdfColor.fromHex('#64748B')),
        ),
        pw.Text(
          value,
          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#0F172A')),
        ),
      ],
    );
  }

  /// Calcula el hash SHA-256 sobre los bytes reales del documento PDF.
  static String computeSha256(Uint8List bytes) {
    return sha256.convert(bytes).toString();
  }

  /// Formatea el tamaño real de bytes a string legible (KB o MB).
  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  /// Guarda el documento PDF en el almacenamiento accesible del dispositivo Android.
  /// Prioriza el directorio público de Descargas (/storage/emulated/0/Download)
  /// con fallback seguro al directorio de documentos de la aplicación.
  static Future<File> savePdfLocally(Uint8List bytes, String filename) async {
    // 1. Validar firma inicial %PDF-
    if (bytes.length < 5 ||
        bytes[0] != 0x25 ||
        bytes[1] != 0x50 ||
        bytes[2] != 0x44 ||
        bytes[3] != 0x46 ||
        bytes[4] != 0x2D) {
      throw Exception('Los datos no corresponden a un documento PDF válido (%PDF-).');
    }

    String safeName = filename.endsWith('.pdf') ? filename : '$filename.pdf';

    Directory? targetDir;

    final isTestEnv = Platform.environment.containsKey('FLUTTER_TEST') ||
        WidgetsBinding.instance.runtimeType.toString().contains('Test');

    if (isTestEnv) {
      targetDir = Directory.systemTemp;
    } else {
      try {
        // Intentar ubicar Descargas en Android
        if (Platform.isAndroid) {
          final downloadDir = Directory('/storage/emulated/0/Download');
          if (downloadDir.existsSync()) {
            targetDir = downloadDir;
          }
        }

        if (targetDir == null) {
          final extDirs = await getExternalStorageDirectories(type: StorageDirectory.downloads);
          if (extDirs != null && extDirs.isNotEmpty) {
            targetDir = extDirs.first;
          }
        }

        targetDir ??= await getApplicationDocumentsDirectory();
      } catch (_) {
        targetDir = Directory.systemTemp;
      }
    }

    final targetPath = '${targetDir.path}/$safeName';
    final file = File(targetPath);
    file.writeAsBytesSync(bytes, flush: true);

    if (!file.existsSync() || file.lengthSync() == 0) {
      throw Exception('No se pudo verificar el archivo guardado en $targetPath');
    }

    return file;
  }

  /// Abre el menú nativo de compartir de Android (Share Sheet) con el archivo PDF real.
  static Future<ShareResult> sharePdfNative({
    required Uint8List bytes,
    required String filename,
    String? subject,
    String? text,
  }) async {
    Directory tempDir;
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      tempDir = Directory.systemTemp;
    } else {
      try {
        tempDir = await getTemporaryDirectory();
      } catch (_) {
        tempDir = Directory.systemTemp;
      }
    }
    final safeName = filename.endsWith('.pdf') ? filename : '$filename.pdf';
    final tempFile = File('${tempDir.path}/$safeName');
    await tempFile.writeAsBytes(bytes, flush: true);

    final xFile = XFile(
      tempFile.path,
      mimeType: 'application/pdf',
      name: safeName,
    );

    return SharePlus.instance.share(
      ShareParams(
        files: [xFile],
        subject: subject ?? 'Reporte Clínico Oficial DentiScan',
        text: text ?? 'Se adjunta el reporte clínico oficial emitido por DentiScan.',
      ),
    );
  }
}
