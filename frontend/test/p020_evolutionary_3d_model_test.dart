import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/patient_3d_model.dart';
import 'package:frontend/features/patients/data/patient_3d_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p020_evolutionary_3d_model_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p049_tooth_clinical_detail_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p050_buccal_evolution_modal.dart';
import 'package:frontend/features/patients/presentation/screens/p072_about_3d_view_modal.dart';
import 'package:frontend/features/patients/presentation/widgets/longitudinal_progress_bar_widget.dart';
import 'package:frontend/features/patients/presentation/widgets/tooth_3d_card_widget.dart';

class MockPatient3DRepository extends Patient3DRepository {
  final bool returnUnlocked;
  final int planCount;

  MockPatient3DRepository({
    this.returnUnlocked = true,
    this.planCount = 2,
  }) : super(isTest: true);

  @override
  Future<Map<String, dynamic>> fetchEvolutionary3DModel({String? patientId}) async {
    if (!returnUnlocked) {
      return {
        'unlocked': false,
        'plans_count': 0,
        'plans': <PatientUnlockedPlanModel>[],
        'message': 'Sin planes habilitados',
      };
    }

    final teethPlan1 = <int, ToothEvolutionItem>{};
    final teethPlan2 = <int, ToothEvolutionItem>{};

    const superiorTeeth = [18, 17, 16, 15, 14, 13, 12, 11, 21, 22, 23, 24, 25, 26, 27, 28];
    const inferiorTeeth = [48, 47, 46, 45, 44, 43, 42, 41, 31, 32, 33, 34, 35, 36, 37, 38];
    final allTeeth = [...superiorTeeth, ...inferiorTeeth];

    for (final fdi in allTeeth) {
      final isSup = fdi < 30;
      if (fdi == 46) {
        teethPlan1[fdi] = ToothEvolutionItem(
          fdi: 46,
          anatomicalName: 'Primer molar inferior derecho',
          maxilla: 'I',
          hasFindings: true,
          severity: ToothSeverity3D.d3,
          priority: 'ALTA',
          condition: 'Caries Oclusal Profunda D3',
          treatmentName: 'Resina Compuesta y Endodoncia',
          dentistNotes: 'Afectación dentinaria con compromiso proximal.',
          procedureDurationMinutes: 60,
        );
      } else if (fdi == 16) {
        teethPlan1[fdi] = ToothEvolutionItem(
          fdi: 16,
          anatomicalName: 'Primer molar superior derecho',
          maxilla: 'S',
          hasFindings: true,
          severity: ToothSeverity3D.d2,
          priority: 'MEDIA',
          condition: 'Caries en Esmalte D2',
          treatmentName: 'Obturación Estética',
          dentistNotes: 'Desmineralización moderada en fosa distal.',
          procedureDurationMinutes: 45,
        );
      } else {
        teethPlan1[fdi] = ToothEvolutionItem(
          fdi: fdi,
          anatomicalName: isSup ? 'Pieza superior $fdi' : 'Pieza inferior $fdi',
          maxilla: isSup ? 'S' : 'I',
          hasFindings: false,
          severity: ToothSeverity3D.none,
          priority: 'BAJA',
          condition: 'Sin hallazgos activos registrados',
        );
      }

      // Para el Plan 2: hallazgo en pieza 11
      if (fdi == 11) {
        teethPlan2[fdi] = ToothEvolutionItem(
          fdi: 11,
          anatomicalName: 'Incisivo central superior derecho',
          maxilla: 'S',
          hasFindings: true,
          severity: ToothSeverity3D.d1,
          priority: 'BAJA',
          condition: 'Mancha Blanca D1',
          treatmentName: 'Fluorización Tópica',
          dentistNotes: 'Esmalte vestibular con desmineralización leve.',
          procedureDurationMinutes: 20,
        );
      } else {
        teethPlan2[fdi] = ToothEvolutionItem(
          fdi: fdi,
          anatomicalName: isSup ? 'Pieza superior $fdi' : 'Pieza inferior $fdi',
          maxilla: isSup ? 'S' : 'I',
          hasFindings: false,
          severity: ToothSeverity3D.none,
          priority: 'BAJA',
          condition: 'Sin hallazgos activos registrados',
        );
      }
    }

    final plan1 = PatientUnlockedPlanModel(
      id: 'plan-v6-id',
      planId: 'TX202601',
      version: 6,
      title: 'Blanqueamiento y Restauración',
      paymentStatus: 'PAID',
      totalAmount: 350.0,
      paidAmount: 350.0,
      durationValue: 14,
      durationUnit: 'meses',
      durationFormatted: '14 meses',
      totalMonths: 14,
      elapsedMonths: 0,
      temporalRatio: 0.0,
      temporalStatusLabel: 'Pendiente de inicio',
      completedProceduresCount: 0,
      totalProceduresCount: 2,
      teeth: teethPlan1,
      generalProcedures: [
        {
          'procedure_name': 'Blanqueamiento Dental General',
          'category': 'ESTETICA',
          'notes': 'Sesión de fotoactivación en clínica.',
          'unit_price': 350.0,
        }
      ],
    );

    final plan2 = PatientUnlockedPlanModel(
      id: 'plan-v2-id',
      planId: 'TX202602',
      version: 2,
      title: 'Ortodoncia Preventiva',
      paymentStatus: 'ACTIVE_INSTALLMENTS',
      totalAmount: 1200.0,
      paidAmount: 300.0,
      paidInstallments: 1,
      totalInstallments: 4,
      durationValue: 24,
      durationUnit: 'meses',
      durationFormatted: '24 meses',
      totalMonths: 24,
      elapsedMonths: 0,
      temporalRatio: 0.0,
      temporalStatusLabel: 'Pendiente de inicio',
      completedProceduresCount: 0,
      totalProceduresCount: 4,
      teeth: teethPlan2,
    );

    final plansList = planCount > 1 ? [plan1, plan2] : [plan1];
    final repoHelper = Patient3DRepository(isTest: true);
    final synthesized = repoHelper.fetchEvolutionary3DModel(); // gets synthesized

    return {
      'unlocked': true,
      'plans_count': planCount,
      'plans': plansList,
      'message': 'Modelo 3D cargado exitosamente',
    };
  }
}

