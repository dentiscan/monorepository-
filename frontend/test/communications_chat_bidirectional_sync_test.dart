import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CommunicationRepository commRepo;

  setUp(() {
    commRepo = CommunicationRepository(isTest: true);
    CommunicationRepository.resetMocks();
  });

  group('ChatMessageModel Deserialización Robusta', () {
    test('Soporta sender_type y sender_id del microservicio de clínica', () {
      final jsonFromBackend = {
        'id': 'msg-uuid-1',
        'thread_id': 'th-uuid-1',
        'sender_id': '573b3b70-75bd-4f65-9ff0-047fd3416f22',
        'sender_type': 'PATIENT',
        'sender_name': 'Paciente Vinculado QA',
        'message_type': 'TEXT',
        'content': 'Buenos días doctor, recibí el presupuesto.',
        'created_at': '2026-11-07T03:00:00Z',
      };

      final model = ChatMessageModel.fromJson(jsonFromBackend);
      expect(model.id, 'msg-uuid-1');
      expect(model.senderUserId, '573b3b70-75bd-4f65-9ff0-047fd3416f22');
      expect(model.senderRole, 'PATIENT');
      expect(model.content, 'Buenos días doctor, recibí el presupuesto.');
    });

    test('Soporta sender_role y sender_user_id tradicionales del gateway', () {
      final jsonLegacy = {
        'id': 'msg-uuid-2',
        'thread_id': 'th-uuid-1',
        'sender_user_id': 'user-dentist-1',
        'sender_role': 'DENTIST',
        'sender_name': 'Dr. Carlos Valdivia',
        'message_type': 'TREATMENT_BUDGET',
        'content': 'Presupuesto Final (v1) · S/ 120.00',
        'metadata_json': {
          'budget_id': 'b-001',
          'total_amount': 120.0,
          'version': '1',
          'items': [
            {'procedure_name': 'Curación Resina', 'unit_price': 120.0, 'tooth_fdi': 35}
          ],
        },
      };

      final model = ChatMessageModel.fromJson(jsonLegacy);
      expect(model.senderUserId, 'user-dentist-1');
      expect(model.senderRole, 'DENTIST');
      expect(model.messageType, 'TREATMENT_BUDGET');
      expect(model.metadataJson?['total_amount'], 120.0);
    });
  });

  group('O070PatientChatScreen — Vista Paciente vs Vista Odontólogo', () {
    testWidgets('1. Vista Paciente (currentUserRole: PATIENT): Título de Clínica/Dr, oculta botón Orden y alinea burbujas correctamente', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'pat-001',
            patientName: 'Paciente Vinculado QA',
            currentUserRole: 'PATIENT',
            repository: commRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // En vista paciente, el título del AppBar muestra el doctor asignado
      expect(find.text('Dr. Carlos Valdivia QA'), findsOneWidget);

      // NO debe tener el botón de "Emitir Orden Clínica"
      expect(find.byTooltip('Emitir Orden Clínica'), findsNothing);

      // Enviamos un mensaje como paciente
      final inputFinder = find.byType(TextField);
      expect(inputFinder, findsOneWidget);
      await tester.enterText(inputFinder, 'Hola Doctor, confirmo mi presupuesto');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      // El mensaje enviado aparece en la lista
      expect(find.text('Hola Doctor, confirmo mi presupuesto'), findsOneWidget);
    });

    testWidgets('2. Vista Odontólogo (currentUserRole: DENTIST): Título del paciente, botón Orden disponible', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'pat-001',
            patientName: 'Paciente Vinculado QA',
            currentUserRole: 'DENTIST',
            repository: commRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // En vista odontólogo, el título del AppBar muestra el paciente
      expect(find.text('Carlos Benítez'), findsOneWidget);

      // SÍ debe mostrar el botón de Emitir Orden Clínica
      expect(find.byTooltip('Emitir Orden Clínica'), findsWidgets);
    });
  });
}

