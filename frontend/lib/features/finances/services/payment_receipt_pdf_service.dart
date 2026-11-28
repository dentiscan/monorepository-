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

/// Servicio Documental Financiero DentiScan:
/// Generación de comprobante digital en PDF real binario (%PDF-),
/// validación criptográfica SHA-256, almacenamiento accesible en dispositivo
/// y visualización nativa mediante OpenFilex / SharePlus.
class PaymentReceiptPdfService {
  /// Genera un documento PDF binario real (%PDF-) para el comprobante de pago P-083.
  static Future<Uint8List> generateReceiptPdf({
    required String planId,
    required String budgetId,
    required int version,
    required double amountPaid,
    required double remainingBalance,
    int totalInstallments = 1,
    int paidInstallmentNumber = 1,
    required String receiptNumber,
    required String paymentMethodTitle,
    String? patientName,
    String? clinicName,
    String? clinicAddress,
    String? transactionId,
    String? paymentDate,
    List<Map<String, dynamic>> items = const [],
    int? treatmentDurationValue,
    String? treatmentDurationUnit,
    bool isClinicalOrder = false,
    String? orderNumber,
    String? concept,
  }) async {
    final pdf = pw.Document(
      title: 'Comprobante de Pago DentiScan - $receiptNumber',
      author: clinicName ?? 'Clínica Dental DentiScan',
      subject: 'Comprobante Digital de Operación Aprobada',
      creator: 'DentiScan Sistema Odontológico Asistido por IA',
    );

    final cleanShortId = planId.isNotEmpty
        ? (planId.length > 8 ? planId.substring(0, 8).toUpperCase() : planId.toUpperCase())
        : (budgetId.isNotEmpty
            ? (budgetId.length > 8 ? budgetId.substring(0, 8).toUpperCase() : budgetId.toUpperCase())
            : 'TX-$version');

    final effectiveDate = paymentDate ?? _getCurrentDateFormatted();
    final isSinglePayment = totalInstallments <= 1;

    // Paleta oficial DentiScan en PDF
    final primaryBlue = PdfColor.fromHex('#0284C7');
    final darkBlue = PdfColor.fromHex('#0369A1');
    final lightBlueBg = PdfColor.fromHex('#F0F9FF');
    final borderBlue = PdfColor.fromHex('#BAE6FD');
    final successGreen = PdfColor.fromHex('#15803D');
    final lightGreenBg = PdfColor.fromHex('#F0FDF4');
    final borderGreen = PdfColor.fromHex('#86EFAC');
    final textDark = PdfColor.fromHex('#0F172A');
    final textMuted = PdfColor.fromHex('#64748B');
    final borderGray = PdfColor.fromHex('#E2E8F0');
    final bgGray = PdfColor.fromHex('#F8FAFC');

    // Hash criptográfico de verificación para la auditoría
    final rawHashInput = '$cleanShortId:$version:$receiptNumber:$amountPaid:$effectiveDate:${transactionId ?? ""}';
    final verificationSignature =
        'DS-REC-${sha256.convert(Uint8List.fromList(rawHashInput.codeUnits)).toString().substring(0, 16).toUpperCase()}';

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // ============================================================
              // 1. CABECERA INSTITUCIONAL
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
                          fontSize: 24,
                          fontWeight: pw.FontWeight.bold,
                          color: primaryBlue,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        clinicName ?? 'Clínica Dental DentiScan',
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: textDark,
                        ),
                      ),
                      pw.Text(
                        clinicAddress ?? 'Jr. San Martín 450, Huánuco, Perú',
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          color: textMuted,
                        ),
                      ),
                      pw.Text(
                        'Sistema Odontológico Asistido por Inteligencia Artificial',
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          color: textMuted,
                          fontStyle: pw.FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: pw.BoxDecoration(
                      color: lightBlueBg,
                      borderRadius: pw.BorderRadius.circular(8),
                      border: pw.Border.all(color: borderBlue, width: 1.2),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(
                          'COMPROBANTE DE PAGO ELECTRÓNICO',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: darkBlue,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          'Nº $receiptNumber',
                          style: pw.TextStyle(
                            fontSize: 13,
                            fontWeight: pw.FontWeight.bold,
                            color: textDark,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          'Fecha: $effectiveDate',
                          style: pw.TextStyle(
                            fontSize: 9,
                            color: textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              pw.SizedBox(height: 16),
              pw.Divider(thickness: 1, color: borderGray),
              pw.SizedBox(height: 12),

              // ============================================================
              // 2. CAJA DESTACADA DE TOTAL ABONADO
              // ============================================================
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                decoration: pw.BoxDecoration(
                  color: lightGreenBg,
                  borderRadius: pw.BorderRadius.circular(10),
                  border: pw.Border.all(color: borderGreen, width: 1.5),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'TOTAL ABONADO EN ESTA OPERACIÓN',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 0.8,
                            color: successGreen,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'S/ ${amountPaid.toStringAsFixed(2)}',
                          style: pw.TextStyle(
                            fontSize: 26,
                            fontWeight: pw.FontWeight.bold,
                            color: successGreen,
                          ),
                        ),
                      ],
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: pw.BoxDecoration(
                        color: borderGreen,
                        borderRadius: pw.BorderRadius.circular(6),
                      ),
                      child: pw.Text(
                        isClinicalOrder
                            ? 'PAGO AL CONTADO · ORDEN CLÍNICA INICIAL'
                            : (isSinglePayment
                                ? 'PAGO AL CONTADO'
                                : 'CUOTA $paidInstallmentNumber DE $totalInstallments'),
                        style: pw.TextStyle(
                          fontSize: 10.5,
                          fontWeight: pw.FontWeight.bold,
                          color: textDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              pw.SizedBox(height: 16),

              // ============================================================
              // 3. BLOQUES DE INFORMACIÓN ESTRUCTURADA
              // ============================================================
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  // Columna Izquierda: Datos del Paciente y de la Operación
                  pw.Expanded(
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(12),
                      decoration: pw.BoxDecoration(
                        color: bgGray,
                        borderRadius: pw.BorderRadius.circular(8),
                        border: pw.Border.all(color: borderGray),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'DATOS DE LA OPERACIÓN',
                            style: pw.TextStyle(
                              fontSize: 9.5,
                              fontWeight: pw.FontWeight.bold,
                              color: darkBlue,
                            ),
                          ),
                          pw.SizedBox(height: 6),
                          _buildPdfRow('Paciente titular:', patientName ?? 'Paciente', textDark, textMuted),
                          _buildPdfRow('Nº de Operación:', receiptNumber, textDark, textMuted, isBold: true),
                          _buildPdfRow('Método de pago:', paymentMethodTitle, textDark, textMuted),
                          _buildPdfRow('Fecha y hora:', effectiveDate, textDark, textMuted),
                          _buildPdfRow('Estado:', 'Aprobado (Simulación QA)', successGreen, textMuted, isBold: true),
                          if (transactionId != null && transactionId.isNotEmpty)
                            _buildPdfRow('Identificador seguro:', transactionId, textDark, textMuted, isSmall: true),
                        ],
                      ),
                    ),
                  ),

                  pw.SizedBox(width: 12),

                  // Columna Derecha: Datos del Plan Clínico u Orden Clínica
                  pw.Expanded(
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(12),
                      decoration: pw.BoxDecoration(
                        color: bgGray,
                        borderRadius: pw.BorderRadius.circular(8),
                        border: pw.Border.all(color: borderGray),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            isClinicalOrder ? 'DATOS DE LA ORDEN CLÍNICA' : 'DATOS DEL PLAN CLÍNICO',
                            style: pw.TextStyle(
                              fontSize: 9.5,
                              fontWeight: pw.FontWeight.bold,
                              color: darkBlue,
                            ),
                          ),
                          pw.SizedBox(height: 6),
                          _buildPdfRow(
                            'Identificador:',
                            isClinicalOrder ? 'Orden #${orderNumber ?? cleanShortId}' : 'Plan #$cleanShortId',
                            textDark,
                            textMuted,
                            isBold: true,
                          ),
                          if (isClinicalOrder) ...[
                            _buildPdfRow('Procedimiento:', 'Radiografía Panorámica', textDark, textMuted),
                            _buildPdfRow('Modalidad:', 'Pago Total al Contado', textDark, textMuted),
                            _buildPdfRow('Saldo restante:', 'S/ 0.00 (Cancelado)', successGreen, textMuted, isBold: true),
                          ] else ...[
                            _buildPdfRow('Versión clínica:', 'Versión $version', textDark, textMuted),
                            if (treatmentDurationValue != null && treatmentDurationValue > 0)
                              _buildPdfRow(
                                'Duración estimada:',
                                '$treatmentDurationValue ${treatmentDurationUnit ?? "meses"}',
                                textDark,
                                textMuted,
                              ),
                            _buildPdfRow(
                              'Modalidad:',
                              isSinglePayment ? 'Pago Total al Contado' : 'Plan en $totalInstallments cuotas',
                              textDark,
                              textMuted,
                            ),
                            _buildPdfRow(
                              'Saldo restante:',
                              remainingBalance > 0
                                  ? 'S/ ${remainingBalance.toStringAsFixed(2)}'
                                  : 'S/ 0.00 (Cancelado)',
                              remainingBalance > 0 ? PdfColor.fromHex('#EA580C') : successGreen,
                              textMuted,
                              isBold: true,
                            ),
                            if (!isSinglePayment)
                              _buildPdfRow(
                                'Cuotas restantes:',
                                '${totalInstallments - paidInstallmentNumber}',
                                textDark,
                                textMuted,
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              pw.SizedBox(height: 12),

              // Concepto del comprobante
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: pw.BoxDecoration(
                  color: bgGray,
                  borderRadius: pw.BorderRadius.circular(8),
                  border: pw.Border.all(color: borderGray),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'CONCEPTO',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: darkBlue,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      isClinicalOrder
                          ? (concept ?? 'Orden Clínica Inicial - Radiografía Panorámica (Orden #${orderNumber ?? cleanShortId}).')
                          : (isSinglePayment
                              ? 'Liquidación integral de tratamiento dental correspondiente al Plan #$cleanShortId (Versión $version).'
                              : 'Abono de cuota $paidInstallmentNumber de $totalInstallments correspondiente al Plan #$cleanShortId (Versión $version).'),
                      style: pw.TextStyle(fontSize: 10, color: textDark),
                    ),
                  ],
                ),
              ),

              pw.SizedBox(height: 14),

              // ============================================================
              // 4. DETALLE DE PROCEDIMIENTOS CLÍNICOS INCLUIDOS
              // ============================================================
              pw.Text(
                'DETALLE DE PROCEDIMIENTOS INCLUIDOS',
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 0.6,
                  color: darkBlue,
                ),
              ),
              pw.SizedBox(height: 6),

              if (items.isNotEmpty)
                pw.Table(
                  border: pw.TableBorder.all(color: borderGray, width: 0.8),
                  columnWidths: const {
                    0: pw.FlexColumnWidth(3.5),
                    1: pw.FlexColumnWidth(1.2),
                    2: pw.FlexColumnWidth(0.8),
                    3: pw.FlexColumnWidth(1.5),
                    4: pw.FlexColumnWidth(1.5),
                  },
                  children: [
                    // Cabecera de la tabla
                    pw.TableRow(
                      decoration: pw.BoxDecoration(color: lightBlueBg),
                      children: [
                        _buildTableHeaderCell('Procedimiento / Servicio'),
                        _buildTableHeaderCell('Pieza FDI', alignCenter: true),
                        _buildTableHeaderCell('Cant.', alignCenter: true),
                        _buildTableHeaderCell('Precio Unit.', alignRight: true),
                        _buildTableHeaderCell('Subtotal', alignRight: true),
                      ],
                    ),
                    // Filas de procedimientos
                    ...items.map((item) {
                      final name = item['procedure_name']?.toString() ?? 'Procedimiento Odontológico';
                      final tooth = item['tooth_number'] != null ? item['tooth_number'].toString() : '-';
                      final qty = (item['quantity'] as num?)?.toInt() ?? 1;
                      final unitPrice = (item['unit_price'] as num?)?.toDouble() ?? 0.0;
                      final subtotal = (item['subtotal'] as num?)?.toDouble() ?? (unitPrice * qty);

                      return pw.TableRow(
                        children: [
                          _buildTableCell(name),
                          _buildTableCell(tooth, alignCenter: true),
                          _buildTableCell(qty.toString(), alignCenter: true),
                          _buildTableCell('S/ ${unitPrice.toStringAsFixed(2)}', alignRight: true),
                          _buildTableCell('S/ ${subtotal.toStringAsFixed(2)}', alignRight: true, isBold: true),
                        ],
                      );
                    }),
                  ],
                )
              else if (isClinicalOrder)
                pw.Table(
                  border: pw.TableBorder.all(color: borderGray, width: 0.8),
                  columnWidths: const {
                    0: pw.FlexColumnWidth(3.5),
                    1: pw.FlexColumnWidth(1.2),
                    2: pw.FlexColumnWidth(0.8),
                    3: pw.FlexColumnWidth(1.5),
                    4: pw.FlexColumnWidth(1.5),
                  },
                  children: [
                    pw.TableRow(
                      decoration: pw.BoxDecoration(color: lightBlueBg),
                      children: [
                        _buildTableHeaderCell('Procedimiento / Servicio'),
                        _buildTableHeaderCell('Pieza FDI', alignCenter: true),
                        _buildTableHeaderCell('Cant.', alignCenter: true),
                        _buildTableHeaderCell('Precio Unit.', alignRight: true),
                        _buildTableHeaderCell('Subtotal', alignRight: true),
                      ],
                    ),
                    pw.TableRow(
                      children: [
                        _buildTableCell('Radiografía Panorámica'),
                        _buildTableCell('General', alignCenter: true),
                        _buildTableCell('1', alignCenter: true),
                        _buildTableCell('S/ ${amountPaid.toStringAsFixed(2)}', alignRight: true),
                        _buildTableCell('S/ ${amountPaid.toStringAsFixed(2)}', alignRight: true, isBold: true),
                      ],
                    ),
                  ],
                )
              else
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: bgGray,
                    borderRadius: pw.BorderRadius.circular(6),
                    border: pw.Border.all(color: borderGray),
                  ),
                  child: pw.Text(
                    'Tratamiento Odontológico General Plan #$cleanShortId · Versión $version · Atención Clínica DentiScan',
                    style: pw.TextStyle(fontSize: 10, color: textMuted, fontStyle: pw.FontStyle.italic),
                  ),
                ),

              pw.Spacer(),

              // ============================================================
              // 5. LEYENDA OBLIGATORIA DE SIMULACIÓN ACADÉMICA Y AUDITORÍA
              // ============================================================
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: pw.BoxDecoration(
                  color: bgGray,
                  borderRadius: pw.BorderRadius.circular(8),
                  border: pw.Border.all(color: borderGray),
                ),
                child: pw.Column(
                  children: [
                    pw.Text(
                      'Comprobante de simulación para fines académicos y pruebas controladas.\nNo constituye documento tributario emitido ante SUNAT.',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        color: textMuted,
                        fontStyle: pw.FontStyle.italic,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Firma de Verificación Digital: $verificationSignature',
                      style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                        color: textDark,
                      ),
                    ),
                  ],
                ),
              ),

              pw.SizedBox(height: 6),
              pw.Center(
                child: pw.Text(
                  'DentiScan Plataforma Dental · Documento Electrónico Generado Automáticamente',
                  style: pw.TextStyle(fontSize: 7.5, color: textMuted),
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _buildPdfRow(
    String label,
    String value,
    PdfColor valColor,
    PdfColor lblColor, {
    bool isBold = false,
    bool isSmall = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(fontSize: isSmall ? 8 : 8.5, color: lblColor),
          ),
          pw.SizedBox(width: 8),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: isSmall ? 8 : 9,
              fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: valColor,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildTableHeaderCell(String text, {bool alignCenter = false, bool alignRight = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        textAlign: alignRight
            ? pw.TextAlign.right
            : (alignCenter ? pw.TextAlign.center : pw.TextAlign.left),
        style: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: pw.FontWeight.bold,
          color: PdfColor.fromHex('#0369A1'),
        ),
      ),
    );
  }

  static pw.Widget _buildTableCell(
    String text, {
    bool alignCenter = false,
    bool alignRight = false,
    bool isBold = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        textAlign: alignRight
            ? pw.TextAlign.right
            : (alignCenter ? pw.TextAlign.center : pw.TextAlign.left),
        style: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: PdfColor.fromHex('#0F172A'),
        ),
      ),
    );
  }

  /// Guarda el documento PDF en el almacenamiento accesible del dispositivo.
  /// Prioriza el directorio público de Descargas (/storage/emulated/0/Download) en Android
  /// y realiza fallback al directorio de documentos de la aplicación.
  static Future<File> savePdfLocally({
    required Uint8List bytes,
    required String receiptNumber,
  }) async {
    // 1. Validar firma inicial de archivo PDF (%PDF-)
    if (bytes.length < 5 ||
        bytes[0] != 0x25 ||
        bytes[1] != 0x50 ||
        bytes[2] != 0x44 ||
        bytes[3] != 0x46 ||
        bytes[4] != 0x2D) {
      throw Exception('Los datos generados no corresponden a un documento PDF binario válido (%PDF-).');
    }

    final sanitizedNumber = receiptNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    final filename = 'DentiScan_Comprobante_$sanitizedNumber.pdf';

    Directory? targetDir;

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

    final targetPath = '${targetDir.path}/$filename';
    final file = File(targetPath);
    file.writeAsBytesSync(bytes, flush: true);

    if (!file.existsSync() || file.lengthSync() == 0) {
      throw Exception('No se pudo verificar el archivo guardado en $targetPath');
    }

    return file;
  }

  /// Abre el comprobante PDF con el visor predeterminado del dispositivo
  /// o muestra la hoja nativa de compartir como fallback seguro.
  static Future<void> openPdf(File file) async {
    try {
      final result = await OpenFilex.open(file.path);
      if (result.type != ResultType.done) {
        // Fallback a share sheet si no hay visor por defecto
        final xFile = XFile(file.path, mimeType: 'application/pdf', name: file.uri.pathSegments.last);
        await SharePlus.instance.share(
          ShareParams(
            files: [xFile],
            subject: 'Comprobante de Pago DentiScan',
            text: 'Comprobante digital de operación DentiScan.',
          ),
        );
      }
    } catch (_) {
      try {
        final xFile = XFile(file.path, mimeType: 'application/pdf', name: file.uri.pathSegments.last);
        await SharePlus.instance.share(
          ShareParams(
            files: [xFile],
            subject: 'Comprobante de Pago DentiScan',
            text: 'Comprobante digital de operación DentiScan.',
          ),
        );
      } catch (_) {}
    }
  }

  static String _getCurrentDateFormatted() {
    final now = DateTime.now();
    final d = now.day.toString().padLeft(2, '0');
    final m = now.month.toString().padLeft(2, '0');
    final y = now.year.toString();
    final h = now.hour.toString().padLeft(2, '0');
    final min = now.minute.toString().padLeft(2, '0');
    return '$d/$m/$y $h:$min';
  }
}
