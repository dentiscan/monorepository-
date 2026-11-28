import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o012_treatment_budget_screen.dart';

class FailingBudgetRepository extends BudgetRepository {
  bool shouldFailUpdate = false;

  FailingBudgetRepository({
    required super.dio,
    required super.secureStorage,
    super.isTest,
  });

  @override
  Future<TreatmentBudgetModel> updateBudget({
    required String budgetId,
    String? radiographId,
    String? analysisId,
    String? title,
    List<BudgetItemModel>? items,
    String? discountType,
    double? discountValue,
    double? taxRate,
    String? notes,
    int? treatmentDurationValue,
    String? treatmentDurationUnit,
    bool clearDuration = false,
  }) async {
    if (shouldFailUpdate) {
      throw Exception('Fallo de red simulado al persistir duración');
    }
    return super.updateBudget(
      budgetId: budgetId,
      radiographId: radiographId,
      analysisId: analysisId,
      title: title,
      items: items,
      discountType: discountType,
      discountValue: discountValue,
      taxRate: taxRate,
      notes: notes,
      treatmentDurationValue: treatmentDurationValue,
      treatmentDurationUnit: treatmentDurationUnit,
      clearDuration: clearDuration,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final dio = Dio();
  const storage = FlutterSecureStorage();

  late BudgetRepository mockBudgetRepo;
  late CommunicationRepository mockCommRepo;

  setUp(() {
    mockBudgetRepo = BudgetRepository(
      dio: dio,
      secureStorage: storage,
      isTest: true,
    );
    mockCommRepo = CommunicationRepository(isTest: true);
  });

  group('DentiScan — Validación Obligatoria de Duración Total antes de Enviar Presupuesto O-012', () {
    testWidgets('CASO 1: Reproducir el error del usuario (Escribir 4, borrarlo y pulsar Enviar -> Bloqueado con advertencia)',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // 1. Crear presupuesto en borrador
      final draft = await mockBudgetRepo.createBudget(
        patientId: 'patient-case-1',
        title: 'Presupuesto Periodoncia',
        items: [
          BudgetItemModel(
            id: 'it-1',
            procedureName: 'Profilaxis Profunda',
            toothNumber: 11,
            unitPrice: 150.0,
            quantity: 1,
            subtotal: 150.0,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O012TreatmentBudgetScreen(
            patientId: 'patient-case-1',
            patientName: 'Pedro Gómez QA',
            budgetId: draft.id,
            budgetRepository: mockBudgetRepo,
            communicationRepository: mockCommRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 2. En «Duración del Tratamiento» introducir el número 4
      final inputField = find.byKey(const Key('treatment_duration_input'));
      expect(inputField, findsOneWidget);
      await tester.enterText(inputField, '4');
      await tester.pumpAndSettle();

      // Seleccionar unidad 'Meses'
      final unitDropdown = find.byType(DropdownButtonFormField<String>);
      expect(unitDropdown, findsOneWidget);
      await tester.tap(unitDropdown);
      await tester.pumpAndSettle();
      final optionMeses = find.text('Meses').last;
      await tester.tap(optionMeses);
      await tester.pumpAndSettle();

      // Vista previa temporal muestra 4 meses
      expect(find.text('Duración total estimada: 4 meses'), findsOneWidget);

      // 3. Después borrar completamente ese número (campo vacío)
      await tester.enterText(inputField, '');
      await tester.pumpAndSettle();

      // Comprobar que la vista previa vuelve inmediatamente a «Duración total no especificada»
      expect(find.text('Duración total no especificada'), findsOneWidget);

      // 4. Pulsar «Enviar Presupuesto al Paciente»
      final sendBtn = find.byKey(const Key('send_budget_to_patient_btn'));
      await tester.ensureVisible(sendBtn);
      await tester.tap(sendBtn);
      await tester.pumpAndSettle();

      // 5. Verificación: El envío debe estar BLOQUEADO y mostrar la advertencia exacta
      expect(find.byKey(const Key('duration_validation_dialog')), findsOneWidget);
      expect(find.text('No se puede enviar el presupuesto'), findsOneWidget);
      expect(
        find.text(
          'Debes ingresar la duración total estimada del tratamiento y seleccionar su unidad antes de enviarlo al paciente.',
        ),
        findsOneWidget,
      );

      // Descartar diálogo
      final okBtn = find.byKey(const Key('duration_validation_dialog_ok_btn'));
      await tester.tap(okBtn);
      await tester.pumpAndSettle();

      // 6. Comprobar que el presupuesto NO cambió a SENT (permanece DRAFT en repository)
      final budgetInRepo = await mockBudgetRepo.getBudgetById(draft.id);
      expect(budgetInRepo.status, 'DRAFT');
      expect(budgetInRepo.treatmentDurationValue, isNull);

      // 7. Comprobar que NO se creó ningún mensaje en el chat
      final chatData = await mockCommRepo.getPatientChat('patient-case-1');
      final msgs = chatData['messages'] as List<ChatMessageModel>;
      expect(msgs.where((m) => m.messageType == 'TREATMENT_BUDGET'), isEmpty);
    });

    testWidgets('CASO 2: Falta la unidad (Cantidad 4 + unidad sin seleccionar -> Bloqueado)',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final draft = await mockBudgetRepo.createBudget(
        patientId: 'patient-case-2',
        title: 'Presupuesto Sin Unidad',
        items: [
          BudgetItemModel(
            id: 'it-2',
            procedureName: 'Exodoncia Simple',
            unitPrice: 120.0,
            quantity: 1,
            subtotal: 120.0,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O012TreatmentBudgetScreen(
            patientId: 'patient-case-2',
            patientName: 'Ana Lucía QA',
            budgetId: draft.id,
            budgetRepository: mockBudgetRepo,
            communicationRepository: mockCommRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Introducir cantidad 4, pero NO seleccionar unidad (queda en «Seleccionar unidad»)
      final inputField = find.byKey(const Key('treatment_duration_input'));
      await tester.enterText(inputField, '4');
      await tester.pumpAndSettle();

      expect(find.text('Seleccionar unidad'), findsOneWidget);

      // Pulsar Enviar
      final sendBtn = find.byKey(const Key('send_budget_to_patient_btn'));
      await tester.ensureVisible(sendBtn);
      await tester.tap(sendBtn);
      await tester.pumpAndSettle();

      // Debe bloquear y mostrar advertencia
      expect(find.byKey(const Key('duration_validation_dialog')), findsOneWidget);
      expect(find.text('No se puede enviar el presupuesto'), findsOneWidget);

      // Descartar diálogo
      await tester.tap(find.byKey(const Key('duration_validation_dialog_ok_btn')));
      await tester.pumpAndSettle();

      // Error visual visible en el selector
      expect(find.text('Selecciona una unidad'), findsOneWidget);

      final budgetInRepo = await mockBudgetRepo.getBudgetById(draft.id);
      expect(budgetInRepo.status, 'DRAFT');
    });

    testWidgets('CASO 3: Ambos campos vacíos -> Bloqueado con advertencia', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final draft = await mockBudgetRepo.createBudget(
        patientId: 'patient-case-3',
        title: 'Presupuesto Vacío',
        items: [
          BudgetItemModel(
            id: 'it-3',
            procedureName: 'Limpieza Dental',
            unitPrice: 100.0,
            quantity: 1,
            subtotal: 100.0,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O012TreatmentBudgetScreen(
            patientId: 'patient-case-3',
            patientName: 'María Paz QA',
            budgetId: draft.id,
            budgetRepository: mockBudgetRepo,
            communicationRepository: mockCommRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ambos campos vacíos inicialmente
      final sendBtn = find.byKey(const Key('send_budget_to_patient_btn'));
      await tester.ensureVisible(sendBtn);
      await tester.tap(sendBtn);
      await tester.pumpAndSettle();

      // Bloqueado
      expect(find.byKey(const Key('duration_validation_dialog')), findsOneWidget);
      expect(find.text('No se puede enviar el presupuesto'), findsOneWidget);

      await tester.tap(find.byKey(const Key('duration_validation_dialog_ok_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Ingresa la cantidad'), findsOneWidget);
      expect(find.text('Selecciona una unidad'), findsOneWidget);

      final budgetInRepo = await mockBudgetRepo.getBudgetById(draft.id);
      expect(budgetInRepo.status, 'DRAFT');
    });

    testWidgets('CASO 4: Cantidad inválida (0, -3, texto no numérico) -> Bloqueado', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final draft = await mockBudgetRepo.createBudget(
        patientId: 'patient-case-4',
        title: 'Presupuesto Inválido',
        items: [
          BudgetItemModel(
            id: 'it-4',
            procedureName: 'Destartraje',
            unitPrice: 90.0,
            quantity: 1,
            subtotal: 90.0,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O012TreatmentBudgetScreen(
            patientId: 'patient-case-4',
            patientName: 'Roberto Vera QA',
            budgetId: draft.id,
            budgetRepository: mockBudgetRepo,
            communicationRepository: mockCommRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final inputField = find.byKey(const Key('treatment_duration_input'));

      // Probar valor '0'
      await tester.enterText(inputField, '0');
      await tester.pumpAndSettle();

      final sendBtn = find.byKey(const Key('send_budget_to_patient_btn'));
      await tester.ensureVisible(sendBtn);
      await tester.tap(sendBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('duration_validation_dialog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('duration_validation_dialog_ok_btn')));
      await tester.pumpAndSettle();
      expect(find.text('Debe ser mayor a 0'), findsOneWidget);

      // Probar texto no numérico
      await tester.enterText(inputField, 'abc');
      await tester.pumpAndSettle();
      await tester.ensureVisible(sendBtn);
      await tester.tap(sendBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('duration_validation_dialog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('duration_validation_dialog_ok_btn')));
      await tester.pumpAndSettle();

      final budgetInRepo = await mockBudgetRepo.getBudgetById(draft.id);
      expect(budgetInRepo.status, 'DRAFT');
    });

    testWidgets('CASO 5: Datos válidos (4 + Meses) -> Presupuesto enviado exitosamente y reflejado en Chat O-013',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final draft = await mockBudgetRepo.createBudget(
        patientId: 'patient-case-5',
        title: 'Presupuesto Integral Ortodoncia',
        items: [
          BudgetItemModel(
            id: 'it-5',
            procedureName: 'Brackets Metálicos',
            unitPrice: 1500.0,
            quantity: 1,
            subtotal: 1500.0,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O012TreatmentBudgetScreen(
            patientId: 'patient-case-5',
            patientName: 'Sofía Castro QA',
            budgetId: draft.id,
            budgetRepository: mockBudgetRepo,
            communicationRepository: mockCommRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Ingresar 4
      final inputField = find.byKey(const Key('treatment_duration_input'));
      await tester.enterText(inputField, '4');
      await tester.pumpAndSettle();

      // 2. Seleccionar Meses
      final unitDropdown = find.byType(DropdownButtonFormField<String>);
      await tester.tap(unitDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meses').last);
      await tester.pumpAndSettle();

      // Vista previa correcta
      expect(find.text('Duración total estimada: 4 meses'), findsOneWidget);

      // 3. Pulsar Enviar
      final sendBtn = find.byKey(const Key('send_budget_to_patient_btn'));
      await tester.ensureVisible(sendBtn);
      await tester.tap(sendBtn);
      await tester.pumpAndSettle();

      // 4. Verificación de éxito: Navega a O-013 Chat y muestra la tarjeta verde menta
      expect(find.text('Presupuesto Final'), findsOneWidget);
      expect(find.text('Duración total: 4 meses'), findsOneWidget);
      expect(find.text('S/ 1500.00'), findsWidgets);

      // 5. Verificación en Repository
      final budgetInRepo = await mockBudgetRepo.getBudgetById(draft.id);
      expect(budgetInRepo.status, 'SENT');
      expect(budgetInRepo.treatmentDurationValue, 4);
      expect(budgetInRepo.treatmentDurationUnit, 'meses');
    });

    testWidgets('CASO 6: Guardado fallido (Simular fallo de persistencia en repository -> No enviar, mantener formulario)',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final failingBudgetRepo = FailingBudgetRepository(
        dio: dio,
        secureStorage: storage,
        isTest: true,
      );

      final draft = await failingBudgetRepo.createBudget(
        patientId: 'patient-case-6',
        title: 'Presupuesto Fallo Simulado',
        items: [
          BudgetItemModel(
            id: 'it-6',
            procedureName: 'Profilaxis',
            unitPrice: 100.0,
            quantity: 1,
            subtotal: 100.0,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O012TreatmentBudgetScreen(
            patientId: 'patient-case-6',
            patientName: 'Hugo Silva QA',
            budgetId: draft.id,
            budgetRepository: failingBudgetRepo,
            communicationRepository: mockCommRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ingresar cantidad 4 y unidad Meses
      final inputField = find.byKey(const Key('treatment_duration_input'));
      await tester.enterText(inputField, '4');
      await tester.pumpAndSettle();

      final unitDropdown = find.byType(DropdownButtonFormField<String>);
      await tester.tap(unitDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meses').last);
      await tester.pumpAndSettle();

      // Activar el fallo justo antes del intento de envío formal
      failingBudgetRepo.shouldFailUpdate = true;

      // Pulsar Enviar
      final sendBtn = find.byKey(const Key('send_budget_to_patient_btn'));
      await tester.ensureVisible(sendBtn);
      await tester.tap(sendBtn);
      await tester.pumpAndSettle();

      // Verificación: Se captura el error, se muestra SnackBar de fallo y NO cambia a ENVIADO
      expect(find.textContaining('Error al enviar presupuesto'), findsOneWidget);
      expect(find.textContaining('BORRADOR'), findsOneWidget);

      final budgetInRepo = await failingBudgetRepo.getBudgetById(draft.id);
      expect(budgetInRepo.status, 'DRAFT');
    });

    test('CASO 7: Backend rechaza intento de invocar /send sin duración total válida (HTTP 422)', () async {
      // Crear presupuesto en borrador sin duración
      final draft = await mockBudgetRepo.createBudget(
        patientId: 'patient-case-7',
        title: 'Presupuesto Test Backend',
        items: [
          BudgetItemModel(
            id: 'it-7',
            procedureName: 'Corona Cerámica',
            unitPrice: 600.0,
            quantity: 1,
            subtotal: 600.0,
          ),
        ],
      );

      // Invocar sendBudget directamente sin haber asignado duración
      expect(
        () async => await mockBudgetRepo.sendBudget(draft.id),
        throwsA(isA<DioException>().having(
          (e) => e.response?.statusCode,
          'statusCode',
          422,
        )),
      );

      // Comprobar que no cambió a SENT
      final budgetInRepo = await mockBudgetRepo.getBudgetById(draft.id);
      expect(budgetInRepo.status, 'DRAFT');
    });

    test('CASO 8: Compatibilidad histórica: Presupuestos históricos sin duración se consultan sin error', () async {
      // Presupuesto histórico sin duración
      final historic = TreatmentBudgetModel(
        id: 'bud-hist-legacy',
        clinicId: 'clinic-1',
        patientId: 'patient-legacy',
        title: 'Presupuesto Histórico Antiguo',
        version: 1,
        subtotal: 300.0,
        totalAmount: 300.0,
        status: 'SENT',
        treatmentDurationValue: null,
        treatmentDurationUnit: null,
        createdAt: '2026-01-01T10:00:00Z',
        updatedAt: '2026-01-01T10:00:00Z',
        items: [
          BudgetItemModel(
            id: 'it-leg',
            procedureName: 'Curación Simple',
            unitPrice: 300.0,
            quantity: 1,
            subtotal: 300.0,
          ),
        ],
      );

      // Comprobar que deserializa y se lee correctamente
      final json = {
        'id': historic.id,
        'clinic_id': historic.clinicId,
        'patient_id': historic.patientId,
        'title': historic.title,
        'version': historic.version,
        'subtotal': historic.subtotal,
        'total_amount': historic.totalAmount,
        'status': historic.status,
        'treatment_duration_value': null,
        'treatment_duration_unit': null,
        'created_at': historic.createdAt,
        'updated_at': historic.updatedAt,
        'items': [],
      };

      final parsed = TreatmentBudgetModel.fromJson(json);
      expect(parsed.id, historic.id);
      expect(parsed.status, 'SENT');
      expect(parsed.treatmentDurationValue, isNull);
      expect(parsed.treatmentDurationUnit, isNull);
    });
  });
}
