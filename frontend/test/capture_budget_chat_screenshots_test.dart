import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';

const String artifactDir = 'C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> saveScreenshot(WidgetTester tester, GlobalKey key, String filename) async {
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = byteData!.buffer.asUint8List();

      final fileArtifact = File('$artifactDir/$filename');
      await fileArtifact.writeAsBytes(bytes);

      final fileDocs = File('../docs/screenshots/$filename');
      await fileDocs.parent.create(recursive: true);
      await fileDocs.writeAsBytes(bytes);
    });
  }

  group('Captura Visual Tarjeta de Presupuesto en Chat O-013 (Figma 1984:65590)', () {
    testWidgets('1. 46_o013_chat_odontologo_tarjeta_presupuesto.png (Vista Odontólogo)', (tester) async {
      tester.view.physicalSize = const Size(800, 1500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final commRepoDentist = CommunicationRepository(isTest: true);

      // 1. Mensaje de bienvenida inicial
      await commRepoDentist.sendMessage(
        'pat-real-001',
        content: 'Estimado Carlos, tras evaluar su radiografía panorámica y validar los hallazgos clínicos, le presento el Presupuesto Formal de Tratamiento para su revisión.',
        messageType: 'TEXT',
      );

      // 2. Tarjeta visual de presupuesto emitida por el odontólogo (isMe == true)
      await commRepoDentist.sendMessage(
        'pat-real-001',
        content: 'Presupuesto Final (v1) · S/ 180.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'bud-carlos-001',
          'title': 'Presupuesto Integral · Carlos Mendoza Prado',
          'version': 1,
          'patient_id': 'pat-real-001',
          'patient_name': 'Carlos Mendoza Prado',
          'status': 'ENVIADO',
          'currency': 'PEN',
          'total_amount': 180.0,
          'subtotal': 180.0,
          'sent_at': '2026-11-05T01:30:00Z',
          'items_count': 2,
          'items': [
            {
              'id': 'it-1',
              'procedure_name': 'Prueba de tratamiento',
              'tooth_fdi': 22,
              'severity': 'D1',
              'priority': 'Alta',
              'duration': '45 minutos',
              'unit_price': 100.0,
              'quantity': 1,
              'subtotal': 100.0,
              'is_general_service': false,
            },
            {
              'id': 'it-2',
              'procedure_name': 'Limpieza dental general',
              'tooth_fdi': null,
              'severity': null,
              'priority': null,
              'duration': '45 minutos',
              'unit_price': 80.0,
              'quantity': 1,
              'subtotal': 80.0,
              'is_general_service': true,
            },
          ],
        },
      );

      final keyDentist = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: keyDentist,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: O070PatientChatScreen(
              patientId: 'pat-real-001',
              patientName: 'Carlos Mendoza Prado',
              repository: commRepoDentist,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, keyDentist, '46_o013_chat_odontologo_tarjeta_presupuesto.png');
    });

    testWidgets('2. 47_o013_chat_paciente_tarjeta_presupuesto.png (Vista Paciente)', (tester) async {
      tester.view.physicalSize = const Size(800, 1500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final commRepoPatient = CommunicationRepository(isTest: true);

      // Simular conversación desde la perspectiva del paciente:
      // El odontólogo (senderRole: 'DENTIST') le envió el presupuesto.
      // Cuando el paciente abre la conversación, el mensaje del dentista aparece a la izquierda (isMe == false).
      await commRepoPatient.sendMessage(
        'pat-view-002',
        content: 'Estimado Carlos, le remito su presupuesto para su confirmación.',
        messageType: 'TEXT',
      );

      await commRepoPatient.sendMessage(
        'pat-view-002',
        content: 'Presupuesto Final (v1) · S/ 180.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'bud-carlos-001',
          'title': 'Presupuesto Integral · Carlos Mendoza Prado',
          'version': 1,
          'patient_id': 'pat-view-002',
          'patient_name': 'Carlos Mendoza Prado',
          'status': 'ENVIADO',
          'currency': 'PEN',
          'total_amount': 180.0,
          'subtotal': 180.0,
          'sent_at': '2026-11-05T01:30:00Z',
          'items_count': 2,
          'items': [
            {
              'id': 'it-1',
              'procedure_name': 'Prueba de tratamiento',
              'tooth_fdi': 22,
              'severity': 'D1',
              'priority': 'Alta',
              'duration': '45 minutos',
              'unit_price': 100.0,
              'quantity': 1,
              'subtotal': 100.0,
              'is_general_service': false,
            },
            {
              'id': 'it-2',
              'procedure_name': 'Limpieza dental general',
              'tooth_fdi': null,
              'severity': null,
              'priority': null,
              'duration': '45 minutos',
              'unit_price': 80.0,
              'quantity': 1,
              'subtotal': 80.0,
              'is_general_service': true,
            },
          ],
        },
      );

      // El paciente responde en el chat
      await commRepoPatient.sendMessage(
        'pat-view-002',
        content: 'Muchas gracias Doctor, revisaré los procedimientos detallados para agendar mi cita.',
        senderRole: 'PATIENT',
      );

      final keyPatient = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: keyPatient,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: O070PatientChatScreen(
              patientId: 'pat-view-002',
              patientName: 'Carlos Mendoza Prado',
              repository: commRepoPatient,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, keyPatient, '47_o013_chat_paciente_tarjeta_presupuesto.png');
    });
  });
}
