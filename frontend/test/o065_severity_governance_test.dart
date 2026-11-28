import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o009_add_treatment_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o011_treatment_plan_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o012_treatment_budget_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o064_add_treatment_condition_screen.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';
import 'package:frontend/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o065_findings_review_screen.dart';

class _GovMockRadiographRepository extends RadiographRepository {
  final Map<String, dynamic> analysisPayload;
  Map<String, dynamic>? savedReview;
  Map<String, dynamic>? lastReviewPayload;

  _GovMockRadiographRepository({
    required this.analysisPayload,
    this.savedReview,
  });

  @override
  Future<Map<String, dynamic>> getRadiographAnalysis(
    String radiographId, {
    String? analysisRunId,
  }) async =>
      analysisPayload;

  @override
  Future<Map<String, dynamic>> analyzeRadiograph(String radiographId) async =>
      analysisPayload;

  @override
  Future<Map<String, dynamic>?> getRadiographReview(String radiographId) async =>
      savedReview;

  @override
  Future<Map<String, dynamic>> reviewRadiographFindings(
    String radiographId,
    Map<String, dynamic> payload,
  ) async {
    lastReviewPayload = payload;
    savedReview = payload;
    return payload;
  }

  @override
  Future<Uint8List?> getRadiographImageBytes(String imageUrlOrId) async {
    return Uint8List.fromList([
      137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82,
      0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137,
      0, 0, 0, 10, 73, 68, 65, 84, 120, 156, 99, 0, 1, 0, 0, 5,
      0, 1, 13, 10, 45, 180, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
    ]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final blockedAnalysis = {
    'analysis_id': 'ana-blocked-01',
    'analysis_run_id': 'run-blocked-01',
    'contract_version': '2.0.0',
    'status': 'PARTIAL',
    'image_url': '/api/v1/media/radiographs/qa_sample.png',
    'image_metadata': {'width': 1600, 'height': 800, 'aspect_ratio': 2.0},
    'teeth': [
      {'fdi': '36', 'confidence': 0.92, 'box': [300, 400, 420, 620]},
    ],
    'caries_suspicions': [
      {
        'caries_id': 'c_blocked_36',
        'associated_fdi': '36',
        'confidence': 0.87,
        'box': [320, 430, 370, 490],
        'severity_assessment': {
          'status': 'BLOCKED_PROVENANCE',
          'classification_enabled': false,
          'predicted_severity': null,
          'clinical_use_blocked': true,
        },
      },
    ],
    'other_findings': <dynamic>[],
    'clinical_governance': {
      'severity_status': 'BLOCKED_PROVENANCE',
      'severity_classification_enabled': false,
      'clinical_certification': false,
    },
  };

  testWidgets('O-006 no autoadjudica D1 cuando EfficientNet-B0 esta bloqueado', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final repo = _GovMockRadiographRepository(analysisPayload: blockedAnalysis);
    await tester.pumpWidget(
      MaterialApp(
        home: O032AiPanoramicViewerScreen(
          radiographId: 'rad-blocked-01',
          patientId: 'pat-qa-01',
          patientName: 'Paciente QA',
          imageUrl: '/api/v1/media/radiographs/qa_sample.png',
          initialAnalysis: blockedAnalysis,
          repository: repo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Sin severidad IA · Por definir'), findsWidgets);
    expect(find.textContaining('D1 ·'), findsNothing);
    expect(find.text('D1'), findsNothing);
    expect(find.text('Severidad: D1'), findsNothing);
  });

  testWidgets('O-065 muestra Sin severidad IA · Por definir cuando IA esta bloqueada y no inventa D1', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        home: O065FindingsReviewScreen(
          radiographId: 'rad-blocked-01',
          patientId: 'pat-qa-01',
          patientName: 'Paciente QA',
          analysisData: blockedAnalysis,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Severidad IA: Sin severidad IA · Por definir'), findsOneWidget);
    expect(find.text('Severidad: Sin severidad IA · Por definir'), findsOneWidget);
    expect(find.text('Severidad: D1'), findsNothing);
    expect(find.textContaining('D1'), findsNothing);
  });

  testWidgets('O-065 diferencia claramente IA vs Manual odontologo vs Corregida por odontologo', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final dualAnalysis = {
      'caries_suspicions': [
        {
          'caries_id': 'c_manual',
          'associated_fdi': '36',
          'confidence': 0.85,
          'severity_assessment': {
            'status': 'BLOCKED_PROVENANCE',
            'classification_enabled': false,
            'predicted_severity': null,
          },
        },
        {
          'caries_id': 'c_corrected',
          'associated_fdi': '46',
          'confidence': 0.90,
          'severity_assessment': {
            'status': 'PREDICTED',
            'classification_enabled': true,
            'predicted_severity': 'D2',
          },
        },
      ],
    };

    await tester.pumpWidget(
      MaterialApp(
        home: O065FindingsReviewScreen(
          radiographId: 'rad-dual-01',
          patientId: 'pat-qa-01',
          patientName: 'Paciente QA',
          analysisData: dualAnalysis,
          reviewedActions: const {
            'c_manual': {'action': 'CONFIRMED', 'tooth_fdi': 36},
            'c_corrected': {'action': 'CORRECTED', 'tooth_fdi': 46},
          },
          manualSeverity: const {
            'c_manual': 'D2',
            'c_corrected': 'D3',
          },
          severityStatus: const {
            'c_manual': 'PROFESSIONAL_CONFIRMED',
            'c_corrected': 'PROFESSIONAL_CORRECTED',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Severidad IA: Sin severidad IA · Por definir'), findsOneWidget);
    expect(find.text('Severidad: D2 · Manual odontólogo'), findsOneWidget);
    expect(find.text('Severidad estimada IA: D2'), findsOneWidget);
    expect(find.text('Severidad: D3 · Corregida por odontólogo'), findsOneWidget);
  });

  testWidgets('O-009, O-011, O-012 y O-064 no autoadjudican D1 cuando severidad es nula', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final dio = Dio();
    const storage = FlutterSecureStorage();
    final budgetRepo = BudgetRepository(dio: dio, secureStorage: storage, isTest: true);
    final treatmentRepo = TreatmentRepository(dio: dio, secureStorage: storage);

    // 1. O-009 sin initialSeverity
    await tester.pumpWidget(
      MaterialApp(
        home: O009AddTreatmentScreen(
          patientId: 'pat-qa-01',
          patientName: 'Paciente QA',
          budgetRepository: budgetRepo,
          treatmentRepository: treatmentRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    Color chipBg(Key k) {
      final f = find.descendant(of: find.byKey(k), matching: find.byType(AnimatedContainer));
      final c = tester.widget<AnimatedContainer>(f);
      return (c.decoration as BoxDecoration).color!;
    }

    expect(chipBg(const Key('o009_sev_D1')), isNot(const Color(0xFF16A34A)));

    // 2. O-011 con hallazgo sin severidad
    await tester.pumpWidget(
      MaterialApp(
        home: O011TreatmentPlanScreen(
          patientId: 'pat-qa-01',
          patientName: 'Paciente QA',
          approvedFindings: const [
            {
              'id': 'f_ungraded',
              'tooth_fdi': 36,
              'procedure': 'Evaluación Clínica',
              'price': 90.0,
              'severity': null,
              'priority': 'Media',
            },
          ],
          budgetRepository: budgetRepo,
          treatmentRepository: treatmentRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sin severidad · Por definir'), findsOneWidget);
    expect(find.text('Severidad: D1'), findsNothing);

    // 3. O-012 sin severidad en metadata
    final budget = await budgetRepo.createBudget(
      patientId: 'pat-qa-01',
      title: 'Presupuesto sin D1 por defecto',
      items: [
        BudgetItemModel(
          id: 'item_ungraded',
          procedureName: 'Control Preventivo',
          toothNumber: 36,
          unitPrice: 90.0,
          subtotal: 90.0,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: O012TreatmentBudgetScreen(
          patientId: 'pat-qa-01',
          patientName: 'Paciente QA',
          budgetId: budget.id,
          budgetRepository: budgetRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sin severidad · Por definir'), findsOneWidget);
    expect(find.text('Severidad D1'), findsNothing);

    // 4. O-064 con hallazgo sin severidad
    await tester.pumpWidget(
      MaterialApp(
        home: O064AddTreatmentConditionScreen(
          patientId: 'pat-qa-01',
          patientName: 'Paciente QA',
          availableFindings: const [
            {
              'id': 'f_ungraded',
              'tooth_fdi': 36,
              'procedure': 'Evaluación Clínica',
              'severity': null,
              'priority': 'Media',
            },
          ],
          budgetRepository: budgetRepo,
          treatmentRepository: treatmentRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sin severidad · Por definir'), findsOneWidget);
    expect(find.text('Severidad: D1'), findsNothing);
  });

  testWidgets('Editar severidad manual D3 en O-009 permite confirmar O-068 y persistir sin autoadjudicar AI', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final repo = _GovMockRadiographRepository(analysisPayload: blockedAnalysis);
    const storage = FlutterSecureStorage();
    final budgetRepo = BudgetRepository(dio: Dio(), secureStorage: storage, isTest: true);
    final treatmentRepo = TreatmentRepository(dio: Dio(), secureStorage: storage);

    await tester.pumpWidget(
      MaterialApp(
        home: O032AiPanoramicViewerScreen(
          radiographId: 'rad-corr-01',
          patientId: 'pat-qa-01',
          patientName: 'Paciente QA',
          imageUrl: '/api/v1/media/radiographs/qa_sample.png',
          repository: repo,
          treatmentRepository: treatmentRepo,
          budgetRepository: budgetRepo,
          initialAnalysis: blockedAnalysis,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Abrir O-009 desde el lápiz de ANOTACIÓN 01, asociar procedimiento y elegir D3 manual
    final editBtn = find.byIcon(Icons.edit_outlined).first;
    await tester.ensureVisible(editBtn);
    await tester.tap(editBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('o009_search_catalog_field')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resina Compuesta').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('o009_sev_D3')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('add_to_budget_btn')));
    await tester.tap(find.byKey(const Key('add_to_budget_btn')));
    await tester.pumpAndSettle();

    // Volver a O-006 y pulsar Aprobar Hallazgos y Generar Plan -> O-068 muestra 1 confirmado (CORRECTED)
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save_review_btn')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Hallazgos confirmados: 1'), findsOneWidget);
    await tester.tap(find.byKey(const Key('approve_validation_btn')));
    await tester.pumpAndSettle();

    final savedList = repo.lastReviewPayload?['reviewed_findings'] as List<dynamic>?;
    expect(savedList, isNotNull);
    expect(savedList!.length, 1);
    expect(savedList.first['caries_id'], 'c_blocked_36');
    expect(savedList.first['action'], 'CORRECTED');
    expect(savedList.first['severity'], 'D3');
    expect(savedList.first['ai_severity'], isNull);
    expect(savedList.first['severity_status'], 'PROFESSIONAL_CONFIRMED');
    expect(savedList.first['severity_source'], 'ODONTOLOGO');
  });

  testWidgets('Estados ERROR, FAILED, PROCESSING, UNAVAILABLE, NOT_RUN y BLOCKED_PROVENANCE nunca autoadjudican D1', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    for (final st in [
      'BLOCKED_PROVENANCE',
      'NOT_RUN',
      'UNAVAILABLE',
      'FAILED',
      'ERROR',
      'PROCESSING',
    ]) {
      final statusAnalysis = {
        'analysis_id': 'ana-$st',
        'analysis_run_id': 'run-$st',
        'contract_version': '2.0.0',
        'status': 'PARTIAL',
        'image_url': '/api/v1/media/radiographs/qa_sample.png',
        'image_metadata': {'width': 1600, 'height': 800, 'aspect_ratio': 2.0},
        'teeth': [
          {'fdi': '36', 'confidence': 0.92, 'box': [300, 400, 420, 620]},
        ],
        'caries_suspicions': [
          {
            'caries_id': 'c_$st',
            'associated_fdi': '36',
            'confidence': 0.87,
            'box': [320, 430, 370, 490],
            'severity_assessment': {
              'status': st,
              'classification_enabled': false,
              'predicted_severity': null,
              'clinical_use_blocked': true,
            },
          },
        ],
        'other_findings': <dynamic>[],
      };
      final repo = _GovMockRadiographRepository(analysisPayload: statusAnalysis);
      const storage = FlutterSecureStorage();
      await tester.pumpWidget(
        MaterialApp(
          home: O032AiPanoramicViewerScreen(
            radiographId: 'rad-$st',
            patientId: 'pat-qa-01',
            patientName: 'Paciente QA',
            imageUrl: '/api/v1/media/radiographs/qa_sample.png',
            repository: repo,
            treatmentRepository: TreatmentRepository(dio: Dio(), secureStorage: storage),
            budgetRepository: BudgetRepository(dio: Dio(), secureStorage: storage, isTest: true),
            initialAnalysis: statusAnalysis,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Sin severidad IA · Por definir'), findsWidgets);
      expect(find.textContaining('D1 · IA'), findsNothing);
      expect(find.text('Severidad: D1'), findsNothing);
    }
  });
}
