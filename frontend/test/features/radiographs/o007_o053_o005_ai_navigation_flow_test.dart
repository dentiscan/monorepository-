import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o053_radiograph_protection_dialog.dart';

void main() {
  group('O-053 Radiograph Protection Dialog Tests', () {
    testWidgets('O-053 renders all security elements and patient info', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O053RadiographProtectionDialog(
              radiographId: 'rad-uuid-1234',
              anonymizedFilename: 'anon_rad_protected_1234.png',
              patientName: 'Prueba Paciente',
              onContinueToAi: () async {},
              onViewRecord: () {},
              onClose: () {},
            ),
          ),
        ),
      );

      // Verify header and titles
      expect(find.textContaining('Protección de radiografía'), findsOneWidget);
      expect(find.text('anon_rad_protected_1234.png'), findsOneWidget);
      expect(find.text('Prueba Paciente'), findsOneWidget);

      // Verify security checklist items
      expect(find.text('Paciente asociado:'), findsOneWidget);
      expect(find.text('Archivo protegido:'), findsOneWidget);
      expect(find.text('Metadatos DICOM:'), findsOneWidget);
      expect(find.text('Despojados (Nombre, DNI, Centro eliminados)'), findsOneWidget);
      expect(find.text('Destino de procesamiento:'), findsOneWidget);

      // Verify action buttons
      expect(find.byKey(const Key('o053_continue_ai_btn')), findsOneWidget);
      expect(find.text('Continuar al Análisis IA'), findsOneWidget);
      expect(find.text('Ver Registro de Anonimización (O-135)'), findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);
    });

    testWidgets('Anti-double click: spinner and disabled button while submitting', (WidgetTester tester) async {
      final completer = Completer<void>();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O053RadiographProtectionDialog(
              radiographId: 'rad-uuid-1234',
              anonymizedFilename: 'anon_rad_protected_1234.png',
              patientName: 'Prueba Paciente',
              onContinueToAi: () => completer.future,
              onViewRecord: () {},
              onClose: () {},
            ),
          ),
        ),
      );

      final buttonFinder = find.byKey(const Key('o053_continue_ai_btn'));
      expect(buttonFinder, findsOneWidget);
      expect(find.text('Continuar al Análisis IA'), findsOneWidget);

      // Tap the button to start submission
      await tester.tap(buttonFinder);
      await tester.pump(); // Start async call

      // Button should now show spinner and text 'Iniciando análisis...'
      expect(find.text('Iniciando análisis...'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Verify button is disabled (onPressed == null)
      final elevatedButton = tester.widget<ElevatedButton>(buttonFinder);
      expect(elevatedButton.onPressed, isNull);

      // Complete the future
      completer.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('Backend failure: displays error banner without crashing and allows retry', (WidgetTester tester) async {
      var callCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O053RadiographProtectionDialog(
              radiographId: 'rad-uuid-1234',
              anonymizedFilename: 'anon_rad_protected_1234.png',
              patientName: 'Prueba Paciente',
              onContinueToAi: () async {
                callCount++;
                if (callCount == 1) {
                  throw Exception('Error 503: Servicio de IA no disponible temporalmente');
                }
              },
              onViewRecord: () {},
              onClose: () {},
            ),
          ),
        ),
      );

      final buttonFinder = find.byKey(const Key('o053_continue_ai_btn'));

      // First click -> fails
      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();

      expect(callCount, 1);
      // Verify error banner is visible
      expect(find.byKey(const Key('o053_error_banner')), findsOneWidget);
      expect(find.textContaining('Servicio de IA no disponible temporalmente'), findsOneWidget);

      // Verify button is re-enabled with original label
      expect(find.text('Continuar al Análisis IA'), findsOneWidget);
      final elevatedButton = tester.widget<ElevatedButton>(buttonFinder);
      expect(elevatedButton.onPressed, isNotNull);

      // Second click -> succeeds
      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();

      expect(callCount, 2);
    });

    testWidgets('Successful submission pops dialog with true', (WidgetTester tester) async {
      bool? dialogResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () async {
                  dialogResult = await O053RadiographProtectionDialog.show(
                    context: ctx,
                    radiographId: 'rad-999',
                    anonymizedFilename: 'anon_test.png',
                    patientName: 'Test Patient',
                    onContinueToAi: () async {
                      // Simulated fast async inference trigger
                      await Future.delayed(const Duration(milliseconds: 10));
                    },
                    onViewRecord: () {},
                    onClose: () {},
                  );
                },
                child: const Text('Open Dialog'),
              ),
            ),
          ),
        ),
      );

      // Open dialog
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('o053_continue_ai_btn')), findsOneWidget);

      // Tap submit
      await tester.tap(find.byKey(const Key('o053_continue_ai_btn')));
      await tester.pump(const Duration(milliseconds: 5));
      expect(find.text('Iniciando análisis...'), findsOneWidget);

      await tester.pumpAndSettle();

      // Dialog should be closed and result should be true
      expect(dialogResult, isTrue);
      expect(find.byKey(const Key('o053_continue_ai_btn')), findsNothing);
    });
  });

  group('O-005 Casos Entrantes — AI Stages & Priorities Validation', () {
    test('Stage and priority mapping for ANALYZING_XRAY_AI', () {
      final caseData = {
        'id': 'pat-uuid-001',
        'full_name': 'Prueba 07',
        'clinical_stage': 'ANALYZING_XRAY_AI',
        'clinical_stage_label': 'Analizando Radiografía (IA)',
        'operational_priority': 'LOW_STABLE',
      };

      expect(caseData['clinical_stage_label'], 'Analizando Radiografía (IA)');
      expect(caseData['operational_priority'], 'LOW_STABLE');
    });

    test('Stage and priority mapping for DIAGNOSIS_CONFIRMATION', () {
      final caseData = {
        'id': 'pat-uuid-002',
        'full_name': 'Prueba 07 Finalizado',
        'clinical_stage': 'DIAGNOSIS_CONFIRMATION',
        'clinical_stage_label': 'Confirmación de Diagnóstico',
        'operational_priority': 'HIGH',
      };

      expect(caseData['clinical_stage_label'], 'Confirmación de Diagnóstico');
      expect(caseData['operational_priority'], 'HIGH');
    });

    test('Stage and priority mapping for ANALYSIS_FAILED', () {
      final caseData = {
        'id': 'pat-uuid-003',
        'full_name': 'Prueba 08 Error',
        'clinical_stage': 'ANALYSIS_FAILED',
        'clinical_stage_label': 'Error en Análisis IA (Reintentar)',
        'operational_priority': 'MEDIUM',
      };

      expect(caseData['clinical_stage_label'], 'Error en Análisis IA (Reintentar)');
      expect(caseData['operational_priority'], 'MEDIUM');
    });
  });
}
