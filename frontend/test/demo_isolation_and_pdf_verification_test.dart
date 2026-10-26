import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/subscriptions/data/subscription_repository.dart';
import 'package:frontend/features/subscriptions/utils/receipt_pdf_generator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Aislamiento de Pagos DEMO y Generación de PDF', () {
    setUp(() {
      SubscriptionRepository.resetMocks();
      SubscriptionRepository.isDemoMode = true;
    });

    test('1. Pago con Tarjeta en DEMO no ejecuta HTTP y maneja aprobación aislada', () async {
      final repo = SubscriptionRepository();

      // Pago simulado con tarjeta Visa
      final result = await repo.checkout({
        'plan_code': 'PRO_MONTHLY',
        'payment_method': 'TARJETA',
        'card_number': '4111 1111 1111 4242',
        'card_holder': 'Dr. Valentin Paredes',
        'exp_month': '12',
        'exp_year': '28',
        'cvv': '123',
      });

      expect(result['is_demo'], isTrue);
      expect(result['subscription']['is_demo'], isTrue);
      expect(result['payment']['status'], 'PAID (DEMO)');
      expect(result['payment']['card_last_four'], '4242');
      expect(result['invoice']['invoice_number'], contains('DEMO'));
      expect(result['invoice']['is_demo'], isTrue);
    });

    test('2. Pago con Tarjeta en DEMO rechazada simula HTTP 402 sin mutar estado', () async {
      final repo = SubscriptionRepository();

      expect(
        () async => await repo.checkout({
          'plan_code': 'PRO_MONTHLY',
          'payment_method': 'TARJETA',
          'card_number': '4111 1111 1111 0002',
          'card_holder': 'Dr. Valentin Paredes',
        }),
        throwsA(isA<Exception>().having(
          (e) => e.toString(),
          'mensaje',
          contains('rechazada por la entidad bancaria'),
        )),
      );
    });

    test('3. Pago con Yape en DEMO procesa aprobación aislada en memoria', () async {
      final repo = SubscriptionRepository();

      final result = await repo.checkout({
        'plan_code': 'PRO_MONTHLY',
        'payment_method': 'YAPE',
        'phone_number': '987654321',
        'otp_code': '123456',
      });

      expect(result['is_demo'], isTrue);
      expect(result['payment']['payment_method'], 'YAPE');
      expect(result['payment']['status'], 'PAID (DEMO)');
      expect(result['invoice']['is_demo'], isTrue);
    });

    test('4. Generación real de PDF incluye marca DEMO y estructura estándar 1.4', () async {
      final bytes = ReceiptPdfGenerator.generatePdfBytes(
        invoiceNumber: 'FAC-2026-DEMO-001',
        planName: 'Plan Profesional Mensual',
        amountSoles: '89.00',
        customerName: 'Dr. Valentin Paredes',
        paymentMethod: 'Tarjeta VISA',
        ruc: '20608976543',
      );

      final pdfString = utf8.decode(bytes, allowMalformed: true);

      // Verificación de cabecera y pie estándar PDF
      expect(pdfString.startsWith('%PDF-1.4'), isTrue);
      expect(pdfString.contains('%%EOF'), isTrue);

      // Verificación de marca visible obligatoria
      expect(pdfString.contains('COMPROBANTE DEMO'), isTrue);
      expect(pdfString.contains('SIN VALIDEZ TRIBUTARIA'), isTrue);

      // Verificación de datos consistentes
      expect(pdfString.contains('DENTISCAN'), isTrue);
      expect(pdfString.contains('20608976543'), isTrue);
      expect(pdfString.contains('Dr. Valentin Paredes'), isTrue);
      expect(pdfString.contains('89.00'), isTrue);
      expect(pdfString.contains('Plan Profesional'), isTrue);
    });

    test('5. generateAndSavePdf persiste el archivo en disco y comprueba su existencia física', () async {
      final file = await ReceiptPdfGenerator.generateAndSavePdf(
        invoiceNumber: 'F001-DEMO-TEST',
        planName: 'Plan Profesional Mensual',
        amountSoles: '89.00',
        customerName: 'Dr. Valentin Paredes',
        paymentMethod: 'YAPE',
      );

      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), greaterThan(1000)); // Archivo con contenido real
      expect(file.path, contains('Factura_F001-DEMO-TEST.pdf'));

      // Limpieza de prueba
      if (file.existsSync()) {
        file.deleteSync();
      }
    });

    test('6. Envío de correo en DEMO valida sintaxis y simula error o éxito funcionalmente', () async {
      // Envío exitoso simulado
      final success = await SubscriptionRepository.sendInvoiceEmail(
        invoiceNumber: 'FAC-2026-DEMO-001',
        recipientEmail: 'dr.audit.po@dentiscan.pe',
      );
      expect(success, isTrue);

      // Envío fallido simulado (simulando error de red / SMTP)
      expect(
        () async => await SubscriptionRepository.sendInvoiceEmail(
          invoiceNumber: 'FAC-2026-DEMO-001',
          recipientEmail: 'error@dentiscan.invalid',
        ),
        throwsA(isA<Exception>().having(
          (e) => e.toString(),
          'error',
          contains('Fallo en el servicio de correo'),
        )),
      );
    });

    test('7. Bloqueo estricto: Checkout real desautorizado lanza UnsupportedError', () async {
      final repo = SubscriptionRepository();
      SubscriptionRepository.setDemoMode(false);
      SubscriptionRepository.setTestMode(false);
      SubscriptionRepository.setRealGatewayAuthorization(false);

      expect(
        () async => await repo.checkout({
          'plan_code': 'PRO_MONTHLY',
          'payment_method': 'TARJETA',
          'card_number': '4111 1111 1111 4242',
        }),
        throwsA(isA<UnsupportedError>().having(
          (e) => e.toString(),
          'error',
          contains('El procesamiento de pagos reales no está autorizado'),
        )),
      );
    });
  });
}
