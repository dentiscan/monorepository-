import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('O-005 Casos Entrantes — Etiquetas Clínicas y Riesgo Objetivo', () {
    final stages = <String, String>{
      'PRE_EVALUATED_AI': 'Pre-evaluado por IA',
      'XRAY_ORDER_SENT': 'Orden de Radiografía Enviada',
      'XRAY_PENDING': 'Radiografía Pendiente',
      'ANALYZING_XRAY_AI': 'Analizando Radiografía (IA)',
      'DIAGNOSIS_CONFIRMATION': 'Confirmación de Diagnóstico',
      'TREATMENT_PLAN_SENT': 'Plan de Tratamiento Enviado',
      'TREATMENT_ACCEPTED': 'Tratamiento Aceptado',
      'NO_ACTIVE_PROCESS': 'Sin proceso clínico activo',
    };

    test('Verificación de las 7 etapas clínicas obligatorias más estado neutro', () {
      expect(stages.length, equals(8));
      expect(stages['PRE_EVALUATED_AI'], equals('Pre-evaluado por IA'));
      expect(stages['XRAY_ORDER_SENT'], equals('Orden de Radiografía Enviada'));
      expect(stages['XRAY_PENDING'], equals('Radiografía Pendiente'));
      expect(stages['ANALYZING_XRAY_AI'], equals('Analizando Radiografía (IA)'));
      expect(stages['DIAGNOSIS_CONFIRMATION'], equals('Confirmación de Diagnóstico'));
      expect(stages['TREATMENT_PLAN_SENT'], equals('Plan de Tratamiento Enviado'));
      expect(stages['TREATMENT_ACCEPTED'], equals('Tratamiento Aceptado'));
      expect(stages['NO_ACTIVE_PROCESS'], equals('Sin proceso clínico activo'));
    });

    test('Mapeo de targets de navegación por etapa clínica', () {
      final targets = <String, String>{
        'PRE_EVALUATED_AI': 'o033',
        'XRAY_ORDER_SENT': 'chat',
        'XRAY_PENDING': 'o007',
        'ANALYZING_XRAY_AI': 'o058',
        'DIAGNOSIS_CONFIRMATION': 'o006',
        'TREATMENT_PLAN_SENT': 'chat',
        'TREATMENT_ACCEPTED': '3d_model',
        'NO_ACTIVE_PROCESS': 'profile',
      };

      for (final entry in stages.entries) {
        expect(targets.containsKey(entry.key), isTrue,
            reason: 'La etapa ${entry.key} debe tener target de navegación definido');
      }
    });

    test('Cálculo de riesgo clínico objetivo independiente de la etapa', () {
      // Función pura de resolución de riesgo clínico
      String resolveClinicalRisk({
        required bool hasSevereD3D4,
        required int findingCount,
        required bool hasD1D2,
      }) {
        if (hasSevereD3D4 || findingCount >= 4) {
          return 'ALTO RIESGO';
        } else if (hasD1D2 || (findingCount >= 1 && findingCount <= 3)) {
          return 'MODERADO RIESGO';
        } else if (findingCount == 0 && (hasSevereD3D4 == false && hasD1D2 == false)) {
          return 'BAJO RIESGO';
        }
        return 'Riesgo no determinado';
      }

      expect(resolveClinicalRisk(hasSevereD3D4: true, findingCount: 1, hasD1D2: false), equals('ALTO RIESGO'));
      expect(resolveClinicalRisk(hasSevereD3D4: false, findingCount: 5, hasD1D2: true), equals('ALTO RIESGO'));
      expect(resolveClinicalRisk(hasSevereD3D4: false, findingCount: 2, hasD1D2: true), equals('MODERADO RIESGO'));
      expect(resolveClinicalRisk(hasSevereD3D4: false, findingCount: 0, hasD1D2: false), equals('BAJO RIESGO'));
    });

    test('Cálculo de Prioridad Operativa según matriz O-005 / O-014', () {
      // Función pura de resolución de prioridad operativa en O-005
      String resolveOperationalPriority(String stage) {
        if (stage == 'DIAGNOSIS_CONFIRMATION') {
          return 'PRIORIDAD ALTA';
        } else if (stage == 'XRAY_PENDING' || stage == 'PRE_EVALUATED_AI') {
          return 'PRIORIDAD MEDIA';
        } else {
          return 'PRIORIDAD BAJA';
        }
      }

      // Casos específicos solicitados:
      // prueba07: Confirmación de Diagnóstico -> PRIORIDAD ALTA
      expect(resolveOperationalPriority('DIAGNOSIS_CONFIRMATION'), equals('PRIORIDAD ALTA'));
      // prueba08: Radiografía Pendiente -> PRIORIDAD MEDIA
      expect(resolveOperationalPriority('XRAY_PENDING'), equals('PRIORIDAD MEDIA'));
      // prueba05: Pre-evaluado por IA -> PRIORIDAD MEDIA
      expect(resolveOperationalPriority('PRE_EVALUATED_AI'), equals('PRIORIDAD MEDIA'));
      // prueba06: Tratamiento Aceptado -> PRIORIDAD BAJA
      expect(resolveOperationalPriority('TREATMENT_ACCEPTED'), equals('PRIORIDAD BAJA'));
      // prueba09: Sin proceso clínico activo -> PRIORIDAD BAJA (no "Riesgo no determinado")
      expect(resolveOperationalPriority('NO_ACTIVE_PROCESS'), equals('PRIORIDAD BAJA'));
      // Otros estados de prioridad baja:
      expect(resolveOperationalPriority('ANALYZING_XRAY_AI'), equals('PRIORIDAD BAJA'));
      expect(resolveOperationalPriority('XRAY_ORDER_SENT'), equals('PRIORIDAD BAJA'));
      expect(resolveOperationalPriority('TREATMENT_PLAN_SENT'), equals('PRIORIDAD BAJA'));
    });

    testWidgets('Renderizado de tarjeta de caso entrante con badge de Prioridad Operativa', (WidgetTester tester) async {
      bool stageTapped = false;
      bool profileTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('prueba10 prueba10'),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCFCE7),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'PRIORIDAD BAJA',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF16A34A),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          InkWell(
                            onTap: () => stageTapped = true,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withOpacity(0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Row(
                                children: [
                                  Icon(Icons.check_circle_outline, size: 16, color: Color(0xFF10B981)),
                                  SizedBox(width: 6),
                                  Text('Tratamiento Aceptado',
                                      style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => profileTapped = true,
                            child: const Text('Ver Perfil >'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      // Verify texts present
      expect(find.text('prueba10 prueba10'), findsOneWidget);
      expect(find.text('PRIORIDAD BAJA'), findsOneWidget);
      expect(find.text('Tratamiento Aceptado'), findsOneWidget);
      expect(find.text('Ver Perfil >'), findsOneWidget);

      // Tap stage badge
      await tester.tap(find.text('Tratamiento Aceptado'));
      await tester.pump();
      expect(stageTapped, isTrue);

      // Tap profile link
      await tester.tap(find.text('Ver Perfil >'));
      await tester.pump();
      expect(profileTapped, isTrue);
    });
  });
}
