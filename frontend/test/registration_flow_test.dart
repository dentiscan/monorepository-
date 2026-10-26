import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/main.dart';
import 'package:frontend/features/registration/presentation/screens/o046_cop_error_screen.dart';
import 'package:frontend/features/registration/presentation/screens/o047_clinic_error_screen.dart';
import 'package:frontend/features/registration/presentation/screens/o126_trial_period_screen.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';
import 'package:frontend/features/registration/presentation/screens/o015_schedules_screen.dart';

void main() {
  group('HU0002 Frontend Widget & Flow Tests', () {
    testWidgets('O-001 Acceso Odontólogo renders correctly with design tokens',
        (tester) async {
      await tester.pumpWidget(const ProviderScope(child: DentiScanApp()));
      await tester.pumpAndSettle();

      expect(find.text('DentiScan'), findsWidgets);
      expect(find.text('Portal de Gestión DentiScan'), findsOneWidget);
      expect(find.text('DENTIST EMAIL'), findsOneWidget);
      expect(find.text('PASSWORD'), findsOneWidget);
      expect(find.text('Log In'), findsOneWidget);
      expect(find.text('Registrarse como Odontólogo'), findsOneWidget);
    });

    testWidgets('Navigation from O-001 to O-015 Registra tu Clínica works',
        (tester) async {
      await tester.pumpWidget(const ProviderScope(child: DentiScanApp()));
      await tester.pumpAndSettle();

      final registerButton = find.text('Registrarse como Odontólogo');
      expect(registerButton, findsOneWidget);
      await tester.tap(registerButton);
      await tester.pumpAndSettle();

      expect(find.text('Registra tu Clínica'), findsOneWidget);
      expect(find.text('NOMBRES'), findsOneWidget);
      expect(find.text('APELLIDOS'), findsOneWidget);
      expect(find.text('NÚMERO DE COLEGIATURA (COP)'), findsOneWidget);
    });

    testWidgets('O-046 Validación profesional (COP Error) renders faithful layout',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O046CopErrorScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Validación profesional'), findsOneWidget);
      expect(find.text('El número de colegiatura no es válido'), findsOneWidget);
      expect(find.text('DETALLE'), findsOneWidget);
      expect(find.text('Corregir COP'), findsOneWidget);
      expect(find.text('Volver al acceso'), findsOneWidget);
    });

    testWidgets('O-047 Datos de la clínica (Clinic Error) renders warning and actions',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O047ClinicErrorScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Datos de la clínica'), findsOneWidget);
      expect(find.text('Completa los datos obligatorios'), findsOneWidget);
      expect(find.text('DETALLE'), findsOneWidget);
      expect(find.text('Completar Datos'), findsOneWidget);
    });

    testWidgets('O-126 Periodo de prueba renders trial duration and activation',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O126TrialPeriodScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Periodo de prueba'), findsOneWidget);
      expect(find.text('Prueba gratuita restante'), findsOneWidget);
      expect(find.text('Herramientas'), findsOneWidget);
      expect(find.text('Ir a Inicio'), findsOneWidget);
    });

    testWidgets('Horarios de Atención screen renders daily controls and exceptions',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O015SchedulesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Horarios de Atención'), findsOneWidget);
      expect(find.text('Lunes'), findsOneWidget);
      expect(find.text('Sábado'), findsOneWidget);
      expect(find.text('Domingo'), findsOneWidget);
      expect(find.text('Feriados y Excepciones'), findsOneWidget);
      expect(find.text('Guardar Horarios'), findsOneWidget);
    });

    testWidgets('O-005 Panel Clínico renders metrics cards, case list, and bottom bar',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O005ClinicDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Odontólogo'), findsOneWidget);
      expect(find.text('REV. PENDIENTES'), findsOneWidget);
      expect(find.text('TRA. ACTIVOS'), findsOneWidget);
      expect(find.text('Subir Radiografía Panorámica'), findsOneWidget);
      expect(find.text('Inicio'), findsOneWidget);
      expect(find.text('Pacientes'), findsOneWidget);
      expect(find.text('Ajustes'), findsOneWidget);
    });
  });
}
