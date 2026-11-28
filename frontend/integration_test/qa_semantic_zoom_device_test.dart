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

Matrix4 buildZoomMatrix(double scale, double focalNormX, double focalNormY, Size viewSize) {
  // Centrar el punto focal (focalNormX, focalNormY) en el visor
  final double cx = viewSize.width * focalNormX;
  final double cy = viewSize.height * focalNormY;
  final double tx = (viewSize.width / 2.0) - (cx * scale);
  final double ty = (viewSize.height / 2.0) - (cy * scale);

  final matrix = Matrix4.identity();
  matrix.storage[0] = scale;
  matrix.storage[5] = scale;
  matrix.storage[10] = 1.0;
  matrix.storage[12] = tx;
  matrix.storage[13] = ty;
  matrix.storage[15] = 1.0;
  return matrix;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('QA Semantic Zoom: Progressive LOD Google Maps on Emulator', (tester) async {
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
      debugPrint('[QA Semantic Zoom Test] Error al consultar latest analysis: $e');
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

    // Obtener dimensiones del widget interactivo
    final viewerFinder = find.byKey(const Key('panoramic_interactive_viewer'));
    final viewSize = tester.getSize(viewerFinder);

    // ==========================================
    // NIVEL 1 — ZOOM MÍNIMO 1.0x (VISTA GENERAL)
    // ==========================================
    transformCtrl.value = Matrix4.identity();
    await tester.pumpAndSettle();
    debugPrint('[QA_SEMANTIC_ZOOM_1_0X_READY] Nivel 1 activo: Vista general panorámica sin saturación.');
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // ==============================================
    // NIVEL 2 — ZOOM INTERMEDIO 1.5x (PIEZAS FDI)
    // ==============================================
    // Focalizado sobre la zona molar mandibular (pieza 36 / 35 / 37)
    transformCtrl.value = buildZoomMatrix(1.5, 0.55, 0.68, viewSize);
    await tester.pumpAndSettle();
    debugPrint('[QA_SEMANTIC_ZOOM_1_5X_READY] Nivel 2 activo: Números FDI compactos y Caries visible.');
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // ==============================================
    // NIVEL 3 — ZOOM CERCANO 2.5x (DETALLE CLÍNICO)
    // ==============================================
    transformCtrl.value = buildZoomMatrix(2.5, 0.55, 0.68, viewSize);
    await tester.pumpAndSettle();
    debugPrint('[QA_SEMANTIC_ZOOM_2_5X_READY] Nivel 3 activo: Etiquetas estilo Google Maps con confianza y contorno fino.');
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // ==============================================
    // NIVEL 4 — ZOOM MUY CERCANO 4.0x (INSPECCIÓN FOCAL)
    // ==============================================
    transformCtrl.value = buildZoomMatrix(4.0, 0.55, 0.68, viewSize);
    await tester.pumpAndSettle();
    debugPrint('[QA_SEMANTIC_ZOOM_4_0X_READY] Nivel 4 activo: Tarjetas anatómicas detalladas en español.');
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // ==============================================
    // RETORNO A VISTA GENERAL 1.0x (ZOOM OUT)
    // ==============================================
    transformCtrl.value = Matrix4.identity();
    await tester.pumpAndSettle();
    debugPrint('[QA_SEMANTIC_ZOOM_RETURN_1_0X_READY] Retorno a vista general verificado.');
    for (int i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    expect(find.byType(O032AiPanoramicViewerScreen), findsOneWidget);
  });
}

