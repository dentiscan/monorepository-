import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/widgets/dentiscan_avatar.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';

void main() {
  group('DentiScanAvatar Unit & Widget Tests', () {
    test('computeInitials generates precise initials', () {
      expect(DentiScanAvatar.computeInitials('Carlos Valdivia'), 'CV');
      expect(DentiScanAvatar.computeInitials('prueba10 prueba10'), 'PP');
      expect(DentiScanAvatar.computeInitials('Doctor'), 'D');
      expect(DentiScanAvatar.computeInitials(''), '?');
      expect(DentiScanAvatar.computeInitials(null), '?');
      expect(DentiScanAvatar.computeInitials('Carlos Valdivia', explicitInitials: 'DR'), 'DR');
    });

    testWidgets('renders fallback initials when photoUrl is null or empty', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DentiScanAvatar(
              name: 'Carlos Valdivia',
              photoUrl: null,
            ),
          ),
        ),
      );

      expect(find.text('CV'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('renders Image.network when photoUrl is provided', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DentiScanAvatar(
              name: 'Carlos Valdivia',
              photoUrl: '/api/v1/media/avatars/avatar_dr.png',
            ),
          ),
        ),
      );

      expect(find.byType(Image), findsOneWidget);
    });
  });

  group('ChatThreadModel Photo Serialization', () {
    test('deserializes photo urls correctly', () {
      final json = {
        'id': 'thread-01',
        'clinic_id': 'c-01',
        'patient_id': 'p-01',
        'patient_name': 'prueba10 prueba10',
        'recipient_name': 'Carlos Valdivia QA',
        'patient_photo_url': '/api/v1/media/avatars/avatar_patient.png',
        'dentist_photo_url': '/api/v1/media/avatars/avatar_dentist.png',
        'recipient_photo_url': '/api/v1/media/avatars/avatar_dentist.png',
      };

      final model = ChatThreadModel.fromJson(json);
      expect(model.patientPhotoUrl, '/api/v1/media/avatars/avatar_patient.png');
      expect(model.dentistPhotoUrl, '/api/v1/media/avatars/avatar_dentist.png');
      expect(model.recipientPhotoUrl, '/api/v1/media/avatars/avatar_dentist.png');
    });
  });

  group('TokenStorage Session Isolation', () {
    test('clearTokens clears profile photo local storage', () async {
      final storage = TokenStorage();
      await storage.saveProfilePhotoLocal('/api/v1/media/avatars/temp.png');
      final saved = await storage.getProfilePhotoLocal();
      expect(saved, '/api/v1/media/avatars/temp.png');

      await storage.clearTokens();
      final afterClear = await storage.getProfilePhotoLocal();
      expect(afterClear, isNull);
    });
  });
}