void _setMobileScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DentiScan - Modelo 3D Evolutivo del Paciente (P-020)', () {
    testWidgets('1. Vista bloqueada cuando no hay planes aprobados con pago', (tester) async {
      _setMobileScreen(tester);
      final mockRepo = MockPatient3DRepository(returnUnlocked: false);

      await tester.pumpWidget(
        MaterialApp(
          home: P020Evolutionary3DModelScreen(repository: mockRepo),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Modelo 3D Evolutivo Bloqueado'), findsOneWidget);
      expect(
        find.textContaining('El Modelo 3D Evolutivo se desbloquea únicamente'),
        findsOneWidget,
      );
      expect(find.text('Ir al Chat con tu Odontólogo'), findsOneWidget);
      expect(find.text('Ir a Planes y Pagos'), findsOneWidget);
    });

    testWidgets('2. Vista conjunta agregada con profundidad, flechas integradas y lista de planes en "Ver Plan de Tratamiento"', (tester) async {
      _setMobileScreen(tester);
      final mockRepo = MockPatient3DRepository(returnUnlocked: true, planCount: 2);

      await tester.pumpWidget(
        MaterialApp(
          home: P020Evolutionary3DModelScreen(repository: mockRepo),
        ),
      );
      await tester.pumpAndSettle();

      // Debe mostrar el título oficial
      expect(find.text('Modelo Dental 3D Evolutivo'), findsOneWidget);

      // Selector de arcadas
      expect(find.text('Arcada Superior (16)'), findsOneWidget);
      expect(find.text('Arcada Inferior (16)'), findsOneWidget);

      // Flechas laterales integradas
      expect(find.byTooltip('Pieza anterior'), findsOneWidget);
      expect(find.byTooltip('Pieza siguiente'), findsOneWidget);

      // Duración longitudinal en meses inmediatamente bajo el carrusel
      expect(find.text('Duración total estimada: 14 meses'), findsOneWidget);
      expect(find.text('Pendiente de inicio'), findsOneWidget);

      // Sección "Progreso de Alineación" con botón circular Play/Pausa
      expect(find.text('Progreso de Alineación'), findsOneWidget);
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);

      // Sección "Ver Plan de Tratamiento" listando todos los planes habilitados
      expect(find.text('Ver Plan de Tratamiento'), findsOneWidget);
      expect(find.text('Plan #TX202601 · Versión 6'), findsOneWidget);
      expect(find.text('Plan #TX202602 · Versión 2'), findsOneWidget);
      expect(find.text('PAGADO'), findsOneWidget);
      expect(find.text('CUOTAS ACTIVAS'), findsOneWidget);
    });

    testWidgets('3. Cambio de Arcada Superior a Arcada Inferior actualiza las 16 piezas', (tester) async {
      _setMobileScreen(tester);
      final mockRepo = MockPatient3DRepository(returnUnlocked: true);

      await tester.pumpWidget(
        MaterialApp(
          home: P020Evolutionary3DModelScreen(repository: mockRepo),
        ),
      );
      await tester.pumpAndSettle();

      // Inicialmente en Arcada Superior (S)
      expect(find.text('Pieza 18'), findsWidgets);

      // Cambiar a Arcada Inferior (I)
      await tester.tap(find.text('Arcada Inferior (16)'));
      await tester.pumpAndSettle();

      // Ahora debe mostrar la primera pieza de la arcada inferior (Pieza 48)
      expect(find.text('Pieza 48'), findsWidgets);
    });

    testWidgets('4. Selector temporal alterna la duración del plan sin ocultar piezas del modelo', (tester) async {
      _setMobileScreen(tester);
      final mockRepo = MockPatient3DRepository(returnUnlocked: true, planCount: 2);

      await tester.pumpWidget(
        MaterialApp(
          home: P020Evolutionary3DModelScreen(repository: mockRepo),
        ),
      );
      await tester.pumpAndSettle();

      // Plan 1 activo: 14 meses
      expect(find.text('Duración total estimada: 14 meses'), findsOneWidget);

      // Cambiar selector temporal a Plan 2
      await tester.tap(find.widgetWithText(ChoiceChip, 'Plan #TX202602 · Versión 2 (24 meses)'));
      await tester.pumpAndSettle();

      // Plan 2 activo en barra temporal: 24 meses
      expect(find.text('Duración total estimada: 24 meses'), findsOneWidget);
    });

    testWidgets('5. Controles de reproducción: botón circular verde Play / Pausa y flechas laterales', (tester) async {
      _setMobileScreen(tester);
      final mockRepo = MockPatient3DRepository(returnUnlocked: true);

      await tester.pumpWidget(
        MaterialApp(
          home: P020Evolutionary3DModelScreen(repository: mockRepo),
        ),
      );
      await tester.pumpAndSettle();

      // Inicialmente en Play (icono de pause visible)
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);

      // Pulsar botón circular verde Play/Pausa
      await tester.tap(find.byIcon(Icons.pause_rounded));
      await tester.pumpAndSettle();

      // Ahora en Pausa (icono de play visible)
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

      // Navegación manual con flechas integradas
      await tester.tap(find.byTooltip('Pieza siguiente'));
      await tester.pumpAndSettle();

      // Reanudar Play
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    });

    testWidgets('6. Apertura del Modal P-072: Sobre la vista 3D con disclaimer clínico ético', (tester) async {
      _setMobileScreen(tester);
      final mockRepo = MockPatient3DRepository(returnUnlocked: true);

      await tester.pumpWidget(
        MaterialApp(
          home: P020Evolutionary3DModelScreen(repository: mockRepo),
        ),
      );
      await tester.pumpAndSettle();

      // Tocar icono de ayuda en AppBar
      await tester.tap(find.byTooltip('Sobre la vista 3D'));
      await tester.pumpAndSettle();

      // Verificar modal P-072
      expect(find.text('Sobre el Modelo Dental 3D'), findsOneWidget);
      expect(
        find.textContaining('La vista 3D es una representación visual basada en los registros clínicos disponibles'),
        findsOneWidget,
      );
      expect(find.text('Escala de Severidad Clínica'), findsOneWidget);
      expect(find.text('Prioridad de Intervención'), findsOneWidget);

      // Botón Entendido cierra el modal
      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();
      expect(find.text('Sobre el Modelo Dental 3D'), findsNothing);
    });

    testWidgets('7. Apertura del Modal P-050 Evolución Bucal y navegación a P-049 Detalle', (tester) async {
      _setMobileScreen(tester);
      final mockRepo = MockPatient3DRepository(returnUnlocked: true);

      await tester.pumpWidget(
        MaterialApp(
          home: P020Evolutionary3DModelScreen(repository: mockRepo),
        ),
      );
      await tester.pumpAndSettle();

      // Tocar acceso P-050
      await tester.tap(find.text('P-050'));
      await tester.pumpAndSettle();

      // Debe aparecer P-050
      expect(find.text('Evolución Clínica de la Pieza'), findsOneWidget);
      expect(find.text('Consultar detalle'), findsOneWidget);
      expect(find.text('Volver al modelo'), findsOneWidget);

      // Pulsar "Consultar detalle" para ir a P-049
      await tester.tap(find.text('Consultar detalle'));
      await tester.pumpAndSettle();

      // Debe mostrarse P-049
      expect(find.textContaining('Detalle Clínico'), findsOneWidget);
      expect(find.text('Diagnóstico Clínico'), findsOneWidget);
      expect(find.text('Anotaciones del Odontólogo'), findsOneWidget);
      expect(find.text('Ver Plan de Tratamiento Completo'), findsOneWidget);
      expect(find.text('Volver al Modelo 3D'), findsOneWidget);

      // Volver a P-020
      await tester.tap(find.text('Volver al Modelo 3D'));
      await tester.pumpAndSettle();
      expect(find.text('Diagnóstico Clínico'), findsNothing);
    });

    testWidgets('8. Barra longitudinal con fechas reales y estado Pendiente de inicio', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LongitudinalProgressBarWidget(
              totalMonths: 14,
              elapsedMonths: 0,
              durationFormatted: '14 meses',
              temporalStatusLabel: 'Pendiente de inicio',
              completedProcedures: 0,
              totalProcedures: 3,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Duración total estimada: 14 meses'), findsOneWidget);
      expect(find.text('Pendiente de inicio'), findsOneWidget);
      expect(find.text('0 de 3 procedimientos'), findsOneWidget);
    });

    testWidgets('9. Tarjeta 3D con colores de prioridad segmentados (50/50 y 33/33/33)', (tester) async {
      // Pieza con 2 prioridades (Baja y Media -> 50% verde, 50% naranja)
      final toothBicolor = ToothEvolutionItem(
        fdi: 14,
        anatomicalName: 'Primer premolar superior derecho',
        maxilla: 'S',
        hasFindings: true,
        severity: ToothSeverity3D.d2,
        priority: 'MEDIA',
        priorities: ['BAJA', 'MEDIA'],
        severityTags: ['D1 · Plan #TX01', 'D2 · Plan #TX02'],
        condition: 'Tratamiento combinado',
        planEntries: [
          ToothPlanEntry(
            planId: 'plan-1',
            planShortId: 'TX01',
            budgetId: 'b1',
            planVersion: 1,
            planTitle: 'Plan A',
            severity: ToothSeverity3D.d1,
            priority: 'BAJA',
            condition: 'Caries D1',
          ),
          ToothPlanEntry(
            planId: 'plan-2',
            planShortId: 'TX02',
            budgetId: 'b2',
            planVersion: 2,
            planTitle: 'Plan B',
            severity: ToothSeverity3D.d2,
            priority: 'MEDIA',
            condition: 'Endodoncia D2',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Tooth3DCardWidget(
              tooth: toothBicolor,
              isSelected: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pieza 14'), findsOneWidget);
      expect(find.text('S'), findsOneWidget);
      expect(find.textContaining('2 planes'), findsOneWidget);
      expect(find.text('2 prioridades'), findsOneWidget);
      expect(find.text('Primer premolar superior derecho'), findsOneWidget);

      final multiColors = toothBicolor.getMultiPriorityColors(false);
      expect(multiColors.length, 2);
      expect(multiColors[0], const Color(0xFF10B981)); // Baja = Verde
      expect(multiColors[1], const Color(0xFFF59E0B)); // Media = Naranja
    });

    testWidgets('10. Tarjeta 3D con tres prioridades segmentadas (33/33/33: Verde, Naranja, Rojo)', (tester) async {
      // Pieza 46 compartida por 3 planes con prioridades Baja, Media y Alta
      final toothTricolor = ToothEvolutionItem(
        fdi: 46,
        anatomicalName: 'Primer molar inferior derecho',
        maxilla: 'I',
        hasFindings: true,
        severity: ToothSeverity3D.d3,
        priority: 'ALTA',
        priorities: ['BAJA', 'MEDIA', 'ALTA'],
        severityTags: ['D1 · Plan #TX01', 'D2 · Plan #TX02', 'D3 · Plan #TX03'],
        condition: 'Tratamiento multidisciplinario',
        planEntries: [
          ToothPlanEntry(
            planId: 'plan-1',
            planShortId: 'TX01',
            budgetId: 'b1',
            planVersion: 1,
            planTitle: 'Plan Preventivo',
            severity: ToothSeverity3D.d1,
            priority: 'BAJA',
            condition: 'Sellante D1',
          ),
          ToothPlanEntry(
            planId: 'plan-2',
            planShortId: 'TX02',
            budgetId: 'b2',
            planVersion: 2,
            planTitle: 'Plan Restaurador',
            severity: ToothSeverity3D.d2,
            priority: 'MEDIA',
            condition: 'Resina D2',
          ),
          ToothPlanEntry(
            planId: 'plan-3',
            planShortId: 'TX03',
            budgetId: 'b3',
            planVersion: 1,
            planTitle: 'Plan Endodóntico',
            severity: ToothSeverity3D.d3,
            priority: 'ALTA',
            condition: 'Endodoncia D3',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Tooth3DCardWidget(
              tooth: toothTricolor,
              isSelected: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pieza 46'), findsOneWidget);
      expect(find.text('I'), findsOneWidget);
      expect(find.textContaining('3 planes'), findsOneWidget);
      expect(find.text('3 prioridades'), findsOneWidget);

      final triColors = toothTricolor.getMultiPriorityColors(false);
      expect(triColors.length, 3);
      expect(triColors[0], const Color(0xFF10B981)); // 1/3 Baja (Verde)
      expect(triColors[1], const Color(0xFFF59E0B)); // 1/3 Media (Naranja)
      expect(triColors[2], const Color(0xFFEF4444)); // 1/3 Alta (Rojo)
    });
  });
}
