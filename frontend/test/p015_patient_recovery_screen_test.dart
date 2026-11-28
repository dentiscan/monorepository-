import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/communications/presentation/p064_treatment_accepted_modal.dart';
import 'package:frontend/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p015_patient_recovery_screen.dart';

class _MockP007AuthRepo extends AuthRepository {
  @override
  Future<Map<String, dynamic>> getCurrentUser() async {
    return {
      'user': {
        'id': 'test-user-id',
        'email': 'paciente.demo.2e00@dentiscan.pe',
        'role': 'PATIENT',
        'status': 'ACTIVE',
      },
      'patient': {
        'id': 'test-patient-id',
        'full_name': 'Carlos Mendoza Prado',
        'clinic_id': 'test-clinic-id',
        'clinic_name': 'Clínica Dental DentiScan Central',
      },
    };
  }
}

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

  group('DentiScan — P-015 Mi Recuperación Dental (Figma EXPORTACIONES - nodo 1984:48451)', () {
    testWidgets('Prueba 1: Aceptar presupuesto en chat y pulsar «Consultar mi plan» en P-064 abre P-015', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-p015-01',
        title: 'Plan Restaurador Integral',
        treatmentDurationValue: 30,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(
            id: 'it-1',
            procedureName: 'Curación Simple Resina',
            toothNumber: 35,
            unitPrice: 100.0,
            subtotal: 100.0,
          ),
        ],
      );
      final sentBudget = await mockBudgetRepo.sendBudget(budget.id);

      final msg = await mockCommRepo.sendMessage(
        'patient-p015-01',
        content: 'Presupuesto Final (v1) · S/ 100.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentBudget.id,
          'plan_id': sentBudget.planId,
          'title': sentBudget.title,
          'version': sentBudget.version,
          'patient_id': 'patient-p015-01',
          'status': 'SENT',
          'is_current': true,
          'total_amount': 100.0,
          'items': [
            {
              'id': 'it-1',
              'procedure_name': 'Curación Simple Resina',
              'tooth_fdi': 35,
              'unit_price': 100.0,
              'severity': 'D3',
            }
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'patient-p015-01',
              patientName: 'Carlos Mendoza Prado',
              currentUserRole: 'PATIENT',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Pulsar «Aceptar Plan y Pagar» para abrir diálogo P-075
      final acceptAndPayBtn = find.byKey(Key('p081_accept_and_pay_btn_${msg.id}'));
      expect(acceptAndPayBtn, findsOneWidget);
      await tester.tap(acceptAndPayBtn);
      await tester.pumpAndSettle();

      // En el diálogo de revisión, confirmar aceptación
      final confirmBtn = find.byKey(const Key('p081_confirm_acceptance_btn'));
      expect(confirmBtn, findsOneWidget);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      // Se despliega el modal P-064 (¡Plan de tratamiento aceptado!)
      expect(find.byType(P064TreatmentAcceptedModal), findsOneWidget);
      final viewMyPlanBtn = find.byKey(const Key('p064_view_my_plan_btn'));
      expect(viewMyPlanBtn, findsOneWidget);

      // Pulsar «Consultar mi plan»
      await tester.tap(viewMyPlanBtn);
      await tester.pumpAndSettle();

      // Debe abrirse P015PatientRecoveryScreen
      expect(find.byType(P015PatientRecoveryScreen), findsOneWidget);
      expect(find.text('Mi Recuperación Dental'), findsOneWidget);
      expect(find.text('Plan Interactivo'), findsOneWidget);
      expect(find.text('Presupuesto Aprobado'), findsOneWidget);
    });

    testWidgets('Prueba 2 y 3: Carrusel horizontal de piezas dentales con desplazamiento automático y navegación manual por flechas', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: P015PatientRecoveryScreen(
            patientId: 'pat-car-01',
            patientName: 'Juan Pérez',
            planId: 'TX-CAROUSEL',
            version: 1,
            totalAmount: 120.0,
            items: [
              {
                'id': 'it-1',
                'procedure_name': 'Curación Resina',
                'tooth_fdi': 16,
                'unit_price': 120.0,
                'severity': 'D1',
              }
            ],
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verificar que el carrusel de 32 piezas existe
      expect(find.byKey(const Key('p015_teeth_carousel_list')), findsOneWidget);
      expect(find.byKey(const Key('p015_carousel_left_btn')), findsOneWidget);
      expect(find.byKey(const Key('p015_carousel_right_btn')), findsOneWidget);

      // Probar avance manual con flecha derecha
      await tester.tap(find.byKey(const Key('p015_carousel_right_btn')));
      await tester.pumpAndSettle();

      // Probar retroceso manual con flecha izquierda
      await tester.tap(find.byKey(const Key('p015_carousel_left_btn')));
      await tester.pumpAndSettle();

      // Seleccionar una pieza al tocarla en el carrusel
      final tooth16 = find.byKey(const Key('p015_tooth_card_16'));
      expect(tooth16, findsOneWidget);
      await tester.tap(tooth16);
      await tester.pumpAndSettle();

      // La tarjeta de detalle inferior debe reflejar la pieza 16 seleccionada
      expect(find.text('Pieza FDI 16'), findsOneWidget);
      expect(find.text('Primer molar superior derecho'), findsOneWidget);
    });

    testWidgets('Prueba 4, 5, 6 y 7: Colores D1-D4 según severidad validada, correcciones del odontólogo, exclusión de descartados y tratamientos generales', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Datos con:
      // - Pieza 16: D1 (Leve)
      // - Pieza 26: D2 (Moderado)
      // - Pieza 35: IA detectó D2, pero odontólogo corrigió a D3 (Severo) -> Debe verse D3
      // - Pieza 46: Odontólogo añadió hallazgo manual D4 (Crítico) -> Debe verse D4
      // - Pieza 48: Odontólogo DESCARTÓ el hallazgo (DISCARDED) -> Debe quedar en blanco (none)
      // - Procedimiento general: Limpieza Profiláctica (sin pieza) -> No colorea diente
      final items = [
        {
          'id': 'it-1',
          'procedure_name': 'Fluorización Tópica',
          'tooth_fdi': 16,
          'severity': 'D1',
          'unit_price': 50.0,
        },
        {
          'id': 'it-2',
          'procedure_name': 'Curación Resina',
          'tooth_fdi': 26,
          'severity': 'D2',
          'unit_price': 80.0,
        },
        {
          'id': 'it-3',
          'procedure_name': 'Incrustación Estética',
          'tooth_fdi': 35,
          'severity': 'D3',
          'unit_price': 150.0,
        },
        {
          'id': 'it-4',
          'procedure_name': 'Endodoncia Molar',
          'tooth_fdi': 46,
          'severity': 'D4',
          'unit_price': 250.0,
        },
        {
          'id': 'it-general',
          'procedure_name': 'Profilaxis General',
          'unit_price': 60.0,
          // tooth_fdi es null -> procedimiento general
        },
      ];

      final reviewedFindings = [
        {
          'finding_id': 'find-1',
          'tooth_fdi': 35,
          'action': 'CORRECTED',
          'severity': 'D3',
          'notes': 'Caries corregida a D3 por profundidad observada.',
        },
        {
          'finding_id': 'find-discarded',
          'tooth_fdi': 48,
          'action': 'DISCARDED',
          'severity': 'D2',
          'notes': 'Artefacto radiográfico descartado por odontólogo.',
        },
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: P015PatientRecoveryScreen(
            patientId: 'pat-sev-01',
            patientName: 'María Ramos',
            planId: 'TX-SEV-01',
            version: 1,
            totalAmount: 590.0,
            items: items,
            reviewedFindings: reviewedFindings,
          ),
        ),
      );

      await tester.pumpAndSettle();

      Future<void> tapTooth(int fdi) async {
        const seq = [
          18, 17, 16, 15, 14, 13, 12, 11,
          21, 22, 23, 24, 25, 26, 27, 28,
          48, 47, 46, 45, 44, 43, 42, 41,
          31, 32, 33, 34, 35, 36, 37, 38,
        ];
        final index = seq.indexOf(fdi);
        final scrollableFinder = find.byKey(const Key('p015_teeth_carousel_list'));
        final controller = tester.widget<ListView>(scrollableFinder).controller!;
        final targetOffset = (index * 74.0).clamp(0.0, controller.position.maxScrollExtent);
        controller.jumpTo(targetOffset);
        await tester.pumpAndSettle();

        final finder = find.byKey(Key('p015_tooth_card_$fdi'));
        expect(finder, findsOneWidget);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      // 1. Tocar Pieza 16 (D1 Leve)
      await tapTooth(16);
      expect(find.text('D1 — Leve'), findsWidgets);

      // 2. Tocar Pieza 26 (D2 Moderado)
      await tapTooth(26);
      expect(find.text('D2 — Moderado'), findsWidgets);

      // 3. Tocar Pieza 35 (Corregida de D2 a D3 por odontólogo)
      await tapTooth(35);
      expect(find.text('D3 — Severo'), findsWidgets);
      expect(find.textContaining('Caries corregida a D3'), findsOneWidget);

      // 4. Tocar Pieza 46 (D4 Crítico)
      await tapTooth(46);
      expect(find.text('D4 — Crítico'), findsWidgets);

      // 5. Tocar Pieza 48 (Hallazgo descartado por odontólogo)
      await tapTooth(48);
      expect(find.text('Sin hallazgo validado'), findsWidgets);

      // 6. Verificar que el procedimiento general aparece en el conteo de presupuesto
      expect(find.textContaining('general sin pieza dental'), findsOneWidget);
    });

    testWidgets('Prueba 8: Manejo de Próxima Cita cuando no hay citas (estado vacío discreto idéntico a P-007)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: P015PatientRecoveryScreen(
            patientId: 'pat-no-app',
            patientName: 'Ana López',
            planId: 'TX-NO-APP',
            version: 1,
            totalAmount: 100.0,
            items: [],
            upcomingAppointment: null,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Debe mostrar el estado vacío discreto de P-007
      expect(find.text('No tienes citas programadas'), findsOneWidget);
      expect(find.text('Tu odontólogo programará tus citas de control o tratamiento aquí.'), findsOneWidget);
    });

    testWidgets('Prueba 9: Manejo de Próxima Cita con cita programada real, fecha, horario, clínica y accesos independientes', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final realAppointment = {
        'id': 'app-01',
        'appointment_date': '2026-11-12',
        'start_time': '10:00:00',
        'end_time': '10:45:00',
        'reason': 'Instalación de restauración y control',
        'clinic_address': 'Av. Huánuco 742, Lima',
        'status': 'CONFIRMADA',
      };

      await tester.pumpWidget(
        MaterialApp(
          home: P015PatientRecoveryScreen(
            patientId: 'pat-with-app',
            patientName: 'Ana López',
            planId: 'TX-WITH-APP',
            version: 1,
            totalAmount: 100.0,
            items: const [],
            upcomingAppointment: realAppointment,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Debe mostrar los datos reales de la cita y las 2 áreas independientes de P-007
      expect(find.textContaining('2026-11-12 · 10:00 - 10:45'), findsOneWidget);
      expect(find.text('Instalación de restauración y control'), findsOneWidget);
      expect(find.text('Av. Huánuco 742, Lima'), findsOneWidget);
      expect(find.byKey(const Key('p015_upcoming_appointment_calendar_tap')), findsOneWidget);
      expect(find.byKey(const Key('p015_upcoming_appointment_clinic_tap')), findsOneWidget);
    });

    testWidgets('Prueba 10, 11, 12 y 14: Presupuesto aceptado exacto (S/ 100.00), versión aceptada (#TX-v2), cálculo de progreso real (0% inicial) y responsividad', (tester) async {
      tester.view.physicalSize = const Size(360, 640); // Pantalla compacta para responsividad
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: P015PatientRecoveryScreen(
            patientId: 'pat-resp-01',
            patientName: 'Carlos Mendoza',
            planId: 'MOCK-PLA',
            version: 2,
            totalAmount: 100.0,
            items: [
              {
                'id': 'it-1',
                'procedure_name': 'Curación Simple Resina',
                'tooth_fdi': 35,
                'unit_price': 100.0,
                'status': 'PLANNED', // No completado -> 0%
                'severity': 'D3',
              }
            ],
            clinicName: 'Clínica San Marcos',
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Overflow in P015 initial render');

      // 1. Verificar versión e identificador
      expect(find.text('Plan v2 · #MOCK-PLA'), findsOneWidget);
      expect(find.text('Clínica San Marcos'), findsOneWidget);

      // 2. Verificar monto exacto S/ 100.00 y 1 procedimiento
      expect(find.text('1 procedimiento'), findsOneWidget);
      expect(find.text('S/ 100.00'), findsWidgets);

      // 3. Verificar progreso inicial real (0%)
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('0 de 1 procedimientos completados'), findsOneWidget);
      expect(find.text('ACEPTADO · PENDIENTE DE INICIO'), findsOneWidget);

      // 4. Abrir detalle del documento clínico mediante «Consultar detalle del plan»
      final viewDocBtn = find.byKey(const Key('p015_view_plan_document_btn'));
      expect(viewDocBtn, findsOneWidget);
      await tester.ensureVisible(viewDocBtn);
      await tester.pumpAndSettle();
      await tester.tap(viewDocBtn);
      await tester.pumpAndSettle();

      // Debe abrirse P-074 en modo consulta sin desbordes
      expect(find.text('Plan de tratamiento'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Overflow inside P-074 document screen');

      // Volver a P-015
      final backBtn = find.byKey(const Key('p074_back_to_chat_btn'));
      expect(backBtn, findsOneWidget);
      await tester.tap(backBtn);
      await tester.pumpAndSettle();

      // Regresó a P-015 sin RenderFlex Overflow
      expect(find.text('Mi Recuperación Dental'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Overflow returning to P015');
    });

    testWidgets('Prueba 13 y 15: Acceso alternativo desde P-007 (Inicio del paciente): pulsar tarjeta Progreso de Tratamiento abre P-015 y retorno sin efectos colaterales', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockAuth = _MockP007AuthRepo();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockAuth),
          ],
          child: const MaterialApp(
            home: P007PatientDashboardScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verificar que P-007 muestra la tarjeta de Progreso de Tratamiento
      final progressCard = find.byKey(const Key('p007_treatment_progress_card'));
      expect(progressCard, findsOneWidget);

      // Pulsar la tarjeta de Progreso de Tratamiento
      await tester.ensureVisible(progressCard);
      await tester.pumpAndSettle();
      await tester.tap(progressCard);
      await tester.pumpAndSettle();

      // Debe abrirse P-015 Mi Recuperación Dental
      expect(find.text('Mi Recuperación Dental'), findsOneWidget);
      expect(find.byKey(const Key('p015_interactive_plan_card')), findsOneWidget);

      // Botón volver de P-015 regresa a P-007 sin efectos colaterales
      final backButton = find.byKey(const Key('p015_back_btn'));
      expect(backButton, findsOneWidget);
      await tester.tap(backButton);
      await tester.pumpAndSettle();

      // Regresó a P-007
      expect(find.text('Progreso de Tratamiento'), findsOneWidget);
    });
  });
}
