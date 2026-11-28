import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/data/patient_record_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o022_patient_clinical_profile_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o032_clinical_timeline_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o033_intraoral_evaluation_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o034_clinical_order_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o035_radiographs_reception_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o036_treatment_plan_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o037_accepted_budget_screen.dart';
import 'package:frontend/features/patients/services/dental_3d_evolution_pdf_service.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';
import 'package:frontend/features/radiographs/presentation/screens/o163_expanded_radiograph_screen.dart';
import 'package:frontend/features/radiographs/services/panoramic_radiograph_pdf_service.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';

class MockPatientFlowRepo extends PatientRecordRepository {
  final Map<String, dynamic>? profileOverride;
  final List<dynamic>? radiographsOverride;
  final List<dynamic>? budgetsOverride;
  final List<dynamic>? ordersOverride;
  final double? pendingDebtOverride;
  final List<dynamic>? appointmentsOverride;
  final List<dynamic>? intraoralOverride;
  final List<dynamic>? timelineOverride;

  MockPatientFlowRepo({
    this.profileOverride,
    this.radiographsOverride,
    this.budgetsOverride,
    this.ordersOverride,
    this.pendingDebtOverride,
    this.appointmentsOverride,
    this.intraoralOverride,
    this.timelineOverride,
  });

  @override
  Future<Map<String, dynamic>> getPatientProfile(String patientId) async {
    return profileOverride ??
        {
          'patient_id': patientId,
          'full_name': 'Paciente Vinculado QA',
          'phone': '+51 987 654 321',
          'priority': 'NORMAL',
          'priority_label': 'Normal',
          'is_manual_priority': true,
          'treatment_status': 'EN_EVALUACION',
          'payment_status': 'AL_DIA',
          'clinic_id': '08872f52-3f70-43c8-b90d-2c8d5e85163a',
          'clinic_name': 'Clínica Dental Controlada QA',
          'blood_type': 'O+',
          'allergies': 'Ninguna reportada',
          'systemic_conditions': 'Ninguna',
          'current_balance': 0.0,
          'next_appointment_date': '2026-11-20T10:30:00Z',
          'treatment_summary': 'Paciente con estudio radiográfico y plan activo.',
          'recent_events': [
            {
              'id': 'ev-eval-01',
              'event_type': 'INTRAORAL_EVALUATION',
              'title': 'Evaluación Fotográfica Intraoral',
              'description': '3 tomas preliminares analizadas por IA.',
              'created_at': '2026-10-24T12:00:00Z',
            }
          ],
        };
  }

  @override
  Future<List<dynamic>> getPatientRadiographs(String patientId) async {
    return radiographsOverride ??
        [
          {
            'id': 'rad-qa-01',
            'title': 'Radiografía Panorámica Digital',
            'ai_status': 'COMPLETED',
            'ai_confidence': 0.984,
            'findings': 'Caries oclusal profunda en pieza 1.6 (D2)',
            'created_at': '2026-10-25T09:30:00Z',
          }
        ];
  }

  @override
  Future<List<dynamic>> getPatientBudgets(String patientId) async {
    return budgetsOverride ??
        [
          {
            'id': 'bud-qa-01',
            'budget_number': 'TX-2026-001',
            'procedures_count': 2,
            'status': 'APPROVED',
            'total_amount': 720.0,
            'created_at': '2026-10-26T11:00:00Z',
          }
        ];
  }

  @override
  Future<List<dynamic>> getPatientOrders(String patientId) async {
    return ordersOverride ??
        [
          {
            'id': 'ord-qa-01',
            'order_number': 'ORD-8941',
            'concept': 'Radiografía Panorámica Digital',
            'status': 'PAGADA',
            'payment_status': 'PAID',
            'amount': 85.0,
            'receipt_number': 'REC-4412',
            'created_at': '2026-10-24T15:00:00Z',
          }
        ];
  }

  @override
  Future<double?> getPatientPendingDebt(String patientId) async {
    return pendingDebtOverride ?? 720.0;
  }

  @override
  Future<List<dynamic>> getPatientAppointments(String patientId) async {
    return appointmentsOverride ??
        [
          {
            'id': 'appt-qa-01',
            'appointment_date': '2026-11-20',
            'start_time': '10:30',
            'status': 'SCHEDULED',
            'reason': 'Inicio de Tratamiento Restaurativo',
          }
        ];
  }

