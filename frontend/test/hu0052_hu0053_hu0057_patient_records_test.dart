import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/patient_record_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o022_patient_clinical_profile_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o032_clinical_timeline_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o057_dental_evolution_screen.dart';

class MockUnauthorizedPatientRecordRepository extends PatientRecordRepository {
  @override
  Future<Map<String, dynamic>> getPatientProfile(String patientId) async {
    throw Exception('Acceso no autorizado: Este paciente pertenece a otra clínica.');
  }
}

void main() {
  group('HU0052 — Perfil Clínico Completo del Paciente (O-022: 1984:74923)', () {
    testWidgets('HU0052 CA1, CA2, CA3: Renderiza datos principales, balance, acciones y eventos recientes', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const MaterialApp(
          home: O022PatientClinicalProfileScreen(
            patientId: 'patient-test-uuid',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // CA1: Datos principales
      expect(find.text('Paciente de Prueba'), findsOneWidget);
      expect(find.text('Prioridad Alta (Manual)'), findsOneWidget);
      expect(find.text('EN TRATAMIENTO'), findsOneWidget);
      expect(find.text('S/. 350.00'), findsOneWidget);

      // CA2: Acciones disponibles
      expect(find.text('Chat Seguro'), findsOneWidget);
      expect(find.text('Orden Clínica'), findsOneWidget);
      expect(find.text('Agendar Cita'), findsOneWidget);
      expect(find.text('Evolución 3D'), findsOneWidget);

      // CA3: Resumen clínico y acceso a "Ver todo"
      expect(find.text('Eventos Recientes'), findsOneWidget);
      expect(find.text('Ver todo'), findsOneWidget);
      expect(find.text('Evaluación Diagnóstica'), findsOneWidget);
    });

    testWidgets('HU0052 CA4: Bloquea información y muestra advertencia si no tiene autorización', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: O022PatientClinicalProfileScreen(
            patientId: 'unauthorized-patient-id',
            repository: MockUnauthorizedPatientRecordRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Expediente Clínico Protegido'), findsOneWidget);
      expect(find.text('Volver al Directorio'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    });
  });

  group('HU0053 — Línea de Tiempo de Eventos Clínicos (O-032: 1984:75028)', () {
    testWidgets('HU0053 CA1, CA2, CA3, CA4: Muestra cronología, filtros, detalle y botón nuevo evento', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: O032ClinicalTimelineScreen(
            patientId: 'patient-test-uuid',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // CA1 & CA2: Título, filtros y eventos ordenados
      expect(find.text('Línea de Tiempo Clínica'), findsOneWidget);
      expect(find.text('Todos'), findsOneWidget);
      expect(find.text('Evaluación'), findsOneWidget);
      expect(find.text('Orden Clínica'), findsOneWidget);
      expect(find.text('Orden de Radiografía Panorámica'), findsOneWidget);

      // CA4: Botón flotante para nuevo evento
      expect(find.text('Nuevo Evento'), findsOneWidget);

      // CA3: Clic en detalle abre bottom sheet
      await tester.tap(find.text('Orden de Radiografía Panorámica'));
      await tester.pumpAndSettle();

      expect(find.text('Descripción Clínica:'), findsOneWidget);
      expect(find.text('Cerrar'), findsOneWidget);
    });
  });

  group('HU0057 — Representación Evolutiva Dental y Estado de Piezas (O-057)', () {
    testWidgets('HU0057 CA1, CA2, CA3, CA4: Renderiza 32 piezas FDI, presupuesto, disclaimer no IA y detalle de pieza', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: O057DentalEvolutionScreen(
            patientId: 'patient-test-uuid',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // CA4: Disclaimer explícito de no IA
      expect(
        find.textContaining('No constituye una reconstrucción diagnóstica automatizada'),
        findsOneWidget,
      );

      // CA3: Presupuesto aprobado y próxima visita
      expect(find.text('Presupuesto Aprobado'), findsOneWidget);
      expect(find.text('S/. 450.00'), findsOneWidget);
      expect(find.text('Próxima Cita'), findsOneWidget);

      // CA1: Estados cuantitativos y arcadas
      expect(find.text('Saludable'), findsWidgets);
      expect(find.text('Tratamiento'), findsWidgets);
      expect(find.text('MAXILAR SUPERIOR'), findsOneWidget);
      expect(find.text('MANDÍBULA INFERIOR'), findsOneWidget);

      // CA2: Tocar la pieza 16 abre modal de detalle y edición
      expect(find.text('16'), findsOneWidget);
      await tester.tap(find.text('16'));
      await tester.pumpAndSettle();

      expect(find.text('Pieza FDI #16'), findsOneWidget);
      expect(find.text('Primer Molar Sup. Der.'), findsOneWidget);
      expect(find.text('Guardar Estado Clínico'), findsOneWidget);
    });
  });
}
