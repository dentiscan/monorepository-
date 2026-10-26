import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

/// Generador de comprobantes PDF en puro Dart (100% estándar PDF 1.4, sin dependencias complejas).
/// Produce un archivo binario .pdf válido y visualizable con sello visible «DEMO — Sin validez tributaria».
class ReceiptPdfGenerator {
  /// Genera los bytes de un PDF estándar 1.4 con los datos del comprobante.
  static List<int> generatePdfBytes({
    required String invoiceNumber,
    required String planName,
    required String amountSoles,
    required String customerName,
    required String paymentMethod,
    String? emissionDate,
    String? ruc,
  }) {
    final date = emissionDate ?? '26 de Octubre de 2026';
    final safeRuc = ruc ?? '20608976543';

    // Desglose de montos
    final double total = double.tryParse(amountSoles.replaceAll(',', '')) ?? 89.00;
    final double subtotal = total / 1.18;
    final double igv = total - subtotal;

    final subtotalStr = subtotal.toStringAsFixed(2);
    final igvStr = igv.toStringAsFixed(2);
    final totalStr = total.toStringAsFixed(2);

    String escapePdf(String s) {
      return s.replaceAll('\\', '\\\\').replaceAll('(', '\\(').replaceAll(')', '\\)');
    }

    final contentBuffer = StringBuffer();

    // 1. Barra superior turquesa DentiScan (x=40, y=750, w=515, h=45)
    contentBuffer.writeln('0.05 0.58 0.53 rg'); // #0D9488
    contentBuffer.writeln('40 750 515 45 re f');

    // Texto de cabecera
    contentBuffer.writeln('BT');
    contentBuffer.writeln('1 1 1 rg'); // Blanco
    contentBuffer.writeln('/F2 16 Tf');
    contentBuffer.writeln('55 765 Td');
    contentBuffer.writeln('(${escapePdf('DENTISCAN PERÚ S.A.C.')}) Tj');
    contentBuffer.writeln('ET');

    // 2. Banner prominente DEMO (x=40, y=695, w=515, h=40) en fondo ámbar suave
    contentBuffer.writeln('0.99 0.95 0.78 rg'); // Amber claro
    contentBuffer.writeln('40 695 515 40 re f');
    contentBuffer.writeln('0.85 0.47 0.02 RG'); // Borde ámbar
    contentBuffer.writeln('1 w 40 695 515 40 re s');

    contentBuffer.writeln('BT');
    contentBuffer.writeln('0.71 0.33 0.04 rg'); // Texto ámbar oscuro
    contentBuffer.writeln('/F2 13 Tf');
    contentBuffer.writeln('70 710 Td');
    contentBuffer.writeln('(${escapePdf('*** COMPROBANTE DEMO — SIN VALIDEZ TRIBUTARIA ***')}) Tj');
    contentBuffer.writeln('ET');

    // 3. Cuadro de datos de la empresa y del comprobante (x=40, y=530, w=515, h=150)
    contentBuffer.writeln('0.97 0.98 0.99 rg'); // Gris muy claro
    contentBuffer.writeln('40 530 515 150 re f');
    contentBuffer.writeln('0.88 0.91 0.94 RG');
    contentBuffer.writeln('1 w 40 530 515 150 re s');

    contentBuffer.writeln('BT');
    contentBuffer.writeln('0.06 0.09 0.16 rg'); // Texto oscuro

    // Columna izquierda: Datos empresa
    contentBuffer.writeln('/F2 11 Tf');
    contentBuffer.writeln('55 650 Td');
    contentBuffer.writeln('(${escapePdf('RUC:')}) Tj');
    contentBuffer.writeln('/F1 11 Tf');
    contentBuffer.writeln('35 0 Td');
    contentBuffer.writeln('(${escapePdf('$safeRuc (DEMO)')}) Tj');

    contentBuffer.writeln('/F2 11 Tf');
    contentBuffer.writeln('-35 -20 Td');
    contentBuffer.writeln('(${escapePdf('Dirección:')}) Tj');
    contentBuffer.writeln('/F1 11 Tf');
    contentBuffer.writeln('60 0 Td');
    contentBuffer.writeln('(${escapePdf('Av. Javier Prado Este 456, Lima')}) Tj');

    contentBuffer.writeln('/F2 11 Tf');
    contentBuffer.writeln('-60 -20 Td');
    contentBuffer.writeln('(${escapePdf('Cliente:')}) Tj');
    contentBuffer.writeln('/F1 11 Tf');
    contentBuffer.writeln('50 0 Td');
    contentBuffer.writeln('(${escapePdf(customerName)}) Tj');

    contentBuffer.writeln('/F2 11 Tf');
    contentBuffer.writeln('-50 -20 Td');
    contentBuffer.writeln('(${escapePdf('Método:')}) Tj');
    contentBuffer.writeln('/F1 11 Tf');
    contentBuffer.writeln('50 0 Td');
    contentBuffer.writeln('(${escapePdf(paymentMethod)}) Tj');

    // Columna derecha: Datos comprobante
    contentBuffer.writeln('/F2 11 Tf');
    contentBuffer.writeln('180 60 Td');
    contentBuffer.writeln('(${escapePdf('Nro. Comprobante:')}) Tj');
    contentBuffer.writeln('/F1 11 Tf');
    contentBuffer.writeln('105 0 Td');
    contentBuffer.writeln('(${escapePdf(invoiceNumber)}) Tj');

    contentBuffer.writeln('/F2 11 Tf');
    contentBuffer.writeln('-105 -20 Td');
    contentBuffer.writeln('(${escapePdf('Fecha de Emisión:')}) Tj');
    contentBuffer.writeln('/F1 11 Tf');
    contentBuffer.writeln('105 0 Td');
    contentBuffer.writeln('(${escapePdf(date)}) Tj');

    contentBuffer.writeln('/F2 11 Tf');
    contentBuffer.writeln('-105 -20 Td');
    contentBuffer.writeln('(${escapePdf('Estado:')}) Tj');
    contentBuffer.writeln('/F2 11 Tf');
    contentBuffer.writeln('0.09 0.40 0.20 rg'); // Verde
    contentBuffer.writeln('50 0 Td');
    contentBuffer.writeln('(${escapePdf('PAGADO (SIMULACIÓN)')}) Tj');

    contentBuffer.writeln('ET');

    // 4. Tabla de Ítems (x=40, y=380, w=515, h=120)
    // Encabezado de tabla
    contentBuffer.writeln('0.06 0.09 0.16 rg');
    contentBuffer.writeln('40 480 515 25 re f');
    contentBuffer.writeln('BT');
    contentBuffer.writeln('1 1 1 rg');
    contentBuffer.writeln('/F2 10 Tf');
    contentBuffer.writeln('55 488 Td');
    contentBuffer.writeln('(${escapePdf('DESCRIPCIÓN DEL PLAN')}) Tj');
    contentBuffer.writeln('320 0 Td');
    contentBuffer.writeln('(${escapePdf('CANT.')}) Tj');
    contentBuffer.writeln('60 0 Td');
    contentBuffer.writeln('(${escapePdf('TOTAL (PEN)')}) Tj');
    contentBuffer.writeln('ET');

    // Fila del ítem
    contentBuffer.writeln('0.98 0.98 0.98 rg');
    contentBuffer.writeln('40 445 515 35 re f');
    contentBuffer.writeln('0.88 0.91 0.94 RG');
    contentBuffer.writeln('1 w 40 445 515 35 re s');

    contentBuffer.writeln('BT');
    contentBuffer.writeln('0.06 0.09 0.16 rg');
    contentBuffer.writeln('/F1 11 Tf');
    contentBuffer.writeln('55 458 Td');
    contentBuffer.writeln('(${escapePdf(planName)}) Tj');
    contentBuffer.writeln('330 0 Td');
    contentBuffer.writeln('(1) Tj');
    contentBuffer.writeln('50 0 Td');
    contentBuffer.writeln('(${escapePdf('S/ $totalStr')}) Tj');
    contentBuffer.writeln('ET');

    // 5. Cuadro de Totales (x=300, y=280, w=255, h=90)
    contentBuffer.writeln('BT');
    contentBuffer.writeln('0.20 0.25 0.33 rg');
    contentBuffer.writeln('/F1 11 Tf');
    contentBuffer.writeln('340 340 Td');
    contentBuffer.writeln('(${escapePdf('Subtotal:')}) Tj');
    contentBuffer.writeln('120 0 Td');
    contentBuffer.writeln('(${escapePdf('S/ $subtotalStr')}) Tj');

    contentBuffer.writeln('-120 -18 Td');
    contentBuffer.writeln('(${escapePdf('I.G.V. (18%):')}) Tj');
    contentBuffer.writeln('120 0 Td');
    contentBuffer.writeln('(${escapePdf('S/ $igvStr')}) Tj');

    contentBuffer.writeln('0.05 0.58 0.53 rg'); // Teal
    contentBuffer.writeln('/F2 13 Tf');
    contentBuffer.writeln('-120 -24 Td');
    contentBuffer.writeln('(${escapePdf('Total a Pagar:')}) Tj');
    contentBuffer.writeln('110 0 Td');
    contentBuffer.writeln('(${escapePdf('S/ $totalStr')}) Tj');
    contentBuffer.writeln('ET');

    // Línea separadora
    contentBuffer.writeln('0.85 0.88 0.92 RG');
    contentBuffer.writeln('1 w 330 315 m 550 315 l s');

    // 6. Pie de página legal informativo
    contentBuffer.writeln('BT');
    contentBuffer.writeln('0.45 0.50 0.58 rg');
    contentBuffer.writeln('/F1 9 Tf');
    contentBuffer.writeln('60 160 Td');
    contentBuffer.writeln('(${escapePdf('Comprobante de membresía generado para demostración en la aplicación DentiScan.')}) Tj');
    contentBuffer.writeln('0 -14 Td');
    contentBuffer.writeln('(${escapePdf('Este documento NO tiene validez tributaria ante la SUNAT ni ante Operadores OSE.')}) Tj');
    contentBuffer.writeln('0 -14 Td');
    contentBuffer.writeln('(${escapePdf('Operación de prueba protegida. No se ha realizado ningún cobro bancario real.')}) Tj');
    contentBuffer.writeln('ET');

    // Marca de agua central grande semi-transparente
    contentBuffer.writeln('BT');
    contentBuffer.writeln('0.90 0.90 0.90 rg');
    contentBuffer.writeln('/F2 32 Tf');
    contentBuffer.writeln('140 230 Td');
    contentBuffer.writeln('(${escapePdf('COPIA DE PRUEBA')}) Tj');
    contentBuffer.writeln('ET');

    final contentStream = contentBuffer.toString();
    final contentBytes = utf8.encode(contentStream);

    // Ensamblar PDF estándar con tabla xref
    final pdfBuffer = StringBuffer();
    pdfBuffer.write('%PDF-1.4\n');

    final offsets = <int>[];

    void recordObj(StringBuffer buf) {
      offsets.add(utf8.encode(buf.toString()).length);
    }

    recordObj(pdfBuffer);
    pdfBuffer.write('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');

    recordObj(pdfBuffer);
    pdfBuffer.write('2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n');

    recordObj(pdfBuffer);
    pdfBuffer.write('3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R /F2 5 0 R >> >> /Contents 6 0 R >>\nendobj\n');

    recordObj(pdfBuffer);
    pdfBuffer.write('4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n');

    recordObj(pdfBuffer);
    pdfBuffer.write('5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>\nendobj\n');

    recordObj(pdfBuffer);
    pdfBuffer.write('6 0 obj\n<< /Length ${contentBytes.length} >>\nstream\n');
    pdfBuffer.write(contentStream);
    pdfBuffer.write('\nendstream\nendobj\n');

    final xrefStart = utf8.encode(pdfBuffer.toString()).length;
    pdfBuffer.write('xref\n0 7\n');
    pdfBuffer.write('0000000000 65535 f \n');
    for (final offset in offsets) {
      pdfBuffer.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
    }
    pdfBuffer.write('trailer\n<< /Size 7 /Root 1 0 R >>\n');
    pdfBuffer.write('startxref\n$xrefStart\n%%EOF\n');

    return utf8.encode(pdfBuffer.toString());
  }

