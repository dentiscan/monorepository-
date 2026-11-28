import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/screens/o016_patients_directory_screen.dart';

class MockSubscriptionPatientsRepo extends PatientsRepository {
  Map<String, dynamic>? sharedInv;
  bool shouldThrow;

  MockSubscriptionPatientsRepo({this.sharedInv, this.shouldThrow = false});

  @override
  Future<List<Map<String, dynamic>>> getPatientsDirectory({
    String? search,
    String? priority,
    String? treatmentStatus,
    String? paymentStatus,
    String? orderBy,
  }) async {
    return [];
  }

  @override
  Future<Map<String, dynamic>> getSharedInvitation() async {
    if (shouldThrow) {
      throw Exception('Error 504 Gateway Timeout al consultar suscripción');
    }
    return sharedInv ?? {};
  }

  @override
  Future<Map<String, dynamic>> createIndividualInvitation({String? patientName}) async => {};

  @override
  Future<List<Map<String, dynamic>>> getInvitationsHistory() async => sharedInv != null ? [sharedInv!] : [];
}

Widget buildTestWidget({
  Map<String, dynamic>? sharedData,
  bool shouldThrow = false,
  ThemeMode themeMode = ThemeMode.light,
}) {
  final repo = MockSubscriptionPatientsRepo(sharedInv: sharedData, shouldThrow: shouldThrow);
  return ProviderScope(
    overrides: [
      patientsRepositoryProvider.overrideWithValue(repo),
    ],
    child: MaterialApp(
      themeMode: themeMode,
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      home: const O016PatientsDirectoryScreen(),
    ),
  );
}

