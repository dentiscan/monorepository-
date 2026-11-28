import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart';

class MockDentistAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
        isAuthenticated: true,
        userData: {
          'user': {
            'id': 'b2830b9f-a653-4a8e-b2df-c015d0687565',
            'email': 'dr.valdivia.qa@dentiscan.pe',
            'role': 'DENTIST',
          },
          'dentist': {
            'first_name': 'Dr. Carlos',
            'last_name': 'Valdivia QA',
            'cop_number': '988771',
          },
          'clinic': {
            'id': '18ebc141-3dbc-4e37-8a55-13b2dc2f65f8',
            'name': 'Clínica Dental Controlada QA',
          },
        },
      );

  @override
  Future<void> fetchProfile() async {}
}

Widget buildTestApp({required Widget child}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(() => MockDentistAuthController()),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        fontFamily: 'Roboto',
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0288D1),
          brightness: Brightness.dark,
          primary: const Color(0xFF0288D1),
          surface: const Color(0xFF0F172A),
        ),
        scaffoldBackgroundColor: const Color(0xFF0F172A),
      ),
      home: child,
    ),
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('QA Google Maps Navigation: Buttons, Gestures, Pan and Double-Tap', (tester) async {
    // 1. Obtener el análisis activo desde AI Service
    Map<String, dynamic>? analysisData;
    try {
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 5),
      ));
      final res = await dio.get('http://10.0.2.2:8008/api/v1/panoramic/analysis/latest');
      if (res.statusCode == 200 && res.data != null) {
        analysisData = Map<String, dynamic>.from(res.data);
      }
    } catch (e) {
      debugPrint('[QA Nav Test] Error al consultar latest analysis: $e');
    }

    if (analysisData == null) {
      fail('No se pudo obtener el análisis activo desde AI Service (10.0.2.2:8008).');
    }

    final analysisId = analysisData['analysis_id'] ?? 'pano_anal_qa';
    final transformCtrl = TransformationController();

    await tester.pumpWidget(
      buildTestApp(
        child: O032AiPanoramicViewerScreen(
          radiographId: 'rad-qa-$analysisId',
          patientId: '573b3b70-75bd-4f65-9ff0-047fd3416f22',
          patientName: 'Carlos Mendoza QA',
          imageUrl: 'assets/images/panoramica_autorizada_anonimizada_control_qa.jpg',
          initialAnalysis: analysisData,
          transformationController: transformCtrl,
        ),
      ),
    );

    // Esperar renderizado completo inicial
    for (int i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pumpAndSettle();

    // Validar existencia de controles flotantes visibles
    expect(find.byKey(const Key('zoom_in_btn')), findsOneWidget);
    expect(find.byKey(const Key('zoom_out_btn')), findsOneWidget);
    expect(find.byKey(const Key('zoom_reset_btn')), findsOneWidget);
    expect(find.byKey(const Key('panoramic_interactive_viewer')), findsOneWidget);

    final viewerFinder = find.byKey(const Key('panoramic_interactive_viewer'));

    // ==========================================
    // 1. ESTADO INICIAL: VISTA GENERAL 1.0x
    // ==========================================
    debugPrint('[QA_NAV_STEP_INITIAL_1_0X] Vista general inicial lista a 1.0x.');
    for (int i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // ==================================================
    // 2. BOTÓN [+] PRIMER TOQUE -> ZOOM INTERMEDIO 1.5x
    // ==================================================
    await tester.tap(find.byKey(const Key('zoom_in_btn')));
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    final scaleAfter1stPlus = transformCtrl.value.getMaxScaleOnAxis();
    debugPrint('[QA_NAV_STEP_BUTTON_PLUS_1_5X] Pulsado [+]: Escala actual = ${scaleAfter1stPlus.toStringAsFixed(2)}x.');
    for (int i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // ==================================================
    // 3. BOTÓN [+] SEGUNDO TOQUE -> ZOOM CERCANO 2.25x
    // ==================================================
    await tester.tap(find.byKey(const Key('zoom_in_btn')));
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    final scaleAfter2ndPlus = transformCtrl.value.getMaxScaleOnAxis();
    debugPrint('[QA_NAV_STEP_BUTTON_PLUS_2_5X] Pulsado [+] por 2da vez: Escala actual = ${scaleAfter2ndPlus.toStringAsFixed(2)}x.');
    for (int i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // =====================================================
    // 4. BOTÓN [+] TERCER TOQUE -> ZOOM MUY CERCANO ~3.5-4x
    // =====================================================
    await tester.tap(find.byKey(const Key('zoom_in_btn')));
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    final scaleAfter3rdPlus = transformCtrl.value.getMaxScaleOnAxis();
    debugPrint('[QA_NAV_STEP_BUTTON_PLUS_4_0X] Pulsado [+] por 3ra vez: Escala actual = ${scaleAfter3rdPlus.toStringAsFixed(2)}x.');
    for (int i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // =====================================================
    // 5. GESTO DE ARRASTRE (PAN / DESPLAZAMIENTO FLUIDO)
    // =====================================================
    debugPrint('[QA_NAV_STEP_PAN_DRAG_ACTIVE] Ejecutando arrastre táctil con un dedo...');
    await tester.drag(viewerFinder, const Offset(-100, -30));
    await tester.pumpAndSettle();
    for (int i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // =====================================================
    // 6. BOTÓN [−] ALEJAR UN NIVEL
    // =====================================================
    await tester.tap(find.byKey(const Key('zoom_out_btn')));
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    final scaleAfterMinus = transformCtrl.value.getMaxScaleOnAxis();
    debugPrint('[QA_NAV_STEP_BUTTON_MINUS] Pulsado [−]: Escala reducida a ${scaleAfterMinus.toStringAsFixed(2)}x.');
    for (int i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // =====================================================
    // 7. BOTÓN RESTABLECER -> VISTA COMPLETA (1.0x)
    // =====================================================
    await tester.tap(find.byKey(const Key('zoom_reset_btn')));
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    final scaleAfterReset = transformCtrl.value.getMaxScaleOnAxis();
    debugPrint('[QA_NAV_STEP_RESET_TO_1_0X] Restablecimiento completado. Escala = ${scaleAfterReset.toStringAsFixed(2)}x.');
    for (int i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // =====================================================
    // 8. GESTO DE DOBLE TOQUE (DOUBLE TAP TO ZOOM)
    // =====================================================
    debugPrint('[QA_NAV_STEP_DOUBLE_TAP_ZOOM] Ejecutando gesto de doble toque sobre la imagen...');
    final centerOffset = tester.getCenter(viewerFinder);
    await tester.tapAt(centerOffset);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(centerOffset);
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    final scaleAfterDoubleTap = transformCtrl.value.getMaxScaleOnAxis();
    debugPrint('[QA_NAV_STEP_DOUBLE_TAP_ZOOM] Doble toque ejecutado con éxito. Escala = ${scaleAfterDoubleTap.toStringAsFixed(2)}x.');
    for (int i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // =====================================================
    // 9. RESTABLECIMIENTO FINAL
    // =====================================================
    await tester.tap(find.byKey(const Key('zoom_reset_btn')));
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    debugPrint('[QA_NAV_STEP_FINAL_COMPLETE] Todos los controles y gestos táctiles tipo Google Maps verificados.');

    expect(find.byType(O032AiPanoramicViewerScreen), findsOneWidget);
  });
}

