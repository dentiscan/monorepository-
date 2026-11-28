import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:frontend/features/patients/presentation/screens/o011_treatment_plan_screen.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Dispositivo emulator-5554: O-011 muestra Pieza 22 Endodoncia Unirradicular con Prioridad Alta', (tester) async {
    final mockBudgetRepo = BudgetRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
      isTest: true,
    );
    final mockTreatmentRepo = TreatmentRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
    );

    final approvedFindings = [
      {
        'id': 'f_caries_22',
        'caries_id': 'f_caries_22',
        'tooth_fdi': 22,
        'procedure': 'Endodoncia Unirradicular',
        'price': 250.0,
        'severity': 'D1',
        'priority': 'Alta',
        'duration_value': 30,
        'duration_unit': 'minutos',
        'notes': 'Posible lesión cariosa en pieza 22 con endodoncia confirmada por odontólogo.',
      }
    ];

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Roboto'),
        home: O011TreatmentPlanScreen(
          patientId: 'patient-qa-22',
          patientName: 'Carlos Mendoza Prado',
          radiographId: 'rad-qa-22',
          analysisId: 'ana-qa-22',
          approvedFindings: approvedFindings,
          budgetRepository: mockBudgetRepo,
          treatmentRepository: mockTreatmentRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verificaciones en pantalla de emulator-5554
    expect(find.text('Generar Plan de Tratamiento'), findsOneWidget);
    expect(find.text('Endodoncia Unirradicular'), findsOneWidget);
    expect(find.text('Pieza 22'), findsOneWidget);
    expect(find.text('Severidad: D1'), findsOneWidget);
    expect(find.text('Prioridad: Alta'), findsOneWidget);
    expect(find.text('Prioridad: Media'), findsNothing);
    expect(find.text('S/ 250.00'), findsWidgets);
    expect(find.text('30 minutos'), findsOneWidget);
    expect(find.text('Posible lesión cariosa en pieza 22 con endodoncia confirmada por odontólogo.'), findsOneWidget);

    // Mantener la pantalla visible para captura por adb
    await Future.delayed(const Duration(seconds: 12));
  });
}
