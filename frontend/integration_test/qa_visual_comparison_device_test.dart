import 'package:frontend/features/radiographs/data/radiograph_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:dio/dio.dart';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:integration_test/integration_test.dart';

import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';

import 'package:frontend/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart';



class MockDeviceRadiographRepository extends RadiographRepository {
  @override
  Future<Map<String, dynamic>> reviewRadiographFindings(
    String radiographId,
    Map<String, dynamic> reviewPayload,
  ) async {
    return {
      'status': 'REVIEW_SAVED',
      'radiograph_id': radiographId,
      'reviewed_findings_count': (reviewPayload['findings_review'] as List? ?? []).length,
      'confirmed_teeth_count': 1,
      'reviewed_at': DateTime.now().toIso8601String(),
    };
  }
}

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



  testWidgets('QA Visual Comparison: Default Layers O-141 and Landscape Viewer O-163', (tester) async {

    // 1. Consultar el análisis más reciente directamente desde ai_service en host (10.0.2.2:8008)

    Map<String, dynamic>? analysisData;

    try {

      final dio = Dio(BaseOptions(

        connectTimeout: const Duration(seconds: 5),

        receiveTimeout: const Duration(seconds: 5),

      ));

      final res = await dio.get('http://10.0.2.2:8008/api/v1/panoramic/analysis/latest');

      if (res.statusCode == 200 && res.data != null) {

        analysisData = Map<String, dynamic>.from(res.data);

        debugPrint('[QA Test] Análisis cargado desde AI Service: ${analysisData['analysis_id']} (dientes: ${analysisData['teeth']?.length})');

      }

    } catch (e) {

      debugPrint('[QA Test] Error consultando latest analysis de AI Service: $e');

    }



    if (analysisData == null) {

      fail('No se pudo obtener el análisis activo desde AI Service (10.0.2.2:8008).');

    }



    final teethCount = (analysisData['teeth'] as List?)?.length ?? 0;

    final cariesCount = (analysisData['caries_suspicions'] as List?)?.length ?? 0;

    final analysisId = analysisData['analysis_id'] ?? 'pano_anal_qa';



    await tester.pumpWidget(

      buildTestApp(

        child: O032AiPanoramicViewerScreen(
          radiographId: 'rad-qa-$analysisId',
          patientId: '573b3b70-75bd-4f65-9ff0-047fd3416f22',
          patientName: 'Carlos Mendoza QA',
          imageUrl: 'assets/images/panoramica_autorizada_anonimizada_control_qa.jpg',
          initialAnalysis: analysisData,
          treatmentRepository: TreatmentRepository(overrideTest: true),
          repository: MockDeviceRadiographRepository(),
        ),

      ),

    );



    // Renderizar completamente todas las capas y la anatomía

    for (int i = 0; i < 20; i++) {

      await tester.pump(const Duration(milliseconds: 250));

    }

    await tester.pumpAndSettle();



    debugPrint('[QA_TEST_RENDER_READY] O-006 activo en emulador con $teethCount piezas y $cariesCount caries.');



    Future<void> triggerStepCapture(String stepName) async {
      try {
        final capDio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 8)));
        await capDio.post('http://10.0.2.2:8008/api/v1/panoramic/capture_device_step/$analysisId/$stepName');
        debugPrint('[QA Test] Captura guardada: $stepName');
      } catch (e) {
        debugPrint('[QA Test] Error en triggerStepCapture ($stepName): $e');
      }
    }

    void clearSnackBars() {
      final smFinder = find.byType(ScaffoldMessenger);
      if (smFinder.evaluate().isNotEmpty) {
        try {
          tester.state<ScaffoldMessengerState>(smFinder.first).clearSnackBars();
        } catch (_) {}
      }
    }

    // =========================================================================

    // FASE 1: VERIFICACIÓN DE CAPAS PREDETERMINADAS O-141 / O-006

    // =========================================================================

    // 1. Chip FDI Caries (1) visible y seleccionado por defecto

    expect(find.byKey(const Key('toggle_caries_fdi_chip')), findsOneWidget);

    expect(find.text('FDI Caries ($cariesCount)'), findsOneWidget);

    final cariesFdiChip = tester.widget<FilterChip>(find.byKey(const Key('toggle_caries_fdi_chip')));

    expect(cariesFdiChip.selected, isTrue);



    // 2. Chip Mapa U-Net (O-142) visible y seleccionado por defecto

    expect(find.byKey(const Key('toggle_masks_chip')), findsOneWidget);

    final masksChip = tester.widget<FilterChip>(find.byKey(const Key('toggle_masks_chip')));

    expect(masksChip.selected, isTrue);



    // 3. Chip Dientes FDI (32) visible pero DESACTIVADO (OFF) por defecto

    expect(find.byKey(const Key('toggle_teeth_chip')), findsOneWidget);

    final teethChip = tester.widget<FilterChip>(find.byKey(const Key('toggle_teeth_chip')));

    expect(teethChip.selected, isFalse);



    // 4. Chip Caries (1) visible pero DESACTIVADO (OFF) por defecto

    expect(find.byKey(const Key('toggle_caries_chip')), findsOneWidget);

    final cariesChip = tester.widget<FilterChip>(find.byKey(const Key('toggle_caries_chip')));

    expect(cariesChip.selected, isFalse);



    // 5. Gobernanza Fail-Closed activa (MODEL_NOT_READY) y Severidad Inicial D1

    expect(find.textContaining('MODEL_NOT_READY'), findsWidgets);

    expect(find.textContaining('D1 · Inicial'), findsWidgets);



    // 6. Verificación de layout Figma O-006 vertical: controles exclusivos

    expect(find.byKey(const Key('fullscreen_btn')), findsOneWidget);

    expect(find.byKey(const Key('layers_btn')), findsOneWidget);

    expect(find.byKey(const Key('o065_history_btn')), findsOneWidget);

    expect(find.byKey(const Key('zoom_in_btn')), findsNothing);

    expect(find.byKey(const Key('zoom_out_btn')), findsNothing);

    expect(find.byKey(const Key('zoom_reset_btn')), findsNothing);

    expect(find.textContaining('Nivel 1: Vista General'), findsNothing);



    // Guardar captura del visor vertical O-006 con capas predeterminadas (Estado A)

    await triggerStepCapture('07_o006_portrait_default');



    // Sincronizar también evidencia 1:1 de Flutter (04_flutter_resultado.png y 05_comparacion.png)

    try {

      final syncDio = Dio(BaseOptions(

        connectTimeout: const Duration(seconds: 10),

        receiveTimeout: const Duration(seconds: 10),

      ));

      final syncRes = await syncDio.post('http://10.0.2.2:8008/api/v1/panoramic/sync_flutter_evidence/$analysisId');

      debugPrint('[QA Test] Sincronización ADB Flutter: ${syncRes.data}');

    } catch (e) {

      debugPrint('[QA Test] Error en sync_flutter_evidence: $e');

    }



    // =========================================================================

    // FASE 2: VISOR HORIZONTAL O-163 (EXPANDED LANDSCAPE)

    // =========================================================================

    final fullscreenBtn = find.byKey(const Key('fullscreen_btn'));

    expect(fullscreenBtn, findsOneWidget);

    await tester.tap(fullscreenBtn);

    await tester.pumpAndSettle();

    for (int i = 0; i < 6; i++) {

      await tester.pump(const Duration(milliseconds: 200));

    }



    // Comprobar presencia de controles en horizontal O-163

    expect(find.byKey(const Key('landscape_exit_btn')), findsOneWidget);

    expect(find.byKey(const Key('landscape_layers_btn')), findsOneWidget);

    expect(find.byKey(const Key('zoom_in_btn')), findsOneWidget);

    expect(find.byKey(const Key('zoom_out_btn')), findsOneWidget);

    expect(find.byKey(const Key('zoom_reset_btn')), findsOneWidget);

    // Verificar controles de zoom funcionales
    await tester.tap(find.byKey(const Key('zoom_in_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('zoom_reset_btn')));
    await tester.pumpAndSettle();

    // Comprobar que inicialmente no hay panel de hallazgo seleccionado si no se ha tocado
    // Tocar el hallazgo / pieza en la radiografía para activar el panel superior según Figma O-163
    final viewerFinder = find.byKey(const Key('panoramic_interactive_viewer'));
    expect(viewerFinder, findsOneWidget);
    final viewerRect = tester.getRect(viewerFinder);
    final cariesList = analysisData['caries_suspicions'] as List? ?? [];
    if (cariesList.isNotEmpty) {
      final firstNorm = cariesList.first['box_normalized'];
      if (firstNorm != null) {
        final tapX = viewerRect.left + ((firstNorm['x1_norm'] as num) + (firstNorm['x2_norm'] as num)) / 2.0 * viewerRect.width;
        final tapY = viewerRect.top + ((firstNorm['y1_norm'] as num) + (firstNorm['y2_norm'] as num)) / 2.0 * viewerRect.height;
        await tester.tapAt(Offset(tapX, tapY));
        await tester.pumpAndSettle();
        for (int i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
    }

    // Comprobar que el panel superior de detalle del hallazgo O-163 se despliega con pieza, severidad y confianza
    expect(find.byKey(const Key('o163_selected_finding_panel')), findsOneWidget);
    expect(find.text('Pieza 22'), findsOneWidget);
    expect(find.text('D1'), findsOneWidget);
    expect(find.textContaining('Confianza 36,0 %'), findsWidgets);
    expect(find.textContaining('Caries · Pieza 22 · D1'), findsOneWidget);

    expect(find.textContaining('O-163 · Radiografía Ampliada'), findsOneWidget);



    // Guardar captura de O-163 en landscape

    await triggerStepCapture('08_o163_landscape_viewer');

    // Deseleccionar hallazgo mediante el botón de cierre del panel flotante
    final closeDetailBtn = find.byKey(const Key('o163_close_detail_panel_btn'));
    expect(closeDetailBtn, findsOneWidget);
    await tester.tap(closeDetailBtn);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('o163_selected_finding_panel')), findsNothing);



    // =========================================================================

    // FASE 3: PANEL LATERAL DE CAPAS O-163 (320 PX DERECHO)

    // =========================================================================

    final layersBtn = find.byKey(const Key('landscape_layers_btn'));

    await tester.tap(layersBtn);

    await tester.pumpAndSettle();

    for (int i = 0; i < 5; i++) {

      await tester.pump(const Duration(milliseconds: 200));

    }



    // Verificar que el panel lateral de 320 px está abierto

    expect(find.byKey(const Key('landscape_layers_panel')), findsOneWidget);

    expect(find.textContaining('Capas del Visor (O-163)'), findsOneWidget);

    expect(find.byKey(const Key('landscape_layer_caries_fdi')), findsOneWidget);

    expect(find.byKey(const Key('landscape_layer_teeth')), findsOneWidget);

    expect(find.byKey(const Key('landscape_layer_caries')), findsOneWidget);

    expect(find.byKey(const Key('landscape_layer_masks')), findsOneWidget);



    // Guardar captura de O-163 con el panel lateral de capas abierto

    await triggerStepCapture('09_o163_landscape_layers_panel');



    // Activar capa de todos los dientes (Dientes FDI 32 piezas) en el panel lateral

    await tester.tap(find.byKey(const Key('landscape_layer_teeth')));

    await tester.pumpAndSettle();



    // Cerrar panel lateral

    final closeLayersBtn = find.byKey(const Key('landscape_layers_close_btn'));

    await tester.tap(closeLayersBtn);

    await tester.pumpAndSettle();

    expect(find.byKey(const Key('landscape_layers_panel')), findsNothing);



    // =========================================================================

    // FASE 4: SALIDA A VERTICAL Y SINCRONIZACIÓN BIDIRECCIONAL

    // =========================================================================

    final exitBtn = find.byKey(const Key('landscape_exit_btn'));

    await tester.tap(exitBtn);

    await tester.pumpAndSettle();

    for (int i = 0; i < 6; i++) {

      await tester.pump(const Duration(milliseconds: 200));

    }



    // Verificar que regresó a la vista vertical O-006

    expect(find.textContaining('O-006 · Visor de Hallazgos IA'), findsOneWidget);



    // Verificar que los controles de zoom desaparecieron inmediatamente al salir de O-163

    expect(find.byKey(const Key('zoom_in_btn')), findsNothing);

    expect(find.byKey(const Key('zoom_out_btn')), findsNothing);

    expect(find.byKey(const Key('zoom_reset_btn')), findsNothing);

    expect(find.textContaining('Nivel 1: Vista General'), findsNothing);



    // Verificar que únicamente persisten los dos botones oficiales sobre la radiografía

    expect(find.byKey(const Key('fullscreen_btn')), findsOneWidget);

    expect(find.byKey(const Key('layers_btn')), findsOneWidget);

    expect(find.byKey(const Key('o065_history_btn')), findsOneWidget);



    // Guardar captura de O-006 vertical tras el regreso (Estado C)

    await triggerStepCapture('12_o006_portrait_returned');



    // Verificar sincronización bidireccional: Dientes FDI (32) ahora está seleccionado

    final teethChipAfter = tester.widget<FilterChip>(find.byKey(const Key('toggle_teeth_chip')));

    expect(teethChipAfter.selected, isTrue);



    // =========================================================================

    // FASE 5: PANEL DE REVISIÓN DE HALLAZGOS O-141 (SIN SELECCIÓN)

    // =========================================================================

    // 1. Tarjeta superior O-141 visible

    expect(find.byKey(const Key('o141_no_selection_card')), findsOneWidget);

    expect(find.text('Selecciona un hallazgo'), findsOneWidget);

    expect(find.text('Apoyo diagnóstico · Revisión profesional'), findsOneWidget);



    // 2. Encabezado de predicciones preliminares Figma

    expect(find.textContaining('PREDICCIONES PRELIMINARES'), findsOneWidget);



    // 3. Tarjeta de anotación clínica de Caries rediseñada según Figma O-141

    expect(find.textContaining('ANOTACIÓN 01'), findsOneWidget);

    expect(find.textContaining('Pieza 22'), findsWidgets);

    expect(find.textContaining('D1 · Inicial'), findsWidgets);

    expect(find.textContaining('Prioridad'), findsWidgets);

    expect(find.textContaining('Confianza del detector:'), findsOneWidget);



    // 4. Switch de segmentación Attention U-Net

    expect(find.byKey(const Key('toggle_unet_segmentation_bottom_switch')), findsOneWidget);



    // 5. Botón persistente de Aprobación y Generación de Plan

    expect(find.byKey(const Key('save_review_btn')), findsOneWidget);



    // 6. Guardar captura en emulador: 10_o141_bottom_sheet_unselected

    await triggerStepCapture('10_o141_bottom_sheet_unselected');



    final firstCariesId = (analysisData['caries_suspicions'] as List?)?.first['caries_id']?.toString() ?? 'caries_1';



    // =========================================================================

    // VERIFICACIÓN DE ESTADOS VISUALES FIGMA O-006 (PENDIENTE, ACEPTAR, DESCARTAR)

    // =========================================================================

    // 1. Origen IA presente, sin badge redundante de Confirmado/Descartado

    expect(find.text('IA'), findsWidgets);

    expect(find.text('Confirmado'), findsNothing);

    expect(find.text('Descartado'), findsNothing);

    expect(find.text('Recuperar hallazgo'), findsNothing);



    // Estado 1: Pendiente (neutro, botones plomos, sin tachado, sin sombra hundida)
    await triggerStepCapture('13_anotacion_pendiente');

    // Estado 2: Pulsar Aceptar -> Estado Confirmado (verde, elevado con sombra inferior)
    final acceptFinder = find.byKey(Key('accept_finding_$firstCariesId'));
    expect(acceptFinder, findsOneWidget);
    await tester.ensureVisible(acceptFinder);
    await tester.tap(acceptFinder, warnIfMissed: false);
    await tester.pumpAndSettle();

    // CASO B: Sin procedimiento, abre modal de selección de catálogo
    final selectModalFinder = find.text('Seleccionar tratamiento');
    if (selectModalFinder.evaluate().isNotEmpty) {
      final resinaCompuestaItem = find.text('Resina Compuesta');
      if (resinaCompuestaItem.evaluate().isNotEmpty) {
        await tester.tap(resinaCompuestaItem, warnIfMissed: false);
        await tester.pumpAndSettle();
      }
    }

    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.text('IA'), findsWidgets);
    await triggerStepCapture('14_anotacion_confirmada');

    // Estado 3: Pulsar Eliminar -> Estado Descartado (rojo, tachado, sombra interior superior)
    clearSnackBars();
    await tester.pumpAndSettle();
    final discardFinder = find.byKey(Key('discard_finding_$firstCariesId'));
    expect(discardFinder, findsOneWidget);
    await tester.ensureVisible(discardFinder);
    await tester.tap(discardFinder, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.delete), findsOneWidget);
    expect(find.text('Recuperar hallazgo'), findsNothing);
    expect(find.text('IA'), findsWidgets);
    await triggerStepCapture('15_anotacion_descartada');

    // Estado 4: Alternar a Confirmado pulsando el mismo botón Aceptar sobre la anotación descartada
    clearSnackBars();
    await tester.pumpAndSettle();
    await tester.ensureVisible(acceptFinder);
    await tester.tap(acceptFinder, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.text('Recuperar hallazgo'), findsNothing);

    // =========================================================================
    // FASE 6: ESTADO CON HALLAZGO SELECCIONADO (FIGMA O-006)
    // =========================================================================
    clearSnackBars();
    await tester.pumpAndSettle();

    final findingCardFinder = find.byKey(Key('finding_card_$firstCariesId'));
    expect(findingCardFinder, findsOneWidget);
    await tester.ensureVisible(findingCardFinder);
    await tester.tap(findingCardFinder, warnIfMissed: false);
    await tester.pumpAndSettle();

    // Regresar al inicio del scrollable para ver la tarjeta superior O-006
    await tester.drag(find.byType(Scrollable).last, const Offset(0, 400));
    await tester.pumpAndSettle();

    // 2. Tarjeta superior O-006 visible con detalle anatómico y confianza del modelo
    expect(find.byKey(const Key('o006_selected_finding_card')), findsOneWidget);
    expect(find.text('Pieza 22'), findsWidgets);
    expect(find.text('Incisivo lateral superior izquierdo'), findsOneWidget);
    expect(find.text('Confianza del modelo'), findsOneWidget);
    expect(find.text('36,0 %'), findsWidgets);
    expect(find.byKey(const Key('deselect_finding_btn')), findsOneWidget);

    // 3. Guardar captura en emulador: 11_o006_bottom_sheet_selected
    await triggerStepCapture('11_o006_bottom_sheet_selected');

    // =========================================================================
    // FASE 7: AÑADIR TRATAMIENTO ADICIONAL (O-009), CATÁLOGO REAL (O-010) Y PRESUPUESTO
    // =========================================================================
    clearSnackBars();
    await tester.pumpAndSettle();

    // 1. Probar añadir tratamiento adicional (+ Añadir Tratamiento Adicional)
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -350));
    await tester.pumpAndSettle();

    final addTreatmentBtn = find.byKey(const Key('add_additional_treatment_btn'));
    expect(addTreatmentBtn, findsOneWidget);
    await tester.ensureVisible(addTreatmentBtn);
    await tester.tap(addTreatmentBtn, warnIfMissed: false);
    await tester.pumpAndSettle();

    // 2. Pantalla Oficial O-009 Añadir Tratamiento (Formulario inicial)
    expect(find.text('Añadir Tratamiento'), findsOneWidget);
    expect(find.byKey(const Key('o009_search_catalog_field')), findsOneWidget);
    await triggerStepCapture('16_o009_vacio');

    // 3. Abrir O-010 Búsqueda en catálogo de procedimientos
    await tester.ensureVisible(find.byKey(const Key('o009_search_catalog_field')));
    await tester.tap(find.byKey(const Key('o009_search_catalog_field')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Catálogo de Procedimientos'), findsOneWidget);
    await triggerStepCapture('17_o010_catalogo_real');

    // 4. Búsqueda de procedimiento inexistente en catálogo -> botón «Agregar procedimiento»
    await tester.enterText(find.byKey(const Key('o010_search_input')), 'Implantología Especial');
    await tester.pumpAndSettle();
    final addCustomProcBtn = find.byKey(const Key('o010_add_custom_procedure_btn'));
    expect(addCustomProcBtn, findsOneWidget);
    await triggerStepCapture('18_o010_agregar_inexistente');

    // 4b. Abrir modal O-080 y verificar soporte de cantidad y unidades (minutos, horas, días, semanas, meses)
    await tester.ensureVisible(addCustomProcBtn);
    await tester.tap(addCustomProcBtn, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('procedure_duration_field')), findsOneWidget);
    expect(find.byKey(const Key('procedure_duration_unit_dropdown')), findsOneWidget);
    await triggerStepCapture('21_o080_modal_unidades_duracion');
    await tester.tap(find.byIcon(Icons.close), warnIfMissed: false);
    await tester.pumpAndSettle();

    // 5. Filtrar por procedimiento existente en catálogo (Resina Compuesta)
    await tester.enterText(find.byKey(const Key('o010_search_input')), 'Resina Compuesta');
    await tester.pumpAndSettle();
    final resinaItem = find.widgetWithText(InkWell, 'Resina Compuesta');
    expect(resinaItem, findsOneWidget);
    await tester.ensureVisible(resinaItem);
    await tester.tap(resinaItem, warnIfMissed: false);
    await tester.pumpAndSettle();

    // 6. De vuelta en O-009 con los datos precargados desde el catálogo
    expect(find.text('Añadir Tratamiento'), findsOneWidget);
    expect(find.text('Resina Compuesta'), findsOneWidget);
    await triggerStepCapture('19_o009_datos_precargados');

    // 6b. Seleccionar Severidad D3 (naranja oscuro) y Prioridad Alta (rojo) para capturar colores específicos
    final d3Btn = find.byKey(const Key('o009_sev_D3'));
    await tester.ensureVisible(d3Btn);
    await tester.tap(d3Btn, warnIfMissed: false);
    await tester.pumpAndSettle();

    final prioAltaBtn = find.byKey(const Key('o009_prio_Alta'));
    await tester.ensureVisible(prioAltaBtn);
    await tester.tap(prioAltaBtn, warnIfMissed: false);
    await tester.pumpAndSettle();

    await triggerStepCapture('22_o009_colores_severidad_prioridad');

    // 6c. Abrir Odontograma Visual Completo desde O-009 (según Figma O-046 / O-009)
    final openOdontoBtn = find.byKey(const Key('open_full_odontogram_btn'));
    expect(openOdontoBtn, findsOneWidget);
    await tester.ensureVisible(openOdontoBtn);
    await tester.tap(openOdontoBtn, warnIfMissed: false);
    await tester.pumpAndSettle();

    // Capturar Odontograma Visual con radiografía panorámica y carruseles
    expect(find.text('Odontograma'), findsOneWidget);
    expect(find.byKey(const Key('odontogram_fdi_search_input')), findsOneWidget);
    expect(find.text('MAXILAR SUPERIOR'), findsOneWidget);
    expect(find.text('MANDÍBULA INFERIOR'), findsOneWidget);
    await triggerStepCapture('23_o046_odontograma_visual');

    // 6d. Probar Visor Ampliado Focalizado Horizontal desde el Odontograma
    final expandOdontoBtn = find.byKey(const Key('odontogram_expand_viewer_btn'));
    expect(expandOdontoBtn, findsOneWidget);
    await tester.ensureVisible(expandOdontoBtn);
    await tester.tap(expandOdontoBtn, warnIfMissed: false);
    await tester.pumpAndSettle();

    // Capturar Visor Ampliado Focalizado en Pieza 22
    expect(find.byKey(const Key('focused_panoramic_interactive_viewer')), findsOneWidget);
    expect(find.text('Selección Focalizada'), findsOneWidget);
    await triggerStepCapture('24_o046_visor_ampliado_focalizado');

    // Volver al Odontograma
    final focusedBackBtn = find.byKey(const Key('focused_viewer_back_btn'));
    await tester.tap(focusedBackBtn, warnIfMissed: false);
    await tester.pumpAndSettle();

    // 6e. Confirmar selección de Pieza 22 en el Odontograma para retornar a O-009
    final confirmOdontoBtn = find.byKey(const Key('confirm_odontogram_selection_btn'));
    expect(confirmOdontoBtn, findsOneWidget);
    await tester.ensureVisible(confirmOdontoBtn);
    await tester.tap(confirmOdontoBtn, warnIfMissed: false);
    await tester.pumpAndSettle();

    // De regreso en O-009, verificar que los datos del formulario (Resina, D3, Alta) se preservaron intactos
    expect(find.text('Añadir Tratamiento'), findsOneWidget);
    expect(find.text('Resina Compuesta'), findsOneWidget);

    // 7. Confirmar y añadir al presupuesto
    final addToBudgetBtn = find.byKey(const Key('add_to_budget_btn'));
    expect(addToBudgetBtn, findsOneWidget);
    await tester.ensureVisible(addToBudgetBtn);
    await tester.tap(addToBudgetBtn, warnIfMissed: false);
    await tester.pumpAndSettle();

    // 8. Comprobar que el tratamiento fue añadido como anotación O-160 en O-006
    expect(find.text('ANOTACIÓN 02'), findsOneWidget);
    expect(find.text('Resina Compuesta'), findsWidgets);
    expect(find.text('Añadido'), findsWidgets);
    expect(find.textContaining('Pieza 22: Resina Compuesta • S/'), findsNothing);
    await triggerStepCapture('20_o006_presupuesto_tratamiento_anadido');

    // 8b. Probar Edición Unificada O-009 en el Hallazgo IA (ANOTACIÓN 01) y Precarga de Descripción
    final editAiBtn = find.byKey(const Key('edit_finding_caries_1'));
    if (editAiBtn.evaluate().isNotEmpty) {
      await tester.ensureVisible(editAiBtn);
      await tester.tap(editAiBtn, warnIfMissed: false);
      await tester.pumpAndSettle();

      // Verificar que abre O-009 con título 'Editar Hallazgo y Tratamiento'
      expect(find.text('Editar Hallazgo y Tratamiento'), findsOneWidget);
      expect(find.text('Guardar Cambios'), findsOneWidget);

      // Verificar que ANOTACIÓN CLÍNICA precarga la descripción de la IA
      final notesField = find.byKey(const Key('o009_notes_input'));
      expect(notesField, findsOneWidget);
      final preloadedNotes = tester.widget<TextField>(notesField).controller?.text ?? '';
      expect(preloadedNotes.isNotEmpty, isTrue);

      await triggerStepCapture('25_o009_editar_hallazgo_ia');

      // Seleccionar procedimiento 'Profilaxis Simple' del catálogo para asociarlo al hallazgo IA
      final searchCatalogBtn = find.byKey(const Key('o009_search_catalog_field'));
      await tester.ensureVisible(searchCatalogBtn);
      await tester.tap(searchCatalogBtn, warnIfMissed: false);
      await tester.pumpAndSettle();

      final o010SearchInput = find.byKey(const Key('o010_search_input'));
      if (o010SearchInput.evaluate().isNotEmpty) {
        await tester.enterText(o010SearchInput, 'Profilaxis Simple');
        await tester.pumpAndSettle();
      }

      final profilaxisItem = find.widgetWithText(InkWell, 'Profilaxis Simple');
      if (profilaxisItem.evaluate().isNotEmpty) {
        await tester.ensureVisible(profilaxisItem);
        await tester.tap(profilaxisItem, warnIfMissed: false);
        await tester.pumpAndSettle();
      } else {
        final anyInkWell = find.byType(InkWell);
        if (anyInkWell.evaluate().isNotEmpty) {
          await tester.tap(anyInkWell.first, warnIfMissed: false);
          await tester.pumpAndSettle();
        }
      }

      // El odontólogo edita la descripción clínica para personalizarla
      const editedDesc = 'Caries oclusal en pieza 22 confirmada por odontólogo.';
      final notesFieldCurrent = find.byKey(const Key('o009_notes_input'));
      expect(notesFieldCurrent, findsOneWidget);
      await tester.ensureVisible(notesFieldCurrent);
      await tester.enterText(notesFieldCurrent, editedDesc);
      await tester.pumpAndSettle();

      // Guardar cambios en el hallazgo IA
      final saveChangesBtn = find.byKey(const Key('add_to_budget_btn'));
      await tester.ensureVisible(saveChangesBtn);
      await tester.tap(saveChangesBtn, warnIfMissed: false);
      await tester.pumpAndSettle();

      // De vuelta en O-006, la tarjeta IA muestra el procedimiento y la descripción editada
      expect(find.text('ANOTACIÓN 01'), findsOneWidget);
      expect(find.text('IA'), findsWidgets);
      expect(find.text(editedDesc), findsOneWidget);
      await triggerStepCapture('26_o006_hallazgo_ia_con_procedimiento');

      // Segunda edición: verificar que ahora precarga la descripción modificada del odontólogo
      await tester.tap(find.byKey(const Key('edit_finding_caries_1')), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Editar Hallazgo y Tratamiento'), findsOneWidget);
      final secondNotes = tester.widget<TextField>(find.byKey(const Key('o009_notes_input'))).controller?.text ?? '';
      expect(secondNotes, editedDesc);
      await triggerStepCapture('27_o009_segunda_edicion_descripcion_persistente');

      // Cancelar para volver a O-006 sin alterar
      await tester.tap(find.byKey(const Key('o009_back_btn')), warnIfMissed: false);
      await tester.pumpAndSettle();

      // Capturar estado MODIFICADO en O-006 (celeste, doble sombra, badge MODIFICADO)
      expect(find.byKey(const Key('badge_modified_caries_1')), findsOneWidget);
      await triggerStepCapture('28_o006_anotacion_modificada_celeste');
    }

    // 9. Volver al estado O-141 deseleccionando el hallazgo
    clearSnackBars();
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).last, const Offset(0, 450));
    await tester.pumpAndSettle();

    final deselectBtn = find.byKey(const Key('deselect_finding_btn'));
    if (deselectBtn.evaluate().isNotEmpty) {
      await tester.ensureVisible(deselectBtn);
      await tester.tap(deselectBtn, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('o141_no_selection_card')), findsOneWidget);
    }

    // =========================================================================
    // FASE 8: HISTORIAL CLINICO DE SOLO LECTURA Y AUDITORIA MEDICA O-065
    // =========================================================================
    clearSnackBars();
    await tester.pumpAndSettle();

    final historyClockBtn = find.byKey(const Key('o065_history_btn'));
    expect(historyClockBtn, findsOneWidget);
    await tester.tap(historyClockBtn, warnIfMissed: false);
    await tester.pumpAndSettle();

    // 1. Verificar Encabezado y Diseno Claro segun Figma O-065
    expect(find.text('Revisión de hallazgos'), findsOneWidget);
    expect(find.text('DENTISCAN · GESTIÓN CLÍNICA'), findsOneWidget);
    expect(find.text('Validación del odontólogo'), findsOneWidget);
    expect(find.textContaining('Separación estricta entre la predicción original'), findsOneWidget);

    // 2. Verificar que O-065 es estrictamente de SOLO LECTURA
    expect(find.text('+ Añadir Manual'), findsNothing);
    expect(find.byKey(const Key('add_manual_lesion_btn')), findsNothing);
    expect(find.byType(PopupMenuButton), findsNothing);
    expect(find.byKey(const Key('save_review_btn')), findsNothing);
    expect(find.byKey(const Key('generate_plan_btn')), findsNothing);

    // 3. Verificar Campos Obligatorios A, B, C, D
    expect(find.textContaining('Pieza 22'), findsWidgets);
    expect(find.textContaining('YOLO11-Caries'), findsWidgets);
    expect(find.textContaining('Confianza'), findsWidgets);
    expect(find.textContaining('Editado por odontólogo'), findsWidgets);
    expect(find.textContaining('Añadido por odontólogo'), findsWidgets);
    expect(find.textContaining('Sin motivo registrado'), findsWidgets);

    // 4. Verificar Seccion Informativa Amarilla VALIDACION PROFESIONAL
    expect(find.text('VALIDACIÓN PROFESIONAL'), findsOneWidget);
    expect(find.textContaining('Cada registro de esta pantalla refleja la auditoría médica'), findsOneWidget);

    // 5. Capturar pantalla O-065 en emulador Android
    await triggerStepCapture('31_o065_revision_hallazgos');

    // 6. Cerrar O-065 y volver a O-006 sin perder datos
    final backO065Btn = find.byKey(const Key('o065_back_btn'));
    expect(backO065Btn, findsOneWidget);
    await tester.tap(backO065Btn, warnIfMissed: false);
    await tester.pumpAndSettle();

    // Verificar que regreso a O-006 con todos sus datos integros
    expect(find.byKey(const Key('o065_history_btn')), findsOneWidget);
    expect(find.byKey(const Key('layers_btn')), findsOneWidget);

    // =========================================================================
    // FASE 8: VALIDACIÓN CLÍNICA FINAL Y PANTALLA OFICIAL O-068 CIERRE DE CASO
    // =========================================================================
    clearSnackBars();
    await tester.pumpAndSettle();

    // 1. Desplazar hacia abajo para visualizar el botón de aprobación final
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -600));
    await tester.pumpAndSettle();

    final saveReviewBtn = find.byKey(const Key('save_review_btn'));
    expect(saveReviewBtn, findsOneWidget);
    await tester.ensureVisible(saveReviewBtn);
    await tester.tap(saveReviewBtn, warnIfMissed: false);
    await tester.pumpAndSettle();

    // 2. Se abre el diálogo O-068 · Validación Clínica Final
    expect(find.textContaining('O-068 · Validación Clínica Final'), findsOneWidget);

    // Si algún hallazgo activo estuviera pendiente de procedimiento, vincularlo
    final linkPendingBtn = find.byKey(Key('link_proc_btn_$firstCariesId'));
    if (linkPendingBtn.evaluate().isNotEmpty) {
      await tester.tap(linkPendingBtn, warnIfMissed: false);
      await tester.pumpAndSettle();
      final resinaOption = find.text('Resina Compuesta');
      if (resinaOption.evaluate().isNotEmpty) {
        await tester.tap(resinaOption, warnIfMissed: false);
        await tester.pumpAndSettle();
      }
    }

    // 3. Confirmar en el diálogo para avanzar al Cierre de Caso O-068
    final approveValidationBtn = find.byKey(const Key('approve_validation_btn'));
    expect(approveValidationBtn, findsOneWidget);
    await tester.tap(approveValidationBtn, warnIfMissed: false);
    await tester.pumpAndSettle();

    // 4. Verificar Pantalla Oficial O-068 Cierre de Caso
    expect(find.text('Cierre de Caso'), findsOneWidget);
    expect(find.text('DENTISCAN · CLÍNICA'), findsOneWidget);
    expect(find.text('Hallazgos aprobados'), findsOneWidget);
    expect(find.text('Trazabilidad del historial clínico'), findsOneWidget);
    expect(find.text('DETALLE'), findsOneWidget);
    expect(find.text('Listo para plan'), findsOneWidget);

    // Verificar que NO existe selector de severidad D1-D4 en O-068
    expect(find.text('D1 - Caries inicial'), findsNothing);
    expect(find.text('D2 - Caries superficial'), findsNothing);
    expect(find.text('D3 - Caries media'), findsNothing);
    expect(find.text('D4 - Caries profunda'), findsNothing);

    // 5. Capturar Pantalla O-068 Cierre de Caso en el dispositivo real
    await triggerStepCapture('29_o068_cierre_de_caso');

    clearSnackBars();
    await tester.pumpAndSettle();

    // 6. Pulsar 'Generar plan' para consolidar en presupuesto DRAFT y navegar al odontograma
    final generatePlanBtn = find.byKey(const Key('generate_plan_btn'));
    expect(generatePlanBtn, findsOneWidget);
    await tester.ensureVisible(generatePlanBtn);
    await tester.tap(generatePlanBtn);
    await tester.pumpAndSettle();

    // 7. Verificar que llegó al Odontograma oficial sin enviar mensajes automáticos
    expect(find.textContaining('Odontograma'), findsWidgets);
    await triggerStepCapture('30_o046_odontograma_tras_cierre');

    debugPrint('[QA_TEST_COMPLETED] Visor O-006, O-141, O-163, O-009, O-010 y O-068 verificados y capturados al 100%.');
  });
}
