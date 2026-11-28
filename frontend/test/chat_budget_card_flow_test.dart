import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o012_treatment_budget_screen.dart';

void main() {
  final dio = Dio();
  const storage = FlutterSecureStorage();

  late BudgetRepository mockBudgetRepo;
  late TreatmentRepository mockTreatmentRepo;
  late CommunicationRepository mockCommRepo;

  setUp(() {
    mockBudgetRepo = BudgetRepository(dio: dio, secureStorage: storage, isTest: true);
    mockTreatmentRepo = TreatmentRepository(dio: dio, secureStorage: storage);
    mockCommRepo = CommunicationRepository(isTest: true);
  });

  group('DentiScan — Tarjeta Visual de Presupuesto en Chat O-013 (Figma 1984:65590)', () {
    testWidgets('1. Escenario A: Tratamiento Dental con Pieza FDI genera tarjeta estructurada y no texto morado', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final draft = await mockBudgetRepo.createBudget(
        patientId: 'patient-test-01',
        title: 'Presupuesto Integral · Carlos Mendoza Prado',
        treatmentDurationValue: 4,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'item-22',
            procedureName: 'Prueba de tratamiento',
            toothNumber: 22,
            unitPrice: 100.0,
            quantity: 1,
            subtotal: 100.0,
            notes: 'Lesión activa en pieza 22',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: O012TreatmentBudgetScreen(
            patientId: 'patient-test-01',
            patientName: 'Carlos Mendoza Prado',
            budgetId: draft.id,
            budgetRepository: mockBudgetRepo,
            communicationRepository: mockCommRepo,
            itemMetadata: {
              'item-22': {
                'tooth_fdi': 22,
                'procedure': 'Prueba de tratamiento',
                'severity': 'D1',
                'priority': 'Alta',
                'duration': '45 minutos',
                'catalog_price': 100.0,
              }
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar Enviar Presupuesto al Paciente
      final sendBtn = find.byKey(const Key('send_budget_to_patient_btn'));
      expect(sendBtn, findsOneWidget);
      await tester.tap(sendBtn);
      await tester.pumpAndSettle();

      // Navegó al chat O-013
      expect(find.byType(O070PatientChatScreen), findsOneWidget);

      // Verificación de Tarjeta Visual de Presupuesto
      expect(find.text('Presupuesto Final'), findsOneWidget);
      expect(find.textContaining('Versión '), findsOneWidget);
      expect(find.text('ENVIADO'), findsWidgets);
      expect(find.text('Prueba de tratamiento'), findsOneWidget);
      expect(find.text('Pieza FDI 22'), findsOneWidget);
      expect(find.text('Severidad D1'), findsOneWidget);
      expect(find.text('Duración: 45 minutos'), findsOneWidget);
      expect(find.text('S/ 100.00'), findsWidgets);
      expect(find.text('Costo Total Estimado:'), findsOneWidget);

      // NO debe existir el mensaje genérico morado
      expect(find.textContaining('Estimado(a)'), findsNothing);
      expect(find.textContaining('Consta de 1 procedimiento(s) clínicos aprobados'), findsNothing);
    });

    testWidgets('2. Escenario B: Servicio General sin pieza omite FDI, severidad y etiquetas innecesarias', (tester) async {
      final draft = await mockBudgetRepo.createBudget(
        patientId: 'patient-test-general',
        title: 'Presupuesto Limpieza · Carlos Mendoza Prado',
        treatmentDurationValue: 1,
        treatmentDurationUnit: 'días',
        items: [
          BudgetItemModel(
            id: 'item-limpieza',
            procedureName: 'Limpieza dental general',
            toothNumber: null,
            unitPrice: 80.0,
            quantity: 1,
            subtotal: 80.0,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: O012TreatmentBudgetScreen(
            patientId: 'patient-test-general',
            patientName: 'Carlos Mendoza Prado',
            budgetId: draft.id,
            budgetRepository: mockBudgetRepo,
            communicationRepository: mockCommRepo,
            itemMetadata: {
              'item-limpieza': {
                'procedure': 'Limpieza dental general',
                'duration': '45 minutos',
                'catalog_price': 80.0,
                'is_general_service': true,
              }
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('send_budget_to_patient_btn')));
      await tester.pumpAndSettle();

      // Debe mostrar el servicio general con duración y precio
      expect(find.text('Presupuesto Final'), findsOneWidget);
      expect(find.text('Limpieza dental general'), findsOneWidget);
      expect(find.text('Duración: 45 minutos'), findsOneWidget);
      expect(find.text('S/ 80.00'), findsWidgets);

      // NO debe inventar Pieza FDI ni severidad
      expect(find.textContaining('Pieza FDI'), findsNothing);
      expect(find.textContaining('Severidad'), findsNothing);
      expect(find.textContaining('Pieza no disponible'), findsNothing);
      expect(find.textContaining('Severidad nula'), findsNothing);
    });

    testWidgets('3. Escenario C: Presupuesto Mixto muestra todos los procedimientos y total correcto', (tester) async {
      final freshComm = CommunicationRepository(isTest: true);

      // Crear mensaje de presupuesto mixto directamente con metadata
      await freshComm.sendMessage(
        'patient-mixto-01',
        content: 'Presupuesto Final (v1) · S/ 450.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'bud-mix-001',
          'version': 1,
          'patient_id': 'patient-mixto-01',
          'status': 'ENVIADO',
          'total_amount': 450.0,
          'items_count': 3,
          'items': [
            {
              'id': 'it-1',
              'procedure_name': 'Endodoncia Unirradicular',
              'tooth_fdi': 22,
              'severity': 'D1',
              'duration': '45 minutos',
              'unit_price': 250.0,
              'is_general_service': false,
            },
            {
              'id': 'it-2',
              'procedure_name': 'Restauración Resina',
              'tooth_fdi': 36,
              'severity': 'D2',
              'duration': '30 minutos',
              'unit_price': 120.0,
              'is_general_service': false,
            },
            {
              'id': 'it-3',
              'procedure_name': 'Limpieza General',
              'tooth_fdi': null,
              'severity': null,
              'duration': '40 minutos',
              'unit_price': 80.0,
              'is_general_service': true,
            },
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: O070PatientChatScreen(
            patientId: 'patient-mixto-01',
            patientName: 'Carlos Mendoza Prado',
            repository: freshComm,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar 3 procedimientos
      expect(find.text('Endodoncia Unirradicular'), findsOneWidget);
      expect(find.text('Pieza FDI 22'), findsOneWidget);
      expect(find.text('Severidad D1'), findsOneWidget);
      expect(find.text('S/ 250.00'), findsOneWidget);

      expect(find.text('Restauración Resina'), findsOneWidget);
      expect(find.text('Pieza FDI 36'), findsOneWidget);
      expect(find.text('Severidad D2'), findsOneWidget);
      expect(find.text('S/ 120.00'), findsOneWidget);

      expect(find.text('Limpieza General'), findsOneWidget);
      expect(find.text('Duración: 40 minutos'), findsOneWidget);
      expect(find.text('S/ 80.00'), findsOneWidget);

      // Costo total estimado: 250 + 120 + 80 = 450
      expect(find.text('Costo Total Estimado:'), findsOneWidget);
      expect(find.text('S/ 450.00'), findsOneWidget);
    });

    testWidgets('4. Escenario D y F: Inmutabilidad histórica de versión enviada y convivencia con PDF y texto', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final freshComm = CommunicationRepository(isTest: true);

      // 1. Mensaje de texto normal
      await freshComm.sendMessage(
        'pat-hist-01',
        content: 'Estimado paciente, le envío la propuesta aprobada.',
        messageType: 'TEXT',
      );

      // 2. Presupuesto Versión 1 histórico (S/ 200.00)
      await freshComm.sendMessage(
        'pat-hist-01',
        content: 'Presupuesto Final (v1) · S/ 200.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'budget_id': 'bud-hist-01',
          'version': 1,
          'status': 'ENVIADO',
          'total_amount': 200.0,
          'items': [
            {
              'id': 'it-h1',
              'procedure_name': 'Endodoncia Unirradicular',
              'tooth_fdi': 22,
              'severity': 'D1',
              'unit_price': 200.0,
              'duration': '30 minutos',
              'is_general_service': false,
            }
          ],
        },
      );

      // 3. Tarjeta de Reporte Clínico PDF
      await freshComm.sendMessage(
        'pat-hist-01',
        content: 'Reporte Clínico Oficial adjunto: Reporte_Clinico_pat-hist-01.pdf',
        messageType: 'CLINICAL_REPORT',
        metadata: {
          'filename': 'Reporte_Clinico_pat-hist-01.pdf',
          'document_url': '/api/v1/media/documents/report.pdf',
          'size_bytes': 5735,
          'size_formatted': '5.6 KB',
          'mime': 'application/pdf',
          'sha256': '4cfe7d7b494dc953e925973f46c3560da34f0fc1292ab95b891cfa0d2b531022',
        },
      );

      // 4. Presupuesto Versión 2 actualizado tras renegociación (S/ 250.00)
      await freshComm.sendMessage(
        'pat-hist-01',
        content: 'Presupuesto Final (v2) · S/ 250.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'budget_id': 'bud-hist-01',
          'version': 2,
          'status': 'ENVIADO',
          'total_amount': 250.0,
          'items': [
            {
              'id': 'it-h2',
              'procedure_name': 'Endodoncia Unirradicular',
              'tooth_fdi': 22,
              'severity': 'D1',
              'unit_price': 250.0,
              'duration': '30 minutos',
              'is_general_service': false,
            }
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: O070PatientChatScreen(
            patientId: 'pat-hist-01',
            patientName: 'Carlos Mendoza Prado',
            repository: freshComm,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Conviven pacíficamente:
      // A. Mensaje de texto
      expect(find.text('Estimado paciente, le envío la propuesta aprobada.'), findsOneWidget);

      // B. Presupuesto v1 inmutable
      expect(find.text('Versión 1'), findsOneWidget);
      expect(find.text('S/ 200.00'), findsWidgets);

      // C. Reporte PDF con botón Ver Documento Adjunto
      expect(find.text('Reporte Clínico PDF'), findsOneWidget);
      expect(find.text('Ver Documento Adjunto'), findsOneWidget);

      // D. Presupuesto v2 con su propio total
      expect(find.text('Versión 2'), findsOneWidget);
      expect(find.text('S/ 250.00'), findsWidgets);
    });

    testWidgets('5. Escenario E: Renderizado en vista del paciente (senderRole != DENTIST)', (tester) async {
      final freshComm = CommunicationRepository(isTest: true);

      // Mensaje enviado por el odontólogo visto desde la sesión del paciente
      await freshComm.sendMessage(
        'patient-view-01',
        content: 'Presupuesto Final (v1) · S/ 100.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'budget_id': 'bud-p-01',
          'version': 1,
          'status': 'ENVIADO',
          'total_amount': 100.0,
          'items': [
            {
              'id': 'p-1',
              'procedure_name': 'Prueba de tratamiento',
              'tooth_fdi': 22,
              'severity': 'D1',
              'duration': '45 minutos',
              'unit_price': 100.0,
              'is_general_service': false,
            }
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: O070PatientChatScreen(
            patientId: 'patient-view-01',
            patientName: 'Carlos Mendoza Prado',
            repository: freshComm,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // El paciente ve la tarjeta verde completa
      expect(find.text('Presupuesto Final'), findsOneWidget);
      expect(find.text('Versión 1'), findsOneWidget);
      expect(find.text('Prueba de tratamiento'), findsOneWidget);
      expect(find.text('Pieza FDI 22'), findsOneWidget);
      expect(find.text('Severidad D1'), findsOneWidget);
      expect(find.text('S/ 100.00'), findsWidgets);
      expect(find.text('Costo Total Estimado:'), findsOneWidget);
      expect(find.text('Presupuesto Registrado'), findsOneWidget);
    });
  });
}
