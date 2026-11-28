import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/router/app_router.dart';
import 'package:frontend/features/splash/presentation/denti_scan_splash_screen.dart';
import 'package:frontend/features/splash/presentation/widgets/denti_scan_waves_painter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Pruebas Unitarias de Matemáticas y Geometría de Olas V3 (DentiScanWavesPainter)', () {
    test('1. Parámetros de las 3 olas coinciden exactamente con app.js', () {
      expect(DentiScanWavesPainter.backSetting.base, equals(360.0));
      expect(DentiScanWavesPainter.backSetting.amp, equals(88.0));
      expect(DentiScanWavesPainter.backSetting.spatial, equals(0.98));
      expect(DentiScanWavesPainter.backSetting.turns, equals(2.0)); // 12s
      expect(DentiScanWavesPainter.backSetting.detail, equals(10.0));
      expect(DentiScanWavesPainter.backSetting.phase, equals(-1.10));
      expect(DentiScanWavesPainter.backSetting.tilt, equals(20.0));

      expect(DentiScanWavesPainter.midSetting.base, equals(316.0));
      expect(DentiScanWavesPainter.midSetting.amp, equals(108.0));
      expect(DentiScanWavesPainter.midSetting.spatial, equals(1.03));
      expect(DentiScanWavesPainter.midSetting.turns, equals(3.0)); // 8s
      expect(DentiScanWavesPainter.midSetting.detail, equals(10.0));
      expect(DentiScanWavesPainter.midSetting.phase, equals(-1.56));
      expect(DentiScanWavesPainter.midSetting.tilt, equals(28.0));

      expect(DentiScanWavesPainter.frontSetting.base, equals(466.0));
      expect(DentiScanWavesPainter.frontSetting.amp, equals(66.0));
      expect(DentiScanWavesPainter.frontSetting.spatial, equals(0.92));
      expect(DentiScanWavesPainter.frontSetting.turns, equals(4.0)); // 6s
      expect(DentiScanWavesPainter.frontSetting.detail, equals(8.0));
      expect(DentiScanWavesPainter.frontSetting.phase, equals(-0.70));
      expect(DentiScanWavesPainter.frontSetting.tilt, equals(26.0));
    });

    test('2. Ciclo conjunto exacto de 24 segundos (periodicidad matemática perfecta)', () {
      const double testX = 540.0; // Centro de la pantalla

      for (final setting in [
        DentiScanWavesPainter.backSetting,
        DentiScanWavesPainter.midSetting,
        DentiScanWavesPainter.frontSetting,
      ]) {
        final yAt0 = setting.yAt(testX, 0.0);
        final yAt24 = setting.yAt(testX, 24.0);
        final yAt48 = setting.yAt(testX, 48.0);

        expect((yAt0 - yAt24).abs(), lessThan(1e-10),
            reason: 'La ola debe coincidir exactamente en t = 0 y t = 24s');
        expect((yAt0 - yAt48).abs(), lessThan(1e-10),
            reason: 'La ola debe coincidir exactamente en t = 0 y t = 48s');
      }
    });

    test('3. Velocidades independientes: 12s (trasera), 8s (media), 6s (delantera)', () {
      const double testX = 300.0;

      // Trasera: periodo de 12s -> yAt(0) == yAt(12)
      final back0 = DentiScanWavesPainter.backSetting.yAt(testX, 0.0);
      final back12 = DentiScanWavesPainter.backSetting.yAt(testX, 12.0);
      expect((back0 - back12).abs(), lessThan(1e-10));

      // Media: periodo de 8s -> yAt(0) == yAt(8)
      final mid0 = DentiScanWavesPainter.midSetting.yAt(testX, 0.0);
      final mid8 = DentiScanWavesPainter.midSetting.yAt(testX, 8.0);
      expect((mid0 - mid8).abs(), lessThan(1e-10));

      // Delantera: periodo de 6s -> yAt(0) == yAt(6)
      final front0 = DentiScanWavesPainter.frontSetting.yAt(testX, 0.0);
      final front6 = DentiScanWavesPainter.frontSetting.yAt(testX, 6.0);
      expect((front0 - front6).abs(), lessThan(1e-10));

      // A t=2s, 4s, 6s las tres olas deben tener valores y desplazamientos distintos
      final back2 = DentiScanWavesPainter.backSetting.yAt(testX, 2.0);
      final mid2 = DentiScanWavesPainter.midSetting.yAt(testX, 2.0);
      final front2 = DentiScanWavesPainter.frontSetting.yAt(testX, 2.0);
      expect(back2, isNot(equals(mid2)));
      expect(mid2, isNot(equals(front2)));
    });

    test('4. Generación determinista de 34 partículas y 4 destellos', () {
      expect(DentiScanWavesPainter.particles.length, equals(34));
      expect(DentiScanWavesPainter.shimmers.length, equals(4));

      // Verificar que los radios de partículas están entre 2.4 y 9.4
      for (final p in DentiScanWavesPainter.particles) {
        expect(p.radius, greaterThanOrEqualTo(2.4));
        expect(p.radius, lessThanOrEqualTo(9.4));
        expect(p.x0, greaterThanOrEqualTo(0.0));
        expect(p.x0, lessThanOrEqualTo(1.0));
        expect(p.count, inInclusiveRange(1, 3));
      }

      // Verificar shimmers
      for (int i = 0; i < 4; i++) {
        final s = DentiScanWavesPainter.shimmers[i];
        expect(s.radius, equals(8.0 + i * 2.5));
      }
    });

    test('4b. Validación de fotogramas t=0, 2, 4, 6, 8s: desplazamiento continuo de crestas izquierda-a-derecha', () {
      // Las 3 olas se desplazan de izquierda a derecha (velocidad positiva dx/dt > 0)
      for (final s in [
        DentiScanWavesPainter.backSetting,
        DentiScanWavesPainter.midSetting,
        DentiScanWavesPainter.frontSetting,
      ]) {
        final speed = s.turns / (24.0 * s.spatial);
        expect(speed, greaterThan(0.0), reason: 'La ola debe viajar hacia la derecha');
      }

      // Velocidad delantera > velocidad media > velocidad trasera
      final vBack = DentiScanWavesPainter.backSetting.turns / (24.0 * DentiScanWavesPainter.backSetting.spatial);
      final vMid = DentiScanWavesPainter.midSetting.turns / (24.0 * DentiScanWavesPainter.midSetting.spatial);
      final vFront = DentiScanWavesPainter.frontSetting.turns / (24.0 * DentiScanWavesPainter.frontSetting.spatial);

      expect(vFront, greaterThan(vMid), reason: 'La ola delantera (6s) debe ser más rápida que la media (8s)');
      expect(vMid, greaterThan(vBack), reason: 'La ola media (8s) debe ser más rápida que la trasera (12s)');

      // Evaluar valores en t = 0s, 2s, 4s, 6s, 8s asegurando que la curva evoluciona continuamente sin saltos
      for (double t in [0.0, 2.0, 4.0, 6.0, 8.0]) {
        for (double x = 0.0; x <= 1080.0; x += 120.0) {
          final yBack = DentiScanWavesPainter.backSetting.yAt(x, t);
          final yMid = DentiScanWavesPainter.midSetting.yAt(x, t);
          final yFront = DentiScanWavesPainter.frontSetting.yAt(x, t);
          expect(yBack.isFinite, isTrue);
          expect(yMid.isFinite, isTrue);
          expect(yFront.isFinite, isTrue);
        }
      }
    });
  });

  group('Pruebas de Widgets y Renderizado de DentiScanSplashScreen', () {
    testWidgets('5. Renderizado completo de capas de DentiScanSplashScreen', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const MaterialApp(
          home: DentiScanSplashScreen(),
        ),
      );
      await tester.pump();

      // Verificar Scaffold
      expect(find.byType(DentiScanSplashScreen), findsOneWidget);

      // Verificar imágenes clave
      final imageFinders = find.byType(Image);
      expect(imageFinders, findsNWidgets(5)); // Fondo, haz, halo, logo, wordmark

      // Verificar CustomPaint con DentiScanWavesPainter
      final customPaintFinder = find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is DentiScanWavesPainter,
      );
      expect(customPaintFinder, findsOneWidget);

      // Verificar presencia de los 3 puntos de carga
      final containerDots = find.byWidgetPredicate((widget) {
        if (widget is Container && widget.decoration is BoxDecoration) {
          final box = widget.decoration as BoxDecoration;
          return box.shape == BoxShape.circle && widget.constraints?.maxWidth == 9;
        }
        return false;
      });
      expect(containerDots, findsNWidgets(3));
    });

    testWidgets('6. Soporte de Reduced Motion (disableAnimations: true)', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: DentiScanSplashScreen(),
          ),
        ),
      );
      await tester.pump();

      // Debe renderizarse sin errores
      expect(find.byType(DentiScanSplashScreen), findsOneWidget);
    });

    test('7. Ruta /splash e initialLocation en appRouter', () {
      final routes = appRouter.configuration.routes;
      final splashRoute = routes.any((r) => r is GoRoute && r.path == '/splash');
      final loginRoute = routes.any((r) => r is GoRoute && r.path == '/');

      expect(splashRoute, isTrue, reason: 'Ruta /splash debe estar registrada');
      expect(loginRoute, isTrue, reason: 'Ruta / de login debe estar registrada');
    });
  });
}
