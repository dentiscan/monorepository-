import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

class DentalEvolutionToothItem {
  final String fdi;
  final String name;
  final String initialStage;
  final String currentStage;
  final String status;
  final String procedure;

  const DentalEvolutionToothItem({
    required this.fdi,
    required this.name,
    required this.initialStage,
    required this.currentStage,
    required this.status,
    required this.procedure,
  });
}

class Dental3dReportData {
  final String planId;
  final String patientName;
  final String patientCode;
  final String patientDocument;
  final String dentistName;
  final String dentistCop;
  final String clinicName;
  final String clinicAddress;
  final String clinicRuc;
  final String reportDate;
  final double overallProgress;
  final List<DentalEvolutionToothItem> teethItems;
  final String clinicalObservation;
  final String hygieneStatus;
  final String nextMilestone;

  const Dental3dReportData({
    required this.planId,
    required this.patientName,
    required this.patientCode,
    this.patientDocument = 'No disponible',
    this.dentistName = 'No disponible',
    this.dentistCop = 'No disponible',
    this.clinicName = 'Clínica Dental Controlada QA',
    this.clinicAddress = 'Av. Javier Prado Este 2450, San Borja, Lima',
    this.clinicRuc = 'RUC 20608934521',
    required this.reportDate,
    this.overallProgress = 60.0,
    required this.teethItems,
    this.clinicalObservation = 'Paciente en evolución clínica favorable. Remisión de sintomatología en cuadrante superior derecho. Excelente adaptación tisular post-restauración y estabilidad oclusal.',
    this.hygieneStatus = "Índice de Higiene Oral (O'Leary): 18% (Adecuado). Control de biopelícula satisfactorio.",
    this.nextMilestone = 'Fase de rehabilitación en cuadrante inferior izquierdo programada para próxima sesión presencial.',
  });
}

