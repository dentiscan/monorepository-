import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/utils/qr_code_decoder.dart';

void main() {
  group('QrCodeDecoder Unit Tests', () {
    test('1. Extrae código de JSON con minúsculas y caracteres Unicode (O-090 SHARED real)', () {
      const rawJson = '{"clinic_id": "08872f52-3f70-43c8-b90d-2c8d5e85163a", "clinic_name": "Cl\\u00ednica Dental DentiScan Central xD", "code": "CLNICADE-08872", "type": "SHARED", "max_uses": 20}';
      final res = QrCodeDecoder.decode(rawJson);

      expect(res.isValid, isTrue);
      expect(res.code, 'CLNICADE-08872');
      expect(res.errorMessage, isNull);
    });

    test('2. Extrae código de JSON con mayúsculas {"CODE":"CLNICADE-08872"}', () {
      const rawJson = '{"CLINIC_ID":"08872f52","CLINIC_NAME":"Central","CODE":"CLNICADE-08872","TYPE":"SHARED","MAX_USES":20}';
      final res = QrCodeDecoder.decode(rawJson);

      expect(res.isValid, isTrue);
      expect(res.code, 'CLNICADE-08872');
    });

    test('3. Extrae código de Deep Link dentiscan://invite/INV-37BC0BE7 (O-153 real)', () {
      const deepLink = 'dentiscan://invite/INV-37BC0BE7';
      final res = QrCodeDecoder.decode(deepLink);

      expect(res.isValid, isTrue);
      expect(res.code, 'INV-37BC0BE7');
    });

    test('4. Extrae código de Deep Link con parámetros adicionales', () {
      const deepLinkWithQuery = 'dentiscan://invite/CLNICASH-C6B01?clinic_name=ClinicaSanJuan';
      final res = QrCodeDecoder.decode(deepLinkWithQuery);

      expect(res.isValid, isTrue);
      expect(res.code, 'CLNICASH-C6B01');
    });

    test('5. Extrae código de URL web con query param code=...', () {
      const webUrl = 'https://dentiscan.pe/invite?code=INV-4B36447A';
      final res = QrCodeDecoder.decode(webUrl);

      expect(res.isValid, isTrue);
      expect(res.code, 'INV-4B36447A');
    });

    test('6. Extrae código con prefijo propietario DENTISCAN:...', () {
      const prefixed = 'DENTISCAN:CLNICADE-08872';
      final res = QrCodeDecoder.decode(prefixed);

      expect(res.isValid, isTrue);
      expect(res.code, 'CLNICADE-08872');
    });

    test('7. Extrae código de texto alfanumérico plano (INV-37BC0BE7)', () {
      const plain = '  inv-37bc0be7  ';
      final res = QrCodeDecoder.decode(plain);

      expect(res.isValid, isTrue);
      expect(res.code, 'INV-37BC0BE7');
    });

    test('8. Rechaza JSON malformado con error comprensible', () {
      const malformed = '{"code": "CLNICADE-08872",';
      final res = QrCodeDecoder.decode(malformed);

      expect(res.isValid, isFalse);
      expect(res.code, isNull);
      expect(res.errorMessage, contains('JSON malformado'));
    });

    test('9. Rechaza JSON que no contiene campo de código (ej. solo clinic_id)', () {
      const jsonNoCode = '{"clinic_id": "08872f52-3f70-43c8-b90d-2c8d5e85163a", "type": "SHARED"}';
      final res = QrCodeDecoder.decode(jsonNoCode);

      expect(res.isValid, isFalse);
      expect(res.code, isNull);
      expect(res.errorMessage, contains('no contiene un campo de código'));
    });

    test('10. Rechaza URLs arbitrarias externas no asociadas a DentiScan', () {
      const randomUrl = 'https://www.google.com/search?q=test';
      final res = QrCodeDecoder.decode(randomUrl);

      expect(res.isValid, isFalse);
      expect(res.code, isNull);
    });

    test('11. Rechaza entradas nulas o vacías', () {
      final resNull = QrCodeDecoder.decode(null);
      expect(resNull.isValid, isFalse);

      final resEmpty = QrCodeDecoder.decode('   ');
      expect(resEmpty.isValid, isFalse);
    });

    test('12. classifyError clasifica timeout y errores de conexión con título descriptivo', () {
      final dioErr = DioException(
        requestOptions: RequestOptions(path: '/test'),
        type: DioExceptionType.connectionTimeout,
      );
      final classified = QrCodeDecoder.classifyError(dioErr);
      expect(classified.title, 'Error de conexión');
      expect(classified.reason, contains('No se pudo conectar'));
    });

    test('13. classifyError clasifica 404 como Código no encontrado', () {
      final dioErr = DioException(
        requestOptions: RequestOptions(path: '/test'),
        response: Response(
          requestOptions: RequestOptions(path: '/test'),
          statusCode: 404,
          data: {'detail': 'Código de vinculación no encontrado o inválido.'},
        ),
      );
      final classified = QrCodeDecoder.classifyError(dioErr);
      expect(classified.title, 'Código no encontrado');
      expect(classified.reason, contains('no encontrado'));
    });

    test('14. classifyError clasifica 400/410 como Invitación expirada', () {
      final dioErr = DioException(
        requestOptions: RequestOptions(path: '/test'),
        response: Response(
          requestOptions: RequestOptions(path: '/test'),
          statusCode: 400,
          data: {'detail': 'El código de vinculación individual ha caducado (vigencia máxima de 48 horas).'},
        ),
      );
      final classified = QrCodeDecoder.classifyError(dioErr);
      expect(classified.title, 'Invitación expirada');
      expect(classified.reason, contains('caducado'));
    });

    test('15. classifyError clasifica 409 como Código no disponible', () {
      final dioErr = DioException(
        requestOptions: RequestOptions(path: '/test'),
        response: Response(
          requestOptions: RequestOptions(path: '/test'),
          statusCode: 409,
          data: {'detail': 'Esta invitación individual ya ha sido utilizada previamente.'},
        ),
      );
      final classified = QrCodeDecoder.classifyError(dioErr);
      expect(classified.title, 'Código no disponible');
      expect(classified.reason, contains('utilizada'));
    });
  });
}
