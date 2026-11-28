import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/presentation/screens/o027_dental_treatment_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p015_patient_recovery_screen.dart';

void main() {
  testWidgets('O-027 renders Tratamiento Dental, patient name, and Chat button in dentist view', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: O027DentalTreatmentScreen(
          patientId: 'patient-uuid-1234',
          patientName: 'Carlos Mendoza',
          planId: 'plan-001',
          version: 2,
          totalAmount: 1850.0,
          items: const [
            {
              'id': '18',
              'procedure_name': 'Resina Compuesta',
              'tooth_fdi': 18,
              'status': 'PLANIFICADO',
            }
          ],
        ),
      ),
    );

    await tester.pump();

    // Verify Title & Subtitle
    expect(find.text('Tratamiento Dental'), findsOneWidget);
    expect(find.text('Carlos Mendoza'), findsOneWidget);

    // Verify Dentist Specific Actions
    expect(find.byKey(const Key('o027_header_chat_button')), findsOneWidget);
    expect(find.byKey(const Key('o027_chat_with_patient_button')), findsOneWidget);
    expect(find.byKey(const Key('o027_budget_card_tap')), findsOneWidget);
  });

  testWidgets('O-027 with upcoming appointment renders VER CALENDARIO for dentist', (tester) async {
    final appointment = {
      'id': 'apt-001',
      'appointment_date': '2026-11-20',
      'start_time': '10:00',
      'end_time': '11:00',
      'reason': 'Control de evolución',
      'clinic_name': 'DentiScan Central',
      'clinic_address': 'Av. Principal 123',
    };

    await tester.pumpWidget(
      MaterialApp(
        home: O027DentalTreatmentScreen(
          patientId: 'patient-uuid-1234',
          patientName: 'Carlos Mendoza',
          planId: 'plan-001',
          version: 1,
          totalAmount: 500.0,
          upcomingAppointment: appointment,
          items: const [],
        ),
      ),
    );

    await tester.pump();

    expect(find.text('Control de evolución'), findsOneWidget);
    expect(find.text('VER CALENDARIO'), findsOneWidget);
  });

  testWidgets('P-015 in patient view does NOT render dentist Chat button or o027 keys', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: P015PatientRecoveryScreen(
          isDentistView: false,
          patientId: 'patient-uuid-1234',
          patientName: 'Carlos Mendoza',
          planId: 'plan-001',
          version: 1,
          totalAmount: 1200.0,
          items: [],
        ),
      ),
    );

    await tester.pump();

    // In patient view, title is default 'Mi Recuperación Dental'
    expect(find.text('Mi Recuperación Dental'), findsOneWidget);

    // Dentist specific widgets must NOT exist
    expect(find.byKey(const Key('o027_header_chat_button')), findsNothing);
    expect(find.byKey(const Key('o027_chat_with_patient_button')), findsNothing);
    expect(find.byKey(const Key('o027_budget_card_tap')), findsNothing);
  });
}
