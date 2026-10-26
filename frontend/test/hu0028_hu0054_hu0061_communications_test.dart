import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/communications/presentation/o071_create_clinical_order_modal.dart';
import 'package:frontend/features/communications/presentation/o008_notifications_center_screen.dart';

void main() {
  group('HU0028, HU0054, HU0061 — Communications, Orders and Notifications Tests', () {
    setUp(() {
      CommunicationRepository.resetMocks();
    });

    test('CommunicationRepository unit tests with in-memory test mocks', () async {
      final repo = CommunicationRepository(isTest: true);

      // HU0028: Threads & Chat Messages
      final threads = await repo.getChatThreads();
      expect(threads.isNotEmpty, true);
      expect(threads.first.patientName, 'Carlos Benítez');

      final chatData = await repo.getPatientChat('pat-001');
      expect(chatData['messages'], isA<List<ChatMessageModel>>());
      final messages = chatData['messages'] as List<ChatMessageModel>;
      expect(messages.length, greaterThanOrEqualTo(3));

      // Send Message
      final sent = await repo.sendMessage('pat-001', content: 'Prueba de mensaje unitario');
      expect(sent.content, 'Prueba de mensaje unitario');
      expect(sent.senderRole, 'DENTIST');

      // HU0054: Clinical Orders
      final order = await repo.createClinicalOrder(
        'pat-001',
        concept: 'Profilaxis Profunda',
        amount: 80.0,
        description: 'Limpieza dental con ultrasonido',
        sendToChat: true,
      );
      expect(order.concept, 'Profilaxis Profunda');
      expect(order.amount, 80.0);
      expect(order.status, 'PENDING');

      final orders = await repo.getPatientOrders('pat-001');
      expect(orders.any((o) => o.concept == 'Profilaxis Profunda'), true);

      // HU0061: Notifications
      final notifsData = await repo.getNotifications();
      expect(notifsData['notifications'], isA<List<UserNotificationModel>>());
      final notifs = notifsData['notifications'] as List<UserNotificationModel>;
      expect(notifs.isNotEmpty, true);

      final unreadSuccess = await repo.markAllNotificationsAsRead();
      expect(unreadSuccess, true);
    });

    testWidgets('HU0028 O-070 Chat Seguro renders encryption badge, message list, input and sending', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = CommunicationRepository(isTest: true);

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'pat-001',
            patientName: 'Carlos Benítez',
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Header and Badges (HU0028 CA1)
      expect(find.text('Carlos Benítez'), findsOneWidget);
      expect(find.text('Canal Clínico Seguro • Encriptado'), findsOneWidget);
      expect(find.text('Mensajería auditada vinculada al expediente del paciente.'), findsOneWidget);

      // Verify Initial Messages (Dentist & Patient)
      expect(find.text('Buenas tardes Dr., tengo una consulta sobre mi cita.'), findsOneWidget);
      expect(find.text('Hola Carlos, cuéntame en qué te puedo ayudar.'), findsOneWidget);

      // Verify Clinical Order Card in Chat (HU0054 CA2)
      expect(find.text('ORD-2026-0001'), findsOneWidget);
      expect(find.text('Curación Simple Resina'), findsOneWidget);
      expect(find.text('S/. 120.00'), findsOneWidget);
      expect(find.text('Pendiente de Pago'), findsOneWidget);

      // Type and send new message
      final textField = find.byType(TextField);
      expect(textField, findsOneWidget);
      await tester.enterText(textField, 'Nos vemos en su cita');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      expect(find.text('Nos vemos en su cita'), findsOneWidget);
    });

    testWidgets('HU0054 O-071 Modal Emitir Orden Clínica validates form and creates order', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = CommunicationRepository(isTest: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => O071CreateClinicalOrderModal.show(
                    context,
                    patientId: 'pat-001',
                    patientName: 'Carlos Benítez',
                    repository: repo,
                  ),
                  child: const Text('Abrir Modal'),
                ),
              ),
            ),
          ),
        ),
      );

      // Open modal
      await tester.tap(find.text('Abrir Modal'));
      await tester.pumpAndSettle();

      // Verify Modal Title and Target Patient
      expect(find.text('Emitir Orden Clínica'), findsNWidgets(2));
      expect(find.text('Para: Carlos Benítez'), findsOneWidget);
      expect(find.text('Enviar al chat del paciente'), findsOneWidget);

      // Attempt submit without filling -> validation error
      await tester.tap(find.widgetWithText(ElevatedButton, 'Emitir Orden Clínica'));
      await tester.pumpAndSettle();
      expect(find.text('El concepto es obligatorio'), findsOneWidget);

      // Fill valid data
      final textFields = find.byType(TextFormField);
      await tester.enterText(textFields.at(0), 'Endodoncia Unirradicular');
      await tester.enterText(textFields.at(1), '250.00');
      await tester.enterText(textFields.at(2), 'Incluye medicación y sellado');

      // Submit
      await tester.tap(find.widgetWithText(ElevatedButton, 'Emitir Orden Clínica'));
      await tester.pumpAndSettle();

      // Modal closed
      expect(find.byType(O071CreateClinicalOrderModal), findsNothing);

      // Verify order exists in repository
      final orders = await repo.getPatientOrders('pat-001');
      expect(orders.any((o) => o.concept == 'Endodoncia Unirradicular'), true);
    });

    testWidgets('HU0061 O-008 Centro de Notificaciones renders list, filters and mark all as read', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = CommunicationRepository(isTest: true);

      await tester.pumpWidget(
        MaterialApp(
          home: O008NotificationsCenterScreen(repository: repo),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Header
      expect(find.text('Notificaciones'), findsOneWidget);
      expect(find.text('Leer todas'), findsOneWidget);

      // Verify Chips
      expect(find.text('Todas'), findsOneWidget);
      expect(find.textContaining('No leídas'), findsOneWidget);

      // Verify Notifications content
      expect(find.text('Nuevo mensaje de Carlos Benítez'), findsOneWidget);
      expect(find.text('Cita programada para mañana'), findsOneWidget);

      // Tap 'Leer todas'
      await tester.tap(find.text('Leer todas'));
      await tester.pumpAndSettle();

      expect(find.text('Todas las notificaciones marcadas como leídas'), findsOneWidget);
    });
  });
}
