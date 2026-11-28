import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/patient_record_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o022_patient_clinical_profile_screen.dart';

class MockActivePatientRecordRepository extends PatientRecordRepository {
  final Map<String, dynamic>? customProfile;
  final List<dynamic>? customRadiographs;

  MockActivePatientRecordRepository({this.customProfile, this.customRadiographs});

  @override
  Future<Map<String, dynamic>> getPatientProfile(String patientId) async {
    if (customProfile != null) return customProfile!;
    return {
      'patient_id': patientId,
      'full_name': 'Carlos Mendoza Prado',
      'age': 28,
      'phone': '+51 987 654 321',
      'priority': 'NORMAL',
      'priority_label': 'Normal',
      'is_manual_priority': true,
      'treatment_status': 'EN_EVALUACION',
      'payment_status': 'AL_DIA',
      'clinic_id': '08872f52-3f70-43c8-b90d-2c8d5e85163a',
      'clinic_name': 'Clínica Dental DentiScan Central',
      'blood_type': 'O+',
      'allergies': 'Ninguna reportada',
      'systemic_conditions': 'Ninguna',
      'current_balance': 0.0,
      'next_appointment_date': null,
      'treatment_summary': 'Paciente en evaluación diagnóstica.',
      'recent_events': [
        {
          'id': 'ev-1',
          'event_type': 'EVALUATION',
          'title': 'Evaluación Diagnóstica',
          'description': 'Revisión periódica de oclusión.',
          'created_at': '2026-10-24T12:00:00Z',
        }
      ],
    };
  }

  @override
  Future<List<dynamic>> getPatientRadiographs(String patientId) async {
    if (customRadiographs != null) return customRadiographs!;
    return [
      {
        'id': 'rad-1',
        'title': 'Escaneo Panorámico',
        'ai_status': 'COMPLETED',
        'ai_confidence': 0.942,
        'created_at': '2026-10-24T09:55:00Z',
      }
    ];
  }

  @override
  Future<List<dynamic>> getPatientBudgets(String patientId) async {
    return [
      {
        'id': 'bud-1',
        'budget_number': 'TX-9021',
        'procedures_count': 3,
        'status': 'APPROVED',
        'total_amount': 450.0,
        'created_at': '2026-10-24T10:05:00Z',
      }
    ];
  }
}

class MockInitialCasePatientRecordRepository extends PatientRecordRepository {
  @override
  Future<Map<String, dynamic>> getPatientProfile(String patientId) async {
    return {
      'patient_id': patientId,
      'full_name': 'Carlos Mendoza Prado',
      'phone': '+51 987 654 321',
      'priority': 'NORMAL',
      'priority_label': 'Normal',
      'is_manual_priority': true,
      'treatment_status': 'EN_EVALUACION',
      'payment_status': 'AL_DIA',
      'clinic_id': '08872f52-3f70-43c8-b90d-2c8d5e85163a',
      'clinic_name': 'Clínica Dental DentiScan Central',
      'blood_type': 'O+',
      'allergies': 'Ninguna reportada',
      'systemic_conditions': 'Ninguna',
      'current_balance': 0.0,
      'next_appointment_date': null,
      'treatment_summary': 'Paciente nuevo para evaluación inicial.',
      'recent_events': [],
    };
  }

  @override
  Future<List<dynamic>> getPatientRadiographs(String patientId) async {
    return [];
  }

  @override
  Future<List<dynamic>> getPatientBudgets(String patientId) async {
    return [];
  }
}

class MockServerErrorPatientRecordRepository extends PatientRecordRepository {
  @override
  Future<Map<String, dynamic>> getPatientProfile(String patientId) async {
    throw Exception('500: Error interno del servidor al consultar expediente');
  }
}

class MockUnauthorizedB1Repository extends PatientRecordRepository {
  @override
  Future<Map<String, dynamic>> getPatientProfile(String patientId) async {
    throw Exception('403: No tiene autorización para acceder al expediente clínico de este paciente.');
  }
}

