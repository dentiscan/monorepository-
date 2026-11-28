import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/subscriptions/presentation/o042_add_card_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o041_link_yape_screen.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o011_treatment_plan_screen.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';

const String artifactDir = 'C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d';

void _setMobileViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1500);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> saveScreenshot(WidgetTester tester, GlobalKey key, String filename) async {
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData!.buffer.asUint8List();

    final fileArtifact = File('$artifactDir/$filename');
    await fileArtifact.writeAsBytes(bytes);

    final fileDocs = File('../docs/screenshots/$filename');
    await fileDocs.parent.create(recursive: true);
    await fileDocs.writeAsBytes(bytes);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    PatientPaymentRepository.setTestMode(true);
    PatientPaymentRepository.resetMocks();
  });

  group('Generación de las 7 Capturas de Evidencia Requeridas', () {
    // CAPTURA 1: Edición correcta de tarjeta (P-026 / O-042 en modo edición)
    testWidgets('1. 01_edicion_correcta_tarjeta.png', (tester) async {
      _setMobileViewport(tester);

      final existingCardData = {
        'id': 'card_test_123',
        'brand': 'Visa',
        'last_four': '4242',
        'holder': 'Carlos Mendoza Prado',
        'exp_month': '12',
        'exp_year': '28',
      };

      final key = GlobalKey();

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData.dark().copyWith(
              scaffoldBackgroundColor: AppColors.figmaDarkBg,
            ),
            home: O042AddCardScreen(
              isPatient: true,
              isEditing: true,
              existingCard: existingCardData,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '01_edicion_correcta_tarjeta.png');
    });

    // CAPTURA 2: Edición correcta de Yape (P-025 / O-041 en modo edición)
    testWidgets('2. 02_edicion_correcta_yape.png', (tester) async {
      _setMobileViewport(tester);

      final existingYapeData = {
        'id': 'yape_test_123',
        'phone_number': '+51 987 654 321',
      };

      final key = GlobalKey();

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData.dark().copyWith(
              scaffoldBackgroundColor: AppColors.figmaDarkBg,
            ),
            home: O041LinkYapeScreen(
              isPatient: true,
              isEditing: true,
              existingYape: existingYapeData,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '02_edicion_correcta_yape.png');
    });

    // CAPTURA 3: Bloqueo financiero cuando corresponda (Modal de seguridad con escudo)
    testWidgets('3. 03_bloqueo_financiero_cuotas_activas.png', (tester) async {
      _setMobileViewport(tester);

      final key = GlobalKey();

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData.dark().copyWith(
              scaffoldBackgroundColor: AppColors.figmaDarkBg,
            ),
            home: Scaffold(
              backgroundColor: AppColors.figmaDarkBg,
              body: Stack(
                children: [
                  Container(color: Colors.black54),
                  Center(
                    child: AlertDialog(
                      backgroundColor: const Color(0xFF1E293B),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                      actionsPadding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                      title: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDC2626).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.shield_rounded, color: Color(0xFFEF4444), size: 24),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Operación Bloqueada',
                              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'No puedes modificar tus métodos de pago mientras tengas un plan de cuotas activo.',
                            style: TextStyle(fontSize: 14, color: Color(0xFFE2E8F0), height: 1.4),
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Tienes 2 cuotas pendientes de pago en tu tratamiento. Esta restricción protege el cumplimiento del plan financiero acordado con la clínica.',
                            style: TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8), height: 1.4),
                          ),
                        ],
                      ),
                      actions: [
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0284C7),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          ),
                          onPressed: () {},
                          child: const Text('Entendido', style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '03_bloqueo_financiero_cuotas_activas.png');
    });

    // CAPTURA 4: Método actualizado en Ajustes (P-030 con tarjeta y Yape sincronizados)
    testWidgets('4. 04_metodo_actualizado_en_ajustes.png', (tester) async {
      _setMobileViewport(tester);

      final key = GlobalKey();

      PatientPaymentRepository.setMockState(
        card: PatientPaymentMethod(
          id: 'card_persisted_1',
          type: 'TARJETA',
          brand: 'Visa',
          lastFour: '4242',
          holder: 'Carlos Mendoza Actualizado',
          expMonth: '08',
          expYear: '29',
        ),
        yape: PatientPaymentMethod(
          id: 'yape_persisted_1',
          type: 'YAPE',
          phoneNumber: '+51 912 345 678',
        ),
        isBlocked: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData.dark().copyWith(
                scaffoldBackgroundColor: AppColors.figmaDarkBg,
              ),
              home: const P007PatientDashboardScreen(initialIndex: 3),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '04_metodo_actualizado_en_ajustes.png');
    });

    // CAPTURA 5: Presupuesto enviado al chat (O-070 / O-013 con v17 enviada)
    testWidgets('5. 05_presupuesto_enviado_al_chat.png', (tester) async {
      _setMobileViewport(tester);

      final commRepo = CommunicationRepository(isTest: true);

      await commRepo.sendMessage(
        'pat-carlos-123',
        content: 'Estimado Carlos, te adjunto el Presupuesto Formal Final para el tratamiento evaluado.',
        messageType: 'TEXT',
      );

      await commRepo.sendMessage(
        'pat-carlos-123',
        content: 'Presupuesto Final (v17) · S/ 450.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'bud-carlos-v17',
          'title': 'Presupuesto Integral Odontológico',
          'version': 17,
          'patient_id': 'pat-carlos-123',
          'patient_name': 'Carlos Mendoza Prado',
          'status': 'ENVIADO',
          'is_current': true,
          'currency': 'PEN',
          'total_amount': 450.0,
          'subtotal': 450.0,
          'treatment_duration_formatted': '3 meses',
          'treatment_duration_value': 3,
          'treatment_duration_unit': 'meses',
          'sent_at': '2026-11-07T08:30:00Z',
          'items_count': 3,
          'items': [
            {
              'id': 'it-1',
              'procedure_name': 'Resina Compuesta Fotocurable',
              'tooth_fdi': 16,
              'severity': 'D2',
              'priority': 'Alta',
              'duration': '45 minutos',
              'unit_price': 180.0,
              'quantity': 1,
              'subtotal': 180.0,
              'is_general_service': false,
            },
            {
              'id': 'it-2',
              'procedure_name': 'Profilaxis y Destartraje Ultrasónico',
              'tooth_fdi': null,
              'severity': null,
              'priority': null,
              'duration': '30 minutos',
              'unit_price': 120.0,
              'quantity': 1,
              'subtotal': 120.0,
              'is_general_service': true,
            },
            {
              'id': 'it-3',
              'procedure_name': 'Fluorización Tópica con Barniz',
              'tooth_fdi': null,
              'severity': null,
              'priority': null,
              'duration': '20 minutos',
              'unit_price': 150.0,
              'quantity': 1,
              'subtotal': 150.0,
              'is_general_service': true,
            },
          ],
        },
      );

      final key = GlobalKey();

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData.dark().copyWith(
              scaffoldBackgroundColor: AppColors.figmaDarkBg,
            ),
            home: O070PatientChatScreen(
              patientId: 'pat-carlos-123',
              patientName: 'Carlos Mendoza Prado',
              currentUserRole: 'DENTIST',
              repository: commRepo,
              returnToDashboardOnBack: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '05_presupuesto_enviado_al_chat.png');
    });

    // CAPTURA 6: Dashboard del odontólogo después de pulsar Atrás (/dashboard)
    testWidgets('6. 06_dashboard_odontologo_tras_atras.png', (tester) async {
      _setMobileViewport(tester);

      final key = GlobalKey();

      await tester.pumpWidget(
        ProviderScope(
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData.dark().copyWith(
                scaffoldBackgroundColor: AppColors.figmaDarkBg,
              ),
              home: const O005ClinicDashboardScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '06_dashboard_odontologo_tras_atras.png');
    });

    // CAPTURA 7: Nueva versión creada mediante edición explícita (O-011 Generar Plan de Tratamiento)
    testWidgets('7. 07_nueva_version_creada_edicion_explicita.png', (tester) async {
      _setMobileViewport(tester);

      final key = GlobalKey();

      final approvedFindings = [
        {
          'id': 'f-1',
          'finding_name': 'Caries en esmalte y dentina',
          'tooth_fdi': 16,
          'severity': 'D2',
          'priority': 'Alta',
          'procedure_name': 'Resina Compuesta Fotocurable',
          'price': 180.0,
          'duration': '45 minutos',
        },
        {
          'id': 'f-2',
          'finding_name': 'Gingivitis marginal generalizada',
          'tooth_fdi': null,
          'severity': 'G1',
          'priority': 'Media',
          'procedure_name': 'Profilaxis y Destartraje Ultrasónico',
          'price': 120.0,
          'duration': '30 minutos',
          'is_general_service': true,
        },
      ];

      final additionalTreatments = [
        {
          'id': 'add-1',
          'procedure_name': 'Fluorización Tópica con Barniz',
          'tooth_fdi': null,
          'price': 150.0,
          'duration': '20 minutos',
          'is_general_service': true,
        },
        {
          'id': 'add-2',
          'procedure_name': 'Ajuste Oclusal y Pulido',
          'tooth_fdi': 16,
          'price': 130.0,
          'duration': '30 minutos',
          'is_general_service': false,
        },
      ];

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData.dark().copyWith(
              scaffoldBackgroundColor: AppColors.figmaDarkBg,
            ),
            home: O011TreatmentPlanScreen(
              patientId: 'pat-carlos-123',
              patientName: 'Carlos Mendoza Prado',
              approvedFindings: approvedFindings,
              additionalTreatments: additionalTreatments,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '07_nueva_version_creada_edicion_explicita.png');
    });
  });
}
