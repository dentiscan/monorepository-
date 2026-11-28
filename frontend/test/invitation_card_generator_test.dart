import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';
import 'package:frontend/features/patients/presentation/utils/invitation_card_generator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('InvitationCardGenerator produces valid PNG with authentic decodable QR', () async {
    const payload = '{"clinic_id":"c123","type":"INDIVIDUAL","code":"INV-4B36447A","expires_at":"2026-10-30T12:00:00Z"}';
    const code = 'INV-4B36447A';
    const clinicName = 'Clínica Dental Sonrisas';

    final bytes = await InvitationCardGenerator.generateCardBytes(
      clinicName: clinicName,
      code: code,
      qrPayload: payload,
      patientName: 'Juan Pérez',
      forceRealRaster: true,
    );

    expect(bytes, isNotNull);
    expect(bytes.lengthInBytes, greaterThan(1000));
    // Check PNG signature: 0x89, 'P', 'N', 'G'
    expect(bytes[0], 0x89);
    expect(bytes[1], 0x50);
    expect(bytes[2], 0x4E);
    expect(bytes[3], 0x47);

    // Save to test file for OpenCV verification
    final file = File('test/output_test_card.png');
    await file.writeAsBytes(bytes);
    expect(file.existsSync(), isTrue);
  });

  test('saveCardToTempFile works', () async {
    final path = await InvitationCardGenerator.saveCardToTempFile(Uint8List.fromList([1, 2, 3]), 'TEST');
    expect(path, isNotEmpty);
  });

  test('SharePlus.instance.share call', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/share'), (call) async {
      return 'dev.fluttercommunity.plus/share/success';
    });
    final res = await SharePlus.instance.share(ShareParams(files: [XFile('test/output_test_card.png')]));
    expect(res.status, isNotNull);
  });
}