void main() {
  group('ETAPA B1 — O-022 y O-122 Perfil Clínico del Paciente (Figma 1984:52104 y 1984:53142)', () {
    testWidgets('O-022: Renderiza diseño fidedigno con banner curvado, tarjetas flotantes y acciones', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: O022PatientClinicalProfileScreen(
            patientId: '4b85aff8-b1d3-4a0d-965c-c66df7b418b2',
            repository: MockActivePatientRecordRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Identificación y Banner Curvado
      expect(find.text('Carlos Mendoza Prado'), findsOneWidget);
      expect(find.text('ID: #4B85 • 28 años'), findsOneWidget);

      // 2. Fila Flotante de Métricas (STATUS, BALANCE, NEXT VISIT)
      expect(find.text('STATUS'), findsOneWidget);
      expect(find.text('En Evaluación'), findsOneWidget);
      expect(find.text('BALANCE'), findsOneWidget);
      expect(find.text('S/. 0.00'), findsOneWidget);
      expect(find.text('NEXT VISIT'), findsOneWidget);
      expect(find.text('Sin cita'), findsOneWidget);

      // 3. Sección Historial Clínico con datos reales de repositorios y disclaimer profesional
      expect(find.text('Historial Clínico'), findsOneWidget);
      expect(find.text('Ver todo'), findsOneWidget);
      expect(find.text('Presupuesto #TX-9021'), findsOneWidget);
      expect(find.text('Escaneo Panorámico'), findsOneWidget);
      expect(find.textContaining('Análisis IA completado (94.2%)'), findsOneWidget);
      expect(find.textContaining('Sujeto a confirmación profesional'), findsOneWidget);

      // 4. Sección Acciones
      expect(find.text('Acciones'), findsOneWidget);
      expect(find.text('Enviar Orden Clínica Inicial'), findsOneWidget);
      expect(find.text('Agendar Nueva Cita'), findsOneWidget);
      expect(find.text('Ver Modelo 3D de Evolución'), findsOneWidget);

      // 5. Módulos complementarios y antecedentes
      expect(find.text('Módulos del Expediente'), findsOneWidget);
      expect(find.text('Odontograma'), findsOneWidget);
      expect(find.text('Radiografías'), findsOneWidget);
      expect(find.text('Antecedentes y Salud General'), findsOneWidget);
    });

    testWidgets('O-122: Renderiza variante fidedigna de caso inicial sin registros previos', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: O022PatientClinicalProfileScreen(
            patientId: '4b85aff8-b1d3-4a0d-965c-c66df7b418b2',
            initialVariant: 'o122',
            repository: MockInitialCasePatientRecordRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Encabezado O-122
      expect(find.text('Volver'), findsOneWidget);
      expect(find.text('Carlos Mendoza Prado'), findsOneWidget);
      expect(find.text('Caso #4B85'), findsOneWidget);

      // Secciones y Tarjetas de Estado O-122
      expect(find.text('Estado'), findsOneWidget);
      expect(find.text('Radiografía realizada'), findsOneWidget);
      expect(find.text('No'), findsOneWidget);

      expect(find.text('Balance'), findsOneWidget);
      expect(find.text('Sin deuda'), findsOneWidget);
      expect(find.text('Al día'), findsOneWidget);

      expect(find.text('Próxima visita'), findsOneWidget);
      expect(find.text('Sin cita'), findsOneWidget);

      expect(find.text('Historial'), findsOneWidget);
      expect(find.text('Sin registros todavía'), findsOneWidget);

      // Botones de acción O-122
      expect(find.text('Subir radiografía'), findsOneWidget);
      expect(find.text('Volver al directorio'), findsOneWidget);
    });

    testWidgets('Variante O-122 y O-022 determinada naturalmente por el contexto clínico', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // 1. Caso inicial (sin radiografías, presupuestos ni eventos) por defecto -> Carga O-022 completo con estados vacíos
      await tester.pumpWidget(
        MaterialApp(
          home: O022PatientClinicalProfileScreen(
            patientId: '4b85aff8-b1d3-4a0d-965c-c66df7b418b2',
            repository: MockInitialCasePatientRecordRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('STATUS'), findsOneWidget);
      expect(find.text('INACTIVO'), findsOneWidget);
      expect(find.text('BALANCE'), findsOneWidget);
      expect(find.text('NEXT VISIT'), findsOneWidget);
      expect(find.text('Historial Clínico'), findsOneWidget);
      expect(find.text('Sin registros todavía'), findsOneWidget);
      expect(find.text('Enviar Orden Clínica Inicial'), findsOneWidget);

      // 2. Caso con initialVariant: 'o122' explícito -> Carga O-122
      await tester.pumpWidget(
        MaterialApp(
          home: O022PatientClinicalProfileScreen(
            key: const Key('explicit_o122_key'),
            patientId: '4b85aff8-b1d3-4a0d-965c-c66df7b418b2',
            initialVariant: 'o122',
            repository: MockInitialCasePatientRecordRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Caso #4B85'), findsOneWidget);
      expect(find.text('Radiografía realizada'), findsOneWidget);
      expect(find.text('Subir radiografía'), findsOneWidget);

      // 3. Paciente con historial clínico activo -> Carga O-022 automáticamente
      await tester.pumpWidget(
        MaterialApp(
          home: O022PatientClinicalProfileScreen(
            key: const Key('active_profile_key'),
            patientId: '4b85aff8-b1d3-4a0d-965c-c66df7b418b2',
            repository: MockActivePatientRecordRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Historial Clínico'), findsOneWidget);
      expect(find.text('Escaneo Panorámico'), findsOneWidget);
      expect(find.text('Presupuesto #TX-9021'), findsOneWidget);
      expect(find.text('Enviar Orden Clínica Inicial'), findsOneWidget);
    });

    testWidgets('Estados diferenciados de Radiografía e IA: Pendiente y Error', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // 1. Radiografía registrada pero pendiente de análisis IA
      await tester.pumpWidget(
        MaterialApp(
          home: O022PatientClinicalProfileScreen(
            patientId: '4b85aff8-b1d3-4a0d-965c-c66df7b418b2',
            repository: MockActivePatientRecordRepository(
              customRadiographs: [
                {
                  'id': 'rad-pending',
                  'title': 'Placa Periapical 11',
                  'ai_status': 'PENDING',
                  'ai_confidence': null,
                  'created_at': '2026-10-26T08:00:00Z',
                },
                {
                  'id': 'rad-failed',
                  'title': 'Placa Bitewing Derecha',
                  'ai_status': 'FAILED',
                  'created_at': '2026-10-25T11:00:00Z',
                }
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Placa Periapical 11'), findsOneWidget);
      expect(find.text('Radiografía registrada • Pendiente de análisis IA'), findsOneWidget);

      expect(find.text('Placa Bitewing Derecha'), findsOneWidget);
      expect(find.text('Error en análisis IA • Requiere evaluación manual del odontólogo'), findsOneWidget);
    });

    testWidgets('Falla de red/servidor (HTTP 500) muestra pantalla de error y NUNCA interpreta falso O-122', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: O022PatientClinicalProfileScreen(
            patientId: 'patient-server-error',
            repository: MockServerErrorPatientRecordRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Debe mostrar pantalla de error con botón Reintentar
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.textContaining('Error interno del servidor'), findsOneWidget);
      // NUNCA debe interpretar el fallo como ausencia de historial (no debe cargar O-122)
      expect(find.text('Caso #PATI'), findsNothing);
      expect(find.text('Subir radiografía'), findsNothing);
    });

    testWidgets('Seguridad: Acceso a paciente no autorizado bloquea el expediente (403)', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: O022PatientClinicalProfileScreen(
            patientId: 'unauthorized-patient-id',
            repository: MockUnauthorizedB1Repository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Expediente Clínico Protegido'), findsOneWidget);
      expect(find.text('Volver al Directorio'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      // No debe cargar O-122 en caso de 403
      expect(find.text('Caso #UNAU'), findsNothing);
    });
  });
}
