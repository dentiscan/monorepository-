import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o079_pricing_catalog_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o114_procedure_added_dialog.dart';

class FailingTreatmentRepository extends TreatmentRepository {
  @override
  Future<List<Map<String, dynamic>>> getProcedures({
    String? category,
    String? search,
    bool activeOnly = true,
  }) async {
    throw DioException(
      requestOptions: RequestOptions(path: '/api/v1/procedures'),
      response: Response(
        requestOptions: RequestOptions(path: '/api/v1/procedures'),
        statusCode: 500,
        statusMessage: 'Internal Server Error',
      ),
      type: DioExceptionType.badResponse,
      error: 'Backend error 500',
    );
  }
}

void main() {
  group('HU0031 O-079 & O-114 Persistence, Security & UI Tests', () {
    testWidgets('O-114 Procedure Added Dialog shows exact texts per PO requirement', (WidgetTester tester) async {
      bool returned = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O114ProcedureAddedDialog(
              procedureName: 'TEST_PERSIST_Fluorización',
              onReturn: () {
                returned = true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check title
      expect(find.text('Procedimiento añadido'), findsOneWidget);
      // Check subtitle
      expect(find.text('Añadido al catálogo de la clínica'), findsOneWidget);
      // Check procedure name
      expect(find.text('TEST_PERSIST_Fluorización'), findsOneWidget);
      // Check availability
      expect(find.text('Disponible para nuevos planes'), findsOneWidget);
      // Check button
      expect(find.text('Volver al catálogo'), findsOneWidget);

      await tester.tap(find.byKey(const Key('return_to_catalog_button')));
      await tester.pumpAndSettle();
      expect(returned, isTrue);
    });

    testWidgets('O-079 Bottom Button says "Finalizar y volver a Ajustes" and syncs on tap', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = TreatmentRepository();

      await tester.pumpWidget(
        MaterialApp(
          home: O079PricingCatalogScreen(repository: repo),
        ),
      );
      await tester.pumpAndSettle();

      final finishButton = find.byKey(const Key('save_catalog_changes_button'));
      expect(finishButton, findsOneWidget);
      expect(find.text('Finalizar y volver a Ajustes'), findsOneWidget);

      await tester.tap(finishButton);
      await tester.pumpAndSettle();

      // Verify success snackbar appears
      expect(find.text('Catálogo sincronizado correctamente.'), findsOneWidget);
    });

    testWidgets('O-079 Backend error on "Finalizar y volver a Ajustes" does not show success and shows error', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final failingRepo = FailingTreatmentRepository();

      await tester.pumpWidget(
        MaterialApp(
          home: O079PricingCatalogScreen(repository: failingRepo),
        ),
      );
      await tester.pumpAndSettle();

      final finishButton = find.byKey(const Key('save_catalog_changes_button'));
      expect(finishButton, findsOneWidget);

      await tester.tap(finishButton);
      await tester.pumpAndSettle();

      // Must NOT show success snackbar
      expect(find.text('Catálogo sincronizado correctamente.'), findsNothing);
      // Must show error snackbar
      expect(find.textContaining('Error al sincronizar con el catálogo'), findsOneWidget);
    });
  });
}