void main() {
  group('B8. O-016 Visualización de Código Permanente según Suscripción', () {
    testWidgets('1. TRIAL con 0 vinculaciones muestra "0 / 20 Usados" y barra en 0.0', (tester) async {
      final shared = {
        'code': 'CLNICADE-08872',
        'used_count': 0,
        'max_uses': 20,
        'is_unlimited': false,
        'status': 'ACTIVE',
      };

      await tester.pumpWidget(buildTestWidget(sharedData: shared));
      await tester.pumpAndSettle();

      // Badge de usos
      expect(find.text('0 / 20 Usados'), findsOneWidget);
      expect(find.text('Ilimitado'), findsNothing);

      // Texto explicativo con contador dentro de RichText
      expect(
        find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('(0/20)')),
        findsOneWidget,
      );

      // Barra de progreso visible con valor 0.0
      final progressFinder = find.byType(LinearProgressIndicator);
      expect(progressFinder, findsOneWidget);
      final indicator = tester.widget<LinearProgressIndicator>(progressFinder);
      expect(indicator.value, 0.0);

      // Código permanente presente
      expect(find.text('CLNICADE-08872'), findsOneWidget);
    });

    testWidgets('2. TRIAL con 8 vinculaciones muestra "8 / 20 Usados" y barra en 0.4', (tester) async {
      final shared = {
        'code': 'CLNICADE-08872',
        'used_count': 8,
        'max_uses': 20,
        'is_unlimited': false,
        'status': 'ACTIVE',
      };

      await tester.pumpWidget(buildTestWidget(sharedData: shared));
      await tester.pumpAndSettle();

      expect(find.text('8 / 20 Usados'), findsOneWidget);
      expect(find.text('Ilimitado'), findsNothing);
      expect(
        find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('(8/20)')),
        findsOneWidget,
      );

      final progressFinder = find.byType(LinearProgressIndicator);
      expect(progressFinder, findsOneWidget);
      final indicator = tester.widget<LinearProgressIndicator>(progressFinder);
      expect(indicator.value, closeTo(0.4, 0.01));
    });

    testWidgets('3. TRIAL con 20 vinculaciones muestra "20 / 20 Usados" y barra al 100% en color alerta', (tester) async {
      final shared = {
        'code': 'CLNICADE-08872',
        'used_count': 20,
        'max_uses': 20,
        'is_unlimited': false,
        'status': 'EXHAUSTED',
      };

      await tester.pumpWidget(buildTestWidget(sharedData: shared));
      await tester.pumpAndSettle();

      expect(find.text('20 / 20 Usados'), findsOneWidget);
      expect(find.text('Ilimitado'), findsNothing);
      expect(
        find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('(20/20)')),
        findsOneWidget,
      );

      final progressFinder = find.byType(LinearProgressIndicator);
      expect(progressFinder, findsOneWidget);
      final indicator = tester.widget<LinearProgressIndicator>(progressFinder);
      expect(indicator.value, 1.0);
    });

    testWidgets('4. Suscripción pagada confirmada con beneficio ilimitado muestra "Ilimitado" y oculta la barra', (tester) async {
      final shared = {
        'code': 'CLNICADE-08872',
        'used_count': 35,
        'max_uses': null,
        'is_unlimited': true,
        'status': 'ACTIVE',
      };

      await tester.pumpWidget(buildTestWidget(sharedData: shared));
      await tester.pumpAndSettle();

      // Badge muestra Ilimitado
      expect(find.text('Ilimitado'), findsOneWidget);
      expect(find.textContaining('/ 20 Usados'), findsNothing);

      // Texto explicativo muestra (Ilimitado)
      expect(
        find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('(Ilimitado)')),
        findsOneWidget,
      );

      // Barra de progreso NO se debe mostrar
      expect(find.byType(LinearProgressIndicator), findsNothing);

      // Código permanente intacto
      expect(find.text('CLNICADE-08872'), findsOneWidget);
    });

    testWidgets('5. Suscripción vencida o cancelada vuelve a modo restringido (20/20 Usados) conservando el código', (tester) async {
      final shared = {
        'code': 'CLNICADE-08872',
        'used_count': 20,
        'max_uses': 20,
        'is_unlimited': false, // Beneficio revocado por vencimiento/cancelación
        'status': 'EXHAUSTED',
      };

      await tester.pumpWidget(buildTestWidget(sharedData: shared));
      await tester.pumpAndSettle();

      // Muestra restricción
      expect(find.text('20 / 20 Usados'), findsOneWidget);
      expect(find.text('Ilimitado'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      // Código permanente sigue intacto
      expect(find.text('CLNICADE-08872'), findsOneWidget);
    });

    testWidgets('6. Correcta representación en modo claro y modo oscuro', (tester) async {
      final shared = {
        'code': 'CLNICADE-08872',
        'used_count': 5,
        'max_uses': 20,
        'is_unlimited': false,
        'status': 'ACTIVE',
      };

      // Test modo claro
      await tester.pumpWidget(buildTestWidget(sharedData: shared, themeMode: ThemeMode.light));
      await tester.pumpAndSettle();
      expect(find.text('5 / 20 Usados'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      // Test modo oscuro
      await tester.pumpWidget(buildTestWidget(sharedData: shared, themeMode: ThemeMode.dark));
      await tester.pumpAndSettle();
      expect(find.text('5 / 20 Usados'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    });

    testWidgets('7. Consulta de suscripción falla en backend (subscription_verified == false): muestra "No verificado" y NO asume TRIAL silencioso', (tester) async {
      final shared = {
        'code': 'CLNICADE-08872',
        'used_count': 0,
        'max_uses': 20,
        'is_unlimited': false,
        'subscription_verified': false,
        'status': 'ACTIVE',
      };

      await tester.pumpWidget(buildTestWidget(sharedData: shared));
      await tester.pumpAndSettle();

      // Badge seguro: no asume "0 / 20 Usados" ni "Ilimitado"
      expect(find.text('No verificado'), findsOneWidget);
      expect(find.text('0 / 20 Usados'), findsNothing);
      expect(find.text('Ilimitado'), findsNothing);

      // Texto de advertencia
      expect(
        find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('(Suscripción no verificada)')),
        findsOneWidget,
      );

      // Barra de progreso oculta porque la suscripción no está verificada
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('8. Falla de conexión con repositorio al cargar suscripción: muestra "No verificado" y no asume TRIAL', (tester) async {
      await tester.pumpWidget(buildTestWidget(shouldThrow: true));
      await tester.pumpAndSettle();

      expect(find.text('No verificado'), findsOneWidget);
      expect(find.text('0 / 20 Usados'), findsNothing);
      expect(find.text('Ilimitado'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('9. Pagos DEMO/simulados con tarjeta de test 4242 reportados por backend mantienen límite 20 y nunca otorgan Ilimitado', (tester) async {
      final shared = {
        'code': 'CLNICADE-08872',
        'used_count': 0,
        'max_uses': 20,
        'is_unlimited': false,
        'subscription_verified': true,
        'is_simulated': true,
        'status': 'ACTIVE',
      };

      await tester.pumpWidget(buildTestWidget(sharedData: shared));
      await tester.pumpAndSettle();

      // Muestra restricción de 20 usos
      expect(find.text('0 / 20 Usados'), findsOneWidget);
      expect(find.text('Ilimitado'), findsNothing);

      // Barra de progreso visible
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('CLNICADE-08872'), findsOneWidget);
    });
  });
}
