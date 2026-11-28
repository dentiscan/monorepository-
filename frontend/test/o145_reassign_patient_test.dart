import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';
import 'package:frontend/features/radiographs/presentation/screens/o030_upload_radiograph_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o145_reassign_patient_screen.dart';

class MockPatientsRepo extends PatientsRepository {
  List<Map<String, dynamic>> mockList;
  String? lastSearchQuery;

  MockPatientsRepo({List<Map<String, dynamic>>? list})
      : mockList = list ?? [
          {
            'id': 'pat-101',
            'first_name': 'Ana',
            'last_name': 'Torres',
            'name': 'Ana Torres',
            'dni': '71234567',
            'priority': 'ALTA',
            'treatment_status': 'EN_TRATAMIENTO',
          },
          {
            'id': 'pat-102',
            'first_name': 'Carlos',
            'last_name': 'Gomez',
            'name': 'Carlos Gomez',
            'dni': '42345678',
            'priority': 'MEDIA',
            'treatment_status': 'EN_EVALUACION',
          },
          {
            'id': 'pat-103',
            'first_name': 'Elena',
            'last_name': 'Rivas',
            'name': 'Elena Rivas',
            'dni': '10987654',
            'priority': 'BAJA',
            'treatment_status': 'ALTA_CLINICA',
          },
        ];

  @override
  Future<List<Map<String, dynamic>>> getPatientsDirectory({
    String? search,
    String? priority,
    String? treatmentStatus,
    String? paymentStatus,
    String? orderBy,
  }) async {
    lastSearchQuery = search;
    if (search != null && search.trim().isNotEmpty) {
      final q = search.trim().toLowerCase();
      return mockList.where((p) {
        final fn = (p['first_name'] ?? '').toString().toLowerCase();
        final ln = (p['last_name'] ?? '').toString().toLowerCase();
        final dni = (p['dni'] ?? '').toString().toLowerCase();
        return fn.contains(q) || ln.contains(q) || dni.contains(q);
      }).toList();
    }
    return mockList;
  }
}

class MockRadiographRepo extends RadiographRepository {
  String? lastReassignedRadId;
  String? lastReassignedNewPatientId;
  bool reassignSuccess = true;

  @override
  Future<Map<String, dynamic>> reassignRadiograph({
    required String radiographId,
    required String newPatientId,
  }) async {
    if (!reassignSuccess) {
      throw Exception('Paciente no pertenece a esta clínica.');
    }
    lastReassignedRadId = radiographId;
    lastReassignedNewPatientId = newPatientId;
    return {
      'id': radiographId,
      'patient_id': newPatientId,
      'reassigned': true,
    };
  }

  @override
  Future<Map<String, dynamic>> uploadRadiograph({
    required String patientId,
    required String filename,
    required List<int> fileBytes,
    String? notes,
  }) async {
    return {
      'id': 'rad-new-999',
      'patient_id': patientId,
      'original_filename': filename,
      'is_anonymized': true,
    };
  }
}

