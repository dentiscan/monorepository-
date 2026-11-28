import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/router/app_router.dart';
import 'package:frontend/features/patients/presentation/screens/o016_patients_directory_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o022_patient_clinical_profile_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o122_patient_state_summary_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Verificación de Rutas de Pacientes en appRouter', () {
    test('La ruta /patients/:id/summary está registrada en appRouter', () {
      final routes = appRouter.configuration.routes;
      final summaryRoute = routes.whereType<dynamic>().firstWhere(
            (r) => r.path == '/patients/:id/summary',
            orElse: () => null,
          );

      expect(summaryRoute, isNotNull,
          reason: 'La ruta /patients/:id/summary debe existir en appRouter');
      expect(summaryRoute.name, equals('patient_summary'));
    });

    test('La ruta /patients/:id está registrada en appRouter', () {
      final routes = appRouter.configuration.routes;
      final profileRoute = routes.whereType<dynamic>().firstWhere(
            (r) => r.path == '/patients/:id',
            orElse: () => null,
          );

      expect(profileRoute, isNotNull,
          reason: 'La ruta /patients/:id debe existir en appRouter');
      expect(profileRoute.name, equals('patient_profile'));
    });

    test('La ruta /patients está registrada en appRouter', () {
      final routes = appRouter.configuration.routes;
      final directoryRoute = routes.whereType<dynamic>().firstWhere(
            (r) => r.path == '/patients',
            orElse: () => null,
          );

      expect(directoryRoute, isNotNull,
          reason: 'La ruta /patients debe existir en appRouter');
    });

    testWidgets('Navegación directa a /patients/:id/summary instancia O122PatientStateSummaryScreen con patientId correcto',
        (tester) async {
      const testPatientId = '573b3b70-75bd-4f65-9ff0-047fd3416f22';

      appRouter.go('/patients/$testPatientId/summary');

      await tester.pumpWidget(MaterialApp.router(
        routerConfig: appRouter,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Verificar que se instancia la pantalla O122PatientStateSummaryScreen
      final summaryFinder = find.byType(O122PatientStateSummaryScreen);
      expect(summaryFinder, findsOneWidget);

      final summaryWidget =
          tester.widget<O122PatientStateSummaryScreen>(summaryFinder);
      expect(summaryWidget.patientId, equals(testPatientId));
    });

    testWidgets('Navegación directa a /patients/:id instancia O022PatientClinicalProfileScreen con patientId correcto',
        (tester) async {
      const testPatientId = '573b3b70-75bd-4f65-9ff0-047fd3416f22';

      appRouter.go('/patients/$testPatientId');

      await tester.pumpWidget(MaterialApp.router(
        routerConfig: appRouter,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final profileFinder = find.byType(O022PatientClinicalProfileScreen);
      expect(profileFinder, findsOneWidget);

      final profileWidget =
          tester.widget<O022PatientClinicalProfileScreen>(profileFinder);
      expect(profileWidget.patientId, equals(testPatientId));
    });
  });
}
