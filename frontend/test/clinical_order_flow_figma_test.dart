import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:frontend/features/appointments/presentation/p013_patient_agenda_screen.dart';
import 'package:frontend/features/appointments/presentation/p024_schedule_and_pay_screen.dart';
import 'package:frontend/features/appointments/presentation/p066_slot_occupied_screen.dart';
import 'package:frontend/features/appointments/presentation/p067_appointment_confirmed_screen.dart';
import 'package:frontend/features/communications/presentation/o071_create_clinical_order_modal.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';

class MockAppointmentRepository extends AppointmentRepository {
  @override
  Future<List<AppointmentModel>> getAppointments({
    String? appointmentDate,
    String? startDate,
    String? endDate,
    String? patientId,
    String? status,
    String? appointmentType,
    String? timeBlock,
  }) async {
    return [
      AppointmentModel(
        id: 'mock-appt-1',
        clinicId: 'clinic-1',
        patientId: 'patient-1',
        patientName: 'Juan Pérez',
        appointmentDate: '2026-11-20',
        startTime: '10:00',
        endTime: '11:00',
        appointmentType: 'IN_PERSON',
        status: 'CONFIRMADA',
        reason: 'Radiografía Panorámica',
        notes: 'Clínica Dental DentiScan QA',
      ),
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> getAvailableSlots({
    required String appointmentDate,
    required int durationMinutes,
    String? excludeAppointmentId,
    ClinicDetailModel? clinic,
  }) async {
    return [
      {'time': '09:00', 'available': true},
      {'time': '10:00', 'available': true},
      {'time': '11:00', 'available': true},
      {'time': '14:00', 'available': false},
    ];
  }
}

class MockPaymentRepository extends PatientPaymentRepository {
  @override
  Future<Map<String, dynamic>> fetchPaymentMethods({String? patientId}) async {
    return {
      'methods': [
        PatientPaymentMethod(
          id: 'pm-yape-1',
          type: 'YAPE',
          phoneNumber: '987654321',
          status: 'ACTIVE',
        ),
        PatientPaymentMethod(
          id: 'pm-card-1',
          type: 'TARJETA',
          brand: 'Visa',
          lastFour: '4242',
          status: 'ACTIVE',
        ),
      ],
    };
  }
}

class MockCommunicationRepository extends CommunicationRepository {
  @override
  Future<ClinicalOrderModel> getClinicalOrder(String orderId) async {
    return ClinicalOrderModel(
      id: orderId,
      clinicId: 'clinic-1',
      patientId: 'patient-123',
      dentistId: 'dentist-1',
      orderNumber: 'ORD-2026-0001',
      concept: 'Evaluación Inicial Completa',
      procedureName: 'Radiografía Panorámica',
      amount: 60.0,
      status: 'PENDIENTE',
    );
  }
}

void main() {
  group('Flujo Integral de Orden Clínica Inicial (Figma O-024, P-024, P-066, P-067, P-013)', () {
    testWidgets('PARTE B — O-024 / O-034: Modal de Emisión de Orden Clínica Inicial', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: O071CreateClinicalOrderModal(
              patientId: 'patient-123',
              patientName: 'Ana María López',
              initialPrice: 60.0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificaciones estrictas de diseño Figma
      expect(find.text('Orden Clínica'), findsOneWidget);
      expect(find.text('Ana María López'), findsOneWidget);
      expect(find.text('EVALUACIÓN INICIAL COMPLETA'), findsOneWidget);
      expect(find.text('Radiografía Panorámica'), findsOneWidget);
      expect(find.text('Toma presencial en clínica'), findsOneWidget);
      expect(find.text('60.00'), findsOneWidget);
      expect(find.text('Enviar Orden al Chat del Paciente'), findsOneWidget);

      // NO debe mencionar escaneo 3D ni modelo evolutivo
      expect(find.textContaining('3D'), findsNothing);
      expect(find.textContaining('escaneo'), findsNothing);

      // Editar precio a 65.00
      final priceField = find.byType(TextField).first;
      await tester.enterText(priceField, '65.00');
      await tester.pumpAndSettle();

      expect(find.text('65.00'), findsOneWidget);
    });

    testWidgets('PARTE E — P-024: Pantalla Agendar y Pagar (Figma 1984-47741)', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final mockApptRepo = MockAppointmentRepository();
      final mockPayRepo = MockPaymentRepository();
      final mockCommRepo = MockCommunicationRepository();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P024ScheduleAndPayScreen(
              orderId: 'order-qa-001',
              patientId: 'patient-123',
              patientName: 'Ana María López',
              initialAmount: 60.0,
              clinicName: 'Clínica Dental DentiScan QA',
              appointmentRepository: mockApptRepo,
              paymentRepository: mockPayRepo,
              communicationRepository: mockCommRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Encabezado y resumen Figma
      expect(find.text('Agendar y Pagar'), findsOneWidget);
      expect(find.text('Paso 1: Evaluación Inicial'), findsOneWidget);
      expect(find.text('Radiografía Panorámica'), findsOneWidget);
      expect(find.text('Clínica Dental DentiScan QA'), findsOneWidget);
      expect(find.text('Total a pagar:'), findsOneWidget);
      expect(find.text('S/ 60.00'), findsOneWidget);

      // NO debe mencionar escaneo 3D
      expect(find.textContaining('3D'), findsNothing);

      // Métodos de pago Yape y Tarjeta (sin cuotas)
      expect(find.text('Yape Autopago'), findsOneWidget);
      expect(find.text('Tarjeta de Crédito / Débito'), findsOneWidget);
      expect(find.textContaining('cuota'), findsNothing);

      // Botón principal
      expect(find.text('Confirmar y Pagar — S/ 60.00'), findsOneWidget);
    });

    testWidgets('PARTE G — P-066: Pantalla Horario Ocupado / Conflicto (Figma 1984-47829)', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const MaterialApp(
          home: P066SlotOccupiedScreen(
            requestedDate: 'Viernes 20 de Noviembre',
            requestedTime: '10:00',
            reason: 'Radiografía Panorámica',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Esta hora acaba de ocuparse'), findsOneWidget);
      expect(find.textContaining('Selecciona uno de los horarios disponibles'), findsOneWidget);
      expect(find.text('Viernes 20 de Noviembre'), findsOneWidget);
      expect(find.text('10:00'), findsOneWidget);
      expect(find.text('Ver otro horario'), findsOneWidget);
      expect(find.text('Volver al calendario'), findsOneWidget);
    });

    testWidgets('PARTE K — P-067: Pantalla Cita Confirmada (Figma 1984-47810)', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const MaterialApp(
          home: P067AppointmentConfirmedScreen(
            date: 'Viernes 20 de Noviembre',
            time: '11:00 – 12:00 (60 min)',
            reason: 'Radiografía Panorámica',
            status: 'Confirmada',
            clinicName: 'Clínica Dental DentiScan QA',
            orderNumber: 'ORD-2026-0001',
            amount: 60.0,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cita confirmada'), findsOneWidget);
      expect(find.textContaining('Se reservó el horario elegido'), findsOneWidget);
      expect(find.text('Radiografía Panorámica'), findsOneWidget);
      expect(find.text('Confirmada'), findsOneWidget);
      expect(find.text('Ver calendario'), findsOneWidget);
      expect(find.text('Volver al inicio'), findsOneWidget);
    });

    testWidgets('PARTE L — P-013: Agenda del Paciente (Figma 1984-47867)', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final mockApptRepo = MockAppointmentRepository();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P013PatientAgendaScreen(
              repository: mockApptRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Agenda del paciente'), findsOneWidget);
      expect(find.text('Radiografía Panorámica'), findsOneWidget);
      expect(find.textContaining('10:00 – 11:00 (60 min)'), findsOneWidget);
      expect(find.text('Confirmada'), findsOneWidget);
    });
  });
}