  /// Guarda el archivo PDF generado en el almacenamiento local y verifica su existencia.
  static Future<File> generateAndSavePdf({
    required String invoiceNumber,
    required String planName,
    required String amountSoles,
    required String customerName,
    required String paymentMethod,
    String? emissionDate,
    String? ruc,
  }) async {
    final pdfBytes = generatePdfBytes(
      invoiceNumber: invoiceNumber,
      planName: planName,
      amountSoles: amountSoles,
      customerName: customerName,
      paymentMethod: paymentMethod,
      emissionDate: emissionDate,
      ruc: ruc,
    );

    // Obtener directorio persistente
    Directory dir;
    final bindingName = WidgetsBinding.instance.runtimeType.toString();
    final isTest = bindingName.contains('Test') ||
        bindingName.contains('test') ||
        Platform.environment.containsKey('FLUTTER_TEST');
    if (isTest) {
      dir = Directory.systemTemp;
    } else {
      try {
        dir = await getApplicationDocumentsDirectory();
      } catch (_) {
        dir = Directory.systemTemp;
      }
    }

    final safeFileName = 'Factura_${invoiceNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_')}.pdf';
    final targetFile = File('${dir.path}/$safeFileName');

    // Escribir bytes síncronamente y asegurar persistencia en disco
    targetFile.writeAsBytesSync(pdfBytes, flush: true);

    // Verificar que realmente se creó y tiene contenido
    if (!targetFile.existsSync() || targetFile.lengthSync() == 0) {
      throw Exception('Fallo de verificación: el archivo PDF no se pudo escribir en ${targetFile.path}');
    }

    // Opcional: intentar guardar también en /sdcard/Download si estamos en Android real
    if (!kIsWeb && Platform.isAndroid && !isTest) {
      try {
        final downloadDir = Directory('/sdcard/Download');
        if (downloadDir.existsSync()) {
          final publicCopy = File('${downloadDir.path}/$safeFileName');
          publicCopy.writeAsBytesSync(pdfBytes, flush: true);
        }
      } catch (_) {
        // No bloquear si el sandbox de Android restringe /sdcard/Download
      }
    }

    return targetFile;
  }
}
