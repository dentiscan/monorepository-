import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';

class _MockIntraoralRepo extends Fake implements IntraoralRepository {
  @override
  bool get isTest => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final mockRepo = _MockIntraoralRepo();

  group('A. Organización y Existencia de Assets de Guía Intraoral', () {
    test('1. Los tres archivos de referencia JPG existen en frontend/assets/images/intraoral_guides/', () {
      final frontal = File('assets/images/intraoral_guides/guia_frontal.jpg');
      final superior = File('assets/images/intraoral_guides/guia_arcada_superior.jpg');
      final inferior = File('assets/images/intraoral_guides/guia_arcada_inferior.jpg');

      expect(frontal.existsSync(), isTrue, reason: 'guia_frontal.jpg debe existir');
      expect(superior.existsSync(), isTrue, reason: 'guia_arcada_superior.jpg debe existir');
      expect(inferior.existsSync(), isTrue, reason: 'guia_arcada_inferior.jpg debe existir');

      expect(frontal.lengthSync(), greaterThan(50000));
      expect(superior.lengthSync(), greaterThan(50000));
      expect(inferior.lengthSync(), greaterThan(50000));
    });

    test('2. No deben quedar archivos JPG/JPEG sueltos en la raíz de frontend/', () {
      final dir = Directory('.');
      final rootJpegs = dir.listSync().whereType<File>().where((f) {
        final name = f.uri.pathSegments.last.toLowerCase();
        return name.contains('foto capturada') || (name.endsWith('.jpg') || name.endsWith('.jpeg'));
      }).toList();

      expect(rootJpegs, isEmpty, reason: 'No deben existir fotos sueltas en la raíz');
    });

    test('3. Constante centralizada intraoralGuideImages contiene los tres mapeos exactos', () {
      expect(
        P005FrontalCaptureScreen.intraoralGuideImages['frontal'],
        'assets/images/intraoral_guides/guia_frontal.jpg',
      );
      expect(
        P005FrontalCaptureScreen.intraoralGuideImages['superior'],
        'assets/images/intraoral_guides/guia_arcada_superior.jpg',
      );
      expect(
        P005FrontalCaptureScreen.intraoralGuideImages['inferior'],
        'assets/images/intraoral_guides/guia_arcada_inferior.jpg',
      );
    });
  });

  group('B. Paso 1 (Frontal): Guía con Fotografía Real y Ampliación Interactiva', () {
    testWidgets('1. Abre Guía Frontal con guia_frontal.jpg, título y explicación exacta', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-guide-test',
            initialStep: 1,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar encabezado de paso para abrir guía
      await tester.tap(find.byKey(const Key('p005_step_header')));
      await tester.pumpAndSettle();

      expect(find.text('Cómo tomar la fotografía frontal'), findsOneWidget);
      expect(find.text('Referencia para fotografía frontal'), findsOneWidget);
      expect(
        find.textContaining('Coloca los dientes anteriores en mordida habitual, como se muestra en la imagen.'),
        findsOneWidget,
      );

      // La imagen de guía debe estar presente
      expect(find.byKey(const Key('p005_guide_photo_frontal')), findsOneWidget);
      expect(find.text('Toca para ampliar'), findsOneWidget);

      // Tocar para ampliar la fotografía
      await tester.tap(find.byKey(const Key('p005_guide_photo_frontal')));
      await tester.pumpAndSettle();

      // Debe abrir el diálogo ampliado con InteractiveViewer
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.byKey(const Key('p005_enlarged_reset_btn')), findsOneWidget);
      expect(find.byKey(const Key('p005_enlarged_close_btn')), findsOneWidget);
      expect(find.text('Pellizca con dos dedos para ampliar y arrastra para mover'), findsOneWidget);

      // Probar restablecer zoom
      await tester.tap(find.byKey(const Key('p005_enlarged_reset_btn')));
      await tester.pumpAndSettle();

      // Cerrar diálogo ampliado
      await tester.tap(find.byKey(const Key('p005_enlarged_close_btn')));
      await tester.pumpAndSettle();

      // La guía sigue abierta
      expect(find.text('Cómo tomar la fotografía frontal'), findsOneWidget);

      // Pulsar botón Entendido
      await tester.tap(find.byKey(const Key('p005_guide_dismiss_button')));
      await tester.pumpAndSettle();

      // Guía cerrada, pantalla de captura activa
      expect(find.text('Cómo tomar la fotografía frontal'), findsNothing);
    });
  });

  group('C. Paso 2 (Arcada Superior): Guía con Fotografía Real y Ampliación Interactiva', () {
    testWidgets('1. Abre Guía Superior con guia_arcada_superior.jpg y contenido específico', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-guide-test',
            initialStep: 2,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar botón info
      await tester.tap(find.byKey(const Key('p005_info_button')));
      await tester.pumpAndSettle();

      expect(find.text('Cómo tomar la fotografía de la arcada superior'), findsOneWidget);
      expect(find.text('Referencia para arcada superior'), findsOneWidget);
      expect(
        find.textContaining('Abre la boca e inclina la cabeza hacia atrás para mostrar los dientes superiores, siguiendo el ejemplo.'),
        findsOneWidget,
      );

      // Imagen de arcada superior
      expect(find.byKey(const Key('p005_guide_photo_superior')), findsOneWidget);

      // Tocar para ampliar
      await tester.tap(find.byKey(const Key('p005_guide_photo_superior')));
      await tester.pumpAndSettle();

      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.byKey(const Key('p005_enlarged_close_btn')), findsOneWidget);

      // Cerrar ampliación
      await tester.tap(find.byKey(const Key('p005_enlarged_close_btn')));
      await tester.pumpAndSettle();

      // Cerrar guía
      await tester.tap(find.byKey(const Key('p005_guide_dismiss_button')));
      await tester.pumpAndSettle();
    });
  });

  group('D. Paso 3 (Arcada Inferior): Guía con Fotografía Real y Ampliación Interactiva', () {
    testWidgets('1. Abre Guía Inferior con guia_arcada_inferior.jpg y contenido específico', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-guide-test',
            initialStep: 3,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar botón info
      await tester.tap(find.byKey(const Key('p005_info_button')));
      await tester.pumpAndSettle();

      expect(find.text('Cómo tomar la fotografía de la arcada inferior'), findsOneWidget);
      expect(find.text('Referencia para arcada inferior'), findsOneWidget);
      expect(
        find.textContaining('Abre la boca y orienta la cámara para mostrar claramente los dientes inferiores, siguiendo el ejemplo.'),
        findsOneWidget,
      );

      // Imagen de arcada inferior
      expect(find.byKey(const Key('p005_guide_photo_inferior')), findsOneWidget);

      // Tocar para ampliar
      await tester.tap(find.byKey(const Key('p005_guide_photo_inferior')));
      await tester.pumpAndSettle();

      expect(find.byType(InteractiveViewer), findsOneWidget);

      // Cerrar ampliación y guía
      await tester.tap(find.byKey(const Key('p005_enlarged_close_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('p005_guide_dismiss_button')));
      await tester.pumpAndSettle();
    });
  });
}
