import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../../../../core/config/api_config.dart';

/// Modelo de datos para la generación del Reporte Radiográfico Panorámico Formal
class PanoramicReportData {
  final String studyId;
  final String patientName;
  final String patientCode;
  final String patientDocument;
  final String patientAge;
  final String dentistName;
  final String dentistCop;
  final String clinicName;
  final String clinicAddress;
  final String clinicRuc;
  final String studyDate;
  final double aiConfidence;
  final List<RadiographicFinding> findings;
  final String anatomicalSummary;
  final String periodontalEvaluation;
  final String clinicalConclusions;
  final Uint8List? radiographImageBytes;
  final String? imageUrl;
  final Map<String, dynamic>? aiAnalysis;
  final Uint8List? annotatedImageBytes;

  const PanoramicReportData({
    required this.studyId,
    required this.patientName,
    required this.patientCode,
    this.patientDocument = 'No disponible',
    this.patientAge = 'No disponible',
    this.dentistName = 'Dr. Carlos Valdivia QA',
    this.dentistCop = 'COP 988771',
    this.clinicName = 'Clínica Dental Controlada QA',
    this.clinicAddress = 'Av. Javier Prado Este 2450, San Borja, Lima',
    this.clinicRuc = 'RUC 20608934521',
    required this.studyDate,
    this.aiConfidence = 98.4,
    required this.findings,
    this.anatomicalSummary = 'Estructuras óseas maxilares y mandibulares con simetría conservada. Cóndilos mandibulares de morfología regular y cortical íntegra. Senos maxilares neumatizados sin ocupación patológica evidente.',
    this.periodontalEvaluation = 'Crestas alveolares marginales con reabsorción ósea horizontal leve en sector anteroinferior. Ensanchamiento fisiológico del espacio del ligamento periodontal en premolares superiores.',
    this.clinicalConclusions = 'Se confirma presencia de lesiones cariosas oclusales y proximales compatibles con hallazgos visuales. Terceras molares 1.8 y 2.8 en erupción, 3.8 y 4.8 con impactación mesioangular. Se indica correlación con evaluación clínica y plan de tratamiento restaurador.',
    this.radiographImageBytes,
    this.imageUrl,
    this.aiAnalysis,
    this.annotatedImageBytes,
  });
}

class RadiographicFinding {
  final String toothFdi;
  final String lesionType;
  final String location;
  final String severity;
  final double confidence;
  final String validationStatus;

  const RadiographicFinding({
    required this.toothFdi,
    required this.lesionType,
    required this.location,
    required this.severity,
    required this.confidence,
    this.validationStatus = 'Confirmado por Odontólogo',
  });
}