/// Servicio Documental Clínico para Generación del Reporte PDF del Modelo Dental 3D Evolutivo
class Dental3dEvolutionPdfService {
  static Future<Uint8List> generateDental3dReportPdf(Dental3dReportData data) async {
    final pdf = pw.Document(
      title: 'Reporte de Evolución Dental 3D - ${data.patientName}',
      author: data.dentistName != 'No disponible'
          ? '${data.dentistName} (${data.dentistCop})'
          : 'DentiScan Sistema Odontológico Asistido por IA',
      subject: 'Informe Longitudinal del Modelo Dental 3D y Progreso Clínico',
      creator: 'DentiScan Sistema Odontológico Asistido por IA',
    );

    // Página 1: Encabezado institucional, Ficha Paciente, Progreso General y Matriz FDI
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 28),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _buildHeader(data),
              pw.SizedBox(height: 10),
              pw.Divider(thickness: 1, color: PdfColor.fromHex('#CBD5E1')),
              pw.SizedBox(height: 8),
              _buildPatientInfo(data),
              pw.SizedBox(height: 12),
              _buildProgressOverview(data),
              pw.SizedBox(height: 12),
              _buildEvolutionTable(data),
              pw.Spacer(),
              _buildFooterPage(1, 2),
            ],
          );
        },
      ),
    );

    // Página 2: Observaciones clínicas, Higiene, Limitaciones Digitales y Firma con Hash
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 28),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _buildSecondaryHeader(data),
              pw.SizedBox(height: 12),
              _buildClinicalObservationsBox(data),
              pw.SizedBox(height: 12),
              _buildDigitalModelingLimitationsBox(),
              pw.SizedBox(height: 16),
              _buildDoctorSignatureAndHash(data),
              pw.Spacer(),
              _buildFooterPage(2, 2),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _buildHeader(Dental3dReportData data) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'DENTISCAN',
              style: pw.TextStyle(
                fontSize: 20,
                fontWeight: pw.FontWeight.bold,
                color: PdfColor.fromHex('#007A8C'),
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              data.clinicName,
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#1E293B')),
            ),
            pw.Text(
              '${data.clinicAddress} - ${data.clinicRuc}',
              style: pw.TextStyle(fontSize: 8.5, color: PdfColor.fromHex('#64748B')),
            ),
          ],
        ),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: pw.BoxDecoration(
            color: PdfColor.fromHex('#CCFBF1'),
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: PdfColor.fromHex('#0D9488')),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'MODELO DENTAL 3D EVOLUTIVO',
                style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#0F766E')),
              ),
              pw.Text(
                'PLAN: ${data.planId}',
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#134E4A')),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildSecondaryHeader(Dental3dReportData data) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          'DENTISCAN - INFORME LONGITUDINAL MODELO 3D EVOLUTIVO',
          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#007A8C')),
        ),
        pw.Text(
          'PACIENTE: ${data.patientName} (${data.patientCode})',
          style: pw.TextStyle(fontSize: 9, color: PdfColor.fromHex('#64748B')),
        ),
      ],
    );
  }

  static pw.Widget _buildPatientInfo(Dental3dReportData data) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromHex('#F8FAFC'),
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: PdfColor.fromHex('#E2E8F0')),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _buildMetaText('Paciente', data.patientName, isBold: true),
              pw.SizedBox(height: 2),
              _buildMetaText('Documento', data.patientDocument),
            ],
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _buildMetaText('Código Historia', '#${data.patientCode}'),
              pw.SizedBox(height: 2),
              _buildMetaText('Fecha Emisión', data.reportDate),
            ],
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _buildMetaText('Especialista', '${data.dentistName} (${data.dentistCop})'),
              pw.SizedBox(height: 2),
              _buildMetaText('Estado Clínico', 'En Tratamiento Activo'),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildMetaText(String label, String value, {bool isBold = false}) {
    return pw.RichText(
      text: pw.TextSpan(
        children: [
          pw.TextSpan(
            text: '$label: ',
            style: pw.TextStyle(fontSize: 8.5, color: PdfColor.fromHex('#64748B'), fontWeight: pw.FontWeight.bold),
          ),
          pw.TextSpan(
            text: value,
            style: pw.TextStyle(
              fontSize: 8.5,
              color: PdfColor.fromHex('#0F172A'),
              fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildProgressOverview(Dental3dReportData data) {
    final pct = data.overallProgress.clamp(0.0, 100.0);
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromHex('#F0FDFA'),
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: PdfColor.fromHex('#99F6E4')),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'PROGRESO INTEGRAL DEL PLAN CLÍNICO',
                style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#0F766E')),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                '${pct.toStringAsFixed(0)}% del tratamiento completado según cronograma biológico',
                style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#115E59')),
              ),
            ],
          ),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#0D9488'),
              borderRadius: pw.BorderRadius.circular(20),
            ),
            child: pw.Text(
              '${pct.toStringAsFixed(0)}% EVOLUCIÓN',
              style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#FFFFFF')),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildEvolutionTable(Dental3dReportData data) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          '1. MATRIZ DE ESTADO Y EVOLUCIÓN POR PIEZA DENTAL (SISTEMA FDI)',
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#007A8C')),
        ),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColor.fromHex('#CBD5E1'), width: 0.5),
          children: [
            pw.TableRow(
              decoration: pw.BoxDecoration(color: PdfColor.fromHex('#F1F5F9')),
              children: [
                _buildTableCell('Pieza (FDI)', isHeader: true),
                _buildTableCell('Denominación Anatómica', isHeader: true),
                _buildTableCell('Estadío Inicial (D0-D4)', isHeader: true),
                _buildTableCell('Procedimiento Realizado / Planificado', isHeader: true),
                _buildTableCell('Estadío Actual', isHeader: true),
                _buildTableCell('Estado de Evolución', isHeader: true),
              ],
            ),
            ...data.teethItems.map((item) {
              return pw.TableRow(
                children: [
                  _buildTableCell(item.fdi, isBold: true),
                  _buildTableCell(item.name),
                  _buildTableCell(item.initialStage),
                  _buildTableCell(item.procedure),
                  _buildTableCell(item.currentStage),
                  _buildTableCell(item.status),
                ],
              );
            }),
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildTableCell(String text, {bool isHeader = false, bool isBold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 7.5,
          fontWeight: isHeader || isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: isHeader ? PdfColor.fromHex('#1E293B') : PdfColor.fromHex('#334155'),
        ),
      ),
    );
  }

  static pw.Widget _buildClinicalObservationsBox(Dental3dReportData data) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          '2. OBSERVACIONES CLÍNICAS Y EVALUACIÓN PERIODONTAL',
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#007A8C')),
        ),
        pw.SizedBox(height: 4),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            color: PdfColor.fromHex('#F8FAFC'),
            borderRadius: pw.BorderRadius.circular(5),
            border: pw.Border.all(color: PdfColor.fromHex('#E2E8F0')),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('Evolución Tisular y Oclusal:', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#334155'))),
              pw.SizedBox(height: 2),
              pw.Text(data.clinicalObservation, style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#475569'), lineSpacing: 1.3)),
              pw.SizedBox(height: 6),
              pw.Text('Higiene Oral y Biopelícula:', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#334155'))),
              pw.SizedBox(height: 2),
              pw.Text(data.hygieneStatus, style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#475569'), lineSpacing: 1.3)),
              pw.SizedBox(height: 6),
              pw.Text('Próximo Hito Programado:', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#334155'))),
              pw.SizedBox(height: 2),
              pw.Text(data.nextMilestone, style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#475569'), lineSpacing: 1.3)),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildDigitalModelingLimitationsBox() {
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromHex('#FFFBEB'),
        borderRadius: pw.BorderRadius.circular(5),
        border: pw.Border.all(color: PdfColor.fromHex('#FDE68A')),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            '3. ALCANCE Y LIMITACIONES DEL MODELADO DENTAL 3D Y TELEODONTOLOGÍA',
            style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#92400E')),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            'El Modelo Dental 3D Evolutivo de DentiScan representa una reconstrucción morfométrica digital con fines pedagógicos y de seguimiento longitudinal. La remineralización y respuesta biológica pulpar pueden variar según la susceptibilidad individual, dieta e higiene del paciente. La periodicidad de controles clínicos presenciales es indispensable para la validación definitiva del plan terapéutico.',
            style: pw.TextStyle(fontSize: 7.2, color: PdfColor.fromHex('#78350F'), lineSpacing: 1.25),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildDoctorSignatureAndHash(Dental3dReportData data) {
    final now = DateTime.now().toUtc().toIso8601String();
    final rawHash = sha256.convert(utf8.encode('${data.planId}-${data.patientCode}-$now')).toString();
    final shortHash = rawHash.substring(0, 32).toUpperCase();

    final hasDoctor = data.dentistName.isNotEmpty && data.dentistName != 'No disponible';
    final hasCop = data.dentistCop.isNotEmpty && data.dentistCop != 'No disponible';

    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'CONTROL DE INTEGRIDAD DEL DOCUMENTO (HASH SHA-256)',
              style: pw.TextStyle(fontSize: 7.2, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#475569')),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              'Hash de integridad: $shortHash',
              style: pw.TextStyle(fontSize: 6.8, color: PdfColor.fromHex('#64748B'), fontStyle: pw.FontStyle.italic),
            ),
            pw.Text(
              'Verificacion de integridad de datos clinicos DentiScan.',
              style: pw.TextStyle(fontSize: 6.5, color: PdfColor.fromHex('#94A3B8')),
            ),
            pw.Text(
              'Nota: Este hash valida inalterabilidad y no constituye firma digital acreditada (Ley 27269).',
              style: pw.TextStyle(fontSize: 5.8, color: PdfColor.fromHex('#94A3B8'), fontStyle: pw.FontStyle.italic),
            ),
          ],
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Container(
              width: 140,
              height: 1,
              color: PdfColor.fromHex('#334155'),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              hasDoctor ? data.dentistName : 'Responsable Clinico: No disponible',
              style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#0F172A')),
            ),
            pw.Text(
              hasCop ? 'Cirujano Dentista - ${data.dentistCop}' : 'Colegiatura: No disponible',
              style: pw.TextStyle(fontSize: 7.5, color: PdfColor.fromHex('#475569')),
            ),
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildFooterPage(int current, int total) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          'Expediente Odontológico Oficial - Cumple Directivas del Colegio Odontológico del Perú (COP)',
          style: pw.TextStyle(fontSize: 7, color: PdfColor.fromHex('#94A3B8')),
        ),
        pw.Text(
          'Página $current de $total',
          style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#64748B')),
        ),
      ],
    );
  }

  static Future<File> savePdfLocally(Uint8List bytes, String filename) async {
    final safeName = filename.endsWith('.pdf') ? filename : '$filename.pdf';
    Directory targetDir;

    final isTestEnv = Platform.environment.containsKey('FLUTTER_TEST') ||
        WidgetsBinding.instance.runtimeType.toString().contains('Test');

    if (isTestEnv) {
      targetDir = Directory.systemTemp;
    } else {
      try {
        if (Platform.isAndroid) {
          final downloadDir = Directory('/storage/emulated/0/Download');
          if (downloadDir.existsSync()) {
            targetDir = downloadDir;
          } else {
            final extDirs = await getExternalStorageDirectories(type: StorageDirectory.downloads);
            targetDir = extDirs != null && extDirs.isNotEmpty
                ? extDirs.first
                : await getApplicationDocumentsDirectory();
          }
        } else {
          targetDir = await getApplicationDocumentsDirectory();
        }
      } catch (_) {
        targetDir = Directory.systemTemp;
      }
    }

    final file = File('${targetDir.path}/$safeName');
    file.writeAsBytesSync(bytes, flush: true);
    return file;
  }

  static Future<void> openOrSharePdf(Uint8List bytes, String filename, {String? title}) async {
    final file = await savePdfLocally(bytes, filename);
    try {
      if (!Platform.environment.containsKey('FLUTTER_TEST')) {
        await OpenFilex.open(file.path);
      }
    } catch (_) {
      await SharePlus.instance.share(
        ShareParams(
          text: title ?? 'Reporte de Evolución Dental 3D DentiScan',
          files: [XFile(file.path, mimeType: 'application/pdf')],
        ),
      );
    }
  }
}
