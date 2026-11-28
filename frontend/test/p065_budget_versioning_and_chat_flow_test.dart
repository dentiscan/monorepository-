import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/communications/presentation/p065_outdated_plan_modal.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';

void main() {
  final dio = Dio();
  const storage = FlutterSecureStorage();

  late BudgetRepository mockBudgetRepo;
  late CommunicationRepository mockCommRepo;

  setUp(() {
    CommunicationRepository.resetMocks();
    mockBudgetRepo = BudgetRepository(dio: dio, secureStorage: storage, isTest: true);
    mockCommRepo = CommunicationRepository(isTest: true);
  });

  group('DentiScan — Versionado de Presupuestos, Chat y Modal P-065 (Figma EXPORTACIONES)', () {
    testWidgets('1. Vista Odontólogo (O-013 / O-150) muestra botones «Enviar Plan (PDF)» y «Editar plan»', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-test-01',
        title: 'Plan Restaurador Integral V1',
        treatmentDurationValue: 45,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(
            id: 'item-1',
            procedureName: 'Curación Simple Resina',
            toothNumber: 16,
            unitPrice: 120.0,
            subtotal: 120.0,
          ),
        ],
      );

      final sentBudget = await mockBudgetRepo.sendBudget(budget.id);

      final sentMsg = await mockCommRepo.sendMessage(
        'patient-test-01',
        content: 'Presupuesto Final (v1) · S/ 120.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentBudget.id,
          'plan_id': sentBudget.planId,
          'title': sentBudget.title,
          'version': sentBudget.version,
          'patient_id': 'patient-test-01',
          'status': 'SENT',
          'currency': 'PEN',
          'total_amount': 120.0,
          'subtotal': 120.0,
          'is_current': true,
          'items': [
            {
              'id': 'item-1',
              'procedure_name': 'Curación Simple Resina',
              'tooth_fdi': 16,
              'unit_price': 120.0,
            }
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'patient-test-01',
              patientName: 'Carlos Mendoza Prado',
              currentUserRole: 'DENTIST',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verificar encabezado de odontólogo O-150
      expect(find.text('Presupuesto Final'), findsOneWidget);
      expect(find.text('Versión 1'), findsOneWidget);

      // Verificar presencia de botones exclusivos de odontólogo O-013 / O-150
      expect(find.byKey(Key('o013_send_pdf_plan_btn_${sentMsg.id}')), findsOneWidget);
      expect(find.byKey(Key('o013_edit_plan_btn_${sentMsg.id}')), findsOneWidget);
      expect(find.text('Enviar Plan (PDF)'), findsOneWidget);
      expect(find.text('Editar plan'), findsOneWidget);

      // Los botones de paciente NO deben existir en la vista odontólogo
      expect(find.byKey(Key('p081_accept_and_pay_btn_${sentMsg.id}')), findsNothing);
    });

    testWidgets('2. Cuando se emite V2, tarjeta V1 en paciente se marca PLAN SUSTITUIDO y botón abre Modal P-065', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // 1. Crear V1 y emitir
      final v1 = await mockBudgetRepo.createBudget(
        patientId: 'patient-test-02',
        title: 'Plan Ortodoncia',
        treatmentDurationValue: 30,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(
            id: 'it-v1',
            procedureName: 'Brackets Metálicos',
            unitPrice: 1000.0,
            subtotal: 1000.0,
          ),
        ],
      );
      final sentV1 = await mockBudgetRepo.sendBudget(v1.id);

      final msgV1 = await mockCommRepo.sendMessage(
        'patient-test-02',
        content: 'Presupuesto Final (v1) · S/ 1000.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentV1.id,
          'plan_id': sentV1.planId,
          'title': sentV1.title,
          'version': 1,
          'patient_id': 'patient-test-02',
          'status': 'SENT',
          'total_amount': 1000.0,
          'is_current': false, // V1 superseded
          'items': [
            {'id': 'it-v1', 'procedure_name': 'Brackets Metálicos', 'unit_price': 1000.0}
          ],
        },
      );

      // 2. Crear V2 y emitir en la misma serie
      final v2 = await mockBudgetRepo.createBudget(
        patientId: 'patient-test-02',
        planId: sentV1.planId,
        parentBudgetId: sentV1.id,
        title: 'Plan Ortodoncia Modificado',
        treatmentDurationValue: 45,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(
            id: 'it-v2',
            procedureName: 'Brackets de Zafiro Estéticos',
            unitPrice: 1500.0,
            subtotal: 1500.0,
          ),
        ],
      );
      final sentV2 = await mockBudgetRepo.sendBudget(v2.id);

      final msgV2 = await mockCommRepo.sendMessage(
        'patient-test-02',
        content: 'Presupuesto Final (v2) · S/ 1500.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentV2.id,
          'plan_id': sentV2.planId,
          'title': sentV2.title,
          'version': 2,
          'patient_id': 'patient-test-02',
          'status': 'SENT',
          'total_amount': 1500.0,
          'is_current': true,
          'items': [
            {'id': 'it-v2', 'procedure_name': 'Brackets de Zafiro Estéticos', 'unit_price': 1500.0}
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'patient-test-02',
              patientName: 'Carlos Mendoza Prado',
              currentUserRole: 'PATIENT',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verificar que V1 muestra PLAN SUSTITUIDO y NO VIGENTE
      expect(find.text('PLAN SUSTITUIDO'), findsOneWidget);
      expect(find.text('NO VIGENTE'), findsOneWidget);

      // Verificar botón de versión no vigente en V1
      final supersededBtn = find.byKey(Key('p081_superseded_version_btn_${msgV1.id}'));
      expect(supersededBtn, findsOneWidget);
      expect(find.text('Versión no vigente (Ver versión 2)'), findsOneWidget);

      // Verificar que V2 muestra PLAN APROBADO y botón de aceptación vigente
      expect(find.text('PLAN APROBADO'), findsOneWidget);
      expect(find.byKey(Key('p081_accept_and_pay_btn_${msgV2.id}')), findsOneWidget);

      // 3. Tocar el botón de versión no vigente en V1 -> Debe desplegar el Modal P-065
      await tester.tap(supersededBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verificar contenido oficial de Figma P-065
      expect(find.text('Plan actualizado'), findsOneWidget);
      expect(find.text('DENTISCAN · PACIENTE'), findsOneWidget);
      expect(find.text('Hay una nueva versión del presupuesto'), findsOneWidget);
      expect(find.text('La propuesta anterior queda sin vigencia y debe revisarse de nuevo.'), findsOneWidget);
      expect(find.text('DETALLE'), findsOneWidget);
      expect(find.text('Versión anterior'), findsOneWidget);
      expect(find.text('V1 · No aceptable'), findsOneWidget);
      expect(find.text('Versión vigente'), findsOneWidget);
      expect(find.text('V2 · S/ 1500.00'), findsOneWidget);
      expect(find.text('Estado'), findsOneWidget);
      expect(find.text('Esperando tu aprobación'), findsOneWidget);

      // Verificar botones de acción del modal P-065
      expect(find.byKey(const Key('p065_review_current_version_btn')), findsOneWidget);
      expect(find.byKey(const Key('p065_view_historical_plan_btn')), findsOneWidget);
      expect(find.text('Revisar versión 2'), findsOneWidget);
      expect(find.text('Consultar plan'), findsOneWidget);

      // 4. Probar «Consultar plan» en modo solo lectura
      await tester.tap(find.byKey(const Key('p065_view_historical_plan_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Plan Histórico · Versión 1'), findsOneWidget);
      expect(find.text('Solo Consulta (No Aceptable)'), findsOneWidget);
      expect(find.text('• Brackets Metálicos'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('S/ 1000.00'),
        ),
        findsOneWidget,
      );
      expect(find.text('Entendido'), findsOneWidget);

      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();
    });

    testWidgets('3. Paciente acepta versión vigente V2 y confirma formalmente (P-074 -> P-076)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final budgetV2 = await mockBudgetRepo.createBudget(
        patientId: 'patient-test-03',
        title: 'Plan Integral V2',
        treatmentDurationValue: 30,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(
            id: 'it-1',
            procedureName: 'Profilaxis Profunda',
            unitPrice: 80.0,
            subtotal: 80.0,
          ),
        ],
      );
      final sentBudget = await mockBudgetRepo.sendBudget(budgetV2.id);

      final msg = await mockCommRepo.sendMessage(
        'patient-test-03',
        content: 'Presupuesto Final (v1) · S/ 80.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentBudget.id,
          'version': sentBudget.version,
          'status': 'SENT',
          'total_amount': 80.0,
          'is_current': true,
          'items': [
            {'id': 'it-1', 'procedure_name': 'Profilaxis Profunda', 'unit_price': 80.0}
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'patient-test-03',
              patientName: 'Carlos Mendoza Prado',
              currentUserRole: 'PATIENT',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Tocar botón «Aceptar Plan y Pagar S/ 80.00»
      final acceptBtn = find.byKey(Key('p081_accept_and_pay_btn_${msg.id}'));
      expect(acceptBtn, findsOneWidget);
      await tester.tap(acceptBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Diálogo de revisión P-074
      expect(find.text('Revisión del Plan Vigente'), findsOneWidget);
      final confirmBtn = find.byKey(const Key('p081_confirm_acceptance_btn'));
      expect(confirmBtn, findsOneWidget);
      await tester.tap(confirmBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Modal de Plan Aceptado P-064 (Figma)
      expect(find.text('Confirmar tratamiento'), findsOneWidget);
      expect(find.text('DENTISCAN AI · SALUD BUCAL'), findsOneWidget);
      expect(find.text('¡Plan de tratamiento aceptado!'), findsOneWidget);
      expect(find.text('Continuar al pago'), findsOneWidget);
      expect(find.text('Consultar mi plan'), findsOneWidget);
      expect(find.byKey(const Key('p064_continue_to_payment_btn')), findsOneWidget);
      expect(find.byKey(const Key('p064_view_my_plan_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('p064_continue_to_payment_btn')));
      await tester.pumpAndSettle();
    });

    testWidgets('4. Respuesta HTTP 409 Conflict (BUDGET_SUPERSEDED) desde backend abre automáticamente el Modal P-065', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Crear V1 y emitir
      final v1 = await mockBudgetRepo.createBudget(
        patientId: 'patient-test-04',
        title: 'Plan Inicial V1',
        treatmentDurationValue: 20,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(
            id: 'it-a',
            procedureName: 'Exodoncia Simple',
            unitPrice: 90.0,
            subtotal: 90.0,
          ),
        ],
      );
      final sentV1 = await mockBudgetRepo.sendBudget(v1.id);

      // Crear V2 y emitir en la misma serie (lo que hace que V1 pase a superseded en mock repo)
      final v2 = await mockBudgetRepo.createBudget(
        patientId: 'patient-test-04',
        planId: sentV1.planId,
        parentBudgetId: sentV1.id,
        title: 'Plan Modificado V2',
        treatmentDurationValue: 35,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(
            id: 'it-b',
            procedureName: 'Exodoncia Quirúrgica',
            unitPrice: 180.0,
            subtotal: 180.0,
          ),
        ],
      );
      await mockBudgetRepo.sendBudget(v2.id);

      // Simular que el mensaje en chat del paciente tenía metadata local antigua (is_current: true)
      final oldMsg = await mockCommRepo.sendMessage(
        'patient-test-04',
        content: 'Presupuesto Final (v1) · S/ 90.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentV1.id,
          'plan_id': sentV1.planId,
          'title': sentV1.title,
          'version': 1,
          'status': 'SENT',
          'total_amount': 90.0,
          'is_current': true, // localmente creía que era vigente
          'items': [
            {'id': 'it-a', 'procedure_name': 'Exodoncia Simple', 'unit_price': 90.0}
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'patient-test-04',
              patientName: 'Carlos Mendoza Prado',
              currentUserRole: 'PATIENT',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // El paciente pulsa Aceptar Plan y Pagar
      final acceptBtn = find.byKey(Key('p081_accept_and_pay_btn_${oldMsg.id}'));
      expect(acceptBtn, findsOneWidget);
      await tester.tap(acceptBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Confirma en el diálogo P-074
      final confirmBtn = find.byKey(const Key('p081_confirm_acceptance_btn'));
      expect(confirmBtn, findsOneWidget);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      // El backend rechaza con 409 Conflict y el frontend despliega inmediatamente P-065
      expect(find.byType(P065OutdatedPlanModal), findsOneWidget);
      expect(find.text('Plan actualizado'), findsOneWidget);
      expect(find.text('DENTISCAN · PACIENTE'), findsOneWidget);
      expect(find.text('Hay una nueva versión del presupuesto'), findsOneWidget);
      expect(find.text('DETALLE'), findsOneWidget);
      expect(find.text('Versión anterior'), findsOneWidget);
      expect(find.text('V1 · No aceptable'), findsOneWidget);
      expect(find.text('Versión vigente'), findsOneWidget);
      expect(find.text('Revisar versión 2'), findsOneWidget);
      expect(find.text('Consultar plan'), findsOneWidget);
    });
  });
}
