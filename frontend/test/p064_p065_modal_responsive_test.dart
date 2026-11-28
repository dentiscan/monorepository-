import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/presentation/p064_treatment_accepted_modal.dart';
import 'package:frontend/features/communications/presentation/p065_outdated_plan_modal.dart';

void main() {
  group('DentiScan — Responsividad y Verificación Visual P-064 y P-065 (Figma EXPORTACIONES)', () {
    final testResolutions = [
      const Size(360, 640),   // Compact Android
      const Size(390, 844),   // Standard iPhone/Android
      const Size(412, 915),   // Pixel 7 / Large Android
      const Size(600, 1024),  // Small tablet
    ];

    for (final size in testResolutions) {
      testWidgets('P-064 Modal: Renderiza sin RenderFlex overflow en resolución ${size.width}x${size.height}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        bool paymentClicked = false;
        bool viewPlanClicked = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () {
                      P064TreatmentAcceptedModal.show(
                        context: context,
                        planId: 'plan-real-8821',
                        version: 2,
                        procedureCount: 3,
                        totalAmount: 1250.50,
                        onContinueToPayment: () => paymentClicked = true,
                        onViewMyPlan: () => viewPlanClicked = true,
                      );
                    },
                    child: const Text('Open P-064'),
                  ),
                ),
              ),
            ),
          ),
        );

        // Abrir modal P-064
        await tester.tap(find.text('Open P-064'));
        await tester.pumpAndSettle();

        // Verificar encabezado y subtítulo
        expect(find.text('Confirmar tratamiento'), findsOneWidget);
        expect(find.text('DENTISCAN AI · SALUD BUCAL'), findsOneWidget);

        // Verificar tarjeta verde de check
        expect(find.text('¡Plan de tratamiento aceptado!'), findsOneWidget);
        expect(
          find.text('Tu odontólogo recibió la confirmación. Puedes consultar los procedimientos y continuar con el pago.'),
          findsOneWidget,
        );

        // Verificar tarjeta blanca de información
        expect(find.text('N.º del plan'), findsOneWidget);
        expect(find.text('Plan v2 · #PLAN-REA'), findsOneWidget);
        expect(find.text('Procedimientos'), findsOneWidget);
        expect(find.text('3 tratamientos'), findsOneWidget);
        expect(find.text('Presupuesto'), findsOneWidget);
        expect(find.text('S/ 1250.50'), findsOneWidget);

        // Verificar botones
        expect(find.text('Continuar al pago'), findsOneWidget);
        expect(find.text('Consultar mi plan'), findsOneWidget);

        // Pulsar botón Continuar al pago
        await tester.ensureVisible(find.byKey(const Key('p064_continue_to_payment_btn')));
        await tester.tap(find.byKey(const Key('p064_continue_to_payment_btn')));
        await tester.pumpAndSettle();
        expect(paymentClicked, isTrue);
        expect(viewPlanClicked, isFalse);

        // No debe haber excepción de overflow
        expect(tester.takeException(), isNull);
      });

      testWidgets('P-065 Modal: Renderiza sin RenderFlex overflow en resolución ${size.width}x${size.height}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        bool reviewClicked = false;
        bool viewHistClicked = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () {
                      P065OutdatedPlanModal.show(
                        context: context,
                        historicalVersion: 16,
                        historicalBudgetId: 'budget_v16',
                        currentVersion: 20,
                        currentBudgetId: 'budget_v20',
                        currentTotalAmount: 1800.00,
                        onReviewCurrentVersion: () => reviewClicked = true,
                        onViewHistoricalPlan: () => viewHistClicked = true,
                      );
                    },
                    child: const Text('Open P-065'),
                  ),
                ),
              ),
            ),
          ),
        );

        // Abrir modal P-065
        await tester.tap(find.text('Open P-065'));
        await tester.pumpAndSettle();

        // Verificar encabezado y subtítulo
        expect(find.text('Plan actualizado'), findsOneWidget);
        expect(find.text('DENTISCAN · PACIENTE'), findsOneWidget);

        // Verificar tarjeta amarilla de advertencia
        expect(find.text('Hay una nueva versión del presupuesto'), findsOneWidget);
        expect(
          find.text('La propuesta anterior queda sin vigencia y debe revisarse de nuevo.'),
          findsOneWidget,
        );

        // Verificar rótulo DETALLE y tarjeta blanca con 3 apartados
        expect(find.text('DETALLE'), findsOneWidget);
        expect(find.text('Versión anterior'), findsOneWidget);
        expect(find.text('V16 · No aceptable'), findsOneWidget);
        expect(find.text('Versión vigente'), findsOneWidget);
        expect(find.text('V20 · S/ 1800.00'), findsOneWidget);
        expect(find.text('Estado'), findsOneWidget);
        expect(find.text('Esperando tu aprobación'), findsOneWidget);

        // Verificar botones dinámicos
        expect(find.text('Revisar versión 20'), findsOneWidget);
        expect(find.text('Consultar plan'), findsOneWidget);

        // Pulsar botón Revisar versión 20
        await tester.ensureVisible(find.byKey(const Key('p065_review_current_version_btn')));
        await tester.tap(find.byKey(const Key('p065_review_current_version_btn')));
        await tester.pumpAndSettle();
        expect(reviewClicked, isTrue);
        expect(viewHistClicked, isFalse);

        // No debe haber excepción de overflow
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('P-064 y P-065 con escala de texto ampliada (1.3x) no generan overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () {
                      P064TreatmentAcceptedModal.show(
                        context: context,
                        planId: 'plan-scale-test',
                        version: 1,
                        procedureCount: 2,
                        totalAmount: 500.0,
                        onContinueToPayment: () {},
                        onViewMyPlan: () {},
                      );
                    },
                    child: const Text('Open Scale Test'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Scale Test'));
      await tester.pumpAndSettle();
      expect(find.text('Confirmar tratamiento'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
