import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';

void main() {
  final dio = Dio();
  const storage = FlutterSecureStorage();

  late BudgetRepository mockBudgetRepo;
  late CommunicationRepository mockCommRepo;

  setUp(() {
    mockBudgetRepo = BudgetRepository(dio: dio, secureStorage: storage, isTest: true);
    mockCommRepo = CommunicationRepository(isTest: true);
  });

  group('DentiScan — Tarjeta P-081 en Chat del Paciente (Figma EXPORTACIONES)', () {
    testWidgets('1. Vista Paciente renderiza PLAN APROBADO, procedimientos, total y dos botones de acción', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Crear presupuesto en mock repo
      final budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-p081-01',
        title: 'Plan Odontológico Integral P-081',
        treatmentDurationValue: 45,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(
            id: 'item-101',
            procedureName: 'Profilaxis y Limpieza Profunda',
            unitPrice: 100.0,
            quantity: 1,
            subtotal: 100.0,
            notes: 'Servicio general clínico',
          ),
          BudgetItemModel(
            id: 'item-102',
            procedureName: 'Restauración con Resina',
            toothNumber: 21,
            toothSurface: 'OCLUSAL',
            unitPrice: 150.0,
            quantity: 1,
            subtotal: 150.0,
            notes: 'Caries detectada',
          ),
        ],
      );

      final sentBudget = await mockBudgetRepo.sendBudget(budget.id);

      // Enviar al chat del paciente
      final sentMsg = await mockCommRepo.sendMessage(
        'patient-p081-01',
        content: 'Presupuesto Final (v${sentBudget.version}) · S/ 250.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentBudget.id,
          'title': sentBudget.title,
          'version': sentBudget.version,
          'patient_id': 'patient-p081-01',
          'status': 'SENT',
          'currency': 'PEN',
          'total_amount': 250.0,
          'subtotal': 250.0,
          'treatment_duration_value': 45,
          'treatment_duration_unit': 'minutos',
          'treatment_duration_formatted': '45 minutos',
          'items': [
            {
              'id': 'item-101',
              'procedure_name': 'Profilaxis y Limpieza Profunda',
              'tooth_number': null,
              'tooth_fdi': null,
              'duration': '30 minutos',
              'unit_price': 100.0,
              'is_general_service': true,
              'notes': 'Servicio general clínico',
            },
            {
              'id': 'item-102',
              'procedure_name': 'Restauración con Resina',
              'tooth_number': 21,
              'tooth_fdi': 21,
              'severity': 'D2',
              'priority': 'Alta',
              'duration': '15 minutos',
              'unit_price': 150.0,
              'notes': 'Caries detectada',
            },
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'patient-p081-01',
            patientName: 'Lucía Alarcón',
            currentUserRole: 'PATIENT',
            repository: mockCommRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar cabecera P-081
      expect(find.text('PLAN APROBADO'), findsOneWidget);
      expect(find.text('v${sentBudget.version}'), findsOneWidget);
      expect(find.text('Plan Odontológico Integral P-081'), findsOneWidget);
      expect(find.text('ENVIADO'), findsWidgets);

      // Procedimientos
      expect(find.text('Profilaxis y Limpieza Profunda'), findsOneWidget);
      expect(find.text('Restauración con Resina'), findsOneWidget);
      expect(find.text('Pieza FDI 21'), findsOneWidget);
      expect(find.text('Severidad D2'), findsOneWidget);
      expect(find.text('Caries detectada'), findsOneWidget);

      // Costo total y duración coherente (30 + 15 = 45 minutos)
      expect(find.text('Costo Total del Plan:'), findsOneWidget);
      expect(find.text('S/ 250.00'), findsWidgets);
      expect(find.text('Duración total: 45 minutos'), findsOneWidget);

      // Botón 1: Ir a Mis Escaneos
      final scansBtn = find.byKey(Key('p081_go_to_scans_btn_${sentMsg.id}'));
      expect(scansBtn, findsOneWidget);
      expect(find.text('Ir a Mis Escaneos (Ver detalles)'), findsOneWidget);

      // Botón 2: Aceptar Plan y Pagar
      final acceptBtn = find.byKey(Key('p081_accept_and_pay_btn_${sentMsg.id}'));
      expect(acceptBtn, findsOneWidget);
      expect(find.text('Aceptar Plan y Pagar S/ 250.00'), findsOneWidget);
    });

    testWidgets('2. Pulsar Aceptar Plan y Pagar abre modal P-074/P-075 y confirma aceptación formal P-076', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-p081-02',
        title: 'Plan Odontológico P-081 Modal',
        treatmentDurationValue: 30,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(
            id: 'item-201',
            procedureName: 'Destartraje Supragingival',
            unitPrice: 120.0,
            quantity: 1,
            subtotal: 120.0,
          ),
        ],
      );

      final sentBudget = await mockBudgetRepo.sendBudget(budget.id);

      final sentMsg = await mockCommRepo.sendMessage(
        'patient-p081-02',
        content: 'Presupuesto Final (v${sentBudget.version}) · S/ 120.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentBudget.id,
          'title': sentBudget.title,
          'version': sentBudget.version,
          'patient_id': 'patient-p081-02',
          'status': 'SENT',
          'currency': 'PEN',
          'total_amount': 120.0,
          'subtotal': 120.0,
          'items': [
            {
              'id': 'item-201',
              'procedure_name': 'Destartraje Supragingival',
              'unit_price': 120.0,
              'duration': '30 minutos',
              'is_general_service': true,
            },
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'patient-p081-02',
            patientName: 'Jorge Romero',
            currentUserRole: 'PATIENT',
            repository: mockCommRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final acceptBtn = find.byKey(Key('p081_accept_and_pay_btn_${sentMsg.id}'));
      expect(acceptBtn, findsOneWidget);

      // Pulsar botón Aceptar Plan y Pagar
      await tester.tap(acceptBtn);
      await tester.pumpAndSettle();

      // Debe abrir modal de revisión P-074 / P-075
      expect(find.text('Revisión del Plan Vigente'), findsOneWidget);
      expect(find.text('Procedimientos incluidos en este presupuesto:'), findsOneWidget);
      expect(find.text('• Destartraje Supragingival'), findsOneWidget);
      expect(find.text('S/ 120.00'), findsWidgets);
      expect(find.textContaining('Al confirmar, manifiestas tu conformidad con la propuesta clínica'), findsOneWidget);

      // Pulsar Confirmar Aceptación
      final confirmBtn = find.byKey(const Key('p081_confirm_acceptance_btn'));
      expect(confirmBtn, findsOneWidget);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      // Debe abrir modal de confirmación oficial Figma P-064
      expect(find.text('Confirmar tratamiento'), findsOneWidget);
      expect(find.text('DENTISCAN AI · SALUD BUCAL'), findsOneWidget);
      expect(find.text('¡Plan de tratamiento aceptado!'), findsOneWidget);
      expect(find.text('Tu odontólogo recibió la confirmación. Puedes consultar los procedimientos y continuar con el pago.'), findsOneWidget);
      expect(find.text('Continuar al pago'), findsOneWidget);
      expect(find.text('Consultar mi plan'), findsOneWidget);
      expect(find.byKey(const Key('p064_continue_to_payment_btn')), findsOneWidget);
      expect(find.byKey(const Key('p064_view_my_plan_btn')), findsOneWidget);
    });

    testWidgets('3. Vista Odontólogo preserva diseño original O-150 / O-012 y no muestra botones del paciente', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-p081-03',
        title: 'Plan Odontólogo View',
        treatmentDurationValue: 20,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(
            id: 'item-301',
            procedureName: 'Fluorización Tópica',
            unitPrice: 50.0,
            quantity: 1,
            subtotal: 50.0,
          ),
        ],
      );

      final sentBudget = await mockBudgetRepo.sendBudget(budget.id);

      final sentMsg = await mockCommRepo.sendMessage(
        'patient-p081-03',
        content: 'Presupuesto Final (v${sentBudget.version}) · S/ 50.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentBudget.id,
          'title': sentBudget.title,
          'version': sentBudget.version,
          'patient_id': 'patient-p081-03',
          'status': 'SENT',
          'currency': 'PEN',
          'total_amount': 50.0,
          'subtotal': 50.0,
          'items': [
            {
              'id': 'item-301',
              'procedure_name': 'Fluorización Tópica',
              'unit_price': 50.0,
              'duration': '20 minutos',
              'is_general_service': true,
            },
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'patient-p081-03',
            patientName: 'María Paz',
            currentUserRole: 'DENTIST',
            repository: mockCommRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Debe mostrar Presupuesto Final y Versión del odontólogo
      expect(find.text('Presupuesto Final'), findsOneWidget);
      expect(find.text('Versión ${sentBudget.version}'), findsOneWidget);
      expect(find.text('ENVIADO'), findsWidgets);

      // NO debe mostrar PLAN APROBADO ni los botones de acción del paciente
      expect(find.text('PLAN APROBADO'), findsNothing);
      expect(find.byKey(Key('p081_go_to_scans_btn_${sentMsg.id}')), findsNothing);
      expect(find.byKey(Key('p081_accept_and_pay_btn_${sentMsg.id}')), findsNothing);
    });
  });
}