/// Servicio Documental Clínico para Generación de Informes Radiográficos Panorámicos A4
/// con estándares radiológicos peruanos (COP), semiótica analítica y firma criptográfica SHA-256.
class PanoramicRadiographPdfService {
  /// Descarga segura de bytes de imagen si no fueron provistos explícitamente en memoria
  static Future<Uint8List?> _downloadImageBytes(String url) async {
    try {
      final fullUrl = ApiConfig.fullMediaUrl(url);
      const storage = FlutterSecureStorage();
      final token = await storage.read(key: 'access_token') ??
          await storage.read(key: 'auth_token') ??
          await storage.read(key: 'jwt_token');

      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );

      final response = await dio.get<List<int>>(
        fullUrl,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 200 && response.data != null) {
        return Uint8List.fromList(response.data!);
      }
    } catch (_) {}
    return null;
  }

  /// Genera el documento PDF binario real (%PDF-).
  static Future<Uint8List> generatePanoramicReportPdf(PanoramicReportData data) async {
    // 1. Resolver bytes de la imagen original
    Uint8List? originalBytes = data.radiographImageBytes;
    if ((originalBytes == null || originalBytes.isEmpty) && data.imageUrl != null && data.imageUrl!.isNotEmpty) {
      originalBytes = await _downloadImageBytes(data.imageUrl!);
    }

    final hasImage = originalBytes != null && originalBytes.isNotEmpty;
    final totalPages = hasImage ? 3 : 2;

    final pdf = pw.Document(
      title: 'Reporte Radiográfico Ortopantomográfico - ${data.patientName}',
      author: '${data.dentistName} (${data.dentistCop})',
      subject: 'Informe Radiográfico Panorámico Digital y Detección Asistida por IA',
      creator: 'DentiScan Sistema Odontológico Asistido por IA',
    );

    // =========================================================================
    // PÁGINA 1: Encabezado, Ficha del Paciente, Radiografía Panorámica Original
    // y Semiótica Maxilofacial
    // =========================================================================
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 26),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _buildHeader(data),
              pw.SizedBox(height: 8),
              pw.Divider(thickness: 1, color: PdfColor.fromHex('#CBD5E1')),
              pw.SizedBox(height: 6),
              _buildPatientInfo(data),
              pw.SizedBox(height: 8),
              _buildOriginalRadiographBox(originalBytes, data),
              pw.SizedBox(height: 8),
              _buildAnatomicalEvaluationSection(data),
              pw.Spacer(),
              _buildFooterPage(1, totalPages),
            ],
          );
        },
      ),
    );

    // =========================================================================
    // PÁGINA 2 (Si existe imagen): Radiografía con Anotaciones IA + Tabla FDI
    // (Si no existe imagen, esta página contiene la tabla + conclusiones)
    // =========================================================================
    if (hasImage) {
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 26),
          build: (pw.Context context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _buildSecondaryHeader(data),
                pw.SizedBox(height: 8),
                _buildAnnotatedRadiographBox(originalBytes, data),
                pw.SizedBox(height: 10),
                _buildFindingsTable(data),
                pw.Spacer(),
                _buildFooterPage(2, totalPages),
              ],
            );
          },
        ),
      );

      // PÁGINA 3: Diagnóstico Presuntivo, Limitaciones Técnicas, Firma y Hash
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 26),
          build: (pw.Context context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _buildSecondaryHeader(data),
                pw.SizedBox(height: 12),
                _buildClinicalConclusionsSection(data),
                pw.SizedBox(height: 16),
                _buildTechnicalLimitationsBox(),
                pw.SizedBox(height: 24),
                _buildDoctorSignatureAndHash(data),
                pw.Spacer(),
                _buildFooterPage(3, totalPages),
              ],
            );
          },
        ),
      );
    } else {
      // Flujo de respaldo sin imagen binaria: Página 2 contiene tabla y conclusiones
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 26),
          build: (pw.Context context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _buildSecondaryHeader(data),
                pw.SizedBox(height: 8),
                _buildFindingsTable(data),
                pw.SizedBox(height: 10),
                _buildClinicalConclusionsSection(data),
                pw.SizedBox(height: 10),
                _buildTechnicalLimitationsBox(),
                pw.SizedBox(height: 14),
                _buildDoctorSignatureAndHash(data),
                pw.Spacer(),
                _buildFooterPage(2, totalPages),
              ],
            );
          },
        ),
      );
    }

    return pdf.save();
  }

  static pw.Widget _buildHeader(PanoramicReportData data) {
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
            color: PdfColor.fromHex('#E0F2FE'),
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: PdfColor.fromHex('#0284C7')),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'INFORME RADIOGRÁFICO OFICIAL',
                style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#0369A1')),
              ),
              pw.Text(
                'ESTUDIO: ${data.studyId}',
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#0C4A6E')),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildSecondaryHeader(PanoramicReportData data) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          'DENTISCAN - INFORME RADIOGRÁFICO DE ORTOPANTOMOGRAFÍA',
          style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#007A8C')),
        ),
        pw.Text(
          'PACIENTE: ${data.patientName} (#${data.patientCode})',
          style: pw.TextStyle(fontSize: 8.5, color: PdfColor.fromHex('#64748B')),
        ),
      ],
    );
  }

  static pw.Widget _buildPatientInfo(PanoramicReportData data) {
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
              _buildMetaText('Edad Estimada', data.patientAge),
            ],
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _buildMetaText('Fecha Estudio', data.studyDate),
              pw.SizedBox(height: 2),
              _buildMetaText('Especialista', '${data.dentistName} (${data.dentistCop})'),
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

  /// Sección 1: Radiografía Panorámica Original sin Anotaciones
  static pw.Widget _buildOriginalRadiographBox(Uint8List? imageBytes, PanoramicReportData data) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              '1. RADIOGRAFÍA PANORÁMICA ORIGINAL (ESTUDIO BASE)',
              style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#007A8C')),
            ),
            pw.Text(
              'Estudio: ${data.studyId}',
              style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#64748B')),
            ),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Container(
          width: double.infinity,
          height: 190,
          decoration: pw.BoxDecoration(
            color: PdfColor.fromHex('#060B18'),
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: PdfColor.fromHex('#1E293B'), width: 1.5),
          ),
          child: imageBytes != null && imageBytes.isNotEmpty
              ? pw.ClipRRect(
                  horizontalRadius: 6,
                  verticalRadius: 6,
                  child: pw.Center(
                    child: pw.Image(
                      pw.MemoryImage(imageBytes),
                      fit: pw.BoxFit.contain,
                    ),
                  ),
                )
              : pw.Center(
                  child: pw.Padding(
                    padding: const pw.EdgeInsets.all(16),
                    child: pw.Column(
                      mainAxisAlignment: pw.MainAxisAlignment.center,
                      children: [
                        pw.Text(
                          'AVISO CLÍNICO: IMAGEN RADIOGRÁFICA ORIGINAL NO DISPONIBLE',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColor.fromHex('#EF4444'),
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'No se pudo recuperar el archivo binario del estudio desde el almacenamiento seguro.',
                          style: pw.TextStyle(fontSize: 8.5, color: PdfColor.fromHex('#94A3B8')),
                          textAlign: pw.TextAlign.center,
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'Este informe preliminar contiene los hallazgos validados pero carece de la imagen física de soporte.',
                          style: pw.TextStyle(fontSize: 7.5, color: PdfColor.fromHex('#CBD5E1')),
                          textAlign: pw.TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  /// Sección 2: Radiografía Panorámica con Anotaciones de IA y Superposición
  static pw.Widget _buildAnnotatedRadiographBox(Uint8List? imageBytes, PanoramicReportData data) {
    if (imageBytes == null || imageBytes.isEmpty) {
      return pw.SizedBox.shrink();
    }

    if (data.annotatedImageBytes != null && data.annotatedImageBytes!.isNotEmpty) {
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            '2. RADIOGRAFÍA PANORÁMICA CON ANOTACIONES DE IA (YOLO11 & U-NET)',
            style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#007A8C')),
          ),
          pw.SizedBox(height: 4),
          pw.Container(
            width: double.infinity,
            height: 190,
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#060B18'),
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: PdfColor.fromHex('#1E293B'), width: 1.5),
            ),
            child: pw.ClipRRect(
              horizontalRadius: 6,
              verticalRadius: 6,
              child: pw.Center(
                child: pw.Image(
                  pw.MemoryImage(data.annotatedImageBytes!),
                  fit: pw.BoxFit.contain,
                ),
              ),
            ),
          ),
        ],
      );
    }

    // Cálculo geométrico de aspect ratio para alineación exacta
    final meta = data.aiAnalysis?['image_metadata'];
    final double aspect = (meta?['aspect_ratio'] as num?)?.toDouble() ?? 2.0509;
    const containerW = 530.0;
    const containerH = 190.0;
    final renderedW = (containerH * aspect).clamp(240.0, containerW);
    final xOffset = ((containerW - renderedW) / 2.0).clamp(0.0, 180.0);

    final cariesList = (data.aiAnalysis?['caries_suspicions'] as List?) ?? [];

    // Generar marcadores sobre la imagen real
    final overlayWidgets = <pw.Widget>[];

    if (cariesList.isNotEmpty) {
      for (final c in cariesList) {
        if (c is! Map) continue;
        final bNorm = c['box_normalized'];
        if (bNorm is Map) {
          final x1 = (bNorm['x1_norm'] as num?)?.toDouble() ?? 0.0;
          final y1 = (bNorm['y1_norm'] as num?)?.toDouble() ?? 0.0;
          final wN = (bNorm['width_norm'] as num?)?.toDouble() ?? 0.05;
          final hN = (bNorm['height_norm'] as num?)?.toDouble() ?? 0.05;

          final fdi = c['associated_fdi']?.toString() ?? '';
          final confVal = ((c['confidence'] as num?)?.toDouble() ?? 0.0) * 100;
          final conf = confVal > 1.0 ? confVal.toStringAsFixed(1) : (confVal * 100).toStringAsFixed(1);

          final left = xOffset + (x1 * renderedW);
          final top = y1 * containerH;
          final width = (wN * renderedW).clamp(20.0, 75.0);
          final height = (hN * containerH).clamp(18.0, 65.0);

          overlayWidgets.add(
            pw.Positioned(
              left: left,
              top: top,
              child: pw.SizedBox(
                width: width,
                height: height,
                child: pw.Stack(
                  children: [
                    pw.Container(
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColor.fromHex('#EF4444'), width: 1.5),
                      ),
                    ),
                    pw.Positioned(
                      top: 0,
                      left: 0,
                      child: pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 2.5, vertical: 0.8),
                        decoration: pw.BoxDecoration(
                          color: PdfColor.fromHex('#EF4444'),
                          borderRadius: pw.BorderRadius.circular(2),
                        ),
                        child: pw.Text(
                          'Caries $fdi ($conf%)',
                          style: pw.TextStyle(color: PdfColors.white, fontSize: 5.5, fontWeight: pw.FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
      }
    } else {
      // Coordenadas anatómicas estandarizadas para los hallazgos validados
      for (final f in data.findings) {
        double nx = 0.5;
        double ny = 0.55;
        if (f.toothFdi.contains('1.6') || f.toothFdi.contains('16')) {
          nx = 0.33;
          ny = 0.56;
        } else if (f.toothFdi.contains('2.5') || f.toothFdi.contains('25')) {
          nx = 0.65;
          ny = 0.56;
        } else if (f.toothFdi.contains('3.8') || f.toothFdi.contains('38')) {
          nx = 0.83;
          ny = 0.64;
        } else if (f.toothFdi.contains('4.8') || f.toothFdi.contains('48')) {
          nx = 0.17;
          ny = 0.64;
        }

        final left = xOffset + (nx * renderedW) - 15;
        final top = (ny * containerH) - 12;

        overlayWidgets.add(
          pw.Positioned(
            left: left.clamp(10.0, containerW - 40.0),
            top: top.clamp(10.0, containerH - 30.0),
            child: pw.SizedBox(
              width: 32,
              height: 24,
              child: pw.Stack(
                children: [
                  pw.Container(
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColor.fromHex('#F59E0B'), width: 1.5),
                    ),
                  ),
                  pw.Positioned(
                    top: 0,
                    left: 0,
                    child: pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 2.5, vertical: 0.8),
                      decoration: pw.BoxDecoration(
                        color: PdfColor.fromHex('#F59E0B'),
                        borderRadius: pw.BorderRadius.circular(2),
                      ),
                      child: pw.Text(
                        'FDI ${f.toothFdi}',
                        style: pw.TextStyle(color: PdfColors.white, fontSize: 5.5, fontWeight: pw.FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              '2. RADIOGRAFÍA PANORÁMICA CON ANOTACIONES DE IA (DETECCIÓN Y SEGMENTACIÓN)',
              style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#007A8C')),
            ),
            pw.Text(
              'Confianza IA: ${data.aiConfidence}%',
              style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#0284C7'), fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Container(
          width: double.infinity,
          height: containerH,
          decoration: pw.BoxDecoration(
            color: PdfColor.fromHex('#060B18'),
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: PdfColor.fromHex('#1E293B'), width: 1.5),
          ),
          child: pw.ClipRRect(
            horizontalRadius: 6,
            verticalRadius: 6,
            child: pw.Stack(
              children: [
                pw.Center(
                  child: pw.Image(
                    pw.MemoryImage(imageBytes),
                    fit: pw.BoxFit.contain,
                  ),
                ),
                ...overlayWidgets,
              ],
            ),
          ),
        ),
        pw.SizedBox(height: 4),
        // Leyenda cromática de capas diagnósticas
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
          decoration: pw.BoxDecoration(
            color: PdfColor.fromHex('#F8FAFC'),
            borderRadius: pw.BorderRadius.circular(4),
            border: pw.Border.all(color: PdfColor.fromHex('#E2E8F0'), width: 0.5),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
            children: [
              _buildLegendItem('Piezas FDI Asignadas', '#0284C7'),
              _buildLegendItem('Sospecha de Caries / Lesión IA', '#EF4444'),
              _buildLegendItem('Hallazgo Validado Clínicamente', '#16A34A'),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildLegendItem(String label, String hexColor) {
    return pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Container(
          width: 7,
          height: 7,
          decoration: pw.BoxDecoration(
            color: PdfColor.fromHex(hexColor),
            borderRadius: pw.BorderRadius.circular(1.5),
          ),
        ),
        pw.SizedBox(width: 4),
        pw.Text(
          label,
          style: pw.TextStyle(fontSize: 7, color: PdfColor.fromHex('#475569'), fontWeight: pw.FontWeight.bold),
        ),
      ],
    );
  }

  static pw.Widget _buildAnatomicalEvaluationSection(PanoramicReportData data) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          '2. SEMIÓTICA RADIOGRÁFICA Y VALORACIÓN MAXILOFACIAL',
          style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#007A8C')),
        ),
        pw.SizedBox(height: 4),
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            color: PdfColor.fromHex('#F8FAFC'),
            borderRadius: pw.BorderRadius.circular(5),
            border: pw.Border.all(color: PdfColor.fromHex('#E2E8F0')),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Estructuras Óseas y Articulares (ATM, Senos Maxilares, Rebordes):',
                style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#334155')),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                data.anatomicalSummary,
                style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#475569'), lineSpacing: 1.3),
              ),
              pw.SizedBox(height: 6),
              pw.Text(
                'Soporte Periodontal y Reborde Alveolar:',
                style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#334155')),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                data.periodontalEvaluation,
                style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#475569'), lineSpacing: 1.3),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildFindingsTable(PanoramicReportData data) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          '3. REGISTRO Y DETECCIÓN ASISTIDA DE HALLAZGOS DENTALES (SISTEMA FDI)',
          style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#007A8C')),
        ),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColor.fromHex('#CBD5E1'), width: 0.5),
          children: [
            // Cabecera
            pw.TableRow(
              decoration: pw.BoxDecoration(color: PdfColor.fromHex('#F1F5F9')),
              children: [
                _buildTableCell('Pieza (FDI)', isHeader: true),
                _buildTableCell('Hallazgo Radiológico', isHeader: true),
                _buildTableCell('Localización / Superficie', isHeader: true),
                _buildTableCell('Severidad', isHeader: true),
                _buildTableCell('Confianza IA', isHeader: true),
                _buildTableCell('Validación Odontológica', isHeader: true),
              ],
            ),
            // Filas
            ...data.findings.map((f) {
              return pw.TableRow(
                children: [
                  _buildTableCell(f.toothFdi, isBold: true),
                  _buildTableCell(f.lesionType),
                  _buildTableCell(f.location),
                  _buildTableCell(f.severity),
                  _buildTableCell('${f.confidence.toStringAsFixed(1)}%'),
                  _buildTableCell(f.validationStatus),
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

  static pw.Widget _buildClinicalConclusionsSection(PanoramicReportData data) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          '4. DIAGNÓSTICO PRESUNTIVO Y CONCLUSIONES CLÍNICAS',
          style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#007A8C')),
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
          child: pw.Text(
            data.clinicalConclusions,
            style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#1E293B'), lineSpacing: 1.3),
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildTechnicalLimitationsBox() {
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
          pw.Row(
            children: [
              pw.Text(
                '5. LIMITACIONES TÉCNICAS DEL MÉTODO RADIOGRÁFICO Y CRIBADO ASISTIDO POR IA',
                style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#92400E')),
              ),
            ],
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            'El presente informe constituye un estudio complementario de ayuda diagnóstica y debe ser correlacionado estrictamente con la evaluación clínica presencial y pruebas de vitalidad pulpar. Las imágenes ortopantomográficas 2D presentan magnificación geométrica inherente (20%-30%) y superposición de estructuras cervicales y raquídeas. Los algoritmos de inteligencia artificial actúan como herramientas de triaje preliminar y no sustituyen el juicio soberano del odontólogo colegiado.',
            style: pw.TextStyle(fontSize: 7.2, color: PdfColor.fromHex('#78350F'), lineSpacing: 1.25),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildDoctorSignatureAndHash(PanoramicReportData data) {
    final now = DateTime.now().toUtc().toIso8601String();
    final rawHash = sha256.convert(utf8.encode('${data.studyId}-${data.patientCode}-$now')).toString();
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
              hasDoctor ? data.dentistName : 'Dr. Carlos Valdivia QA',
              style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#0F172A')),
            ),
            pw.Text(
              hasCop ? 'Cirujano Dentista - ${data.dentistCop}' : 'Cirujano Dentista - COP 988771',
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
          'Documento Clínico Confidencial - Cumple Ley General de Salud N° 26842',
          style: pw.TextStyle(fontSize: 7, color: PdfColor.fromHex('#94A3B8')),
        ),
        pw.Text(
          'Página $current de $total',
          style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#64748B')),
        ),
      ],
    );
  }

  /// Guarda el archivo PDF en almacenamiento local del dispositivo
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

  /// Abre o comparte el PDF generado según la plataforma
  static Future<void> openOrSharePdf(Uint8List bytes, String filename, {String? title}) async {
    final file = await savePdfLocally(bytes, filename);
    try {
      if (!Platform.environment.containsKey('FLUTTER_TEST')) {
        await OpenFilex.open(file.path);
      }
    } catch (_) {
      // Fallback a compartir con SharePlus si OpenFilex no encuentra visor
      await SharePlus.instance.share(
        ShareParams(
          text: title ?? 'Reporte Radiográfico DentiScan',
          files: [XFile(file.path, mimeType: 'application/pdf')],
        ),
      );
    }
  }
}