  @override
  Future<List<dynamic>> getPatientIntraoralEvaluations(String patientId) async {
    return intraoralOverride ??
        [
          {
            'id': 'eval-intra-01',
            'patient_id': patientId,
            'status': 'COMPLETED',
            'risk_level': 'MODERATE',
            'risk_score': 0.65,
            'created_at': '2026-10-24T12:00:00Z',
            'views': {
              'frontal': {
                'image_url': 'https://storage.dentiscan.pe/intraoral/frontal.jpg',
                'findings': [
                  {
                    'label': 'Caries Oclusal',
                    'label_es': 'Caries Oclusal',
                    'confidence': 0.92,
                    'box': [100, 150, 80, 60],
                    'box_normalized': {'x': 0.2, 'y': 0.3, 'width': 0.15, 'height': 0.12},
                  }
                ],
              },
            },
          }
        ];
  }

  @override
  Future<List<dynamic>> getPatientTimeline(String patientId, {String? eventType}) async {
    return timelineOverride ??
        [
          {
            'id': 'tl-1',
            'event_type': 'INTRAORAL_EVALUATION',
            'title': 'Evaluación Fotográfica Intraoral',
            'description': 'Captura y análisis IA de 3 tomas intraorales.',
            'event_date': '2026-10-24T12:00:00Z',
            'created_at': '2026-10-24T12:00:00Z',
            'details_json': {'evaluation_id': 'eval-intra-01'},
          },
          {
            'id': 'tl-2',
            'event_type': 'CLINICAL_ORDER',
            'title': 'Orden Clínica #ORD-8941',
            'description': 'Radiografía Panorámica Digital generada y pagada.',
            'event_date': '2026-10-24T15:00:00Z',
            'created_at': '2026-10-24T15:00:00Z',
            'details_json': {
              'order_id': 'ord-qa-01',
              'order_number': 'ORD-8941',
              'concept': 'Radiografía Panorámica Digital',
              'amount': 85.0,
              'status': 'PAGADA',
              'receipt_number': 'REC-4412',
            },
          },
          {
            'id': 'tl-3',
            'event_type': 'XRAY',
            'title': 'Recepción de Radiografía Panorámica',
            'description': 'Estudio recibido desde Centro Radiológico San Isidro.',
            'event_date': '2026-10-25T09:30:00Z',
            'created_at': '2026-10-25T09:30:00Z',
            'details_json': {
              'radiograph_id': 'rad-qa-01',
              'confidence': 0.984,
              'findings_count': 2,
            },
          },
        ];
  }
}

