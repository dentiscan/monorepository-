import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart';

class MockPatientAuthRepository extends AuthRepository {
  final bool isLinked;
  final String? clinicTitle;

  MockPatientAuthRepository({
    this.isLinked = true,
    this.clinicTitle = 'Clínica Dental DentiScan Central',
  });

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
        'clinic_id': isLinked ? 'test-clinic-id' : null,
        'clinic_name': isLinked ? clinicTitle : null,
      },
    };
  }
}

void main() {
  group('P-007 Figma Patient Dashboard Tests', () {
    testWidgets('1. Renders linked clinic card, upcoming appointment, scans, chat, and treatment progress',
        (tester) async {
      final mockRepo = MockPatientAuthRepository(isLinked: true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: const MaterialApp(
            home: P007PatientDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Top Header & Greeting
      expect(find.textContaining('Hola, Carlos Mendoza Prado'), findsOneWidget);
      expect(find.text('Salud Bucal: 85% Óptima'), findsOneWidget);

      // Card 1: Tu Clínica Odontológica (ASOCIADA)
      expect(find.byKey(const Key('p007_linked_card')), findsOneWidget);
      expect(find.text('Tu Clínica Odontológica'), findsOneWidget);
      expect(find.text('ASOCIADA'), findsOneWidget);
      expect(find.text('Clínica Dental DentiScan Central'), findsOneWidget);

      // Card 2: Próxima Cita
      expect(find.text('Próxima Cita'), findsOneWidget);
      expect(find.text('CONFIRMADA'), findsOneWidget);

      // Card 3 & 4: Mis Escaneos & Chat
      expect(find.text('Mis Escaneos'), findsOneWidget);
      expect(find.text('Chat con Odontólogo General'), findsOneWidget);

      // Card 5: Progreso de Tratamiento
      expect(find.text('Progreso de Tratamiento'), findsOneWidget);
      expect(find.text('Plan #TX-9021'), findsOneWidget);
      expect(find.text('33% Completo'), findsOneWidget);

      // Progreso de Tratamiento es la sección final (Captura y Acciones Rápidas retiradas)
      expect(find.byKey(const Key('p007_start_capture_button')), findsNothing);
      expect(find.byKey(const Key('p007_quick_qr')), findsNothing);
      expect(find.byKey(const Key('p007_quick_privacy')), findsNothing);

      // 5 Bottom Navigation items
      expect(find.text('Inicio'), findsOneWidget);
      expect(find.text('Escaneos'), findsOneWidget);
      expect(find.text('3D'), findsOneWidget);
      expect(find.text('Pagos'), findsOneWidget);
      expect(find.text('Ajustes'), findsOneWidget);
    });

    testWidgets('2. Bottom Navigation Bar switches tabs correctly (Escaneos, 3D, Pagos, Ajustes)',
        (tester) async {
      final mockRepo = MockPatientAuthRepository(isLinked: true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: const MaterialApp(
            home: P007PatientDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Tab 1: Escaneos
      await tester.tap(find.text('Escaneos'));
      await tester.pumpAndSettle();
      expect(find.text('Mis Escaneos'), findsOneWidget);

      // Tap Tab 2: 3D
      await tester.tap(find.text('3D'));
      await tester.pumpAndSettle();
      expect(find.text('Modelo Dental 3D Evolutivo'), findsOneWidget);

      // Tap Tab 3: Pagos
      await tester.tap(find.text('Pagos'));
      await tester.pumpAndSettle();
      expect(find.text('Planes y pagos'), findsOneWidget);

      // Tap Tab 4: Ajustes (P-030 Mis Ajustes)
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      expect(find.text('Mis Ajustes'), findsOneWidget);
      expect(find.text('INFORMACIÓN PERSONAL'), findsOneWidget);
      expect(find.text('MÉTODOS DE PAGO'), findsOneWidget);
      expect(find.text('NOTIFICACIONES'), findsOneWidget);
      expect(find.text('APARIENCIA'), findsOneWidget);
      expect(find.text('Editar Perfil'), findsOneWidget);
      expect(find.text('Restablecer preferencias'), findsOneWidget);
      expect(find.byKey(const Key('p007_settings_logout_button')), findsOneWidget);

      // Return to Tab 0: Inicio
      await tester.tap(find.text('Inicio'));
      await tester.pumpAndSettle();
      expect(find.text('Tu Clínica Odontológica'), findsOneWidget);
    });

    testWidgets('3. Unlinked patient displays unlinked banner with SIN VINCULAR badge and code/QR actions',
        (tester) async {
      final mockRepo = MockPatientAuthRepository(isLinked: false, clinicTitle: null);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: const MaterialApp(
            home: P007PatientDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('p007_unlinked_card')), findsOneWidget);
      expect(find.text('SIN VINCULAR'), findsOneWidget);
      expect(find.text('Sin clínica vinculada'), findsOneWidget);
      expect(find.byKey(const Key('p007_link_clinic_button')), findsOneWidget);
      expect(find.byKey(const Key('p007_scan_qr_dashboard_button')), findsOneWidget);
    });
  });
}
