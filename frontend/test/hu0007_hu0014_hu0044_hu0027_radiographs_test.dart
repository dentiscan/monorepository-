import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/radiographs/presentation/screens/o030_upload_radiograph_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o031_radiographs_gallery_screen.dart';

void main() {
  group('HU0014, HU0007, HU0044 — Carga, Validación, Anonimización y Asociación (O-030)', () {
    testWidgets('HU0044 CA1, CA2: Muestra paciente preseleccionado y permite cambiarlo', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: O030UploadRadiographScreen(
            patientId: 'patient-test-uuid',
            patientName: 'Ana Valdivia',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // CA1: Paciente asociado automáticamente
      expect(find.text('Ana Valdivia'), findsOneWidget);
      expect(find.text('Cambiar'), findsOneWidget);

      // CA2: Cambiar paciente
      await tester.tap(find.text('Cambiar'));
      await tester.pumpAndSettle();

      expect(find.text('Seleccionar Paciente'), findsOneWidget);
      expect(find.text('Lucía Mendoza'), findsOneWidget);

      await tester.tap(find.text('Lucía Mendoza'));
      await tester.pumpAndSettle();

      expect(find.text('Lucía Mendoza'), findsOneWidget);
    });

    testWidgets('HU0014 CA2: Rechaza formato incompatible y muestra mensaje claro', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: O030UploadRadiographScreen(
            patientId: 'patient-test-uuid',
            patientName: 'Ana Valdivia',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Probar formato no compatible (.pdf)
      await tester.tap(find.text('Probar archivo no compatible (.pdf)'));
      await tester.pumpAndSettle();

      expect(
        find.text('Formato no compatible. Solo se admiten archivos de imagen radiográfica (DICOM, JPG, PNG).'),
        findsOneWidget,
      );
    });

    testWidgets('HU0014 CA1, CA4 & HU0007: Carga archivo válido, muestra previsualización y badge de anonimización', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: O030UploadRadiographScreen(
            patientId: 'patient-test-uuid',
            patientName: 'Ana Valdivia',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Seleccionar imagen válida
      await tester.tap(find.text('Seleccionar Imagen JPG'));
      await tester.pumpAndSettle();

      // CA4: Previsualización de la placa
      expect(find.text('Previsualización de la Placa'), findsOneWidget);
      expect(find.text('panoramica_clinica.jpg'), findsOneWidget);

      // HU0007: Badge de anonimización activa
      expect(
        find.textContaining('Anonimización activa (HU0007)'),
        findsOneWidget,
      );
    });
  });

  group('HU0027 — Historial y Galería Radiográfica (O-031)', () {
    testWidgets('HU0027 CA1, CA3, CA4: Muestra grilla histórica, filtro por año y placas sin análisis IA', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: O031RadiographsGalleryScreen(
            patientId: 'patient-test-uuid',
            patientName: 'Ana Valdivia',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // CA1: Grilla de radiografías previas
      expect(find.text('Galería: Ana Valdivia'), findsOneWidget);
      expect(find.text('panoramica_2026.jpg'), findsOneWidget);
      expect(find.text('panoramica_2025.png'), findsOneWidget);

      // CA3: Filtro temporal por año
      expect(find.text('Filtrar por Año:'), findsOneWidget);

      // CA4: Placas etiquetadas como sin análisis IA
      expect(find.text('Sin IA'), findsWidgets);
    });

    testWidgets('HU0027 CA2: Tocar una radiografía abre visor interactivo con zoom', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: O031RadiographsGalleryScreen(
            patientId: 'patient-test-uuid',
            patientName: 'Ana Valdivia',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Clic en la primera radiografía para abrir visor
      await tester.tap(find.text('panoramica_2026.jpg'));
      await tester.pumpAndSettle();

      // CA2: Visor interactivo y zoom
      expect(find.text('Visor Radiográfico de Alta Definición'), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.textContaining('Zoom interactivo habilitado'), findsOneWidget);
    });
  });
}