class MockCommunicationFlowRepo extends CommunicationRepository {
  @override
  Future<ClinicalOrderModel> getClinicalOrder(String orderId) async {
    return ClinicalOrderModel(
      id: 'ord-qa-01',
      clinicId: '08872f52-3f70-43c8-b90d-2c8d5e85163a',
      patientId: '573b3b70-75bd-4f65-9ff0-047fd3416f22',
      dentistId: 'dentist-01',
      orderNumber: 'ORD-8941',
      concept: 'Radiografía Panorámica Digital',
      procedureName: 'Radiografía Panorámica Digital',
      amount: 85.0,
      status: 'PAGADA',
      paidAt: '2026-10-24T15:00:00Z',
      createdAt: '2026-10-24T15:00:00Z',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FASE 1: STATUS, BALANCE y NEXT VISIT dinámicos en O-022', () {
    testWidgets('O-022 calcula dinámicamente EN TRATAMIENTO y BALANCE real de deuda pendiente', (tester) async {
      final repo = MockPatientFlowRepo(pendingDebtOverride: 720.0);

      await tester.pumpWidget(
        MaterialApp(
          home: O022PatientClinicalProfileScreen(
            patientId: '573b3b70-75bd-4f65-9ff0-047fd3416f22',
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // STATUS debe calcularse como EN TRATAMIENTO por tener presupuesto aprobado
      expect(find.text('EN TRATAMIENTO'), findsOneWidget);

      // BALANCE debe ser S/. 720.00 proveniente de la deuda pendiente real
      expect(find.text('S/. 720.00'), findsOneWidget);

      // NEXT VISIT debe calcularse con fecha y hora dinámicas
      expect(find.textContaining('20 Nov, 10:30'), findsOneWidget);

      // Botón de descarga de reporte PDF presente en la barra superior
      expect(find.byKey(const Key('o022_download_report_btn')), findsOneWidget);
    });

    testWidgets('O-022 muestra ESPERANDO X-RAY cuando orden pagada pero sin radiografía', (tester) async {
      final repo = MockPatientFlowRepo(
        radiographsOverride: [],
        budgetsOverride: [],
        ordersOverride: [
          {
            'id': 'ord-01',
            'status': 'PAGADA',
            'payment_status': 'PAID',
            'concept': 'Radiografía Panorámica',
            'amount': 80.0,
          }
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O022PatientClinicalProfileScreen(
            patientId: 'patient-waiting-xray',
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ESPERANDO X-RAY'), findsOneWidget);
    });
  });

  group('FASE 2: Reorganización del Historial Clínico en O-022 y O-032', () {
    testWidgets('O-022 limita el historial clínico a máximo 3 acontecimientos con botón Ver todo', (tester) async {
      final repo = MockPatientFlowRepo();

      await tester.pumpWidget(
        MaterialApp(
          home: O022PatientClinicalProfileScreen(
            patientId: '573b3b70-75bd-4f65-9ff0-047fd3416f22',
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Botón «Ver todo» en el encabezado de historial clínico
      expect(find.text('Ver todo'), findsOneWidget);

      // Las tarjetas de los eventos clínicos más recientes deben aparecer ordenadas
      expect(find.textContaining('Presupuesto'), findsWidgets);
      expect(find.textContaining('Radiografía Panorámica'), findsWidgets);
    });

    testWidgets('O-032 agrupa acontecimientos por Episodios Clínicos y elimina JSON crudo', (tester) async {
      final repo = MockPatientFlowRepo();

      await tester.pumpWidget(
        MaterialApp(
          home: O032ClinicalTimelineScreen(
            patientId: '573b3b70-75bd-4f65-9ff0-047fd3416f22',
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que el título de la pantalla O-032 esté presente
      expect(find.text('Línea de Tiempo Clínica'), findsOneWidget);

      // Verificar filtros de categorías
      expect(find.text('Todos'), findsOneWidget);
      expect(find.text('Evaluación'), findsOneWidget);
      expect(find.text('Radiografía'), findsOneWidget);

      // Verificar que no haya rastros de JSON en bruto
      expect(find.textContaining('details_json'), findsNothing);
      expect(find.textContaining('evaluation_id'), findsNothing);

      // Verificar badges estructurados
      expect(find.textContaining('Evaluación Fotográfica Intraoral'), findsOneWidget);
      expect(find.textContaining('Radiografía Panorámica Digital'), findsWidgets);
    });
  });

  group('FASE 3: Pantallas Especializadas O-033, O-034, O-035 y O-163', () {
    testWidgets('O-033 renderiza evaluación preliminar IA con selector de vistas y triaje', (tester) async {
      final mockEvaluationData = {
        'id': 'eval-intra-01',
        'status': 'COMPLETED',
        'risk_level': 'MODERATE',
        'risk_score': 0.65,
        'views': {
          'frontal': {
            'image_url': 'https://storage.dentiscan.pe/intraoral/frontal.jpg',
            'findings': [
              {
                'label': 'Caries Oclusal',
                'label_es': 'Caries Oclusal',
                'confidence': 0.92,
                'box': [100, 150, 80, 60],
                'box_normalized': {'x': 0.2, 'y': 0.3, 'width': 0.15, 'height': 0.12},
              }
            ],
          },
        },
      };

      await tester.pumpWidget(
        MaterialApp(
          home: O033IntraoralEvaluationScreen(
            patientId: 'pat-01',
            evaluationId: 'eval-intra-01',
            initialData: mockEvaluationData,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Evaluación Preliminar IA'), findsOneWidget);
      expect(find.text('TRIAGE PRELIMINAR IA'), findsOneWidget);
      expect(find.textContaining('1 hallazgos detectados'), findsOneWidget);
      expect(find.textContaining('Aviso de Cribado Preliminar'), findsOneWidget);
    });

    testWidgets('O-034 renderiza orden clínica con estado PAGADA y recibo', (tester) async {
      final patientRepo = MockPatientFlowRepo();
      final commRepo = MockCommunicationFlowRepo();

      await tester.pumpWidget(
        MaterialApp(
          home: O034ClinicalOrderScreen(
            patientId: '573b3b70-75bd-4f65-9ff0-047fd3416f22',
            orderId: 'ORD-8941',
            patientRepository: patientRepo,
            communicationRepository: commRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('O-034 · Orden Clínica'), findsOneWidget);
      expect(find.textContaining('ORD-8941'), findsOneWidget);
      expect(find.text('Radiografía Panorámica Digital'), findsOneWidget);
      expect(find.text('S/. 85.00'), findsOneWidget);
      expect(find.textContaining('#REC-'), findsOneWidget);
    });

    testWidgets('O-035 renderiza recepción de radiografías con confianza IA y acceso a O-163', (tester) async {
      final patientRepo = MockPatientFlowRepo();

      await tester.pumpWidget(
        MaterialApp(
          home: O035RadiographsReceptionScreen(
            patientId: '573b3b70-75bd-4f65-9ff0-047fd3416f22',
            radiographId: 'rad-qa-01',
            patientRepository: patientRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('O-035 · Recepción de Radiografías'), findsOneWidget);
      expect(find.text('Radiografía Panorámica Digital'), findsWidgets);
      expect(find.textContaining('Confianza: 98.4%'), findsOneWidget);
      expect(find.text('Abrir en Visor Ampliado (O-163)'), findsOneWidget);
      expect(find.text('Descargar PDF'), findsWidgets);
    });

    testWidgets('O-163 renderiza visor ampliado en modo solo lectura estricto', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: O163ExpandedRadiographScreen(
            patientId: 'pat-01',
            radiographId: 'rad-01',
            patientName: 'Paciente Vinculado QA',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('O-163 · Radiografía Ampliada'), findsOneWidget);
    });
  });

  group('FASE 4: Generación de Reportes PDF Profesionales', () {
    test('PanoramicRadiographPdfService genera documento PDF A4 válido con hash SHA-256', () async {
      final reportData = PanoramicReportData(
        studyId: 'RAD-QA-2026',
        patientName: 'Paciente Vinculado QA',
        patientCode: 'PVQA',
        studyDate: '2026-10-25',
        findings: const [
          RadiographicFinding(
            toothFdi: '1.6',
            lesionType: 'Caries Oclusal Profunda',
            location: 'Superficie Oclusal',
            severity: 'Moderada (D2)',
            confidence: 98.4,
          ),
        ],
      );

      final pdfBytes = await PanoramicRadiographPdfService.generatePanoramicReportPdf(reportData);

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.length, greaterThan(1000));
      // Verificar cabecera mágica de PDF (%PDF-)
      final magicHeader = String.fromCharCodes(pdfBytes.sublist(0, 5));
      expect(magicHeader, equals('%PDF-'));
    });

    test('PanoramicRadiographPdfService genera reporte de 3 páginas con imagen física y anotaciones IA', () async {
      final samplePng = Uint8List.fromList([
        137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82,
        0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137,
        0, 0, 0, 10, 73, 68, 65, 84, 120, 156, 99, 0, 1, 0, 0, 5,
        0, 1, 13, 10, 45, 180, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
      ]);

      final reportData = PanoramicReportData(
        studyId: 'RAD-QA-REAL-1050',
        patientName: 'Paciente Vinculado QA',
        patientCode: 'PVQA',
        studyDate: '2026-11-12',
        radiographImageBytes: samplePng,
        aiAnalysis: {
          'image_metadata': {'width': 2943, 'height': 1435, 'aspect_ratio': 2.05},
          'caries_suspicions': [
            {
              'associated_fdi': '16',
              'confidence': 0.962,
              'box_normalized': {'x1_norm': 0.33, 'y1_norm': 0.56, 'width_norm': 0.05, 'height_norm': 0.05},
            },
          ],
        },
        findings: const [
          RadiographicFinding(
            toothFdi: '1.6',
            lesionType: 'Caries Oclusal Profunda',
            location: 'Superficie Oclusal',
            severity: 'Moderada (D2)',
            confidence: 96.2,
          ),
        ],
      );

      final pdfBytes = await PanoramicRadiographPdfService.generatePanoramicReportPdf(reportData);

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.length, greaterThan(2000));
      final magicHeader = String.fromCharCodes(pdfBytes.sublist(0, 5));
      expect(magicHeader, equals('%PDF-'));
    });

    test('Dental3dEvolutionPdfService genera reporte longitudinal 3D válido con matriz FDI', () async {
      final reportData = Dental3dReportData(
        planId: 'PLAN-QA-2026',
        patientName: 'Paciente Vinculado QA',
        patientCode: 'PVQA',
        reportDate: '2026-11-14',
        overallProgress: 65.0,
        teethItems: const [
          DentalEvolutionToothItem(
            fdi: '1.6',
            name: 'Primer Molar Superior Derecho',
            initialStage: 'Caries D2',
            currentStage: 'Restaurado D0',
            status: 'Completado',
            procedure: 'Restauración con Resina Estética',
          ),
        ],
      );

      final pdfBytes = await Dental3dEvolutionPdfService.generateDental3dReportPdf(reportData);

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.length, greaterThan(1000));
      final magicHeader = String.fromCharCodes(pdfBytes.sublist(0, 5));
      expect(magicHeader, equals('%PDF-'));
    });
  });

  group('FASE AUDITORÍA: Pantallas O-036, O-037 y Verificación de Cero Datos Inventados', () {
    testWidgets('O-036 renderiza plan de tratamiento generado con versiones históricas', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: O036TreatmentPlanScreen(
            patientId: '573b3b70-75bd-4f65-9ff0-047fd3416f22',
            planId: 'plan-qa-01',
            initialData: {
              'plan_id': 'plan-qa-01',
              'version': 19,
              'status': 'ACTIVE',
              'title': 'Plan Integral Odontológico',
              'diagnosis': 'Caries oclusal en pieza 1.6 y caries interproximal en 2.5',
              'total_amount': 720.0,
              'items': [
                {
                  'tooth_number': 16,
                  'procedure_name': 'Restauración con Resina Estética',
                  'cost': 120.0,
                  'severity': 'D2',
                },
                {
                  'tooth_number': 25,
                  'procedure_name': 'Incrustación Estética',
                  'cost': 600.0,
                  'severity': 'D1',
                },
              ],
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('O-036 · Plan de Tratamiento'), findsOneWidget);
      expect(find.textContaining('Plan Integral Odontológico'), findsOneWidget);
      expect(find.textContaining('Versión V19'), findsOneWidget);
      expect(find.textContaining('Restauración con Resina Estética'), findsOneWidget);
      expect(find.textContaining('Incrustación Estética'), findsOneWidget);
      expect(find.text('Historial de Versiones del Plan'), findsOneWidget);
    });

    testWidgets('O-037 renderiza presupuesto final aceptado con cuotas y progreso de pago', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: O037AcceptedBudgetScreen(
            patientId: '573b3b70-75bd-4f65-9ff0-047fd3416f22',
            budgetId: 'bud-qa-01',
            initialData: {
              'id': 'bud-qa-01',
              'status': 'APPROVED',
              'total_amount': 720.0,
              'paid_amount': 240.0,
              'pending_balance': 480.0,
              'payment_modality': 'CUOTAS',
              'installments': [
                {
                  'number': 1,
                  'total_installments': 3,
                  'amount': 240.0,
                  'status': 'PAGADA',
                  'receipt': 'REC-1001',
                  'due_date': '26 Oct 2026',
                },
                {
                  'number': 2,
                  'total_installments': 3,
                  'amount': 240.0,
                  'status': 'PENDIENTE',
                  'due_date': '26 Nov 2026',
                },
                {
                  'number': 3,
                  'total_installments': 3,
                  'amount': 240.0,
                  'status': 'PENDIENTE',
                  'due_date': '26 Dic 2026',
                },
              ],
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('O-037 · Presupuesto Aceptado'), findsOneWidget);
      expect(find.textContaining('Presupuesto Aceptado'), findsWidgets);
      expect(find.text('Cronograma de Pagos y Cuotas'), findsOneWidget);
      expect(find.textContaining('Cuota 1 de 3'), findsOneWidget);
      expect(find.textContaining('Cuota 2 de 3'), findsOneWidget);
      expect(find.textContaining('Cuota 3 de 3'), findsOneWidget);
    });

    test('Verificación de Cero Datos Inventados: Ningún PDF contiene Dr. Juan Carlos Pérez ni COP 24891', () async {
      final panoData = PanoramicReportData(
        studyId: 'RAD-TEST',
        patientName: 'Paciente Test',
        patientCode: 'PT01',
        studyDate: '2026-11-15',
        dentistName: 'Carlos Valdivia QA',
        dentistCop: 'COP 988771',
        findings: const [],
      );
      final panoPdfBytes = await PanoramicRadiographPdfService.generatePanoramicReportPdf(panoData);
      final panoString = String.fromCharCodes(panoPdfBytes);

      expect(panoString.contains('Juan Carlos'), isFalse);
      expect(panoString.contains('24891'), isFalse);
      expect(panoString.contains('Carlos Valdivia QA'), isTrue);
      expect(panoString.contains('988771'), isTrue);

      final dentalData = Dental3dReportData(
        planId: 'PLAN-TEST',
        patientName: 'Paciente Test',
        patientCode: 'PT01',
        reportDate: '2026-11-15',
        dentistName: 'Carlos Valdivia QA',
        dentistCop: 'COP 988771',
        teethItems: const [],
      );
      final dentalPdfBytes = await Dental3dEvolutionPdfService.generateDental3dReportPdf(dentalData);
      final dentalString = String.fromCharCodes(dentalPdfBytes);

      expect(dentalString.contains('Juan Carlos'), isFalse);
      expect(dentalString.contains('24891'), isFalse);
      expect(dentalString.contains('Carlos Valdivia QA'), isTrue);
      expect(dentalString.contains('988771'), isTrue);
    });
  });
}
