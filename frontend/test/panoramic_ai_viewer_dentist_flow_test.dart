import 'package:dio/dio.dart';



import 'package:flutter/material.dart';



import 'package:flutter_secure_storage/flutter_secure_storage.dart';



import 'package:flutter_test/flutter_test.dart';



import 'package:frontend/features/patients/data/budget_repository.dart';



import 'package:frontend/features/patients/data/treatment_repository.dart';



import 'package:frontend/features/patients/presentation/screens/o009_add_treatment_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o046_visual_odontogram_screen.dart';




import 'package:frontend/features/patients/utils/procedure_duration_formatter.dart';



import 'package:frontend/features/radiographs/data/radiograph_repository.dart';



import 'package:frontend/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart';



import 'package:frontend/features/radiographs/presentation/screens/o030_upload_radiograph_screen.dart';



class MockRadiographRepository extends RadiographRepository {



  bool reviewCalled = false;



  Map<String, dynamic>? lastReviewPayload;



  @override



  Future<Map<String, dynamic>> getRadiographAnalysis(
    String radiographId, {
    String? analysisRunId,
  }) async {



    return _sampleAnalysis();



  }



  @override



  Future<Map<String, dynamic>> analyzeRadiograph(String radiographId) async {



    return _sampleAnalysis();



  }



  @override



  Future<Map<String, dynamic>> reviewRadiographFindings(



    String radiographId,



    Map<String, dynamic> reviewPayload,



  ) async {



    reviewCalled = true;



    lastReviewPayload = reviewPayload;



    return {



      'status': 'REVIEW_SAVED',



      'radiograph_id': radiographId,



      'reviewed_findings_count': (reviewPayload['findings_review'] as List).length,



      'confirmed_teeth_count': 1,



      'reviewed_at': DateTime.now().toIso8601String(),



    };



  }



  @override



  Future<Map<String, dynamic>?> getRadiographReview(String radiographId) async {



    return null;



  }



  Map<String, dynamic> _sampleAnalysis() {



    return {



      'analysis_id': 'pano_anal_test_123',



      'request_id': 'req_test_001',



      'pipeline': 'PANORAMIC',



      'status': 'COMPLETED',



      'image_metadata': {



        'width': 2048,



        'height': 1024,



        'aspect_ratio': 2.0,



        'modality': 'panoramic_radiograph',



      },



      'teeth': [



        {



          'tooth_index': 0,



          'fdi': '36',



          'confidence': 0.94,



          'box': [500, 400, 600, 650],



          'box_normalized': {



            'x1_norm': 0.25,



            'y1_norm': 0.40,



            'x2_norm': 0.30,



            'y2_norm': 0.65,



          },



        },



        {



          'tooth_index': 1,



          'fdi': '16',



          'confidence': 0.91,



          'box': [520, 680, 620, 920],



          'box_normalized': {



            'x1_norm': 0.26,



            'y1_norm': 0.68,



            'x2_norm': 0.31,



            'y2_norm': 0.92,



          },



        },



      ],



      'caries_suspicions': [



        {



          'caries_id': 'caries_1',



          'confidence': 0.825,



          'box': [530, 450, 570, 520],



          'box_normalized': {



            'x1_norm': 0.26,



            'y1_norm': 0.45,



            'x2_norm': 0.28,



            'y2_norm': 0.52,



          },



          'associated_fdi': '36',



          'association_confidence': 0.92,



          'association_status': 'CONFIRMED',



          'segmentation_mask': {



            'polygons_normalized': [



              [



                [0.26, 0.45],



                [0.28, 0.45],



                [0.28, 0.52],



                [0.26, 0.52],



              ]



            ],



            'mask_area_pixels': 420,



          },



          'severity_assessment': {



            'status': 'MODEL_NOT_READY',



            'classification_enabled': false,



            'disclaimer': 'EfficientNet-B0 en gobernanza fail-closed.',



          },



        },



      ],



      'other_findings': [



        {



          'finding_id': 'finding_1',



          'finding_type': 'impacted_tooth',



          'confidence': 0.88,



          'box': [1700, 650, 1850, 880],



          'box_normalized': {



            'x1_norm': 0.83,



            'y1_norm': 0.65,



            'x2_norm': 0.90,



            'y2_norm': 0.88,



          },



          'clinical_status': 'PROVISIONAL_FINDING_REQUIRES_CONFIRMATION',



        },



      ],



      'summary': {



        'teeth_count': 2,



        'caries_count': 1,



        'other_findings_count': 1,



      },



      'clinical_governance': {



        'requires_odontological_confirmation': true,



        'severity_status': 'MODEL_NOT_READY',



      },



    };



  }



}