void main() {
  group('HU0044 / O-145: Reasignación y Selección de Paciente (Node 1984:53170)', () {
    testWidgets('01. Renderiza O-145 y muestra lista de pacientes de la clínica', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final mockPatients = MockPatientsRepo();

      await tester.pumpWidget(
        MaterialApp(
          home: O145ReassignPatientScreen(
            currentPatientId: 'pat-101',
            currentPatientName: 'Ana Torres',
            patientsRepository: mockPatients,
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Seleccionar Paciente'), findsOneWidget);
      expect(find.text('O-145 • Reasignar Radiografía Panorámica'), findsOneWidget);
      expect(find.byKey(const Key('o145_search_field')), findsOneWidget);
      expect(find.text('Ana Torres'), findsOneWidget);
      expect(find.text('Carlos Gomez'), findsOneWidget);
      expect(find.text('Elena Rivas'), findsOneWidget);
      expect(find.text('DNI: 71234567'), findsOneWidget);
      expect(find.text('ALTA'), findsOneWidget);
    });

    testWidgets('02. Filtra pacientes en tiempo real al escribir en el buscador', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final mockPatients = MockPatientsRepo();

      await tester.pumpWidget(
        MaterialApp(
          home: O145ReassignPatientScreen(
            currentPatientId: 'pat-101',
            currentPatientName: 'Ana Torres',
            patientsRepository: mockPatients,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Buscar "Carlos"
      await tester.enterText(find.byKey(const Key('o145_search_field')), 'Carlos');
      await tester.pumpAndSettle();

      expect(find.text('Carlos Gomez'), findsOneWidget);
      expect(find.text('Ana Torres'), findsNothing);
      expect(find.text('Elena Rivas'), findsNothing);
    });

    testWidgets('03. Permite seleccionar otro paciente y confirmar la selección previa a la carga', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final mockPatients = MockPatientsRepo();
      Map<String, dynamic>? selectedResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () async {
                  selectedResult = await Navigator.of(context).push<Map<String, dynamic>>(
                    MaterialPageRoute(
                      builder: (_) => O145ReassignPatientScreen(
                        currentPatientId: 'pat-101',
                        currentPatientName: 'Ana Torres',
                        patientsRepository: mockPatients,
                      ),
                    ),
                  );
                },
                child: const Text('Open O-145'),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Open O-145'));
      await tester.pumpAndSettle();

      // Seleccionar a Elena Rivas
      await tester.tap(find.byKey(const Key('o145_patient_tile_pat-103')));
      await tester.pumpAndSettle();

      // Confirmar selección
      await tester.tap(find.byKey(const Key('o145_confirm_button')));
      await tester.pumpAndSettle();

      expect(selectedResult, isNotNull);
      expect(selectedResult!['id'], 'pat-103');
      expect(selectedResult!['name'], 'Elena Rivas');
    });

    testWidgets('04. Reasigna una radiografía existente en el backend cuando se provee radiographId', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final mockPatients = MockPatientsRepo();
      final mockRadRepo = MockRadiographRepo();

      await tester.pumpWidget(
        MaterialApp(
          home: O145ReassignPatientScreen(
            currentPatientId: 'pat-101',
            currentPatientName: 'Ana Torres',
            radiographId: 'rad-existente-001',
            patientsRepository: mockPatients,
            radiographRepository: mockRadRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Seleccionar Carlos Gomez
      await tester.tap(find.byKey(const Key('o145_patient_tile_pat-102')));
      await tester.pumpAndSettle();

      // Confirmar Reasignación
      await tester.tap(find.byKey(const Key('o145_confirm_button')));
      await tester.pumpAndSettle();

      expect(mockRadRepo.lastReassignedRadId, 'rad-existente-001');
      expect(mockRadRepo.lastReassignedNewPatientId, 'pat-102');
    });

    testWidgets('05. Integración O-030 con O-145: Botón Cambiar abre O-145 y actualiza paciente asociado', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final mockPatients = MockPatientsRepo();
      final mockRadRepo = MockRadiographRepo();

      await tester.pumpWidget(
        MaterialApp(
          home: O030UploadRadiographScreen(
            patientId: 'pat-101',
            patientName: 'Ana Torres',
            repository: mockRadRepo,
            patientsRepository: mockPatients,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ana Torres'), findsOneWidget);

      // Presionar botón "Cambiar"
      await tester.tap(find.text('Cambiar'));
      await tester.pumpAndSettle();

      // Verifica que abrió O-145
      expect(find.text('O-145 • Reasignar Radiografía Panorámica'), findsOneWidget);

      // Seleccionar a Elena Rivas en O-145
      await tester.tap(find.byKey(const Key('o145_patient_tile_pat-103')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('o145_confirm_button')));
      await tester.pumpAndSettle();

      // Verifica que O-030 se actualizó con Elena Rivas
      expect(find.text('Elena Rivas'), findsOneWidget);
    });

    testWidgets('06. Muestra estado vacío cuando la búsqueda no coincide con ningún paciente', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final mockPatients = MockPatientsRepo();

      await tester.pumpWidget(
        MaterialApp(
          home: O145ReassignPatientScreen(
            currentPatientId: 'pat-101',
            patientsRepository: mockPatients,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('o145_search_field')), 'NombreInexistente999');
      await tester.pumpAndSettle();

      expect(find.text('No se encontraron pacientes en la clínica.'), findsOneWidget);
    });
  });
}