void main() {



  group('Flujo Odontólogo: Radiografía e IA Panorámica (Figma O-006, O-007, O-065, O-068)', () {



    testWidgets('1. Renderiza Visor Panorámico O-006 con badge Fail-Closed y controles Figma', (tester) async {



      tester.view.physicalSize = const Size(800, 1200);



      tester.view.devicePixelRatio = 1.0;



      addTearDown(() {



        tester.view.resetPhysicalSize();



        tester.view.resetDevicePixelRatio();



      });



      final mockRepo = MockRadiographRepository();



      await tester.pumpWidget(



        MaterialApp(



          home: O032AiPanoramicViewerScreen(



            radiographId: 'rad-test-uuid',



            patientId: 'patient-test-uuid',



            patientName: 'Carlos Valdivia',



            imageUrl: '/api/v1/media/radiographs/sample.png',



            repository: mockRepo,



          ),



        ),



      );



      await tester.pumpAndSettle();



      // Verifica título Figma O-006 y contexto del paciente



      expect(find.textContaining('O-006 · Visor de Hallazgos IA'), findsOneWidget);



      expect(find.textContaining('Carlos Valdivia'), findsOneWidget);



      // Verifica badge de gobernanza fail-closed O-061



      expect(find.textContaining('MODEL_NOT_READY'), findsWidgets);



      expect(find.textContaining('Gobernanza Fail-Closed'), findsOneWidget);



      // Verifica botones flotantes sobre la radiografía según Figma O-006 (Ampliar O-163 y Capas O-156)



      expect(find.byKey(const Key('fullscreen_btn')), findsOneWidget);



      expect(find.byKey(const Key('layers_btn')), findsOneWidget);



      // Verifica botón de reloj de historial en barra superior conectado a O-065



      expect(find.byKey(const Key('o065_history_btn')), findsOneWidget);



      // Verifica que en O-006 vertical NO se muestran controles de zoom ni badge de zoom flotante



      expect(find.byKey(const Key('zoom_in_btn')), findsNothing);



      expect(find.byKey(const Key('zoom_out_btn')), findsNothing);



      expect(find.byKey(const Key('zoom_reset_btn')), findsNothing);



      expect(find.textContaining('Nivel 1: Vista General'), findsNothing);



      // Verifica InteractiveViewer



      expect(find.byKey(const Key('panoramic_interactive_viewer')), findsOneWidget);



      // Verifica hallazgos en panel de detalle (O-137)



      expect(find.textContaining('Pieza 36'), findsWidgets);



      expect(find.textContaining('82'), findsWidgets);



      // Verifica botones de revisión O-065 y validación O-068



      expect(find.byKey(const Key('open_review_modal_btn')), findsOneWidget);



      expect(find.byKey(const Key('save_review_btn')), findsOneWidget);



    });



    testWidgets('2. Validación final O-068: confirma y guarda en backend', (tester) async {



      tester.view.physicalSize = const Size(800, 1200);



      tester.view.devicePixelRatio = 1.0;



      addTearDown(() {



        tester.view.resetPhysicalSize();



        tester.view.resetDevicePixelRatio();



      });



      final mockRepo = MockRadiographRepository();



      await tester.pumpWidget(



        MaterialApp(



          home: O032AiPanoramicViewerScreen(



            radiographId: 'rad-test-uuid',



            patientId: 'patient-test-uuid',



            patientName: 'Carlos Valdivia',



            imageUrl: '/api/v1/media/radiographs/sample.png',



            repository: mockRepo,



          ),



        ),



      );



      await tester.pumpAndSettle();



      // Pulsar botón Validar (O-068)



      final saveBtn = find.byKey(const Key('save_review_btn'));



      expect(saveBtn, findsOneWidget);



      await tester.tap(saveBtn);



      await tester.pumpAndSettle();



      // Se abre diálogo O-068



      expect(find.textContaining('O-068 · Validación Clínica Final'), findsOneWidget);



      // Vincular procedimiento al hallazgo antes de aprobar
      final linkBtn = find.byKey(const Key('link_proc_btn_caries_1'));
      expect(linkBtn, findsOneWidget);
      await tester.tap(linkBtn);
      await tester.pumpAndSettle();
      final procItem = find.text('Resina Compuesta');
      expect(procItem, findsOneWidget);
      await tester.tap(procItem);
      await tester.pumpAndSettle();
      final approveBtn = find.byKey(const Key('approve_validation_btn'));



      expect(approveBtn, findsOneWidget);



      await tester.tap(approveBtn);



      await tester.pumpAndSettle();



      // Verificar que el repositorio recibió la llamada de revisión



      expect(mockRepo.reviewCalled, isTrue);



      expect(mockRepo.lastReviewPayload, isNotNull);



      final reviewed = mockRepo.lastReviewPayload!['findings_review'] as List;



      expect(reviewed.isNotEmpty, isTrue);



      expect(reviewed.first['action'], 'CONFIRMED');



      expect(reviewed.first['tooth_fdi'], 36);

      // Verificar pantalla oficial O-068 Cierre de Caso
      expect(find.text('Cierre de Caso'), findsOneWidget);
      expect(find.text('DENTISCAN · CLÍNICA'), findsOneWidget);
      expect(find.text('Hallazgos aprobados'), findsOneWidget);
      expect(find.text('Trazabilidad del historial clínico'), findsOneWidget);
      expect(find.text('DETALLE'), findsOneWidget);
      expect(find.text('Listo para plan'), findsOneWidget);
      expect(find.byKey(const Key('generate_plan_btn')), findsOneWidget);



    });



    testWidgets('3. Edición unificada O-009 en hallazgo IA: precarga de descripción IA, corrección profesional persistente, O-065 y cancelación inmutable', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockRepo = MockRadiographRepository();
      final mockTreatRepo = TreatmentRepository(dio: Dio(), secureStorage: const FlutterSecureStorage());
      final mockBudgetRepo = BudgetRepository(dio: Dio(), secureStorage: const FlutterSecureStorage());

      await tester.pumpWidget(
        MaterialApp(
          home: O032AiPanoramicViewerScreen(
            radiographId: 'rad-test-uuid',
            patientId: 'patient-test-uuid',
            patientName: 'Carlos Valdivia',
            imageUrl: '/api/v1/media/radiographs/sample.png',
            repository: mockRepo,
            treatmentRepository: mockTreatRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. O-006 muestra inicialmente la descripción original generada por la IA
      expect(find.textContaining('Posible lesión cariosa localizada en la pieza 36'), findsOneWidget);

      // 2. Abrir edición en hallazgo IA caries_1 mediante botón lápiz
      final editBtn = find.byKey(const Key('edit_finding_caries_1'));
      expect(editBtn, findsOneWidget);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      // 3. Verifica que abre O-009 con título 'Editar Hallazgo y Tratamiento' y botón 'Guardar Cambios'
      expect(find.text('Editar Hallazgo y Tratamiento'), findsOneWidget);
      expect(find.text('Guardar Cambios'), findsOneWidget);

      // 4. VERIFICACIÓN PRINCIPAL: 'ANOTACIÓN CLÍNICA' contiene exactamente la descripción de IA de O-006
      final notesInputFinder = find.byKey(const Key('o009_notes_input'));
      expect(notesInputFinder, findsOneWidget);
      final notesInputWidget = tester.widget<TextField>(notesInputFinder);
      expect(notesInputWidget.controller?.text, contains('Posible lesión cariosa localizada en la pieza 36'));

      // 5. El odontólogo modifica el texto de la anotación clínica
      const professionalEditedText = 'Caries oclusal profunda verificada por odontólogo en pieza 36.';
      await tester.enterText(notesInputFinder, professionalEditedText);
      await tester.pumpAndSettle();

      // 6. Modificar severidad a D3 y prioridad a Alta
      await tester.tap(find.byKey(const Key('o009_sev_D3')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('o009_prio_Alta')));
      await tester.pumpAndSettle();

      // 7. Guardar cambios clínicos
      final saveBtn = find.byKey(const Key('add_to_budget_btn'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // 8. Retorna a O-006 con el texto editado por el odontólogo mostrado en la tarjeta
      expect(find.text('Editar Hallazgo y Tratamiento'), findsNothing);
      expect(find.text(professionalEditedText), findsOneWidget);
      expect(find.text('D3 · Inicial'), findsWidgets);
      expect(find.text('Prioridad Alta'), findsWidgets);

      // 9. La anotación permanece en estado PENDIENTE (no se aprueba automáticamente por editar descripción)
      final checkOutline = tester.widget<IconButton>(find.byKey(const Key('accept_finding_caries_1')));
      expect(checkOutline.tooltip, 'Aceptar hallazgo');

      // 10. SEGUNDA EDICIÓN: al volver a abrir O-009, debe aparecer el texto profesional modificado, no el original de IA
      await tester.tap(find.byKey(const Key('edit_finding_caries_1')));
      await tester.pumpAndSettle();
      expect(find.text('Editar Hallazgo y Tratamiento'), findsOneWidget);
      final secondNotesWidget = tester.widget<TextField>(find.byKey(const Key('o009_notes_input')));
      expect(secondNotesWidget.controller?.text, professionalEditedText);

      // 11. CANCELACIÓN INMUTABLE: si modifica pero cancela (botón atrás), no se persiste el cambio temporal
      await tester.enterText(find.byKey(const Key('o009_notes_input')), 'Texto que será descartado por cancelar');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('o009_back_btn')));
      await tester.pumpAndSettle();
      expect(find.text(professionalEditedText), findsOneWidget);
      expect(find.text('Texto que será descartado por cancelar'), findsNothing);

      // 12. O-065 registra la corrección profesional y preserva trazabilidad
      final o065Btn = find.byKey(const Key('open_review_modal_btn'));
      await tester.ensureVisible(o065Btn);
      await tester.tap(o065Btn);
      await tester.pumpAndSettle();
      expect(find.textContaining('O-065 · Revisión de Hallazgos'), findsOneWidget);
      expect(find.textContaining('Corrección profesional: $professionalEditedText'), findsOneWidget);
      await tester.tap(find.byKey(const Key('close_review_btn')));
      await tester.pumpAndSettle();
    });



    testWidgets('4. Pantalla de Carga O-007 ofrece botón Analizar con Inteligencia Artificial', (tester) async {



      tester.view.physicalSize = const Size(800, 1200);



      tester.view.devicePixelRatio = 1.0;



      addTearDown(() {



        tester.view.resetPhysicalSize();



        tester.view.resetDevicePixelRatio();



      });



      await tester.pumpWidget(



        const MaterialApp(



          home: O030UploadRadiographScreen(



            patientId: 'p-123',



            patientName: 'Carlos Valdivia',



          ),



        ),



      );



      await tester.pumpAndSettle();



      // Verificar título O-007



      expect(find.textContaining('O-007 · Subir Radiografía'), findsOneWidget);



      // Verificar que existe el botón de análisis IA



      final aiBtn = find.byKey(const Key('upload_and_analyze_ai_btn'));



      expect(aiBtn, findsOneWidget);



      expect(find.textContaining('Analizar con Inteligencia Artificial'), findsOneWidget);



    });



    testWidgets('5. Modal de Capas O-156 y Filtro de Confianza O-140', (tester) async {



      tester.view.physicalSize = const Size(800, 1200);



      tester.view.devicePixelRatio = 1.0;



      addTearDown(() {



        tester.view.resetPhysicalSize();



        tester.view.resetDevicePixelRatio();



      });



      final mockRepo = MockRadiographRepository();



      await tester.pumpWidget(



        MaterialApp(



          home: O032AiPanoramicViewerScreen(



            radiographId: 'rad-test-uuid',



            patientId: 'patient-test-uuid',



            patientName: 'Carlos Valdivia',



            imageUrl: '/api/v1/media/radiographs/sample.png',



            repository: mockRepo,



          ),



        ),



      );



      await tester.pumpAndSettle();



      // Abrir Capas O-156



      final layersBtn = find.byKey(const Key('layers_btn'));



      await tester.tap(layersBtn);



      await tester.pumpAndSettle();



      expect(find.textContaining('O-156 · Capas del Visor'), findsOneWidget);



      expect(find.textContaining('Dientes FDI (32 piezas)'), findsOneWidget);



      expect(find.textContaining('Lesiones de Caries'), findsOneWidget);



      // Cerrar modal



      await tester.tap(find.byIcon(Icons.close));



      await tester.pumpAndSettle();



      // Abrir Filtro O-140



      final filterBtn = find.byKey(const Key('conf_filter_chip'));



      await tester.ensureVisible(filterBtn);



      await tester.pumpAndSettle();



      await tester.tap(filterBtn);



      await tester.pumpAndSettle();



      expect(find.textContaining('O-064 · Filtro de Confianza (O-140)'), findsOneWidget);



    });



    testWidgets('6. Configuración Predeterminada de Capas O-141/O-006 y Gobernanza Fail-Closed', (tester) async {



      tester.view.physicalSize = const Size(800, 1200);



      tester.view.devicePixelRatio = 1.0;



      addTearDown(() {



        tester.view.resetPhysicalSize();



        tester.view.resetDevicePixelRatio();



      });



      final mockRepo = MockRadiographRepository();



      await tester.pumpWidget(



        MaterialApp(



          home: O032AiPanoramicViewerScreen(



            radiographId: 'rad-test-uuid',



            patientId: 'patient-test-uuid',



            patientName: 'Carlos Valdivia',



            imageUrl: '/api/v1/media/radiographs/sample.png',



            repository: mockRepo,



          ),



        ),



      );



      await tester.pumpAndSettle();



      // Verificar chips en barra superior O-006



      expect(find.byKey(const Key('toggle_caries_fdi_chip')), findsOneWidget);



      expect(find.textContaining('FDI Caries (1)'), findsOneWidget);



      // Verificar que la anotación muestra D1 · Inicial y el banner superior refleja la gobernanza fail-closed



      expect(find.textContaining('D1 · Inicial'), findsOneWidget);



      expect(find.textContaining('Gobernanza Fail-Closed'), findsWidgets);



      // Abrir modal de capas O-156 para verificar interruptores predeterminados



      final layersBtn = find.byKey(const Key('layers_btn'));



      await tester.tap(layersBtn);



      await tester.pumpAndSettle();



      // Verificar estado de los switches



      final switchCariesFdi = tester.widget<SwitchListTile>(find.byKey(const Key('modal_layer_caries_fdi')));



      expect(switchCariesFdi.value, isTrue);



      final switchTeeth = tester.widget<SwitchListTile>(find.byKey(const Key('modal_layer_teeth')));



      expect(switchTeeth.value, isFalse);



      final switchCaries = tester.widget<SwitchListTile>(find.byKey(const Key('modal_layer_caries')));



      expect(switchCaries.value, isFalse);



      final switchMasks = tester.widget<SwitchListTile>(find.byKey(const Key('modal_layer_masks')));



      expect(switchMasks.value, isTrue);



      final switchFindings = tester.widget<SwitchListTile>(find.byKey(const Key('modal_layer_findings')));



      expect(switchFindings.value, isFalse);



      // Cerrar modal



      await tester.tap(find.byIcon(Icons.close));



      await tester.pumpAndSettle();



    });



    testWidgets('7. Visor Horizontal O-163: entrada fullscreen, panel lateral derecho 320px y salida', (tester) async {



      tester.view.physicalSize = const Size(1200, 800);



      tester.view.devicePixelRatio = 1.0;



      addTearDown(() {



        tester.view.resetPhysicalSize();



        tester.view.resetDevicePixelRatio();



      });



      final mockRepo = MockRadiographRepository();



      await tester.pumpWidget(



        MaterialApp(



          home: O032AiPanoramicViewerScreen(



            radiographId: 'rad-test-uuid',



            patientId: 'patient-test-uuid',



            patientName: 'Carlos Valdivia',



            imageUrl: '/api/v1/media/radiographs/sample.png',



            repository: mockRepo,



          ),



        ),



      );



      await tester.pumpAndSettle();



      // Entrar en modo fullscreen landscape (Figma O-163)



      final fullscreenBtn = find.byKey(const Key('fullscreen_btn'));



      expect(fullscreenBtn, findsOneWidget);



      await tester.tap(fullscreenBtn);



      await tester.pumpAndSettle();



      // Verificar controles de O-163 en landscape



      expect(find.byKey(const Key('landscape_exit_btn')), findsOneWidget);



      expect(find.byKey(const Key('landscape_layers_btn')), findsOneWidget);



      expect(find.byKey(const Key('zoom_in_btn')), findsOneWidget);



      expect(find.byKey(const Key('zoom_out_btn')), findsOneWidget);



      expect(find.byKey(const Key('zoom_reset_btn')), findsOneWidget);



      expect(find.textContaining('O-163 · Radiografía Ampliada'), findsOneWidget);



      // Abrir panel lateral de capas (derecha, 320 px)



      await tester.tap(find.byKey(const Key('landscape_layers_btn')));



      await tester.pumpAndSettle();



      // Verificar que el panel lateral está visible



      expect(find.byKey(const Key('landscape_layers_panel')), findsOneWidget);



      expect(find.textContaining('Capas del Visor (O-163)'), findsOneWidget);



      expect(find.byKey(const Key('landscape_layer_caries_fdi')), findsOneWidget);



      expect(find.byKey(const Key('landscape_layer_teeth')), findsOneWidget);



      // Activar capa de todos los dientes en el panel lateral



      await tester.tap(find.byKey(const Key('landscape_layer_teeth')));



      await tester.pumpAndSettle();



      // Cerrar panel lateral



      await tester.tap(find.byKey(const Key('landscape_layers_close_btn')));



      await tester.pumpAndSettle();



      expect(find.byKey(const Key('landscape_layers_panel')), findsNothing);



      // Salir del modo fullscreen landscape hacia portrait



      await tester.tap(find.byKey(const Key('landscape_exit_btn')));



      await tester.pumpAndSettle();



      // Verificar que regresó a la vista portrait normal O-006 con las capas sincronizadas



      expect(find.textContaining('O-006 · Visor de Hallazgos IA'), findsOneWidget);



      // Verificar que los controles de zoom exclusivos de O-163 desaparecieron inmediatamente



      expect(find.byKey(const Key('zoom_in_btn')), findsNothing);



      expect(find.byKey(const Key('zoom_out_btn')), findsNothing);



      expect(find.byKey(const Key('zoom_reset_btn')), findsNothing);



      expect(find.textContaining('Nivel 1: Vista General'), findsNothing);



      // Verificar que solo permanecen fullscreen_btn y layers_btn sobre la radiografía



      expect(find.byKey(const Key('fullscreen_btn')), findsOneWidget);



      expect(find.byKey(const Key('layers_btn')), findsOneWidget);



      expect(find.byKey(const Key('o065_history_btn')), findsOneWidget);



    });



    testWidgets('8. Figma O-141: Estado sin hallazgo seleccionado, tratamientos adicionales y switch U-Net', (tester) async {



      tester.view.physicalSize = const Size(800, 1200);



      tester.view.devicePixelRatio = 1.0;



      addTearDown(() {



        tester.view.resetPhysicalSize();



        tester.view.resetDevicePixelRatio();



      });



      final mockRepo = MockRadiographRepository();



      await tester.pumpWidget(



        MaterialApp(



          home: O032AiPanoramicViewerScreen(



            radiographId: 'rad-test-uuid',



            patientId: 'patient-test-uuid',



            patientName: 'Carlos Valdivia',



            imageUrl: '/api/v1/media/radiographs/sample.png',



            repository: mockRepo,



          ),



        ),



      );



      await tester.pumpAndSettle();



      // Verificar que inicialmente se muestra la tarjeta O-141 (Sin selección)



      expect(find.byKey(const Key('o141_no_selection_card')), findsOneWidget);



      expect(find.text('Selecciona un hallazgo'), findsOneWidget);



      expect(find.text('Apoyo diagnóstico · Revisión profesional'), findsOneWidget);



      // Verificar encabezado de predicciones preliminares de Figma



      expect(find.textContaining('PREDICCIONES PRELIMINARES. REVISA PIEZA, SEVERIDAD Y CONFIANZA'), findsOneWidget);



      // Desplazar el panel inferior para mostrar los controles inferiores



      await tester.drag(find.byType(Scrollable).last, const Offset(0, -350));



      await tester.pumpAndSettle();



      // Verificar botón de añadir tratamiento adicional



      final addTxBtn = find.byKey(const Key('add_additional_treatment_btn'));



      expect(addTxBtn, findsOneWidget);



      await tester.tap(addTxBtn);



      await tester.pumpAndSettle();



      // Pantalla O-009 Añadir Tratamiento



      expect(find.text('Añadir Tratamiento'), findsOneWidget);



      expect(find.byKey(const Key('o009_search_catalog_field')), findsOneWidget);



      // Abrir O-010 Búsqueda de catálogo



      await tester.tap(find.byKey(const Key('o009_search_catalog_field')));



      await tester.pumpAndSettle();



      expect(find.text('Catálogo de Procedimientos'), findsOneWidget);



      // Seleccionar un procedimiento real del catálogo (ej: Resina Compuesta)



      final procFinder = find.text('Resina Compuesta');



      expect(procFinder, findsWidgets);



      await tester.tap(procFinder.first);



      await tester.pumpAndSettle();



      // De vuelta en O-009 con datos precargados



      expect(find.text('Añadir Tratamiento'), findsOneWidget);



      expect(find.byKey(const Key('add_to_budget_btn')), findsOneWidget);



      await tester.tap(find.byKey(const Key('add_to_budget_btn')));



      await tester.pumpAndSettle();



      // Verificar que el tratamiento aparece listado en O-006



      // Verificar que el tratamiento aparece como ANOTACIÓN 02 con badge Añadido
      expect(find.text('ANOTACIÓN 02'), findsOneWidget);
      expect(find.text('Resina Compuesta'), findsWidgets);
      expect(find.text('Añadido'), findsWidgets);



      // Desplazar un poco más para centrar el switch de segmentación



      await tester.drag(find.byType(Scrollable).last, const Offset(0, -160));



      await tester.pumpAndSettle();



      // Verificar conmutación de switch de segmentación Attention U-Net



      final unetSwitch = find.byKey(const Key('toggle_unet_segmentation_bottom_switch'));



      expect(unetSwitch, findsOneWidget);



      await tester.tap(unetSwitch);



      await tester.pumpAndSettle();



    });



    testWidgets('9. Figma O-006: Estado con hallazgo seleccionado y deselección hacia O-141', (tester) async {



      tester.view.physicalSize = const Size(800, 1200);



      tester.view.devicePixelRatio = 1.0;



      addTearDown(() {



        tester.view.resetPhysicalSize();



        tester.view.resetDevicePixelRatio();



      });



      final mockRepo = MockRadiographRepository();



      await tester.pumpWidget(



        MaterialApp(



          home: O032AiPanoramicViewerScreen(



            radiographId: 'rad-test-uuid',



            patientId: 'patient-test-uuid',



            patientName: 'Carlos Valdivia',



            imageUrl: '/api/v1/media/radiographs/sample.png',



            repository: mockRepo,



          ),



        ),



      );



      await tester.pumpAndSettle();



      // Tocar la tarjeta de la lesión caries_1 para seleccionarla



      final findingCard = find.byKey(const Key('finding_card_caries_1'));



      expect(findingCard, findsOneWidget);



      await tester.tap(findingCard);



      await tester.pumpAndSettle();



      // Verificar que ahora se muestra la tarjeta O-006 (Con selección)



      expect(find.byKey(const Key('o006_selected_finding_card')), findsOneWidget);



      expect(find.textContaining('Pieza 36'), findsWidgets);



      expect(find.textContaining('Primer molar inferior izquierdo'), findsOneWidget);



      expect(find.text('Confianza del modelo'), findsOneWidget);



      expect(find.text('82,5 %'), findsOneWidget);



      // Deseleccionar usando el botón de cerrar en la tarjeta



      final deselectBtn = find.byKey(const Key('deselect_finding_btn'));



      expect(deselectBtn, findsOneWidget);



      await tester.tap(deselectBtn);



      await tester.pumpAndSettle();



      // Verificar que regresó al estado O-141 sin selección



      expect(find.byKey(const Key('o141_no_selection_card')), findsOneWidget);



      expect(find.text('Selecciona un hallazgo'), findsOneWidget);



    });



    testWidgets('10. Heurística de Prioridad Operativa y Acciones Aceptar / Descartar / Recuperar', (tester) async {



      tester.view.physicalSize = const Size(800, 1200);



      tester.view.devicePixelRatio = 1.0;



      addTearDown(() {



        tester.view.resetPhysicalSize();



        tester.view.resetDevicePixelRatio();



      });



      final mockRepo = MockRadiographRepository();



      await tester.pumpWidget(



        MaterialApp(



          home: O032AiPanoramicViewerScreen(



            radiographId: 'rad-test-uuid',



            patientId: 'patient-test-uuid',



            patientName: 'Carlos Valdivia',



            imageUrl: '/api/v1/media/radiographs/sample.png',



            repository: mockRepo,



          ),



        ),



      );



      await tester.pumpAndSettle();



      // En el sample mock, la pieza 36 está distante del hallazgo de diente impactado en 83% de ancho -> Prioridad Baja



      expect(find.textContaining('Prioridad Baja'), findsWidgets);



      // 1. Origen IA presente, sin badge redundante de Confirmado/Descartado/Pendiente junto a prioridad



      expect(find.text('IA'), findsWidgets);



      expect(find.text('Confirmado'), findsNothing);



      expect(find.text('Descartado'), findsNothing);



      // 2. Pulsar Aceptar en la anotación: transición a CONFIRMADO (verde y elevado)



      final acceptBtn = find.byKey(const Key('accept_finding_caries_1'));



      expect(acceptBtn, findsOneWidget);



      await tester.tap(acceptBtn);



      await tester.pumpAndSettle();



      // CASO B: Sin procedimiento, abre modal de selección
      expect(find.text('Seleccionar tratamiento'), findsOneWidget);
      final procTile10 = find.text('Resina Compuesta');
      expect(procTile10, findsOneWidget);
      await tester.tap(procTile10);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle), findsOneWidget);



      expect(find.text('IA'), findsWidgets);



      expect(find.text('Confirmado'), findsNothing);



      // 3. Pulsar Descartar en la anotación: transición a DESCARTADO (rojo y tachado)



      final discardBtn = find.byKey(const Key('discard_finding_caries_1'));



      expect(discardBtn, findsOneWidget);



      await tester.tap(discardBtn);



      await tester.pumpAndSettle();



      expect(find.byIcon(Icons.delete), findsOneWidget);



      expect(find.text('Recuperar hallazgo'), findsNothing); // Sin botón redundante



      expect(find.text('IA'), findsWidgets);



      // 4. Alternar a Confirmado pulsando el mismo botón Aceptar sobre la anotación descartada



      await tester.tap(acceptBtn);



      await tester.pumpAndSettle();



      expect(find.byIcon(Icons.check_circle), findsOneWidget);



      expect(find.text('Recuperar hallazgo'), findsNothing);



    });



    testWidgets('11. Estados Visuales de Anotaciones según Figma O-006: Pendiente, Confirmado, Descartado y Sombra', (tester) async {



      tester.view.physicalSize = const Size(800, 1200);



      tester.view.devicePixelRatio = 1.0;



      addTearDown(() {



        tester.view.resetPhysicalSize();



        tester.view.resetDevicePixelRatio();



      });



      final mockRepo = MockRadiographRepository();



      await tester.pumpWidget(



        MaterialApp(



          home: O032AiPanoramicViewerScreen(



            radiographId: 'rad-test-uuid',



            patientId: 'patient-test-uuid',



            patientName: 'Carlos Valdivia',



            imageUrl: '/api/v1/media/radiographs/sample.png',



            repository: mockRepo,



          ),



        ),



      );



      await tester.pumpAndSettle();



      // Caso 1: Anotación con badge de origen «IA», botones plomos neutros, sin badge Confirmado



      expect(find.text('IA'), findsWidgets);



      expect(find.text('Confirmado'), findsNothing);



      expect(find.byType(CustomPaint), findsWidgets);



      // Caso 2: Pulsar Aceptar -> Estado Confirmado (verde, elevado con sombra inferior)



      final acceptBtn = find.byKey(const Key('accept_finding_caries_1'));



      expect(acceptBtn, findsOneWidget);



      await tester.tap(acceptBtn);



      await tester.pumpAndSettle();



      // CASO B: Sin procedimiento, abre selector flotante
      expect(find.text('Seleccionar tratamiento'), findsOneWidget);
      final procTile11 = find.text('Resina Compuesta');
      expect(procTile11, findsOneWidget);
      await tester.tap(procTile11);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle), findsOneWidget);



      // Caso 3: Pulsar Eliminar -> Estado Descartado (rojo, tachado, sombra interior superior, SIN recuperar hallazgo)



      final discardBtn = find.byKey(const Key('discard_finding_caries_1'));



      expect(discardBtn, findsOneWidget);



      await tester.tap(discardBtn);



      await tester.pumpAndSettle();



      expect(find.byIcon(Icons.delete), findsOneWidget);



      expect(find.text('Recuperar hallazgo'), findsNothing);



      // Caso 4: Alternar de vuelta a Confirmado pulsando Aceptar sobre la anotación descartada



      await tester.tap(acceptBtn);



      await tester.pumpAndSettle();



      expect(find.byIcon(Icons.check_circle), findsOneWidget);



      expect(find.text('Recuperar hallazgo'), findsNothing);



      // Caso 5: Abrir O-065 y verificar historial sincronizado



      final historyBtn = find.byKey(const Key('o065_history_btn'));



      expect(historyBtn, findsOneWidget);



      await tester.tap(historyBtn);



      await tester.pumpAndSettle();



      expect(find.textContaining('O-065 · Revisión de Hallazgos'), findsOneWidget);



      expect(find.textContaining('CONFIRMED'), findsWidgets);



      await tester.tap(find.byIcon(Icons.close));



      await tester.pumpAndSettle();



      // Caso 6: Navegar a O-163 horizontal y regresar -> Conservar estados



      final fullscreenBtn = find.byKey(const Key('fullscreen_btn'));



      await tester.tap(fullscreenBtn);



      await tester.pumpAndSettle();



      expect(find.byKey(const Key('landscape_exit_btn')), findsOneWidget);



      await tester.tap(find.byKey(const Key('landscape_exit_btn')));



      await tester.pumpAndSettle();



      expect(find.byIcon(Icons.check_circle), findsOneWidget);



    });



    testWidgets('12. Flujo completo O-009 y O-010: Selección de piezas, odontograma modal, catálogo y validación', (tester) async {



      tester.view.physicalSize = const Size(800, 1400);



      tester.view.devicePixelRatio = 1.0;



      addTearDown(() {



        tester.view.resetPhysicalSize();



        tester.view.resetDevicePixelRatio();



      });



      final dio = Dio();



      const storage = FlutterSecureStorage();



      final treatmentRepo = TreatmentRepository(dio: dio, secureStorage: storage);



      final budgetRepo = BudgetRepository(dio: dio, secureStorage: storage);



      await tester.pumpWidget(



        MaterialApp(



          home: O009AddTreatmentScreen(



            patientId: 'patient-test-uuid',



            patientName: 'Carlos Valdivia',



            initialToothFdi: 22,



            initialSeverity: 'D1',



            initialPriority: 'Media',



            treatmentRepository: treatmentRepo,



            budgetRepository: budgetRepo,



          ),



        ),



      );



      await tester.pumpAndSettle();



      // 1. Verificar encabezado y campos de O-009



      expect(find.text('Añadir Tratamiento'), findsOneWidget);



      expect(find.byKey(const Key('o009_clear_btn')), findsOneWidget);



      expect(find.byKey(const Key('o009_search_catalog_field')), findsOneWidget);



      expect(find.textContaining('Pieza 22 · Incisivo lateral superior izquierdo'), findsOneWidget);



      // Botón Añadir al Presupuesto inicialmente deshabilitado (sin procedimiento ni precio)



      final addBtnFinder = find.byKey(const Key('add_to_budget_btn'));



      expect(addBtnFinder, findsOneWidget);



      final elevatedBtn = tester.widget<ElevatedButton>(addBtnFinder);



      expect(elevatedBtn.onPressed, isNull);



      // 2. Probar selección horizontal de cuadrante (FDI 22 -> Cuadrante 2: 21..28)



      expect(find.byKey(const Key('fdi_chip_21')), findsOneWidget);



      expect(find.byKey(const Key('fdi_chip_28')), findsOneWidget);



      await tester.tap(find.byKey(const Key('fdi_chip_24')));



      await tester.pumpAndSettle();



      expect(find.textContaining('Pieza 24 · Primer premolar superior izquierdo'), findsOneWidget);



      // 3. Abrir Odontograma Visual Completo (según Figma O-046 / O-009)
      final fullOdontoBtn = find.byKey(const Key('open_full_odontogram_btn'));
      expect(fullOdontoBtn, findsOneWidget);
      await tester.tap(fullOdontoBtn);
      await tester.pumpAndSettle();

      // Verificar pantalla O-046 Odontograma Visual con radiografía y carruseles
      expect(find.text('Odontograma'), findsOneWidget);
      expect(find.text('Seleccionar Pieza'), findsOneWidget);
      expect(find.byKey(const Key('odontogram_fdi_search_input')), findsOneWidget);
      expect(find.text('MAXILAR SUPERIOR'), findsOneWidget);
      expect(find.text('MANDÍBULA INFERIOR'), findsOneWidget);
      expect(find.byKey(const Key('odontogram_expand_viewer_btn')), findsOneWidget);

      // Tocar pieza 36 en el carrusel de mandíbula inferior
      final tooth36Btn = find.byKey(const Key('tooth_btn_36'));
      expect(tooth36Btn, findsOneWidget);
      await tester.tap(tooth36Btn);
      await tester.pumpAndSettle();

      // Verificar tarjeta inferior con pieza 36
      expect(find.byKey(const Key('odontogram_selected_tooth_card')), findsOneWidget);
      expect(find.textContaining('36'), findsWidgets);

      // Confirmar selección para retornar a O-009
      final confirmBtn = find.byKey(const Key('confirm_odontogram_selection_btn'));
      expect(confirmBtn, findsOneWidget);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      // Ahora en O-009 el cuadrante activo es el 3 (31..38) y la pieza seleccionada es 36
      expect(find.textContaining('Pieza 36 · Primer molar inferior izquierdo'), findsOneWidget);
      expect(find.byKey(const Key('fdi_chip_31')), findsOneWidget);
      expect(find.byKey(const Key('fdi_chip_38')), findsOneWidget);

      // 4. Probar Severidad (D1..D4) y Prioridad (Baja, Media, Alta)



      await tester.tap(find.byKey(const Key('o009_sev_D3')));



      await tester.pumpAndSettle();



      await tester.tap(find.byKey(const Key('o009_prio_Alta')));



      await tester.pumpAndSettle();



      // 5. Navegar a O-010 Catálogo de Procedimientos



      await tester.tap(find.byKey(const Key('o009_search_catalog_field')));



      await tester.pumpAndSettle();



      expect(find.text('Catálogo de Procedimientos'), findsOneWidget);



      // 6. Buscar procedimiento inexistente -> debe mostrar botón para agregar



      await tester.enterText(find.byKey(const Key('o010_search_input')), 'Tratamiento Láser Especial');



      await tester.pumpAndSettle();



      expect(find.byKey(const Key('o010_add_custom_procedure_btn')), findsOneWidget);



      expect(find.textContaining('se guardará en tu catálogo de Ajustes'), findsOneWidget);



      // 7. Limpiar búsqueda y seleccionar un procedimiento existente (Resina Compuesta)



      await tester.enterText(find.byKey(const Key('o010_search_input')), 'Resina Compuesta');



      await tester.pumpAndSettle();



      final resinaItem = find.widgetWithText(InkWell, 'Resina Compuesta');



      expect(resinaItem, findsOneWidget);



      await tester.tap(resinaItem);



      await tester.pumpAndSettle();



      // 8. De vuelta en O-009: datos precargados automáticamente



      expect(find.text('Añadir Tratamiento'), findsOneWidget);



      expect(find.text('Resina Compuesta'), findsOneWidget);



      final priceField = tester.widget<TextField>(find.byKey(const Key('o009_price_input')));



      expect(priceField.controller?.text, '120.00');



      // Botón Añadir al Presupuesto ahora debe estar habilitado



      final addBtnAfter = tester.widget<ElevatedButton>(find.byKey(const Key('add_to_budget_btn')));



      expect(addBtnAfter.onPressed, isNotNull);



      // 9. Probar botón Limpiar formulario (o009_clear_btn)



      await tester.tap(find.byKey(const Key('o009_clear_btn')));



      await tester.pumpAndSettle();



      final priceAfterClear = tester.widget<TextField>(find.byKey(const Key('o009_price_input')));



      expect(priceAfterClear.controller?.text, '');



      final addBtnCleared = tester.widget<ElevatedButton>(find.byKey(const Key('add_to_budget_btn')));



      expect(addBtnCleared.onPressed, isNull);



      // 10. Probar Cancelar -> sale sin error



      await tester.tap(find.byKey(const Key('cancel_treatment_btn')));



      await tester.pumpAndSettle();



    });



    testWidgets('13. Colores de Severidad/Prioridad en O-009 y Unidades de Duración en Catálogo (O-079, O-080, O-010, O-009)', (tester) async {



      tester.view.physicalSize = const Size(800, 1400);



      tester.view.devicePixelRatio = 1.0;



      addTearDown(() {



        tester.view.resetPhysicalSize();



        tester.view.resetDevicePixelRatio();



      });



      final dio = Dio();



      const storage = FlutterSecureStorage();



      final treatmentRepo = TreatmentRepository(dio: dio, secureStorage: storage);



      final budgetRepo = BudgetRepository(dio: dio, secureStorage: storage);



      // 1. Probar Colores de Severidad y Prioridad en O-009



      await tester.pumpWidget(



        MaterialApp(



          home: O009AddTreatmentScreen(



            patientId: 'patient-test-uuid',



            initialToothFdi: 22,



            initialSeverity: 'D1',



            initialPriority: 'Media',



            treatmentRepository: treatmentRepo,



            budgetRepository: budgetRepo,



          ),



        ),



      );



      await tester.pumpAndSettle();



      // Helper para verificar color de fondo de AnimatedContainer



      Color getAnimatedContainerColor(Key key) {

        final containerFinder = find.descendant(

          of: find.byKey(key),

          matching: find.byType(AnimatedContainer),

        );

        final container = tester.widget<AnimatedContainer>(containerFinder);

        final box = container.decoration as BoxDecoration;

        return box.color!;

      }



      // Inicial: D1 seleccionado debe ser verde (#16A34A), D2/D3/D4 neutros



      expect(getAnimatedContainerColor(const Key('o009_sev_D1')), const Color(0xFF16A34A));



      expect(getAnimatedContainerColor(const Key('o009_sev_D2')), isNot(const Color(0xFF16A34A)));



      // Tocar D2: amarillo oscuro (#CA8A04)



      await tester.tap(find.byKey(const Key('o009_sev_D2')));



      await tester.pumpAndSettle();



      expect(getAnimatedContainerColor(const Key('o009_sev_D2')), const Color(0xFFCA8A04));



      expect(getAnimatedContainerColor(const Key('o009_sev_D1')), isNot(const Color(0xFF16A34A)));



      // Tocar D3: naranja oscuro (#EA580C)



      await tester.tap(find.byKey(const Key('o009_sev_D3')));



      await tester.pumpAndSettle();



      expect(getAnimatedContainerColor(const Key('o009_sev_D3')), const Color(0xFFEA580C));



      // Tocar D4: rojo (#DC2626)



      await tester.tap(find.byKey(const Key('o009_sev_D4')));



      await tester.pumpAndSettle();



      expect(getAnimatedContainerColor(const Key('o009_sev_D4')), const Color(0xFFDC2626));



      // Prioridad Inicial: Media seleccionada debe ser naranja (#F97316)



      expect(getAnimatedContainerColor(const Key('o009_prio_Media')), const Color(0xFFF97316));



      // Tocar Prioridad Baja: verde (#16A34A)



      await tester.tap(find.byKey(const Key('o009_prio_Baja')));



      await tester.pumpAndSettle();



      expect(getAnimatedContainerColor(const Key('o009_prio_Baja')), const Color(0xFF16A34A));



      // Tocar Prioridad Alta: rojo (#DC2626)



      await tester.tap(find.byKey(const Key('o009_prio_Alta')));



      await tester.pumpAndSettle();



      expect(getAnimatedContainerColor(const Key('o009_prio_Alta')), const Color(0xFFDC2626));



      // 2. Probar creación de procedimientos en Ajustes con minutos, horas, días, semanas, meses



      final proc45m = await treatmentRepo.createProcedure(



        name: 'Limpieza Básica',



        category: 'PREVENCION',



        price: 80.0,



        durationValue: 45,



        durationUnit: 'minutos',



      );



      expect(proc45m['duration_value'], 45);



      expect(proc45m['duration_unit'], 'minutos');



      final proc2h = await treatmentRepo.createProcedure(



        name: 'Cirugía Compleja',



        category: 'CIRUGIA',



        price: 300.0,



        durationValue: 2,



        durationUnit: 'horas',



      );



      expect(proc2h['duration_value'], 2);



      expect(proc2h['duration_unit'], 'horas');



      final proc3d = await treatmentRepo.createProcedure(



        name: 'Férula Miorrelajante',



        category: 'REHABILITACION',



        price: 250.0,



        durationValue: 3,



        durationUnit: 'días',



      );



      expect(proc3d['duration_value'], 3);



      expect(proc3d['duration_unit'], 'días');



      final proc6s = await treatmentRepo.createProcedure(



        name: 'Alineadores Invisibles',



        category: 'ORTODONCIA',



        price: 1800.0,



        durationValue: 6,



        durationUnit: 'semanas',



      );



      expect(proc6s['duration_value'], 6);



      expect(proc6s['duration_unit'], 'semanas');



      final proc4m = await treatmentRepo.createProcedure(



        name: 'Control Postquirúrgico',



        category: 'CIRUGIA',



        price: 120.0,



        durationValue: 4,



        durationUnit: 'meses',



      );



      expect(proc4m['duration_value'], 4);



      expect(proc4m['duration_unit'], 'meses');



      // 3. Probar Formateo singular / plural



      expect(ProcedureDurationFormatter.format(1, 'minutos'), '1 minuto');



      expect(ProcedureDurationFormatter.format(45, 'minutos'), '45 minutos');



      expect(ProcedureDurationFormatter.format(1, 'horas'), '1 hora');



      expect(ProcedureDurationFormatter.format(2, 'horas'), '2 horas');



      expect(ProcedureDurationFormatter.format(1, 'días'), '1 día');



      expect(ProcedureDurationFormatter.format(3, 'días'), '3 días');



      expect(ProcedureDurationFormatter.format(1, 'semanas'), '1 semana');



      expect(ProcedureDurationFormatter.format(6, 'semanas'), '6 semanas');



      expect(ProcedureDurationFormatter.format(1, 'meses'), '1 mes');



      expect(ProcedureDurationFormatter.format(4, 'meses'), '4 meses');



      // 4. Probar edición de procedimiento (de 45 minutos a 2 horas)



      final updatedProc = await treatmentRepo.updateProcedure(



        proc45m['id'],



        durationValue: 2,



        durationUnit: 'horas',



      );



      expect(updatedProc['duration_value'], 2);



      expect(updatedProc['duration_unit'], 'horas');



      // 5. Probar navegación y selección en O-010 con precarga de "2 horas" en O-009



      await tester.tap(find.byKey(const Key('o009_search_catalog_field')));



      await tester.pumpAndSettle();



      // Buscar el procedimiento editado



      await tester.enterText(find.byKey(const Key('o010_search_input')), 'Limpieza Básica');



      await tester.pumpAndSettle();



      expect(find.text('2 horas'), findsOneWidget);



      // Seleccionar el procedimiento editado



      await tester.tap(find.widgetWithText(InkWell, 'Limpieza Básica'));



      await tester.pumpAndSettle();



      // De vuelta en O-009: valor 2 y unidad horas seleccionada



      final durField = tester.widget<TextField>(find.byKey(const Key('o009_duration_input')));



      expect(durField.controller?.text, '2');



      final unitDropdown = tester.widget<DropdownButton<String>>(find.byKey(const Key('o009_duration_unit_dropdown')));



      expect(unitDropdown.value, 'horas');



    });




    testWidgets('14. Odontograma Visual Completo y Visor Focalizado Horizontal (Figma O-046, O-009, O-163)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockRepo = MockRadiographRepository();
      final sampleAnalysis = mockRepo._sampleAnalysis();

      await tester.pumpWidget(
        MaterialApp(
          home: O046VisualOdontogramScreen(
            patientId: 'patient-test-uuid',
            patientName: 'Carlos Valdivia',
            analysisId: 'pano_anal_test_123',
            initialToothFdi: 36,
            radiographAnalysis: sampleAnalysis,
            radiographRepository: mockRepo,
            reviewedActions: const {
              'caries_1': {
                'action': 'CONFIRMED',
                'tooth_fdi': 36,
                'caries_id': 'caries_1',
              }
            },
          ),
        ),
      );

      await tester.pumpAndSettle();

      // A. Verificar elementos del Odontograma Visual
      expect(find.text('Odontograma'), findsOneWidget);
      expect(find.text('Seleccionar Pieza'), findsOneWidget);
      expect(find.byKey(const Key('odontogram_back_btn')), findsOneWidget);
      expect(find.byKey(const Key('odontogram_fdi_search_input')), findsOneWidget);
      expect(find.byKey(const Key('odontogram_expand_viewer_btn')), findsOneWidget);
      expect(find.text('Sin hallazgo activo'), findsOneWidget);
      expect(find.text('Hallazgo IA activo'), findsOneWidget);
      expect(find.text('Selección actual'), findsOneWidget);

      // B. Probar Buscador FDI
      await tester.enterText(find.byKey(const Key('odontogram_fdi_search_input')), '36');
      await tester.pumpAndSettle();
      expect(find.textContaining('Pieza 36'), findsWidgets);

      await tester.enterText(find.byKey(const Key('odontogram_fdi_search_input')), '99');
      await tester.pumpAndSettle();
      expect(find.textContaining('no pertenece a la dentición permanente'), findsOneWidget);

      // C. Probar Selección en Carruseles con Pieza 36 (que tiene caries confirmada)
      final tooth36Btn = find.byKey(const Key('tooth_btn_36'));
      expect(tooth36Btn, findsOneWidget);
      await tester.ensureVisible(tooth36Btn);
      await tester.tap(tooth36Btn, warnIfMissed: false);
      await tester.pumpAndSettle();

      // Pieza 36 tiene hallazgo confirmado en reviewedActions -> debe mostrar hallazgo activo
      expect(find.textContaining('Caries Dental (YOLO11-Caries)'), findsOneWidget);
      expect(find.text('Hallazgo IA Activo'), findsOneWidget);

      // D. Abrir Visor Ampliado Focalizado Horizontal
      final expandBtn = find.byKey(const Key('odontogram_expand_viewer_btn'));
      await tester.ensureVisible(expandBtn);
      await tester.tap(expandBtn, warnIfMissed: false);
      await tester.pumpAndSettle();

      // Verificar pantalla horizontal focalizada
      expect(find.byKey(const Key('focused_panoramic_interactive_viewer')), findsOneWidget);
      expect(find.byKey(const Key('focused_viewer_back_btn')), findsOneWidget);
      expect(find.byKey(const Key('focused_zoom_in_btn')), findsOneWidget);
      expect(find.byKey(const Key('focused_zoom_out_btn')), findsOneWidget);
      expect(find.byKey(const Key('focused_zoom_reset_btn')), findsOneWidget);
      expect(find.text('Selección Focalizada'), findsOneWidget);

      // Probar zoom in y reset
      await tester.tap(find.byKey(const Key('focused_zoom_in_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('focused_zoom_reset_btn')));
      await tester.pumpAndSettle();

      // Volver del visor focalizado al odontograma
      await tester.tap(find.byKey(const Key('focused_viewer_back_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Odontograma'), findsOneWidget);

      // E. Confirmar Selección
      final confirmBtn = find.byKey(const Key('confirm_odontogram_selection_btn'));
      expect(confirmBtn, findsOneWidget);
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn, warnIfMissed: false);
      await tester.pumpAndSettle();
    });
    testWidgets('15. Integración de Tratamientos Añadidos como Anotaciones O-160 y Switch de Mapas de Calor (Figma O-160, O-006, O-141, O-065, O-068)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final mockRepo = MockRadiographRepository();
      final sampleAnalysis = mockRepo._sampleAnalysis();
      final mockTreatRepo = TreatmentRepository(dio: Dio(), secureStorage: const FlutterSecureStorage());
      final mockBudgetRepo = BudgetRepository(dio: Dio(), secureStorage: const FlutterSecureStorage());

      await tester.pumpWidget(
        MaterialApp(
          home: O032AiPanoramicViewerScreen(
            radiographId: 'rad-test-15',
            patientId: 'patient-test-15',
            patientName: 'Carlos Mendoza',
            imageUrl: 'https://example.com/panoramic.png',
            repository: mockRepo,
            treatmentRepository: mockTreatRepo,
            budgetRepository: mockBudgetRepo,
            initialAnalysis: sampleAnalysis,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. O-006 muestra inicialmente ANOTACIÓN 01 correspondiente a IA
      expect(find.text('ANOTACIÓN 01'), findsOneWidget);
      expect(find.text('IA'), findsWidgets);

      // 2. O-009 permite añadir un tratamiento
      final addTxBtn = find.byKey(const Key('add_additional_treatment_btn'));
      expect(addTxBtn, findsOneWidget);
      await tester.ensureVisible(addTxBtn);
      await tester.tap(addTxBtn);
      await tester.pumpAndSettle();

      expect(find.text('Añadir Tratamiento'), findsOneWidget);

      // Seleccionar procedimiento Resina Compuesta
      await tester.tap(find.byKey(const Key('o009_search_catalog_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resina Compuesta').first);
      await tester.pumpAndSettle();

      // Seleccionar Severidad D3 y Prioridad Alta
      await tester.tap(find.byKey(const Key('o009_sev_D3')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('o009_prio_Alta')));
      await tester.pumpAndSettle();

      // Añadir al Presupuesto
      final addToBudgetBtn = find.byKey(const Key('add_to_budget_btn'));
      await tester.ensureVisible(addToBudgetBtn);
      await tester.tap(addToBudgetBtn);
      await tester.pumpAndSettle();

      // 3. Al volver, aparece ANOTACIÓN 02 con badge «Añadido»
      expect(find.text('ANOTACIÓN 02'), findsOneWidget);
      expect(find.text('Añadido'), findsWidgets);

      // 4. No aparece la antigua tarjeta independiente de presupuesto
      expect(find.textContaining('Pieza 22: Resina Compuesta • S/'), findsNothing);

      // 5. La nueva anotación incluye FDI, procedimiento, precio, duración, severidad, prioridad
      expect(find.text('Resina Compuesta'), findsWidgets);
      expect(find.textContaining('S/ 120.00'), findsWidgets);
      expect(find.textContaining('45 minutos'), findsWidgets);
      expect(find.text('D3 · Inicial'), findsWidgets);
      expect(find.text('Prioridad Alta'), findsWidgets);

      // 6. El nuevo tratamiento aparece aceptado en verde desde su creación
      expect(find.byIcon(Icons.check_circle), findsWidgets);

      // 7. Probar Eliminar (Papelera) en el tratamiento
      final discardIcons = find.byIcon(Icons.delete_outline);
      expect(discardIcons, findsWidgets);
      await tester.tap(discardIcons.last);
      await tester.pumpAndSettle();

      // 8. Se mantiene visible como ANOTACIÓN 02 pero en estado DESCARTADO
      expect(find.text('ANOTACIÓN 02'), findsOneWidget);

      // 9. Probar Aceptar para restaurarlo
      final checkOutlines = find.byIcon(Icons.check_circle_outline);
      if (checkOutlines.evaluate().isNotEmpty) {
        await tester.tap(checkOutlines.last);
        await tester.pumpAndSettle();
      }

      // 10. Probar añadir un segundo tratamiento -> debe ser ANOTACIÓN 03
      await tester.ensureVisible(find.byKey(const Key('add_additional_treatment_btn')));
      await tester.tap(find.byKey(const Key('add_additional_treatment_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('o009_search_catalog_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profilaxis Simple').first);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_to_budget_btn')));
      await tester.pumpAndSettle();

      // Debe aparecer ANOTACIÓN 03 con numeración consecutiva estable
      expect(find.text('ANOTACIÓN 03'), findsOneWidget);
      expect(find.text('Profilaxis Simple'), findsWidgets);

      // 11. Verificar switch de mapas de calor (Grad-CAM / U-Net)
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(find.text('Mostrar Mapas de Calor (Grad-CAM)'), findsOneWidget);
      expect(find.textContaining('Visualización actual: segmentación Attention U-Net'), findsOneWidget);

      // 12. Verificar sincronización en O-065
      final o065Btn = find.byKey(const Key('open_review_modal_btn'));
      await tester.ensureVisible(o065Btn);
      await tester.tap(o065Btn);
      await tester.pumpAndSettle();
      expect(find.textContaining('O-065 · Revisión de Hallazgos'), findsOneWidget);
      expect(find.textContaining('Añadido: Resina Compuesta'), findsOneWidget);
      await tester.tap(find.byKey(const Key('close_review_btn')));
      await tester.pumpAndSettle();

      // 13. Limpiar SnackBars y verificar sincronización en O-068
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).clearSnackBars();
      await tester.pumpAndSettle();
      final saveBtn = find.byKey(const Key('save_review_btn'));
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('O-068 · Validación Clínica Final'), findsOneWidget);
      expect(find.textContaining('Tratamientos adicionales añadidos: 2'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
    });

    testWidgets('16. Unificación de botón Editar: Hallazgo IA asocia procedimiento de catálogo, sincroniza presupuesto y respeta ciclo de vida (O-009, O-010, O-006)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final mockRepo = MockRadiographRepository();
      final sampleAnalysis = mockRepo._sampleAnalysis();
      final mockTreatRepo = TreatmentRepository(dio: Dio(), secureStorage: const FlutterSecureStorage());
      final mockBudgetRepo = BudgetRepository(dio: Dio(), secureStorage: const FlutterSecureStorage());

      await tester.pumpWidget(
        MaterialApp(
          home: O032AiPanoramicViewerScreen(
            radiographId: 'rad-test-16',
            patientId: 'patient-test-16',
            patientName: 'Lucía Benavides',
            imageUrl: 'https://example.com/panoramic.png',
            repository: mockRepo,
            treatmentRepository: mockTreatRepo,
            budgetRepository: mockBudgetRepo,
            initialAnalysis: sampleAnalysis,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. ANOTACIÓN 01 de IA inicialmente sin procedimiento asociado
      expect(find.text('ANOTACIÓN 01'), findsOneWidget);
      expect(find.text('IA'), findsWidgets);
      expect(find.text('Resina Compuesta'), findsNothing);

      // 2. Odontólogo pulsa Editar en ANOTACIÓN 01
      final editBtn = find.byKey(const Key('edit_finding_caries_1'));
      expect(editBtn, findsOneWidget);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      // 3. Abre O-009 con título 'Editar Hallazgo y Tratamiento'
      expect(find.text('Editar Hallazgo y Tratamiento'), findsOneWidget);
      expect(find.text('Guardar Cambios'), findsOneWidget);

      // 4. Selecciona procedimiento del catálogo real: 'Resina Compuesta'
      await tester.tap(find.byKey(const Key('o009_search_catalog_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resina Compuesta').first);
      await tester.pumpAndSettle();

      // 5. Guarda cambios
      final saveBtn = find.byKey(const Key('add_to_budget_btn'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // 6. Al retornar a O-006, la tarjeta IA muestra el procedimiento, precio y duración
      expect(find.text('ANOTACIÓN 01'), findsOneWidget);
      expect(find.text('IA'), findsWidgets);
      expect(find.text('Resina Compuesta'), findsWidgets);
      expect(find.textContaining('S/ 120.00'), findsWidgets);
      expect(find.textContaining('45 minutos'), findsWidgets);
      expect(find.textContaining('Confianza del detector:'), findsWidgets);

      // 7. Descartar hallazgo IA con tratamiento asociado: excluye de presupuesto
      final discardBtn = find.byKey(const Key('discard_finding_caries_1'));
      await tester.tap(discardBtn);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.delete), findsOneWidget);

      // 8. Reaceptar hallazgo IA con tratamiento asociado: restaura en presupuesto
      final acceptBtn = find.byKey(const Key('accept_finding_caries_1'));
      await tester.tap(acceptBtn);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle), findsWidgets);

      // 9. Abrir edición nuevamente: precarga el procedimiento asignado previamente
      await tester.tap(find.byKey(const Key('edit_finding_caries_1')));
      await tester.pumpAndSettle();
      expect(find.text('Editar Hallazgo y Tratamiento'), findsOneWidget);
      expect(find.text('Resina Compuesta'), findsWidgets);
      expect(find.text('120.00'), findsWidgets);

      // 10. Cancelar (Back) no altera datos
      await tester.tap(find.byKey(const Key('o009_back_btn')));
      await tester.pumpAndSettle();
      expect(find.text('ANOTACIÓN 01'), findsOneWidget);
      expect(find.text('Resina Compuesta'), findsWidgets);

    });

    testWidgets('17. Estado visual MODIFICADO (Figma O-138): doble relieve, badge MODIFICADO, ciclo completo de transiciones y persistencia sin mutación indebida', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final mockRepo = MockRadiographRepository();
      final sampleAnalysis = mockRepo._sampleAnalysis();
      final mockTreatRepo = TreatmentRepository(dio: Dio(), secureStorage: const FlutterSecureStorage());
      final mockBudgetRepo = BudgetRepository(dio: Dio(), secureStorage: const FlutterSecureStorage());

      await tester.pumpWidget(
        MaterialApp(
          home: O032AiPanoramicViewerScreen(
            radiographId: 'rad-test-17',
            patientId: 'patient-test-17',
            patientName: 'Lucía Benavides',
            imageUrl: 'https://example.com/panoramic.png',
            repository: mockRepo,
            treatmentRepository: mockTreatRepo,
            budgetRepository: mockBudgetRepo,
            initialAnalysis: sampleAnalysis,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Estado inicial PENDIENTE: no hay badge MODIFICADO y botón lápiz es plomo
      expect(find.text('ANOTACIÓN 01'), findsOneWidget);
      expect(find.byKey(const Key('badge_modified_caries_1')), findsNothing);

      // 2. Abrir O-009 y cancelar sin cambios -> Se conserva estado PENDIENTE
      await tester.tap(find.byKey(const Key('edit_finding_caries_1')));
      await tester.pumpAndSettle();
      expect(find.text('Editar Hallazgo y Tratamiento'), findsOneWidget);
      await tester.tap(find.byKey(const Key('o009_back_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('badge_modified_caries_1')), findsNothing);

      // 3. Abrir O-009 y guardar cambios reales (PENDIENTE -> MODIFICADO)
      await tester.tap(find.byKey(const Key('edit_finding_caries_1')));
      await tester.pumpAndSettle();
      // Asociar procedimiento del catálogo
      await tester.tap(find.byKey(const Key('o009_search_catalog_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resina Compuesta').first);
      await tester.pumpAndSettle();
      // Guardar cambios
      final saveBtn = find.byKey(const Key('add_to_budget_btn'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // 4. Verificar estilo MODIFICADO: badge presente, lápiz resaltado azul, doble sombra
      expect(find.byKey(const Key('badge_modified_caries_1')), findsOneWidget);
      expect(find.text('MODIFICADO'), findsOneWidget);

      final editIconFinder = find.descendant(
        of: find.byKey(const Key('edit_finding_caries_1')),
        matching: find.byType(Icon),
      );
      final editIcon = tester.widget<Icon>(editIconFinder);
      expect(editIcon.icon, equals(Icons.edit));
      expect(editIcon.color, equals(const Color(0xFF0284C7)));

      // 5. Transición MODIFICADO -> ACEPTAR: pasa a ACEPTADO y desaparece badge MODIFICADO
      final acceptBtn = find.byKey(const Key('accept_finding_caries_1'));
      await tester.tap(acceptBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('badge_modified_caries_1')), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsWidgets);

      // 6. Transición ACEPTADO -> EDITAR CON CAMBIOS: pasa a MODIFICADO nuevamente
      await tester.tap(find.byKey(const Key('edit_finding_caries_1')));
      await tester.pumpAndSettle();
      // Cambiar severidad a D4
      await tester.tap(find.text('D4'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('add_to_budget_btn')));
      await tester.tap(find.byKey(const Key('add_to_budget_btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('badge_modified_caries_1')), findsOneWidget);

      // 7. Transición MODIFICADO -> ELIMINAR: pasa a DESCARTADO y desaparece badge MODIFICADO
      final discardBtn = find.byKey(const Key('discard_finding_caries_1'));
      await tester.tap(discardBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('badge_modified_caries_1')), findsNothing);
      expect(find.byIcon(Icons.delete), findsOneWidget);

      // 8. Transición DESCARTADO -> ACEPTAR: vuelve a ACEPTADO
      await tester.tap(acceptBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('badge_modified_caries_1')), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsWidgets);

      // 9. Ciclo completo en Tratamiento Añadido por Odontólogo (O-160)
      final addTxBtn = find.byKey(const Key('add_additional_treatment_btn'));
      await tester.ensureVisible(addTxBtn);
      await tester.tap(addTxBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('o009_search_catalog_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profilaxis Simple').first);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('add_to_budget_btn')));
      await tester.tap(find.byKey(const Key('add_to_budget_btn')));
      await tester.pumpAndSettle();

      // Tratamiento recién añadido aparece confirmado (sin badge MODIFICADO)
      expect(find.text('Profilaxis Simple'), findsOneWidget);
      expect(find.text('Añadido'), findsOneWidget);

      // Obtener el key del tratamiento añadido
      final editTxFinders = find.byWidgetPredicate(
        (w) => w.key != null && w.key.toString().contains('edit_finding_tx_'),
      );
      expect(editTxFinders, findsOneWidget);
      final txKey = tester.widget(editTxFinders).key! as ValueKey<String>;
      final txId = txKey.value.replaceFirst('edit_finding_', '');

      expect(find.byKey(Key('badge_modified_$txId')), findsNothing);

      // Editar tratamiento añadido cambiando severidad a D3
      await tester.tap(find.byKey(Key('edit_finding_$txId')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('D3'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('add_to_budget_btn')));
      await tester.tap(find.byKey(const Key('add_to_budget_btn')));
      await tester.pumpAndSettle();

      // Ahora el tratamiento añadido tiene badge MODIFICADO
      expect(find.byKey(Key('badge_modified_$txId')), findsOneWidget);

      // Pulsar Aceptar en tratamiento añadido: vuelve a ACEPTADO y limpia badge MODIFICADO
      await tester.tap(find.byKey(Key('accept_finding_$txId')));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('badge_modified_$txId')), findsNothing);
    });
  });
}
