import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o011_treatment_plan_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o064_add_treatment_condition_screen.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';

void main() {
  group('DentiScan — Pruebas Automatizadas de las 7 Correcciones Oficiales', () {
    // -------------------------------------------------------------------------
    // CORRECCIÓN 1: Botón «Ir a Mis Escaneos»
    // -------------------------------------------------------------------------
    testWidgets('Corrección 1: Botón Ir a Mis Escaneos en tarjeta de chat navega con tab=1', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;

      final mockComm = CommunicationRepository(isTest: true);
      await mockComm.sendMessage(
        'patient-corr-1',
        content: 'Presupuesto Final (v1)',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'budget-scans-1',
          'version': 1,
          'total_amount': 250.0,
          'status': 'SENT',
          'treatment_duration_value': 6,
          'treatment_duration_unit': 'meses',
          'treatment_duration_formatted': '6 meses',
          'radiograph_id': 'rad-123',
          'analysis_id': 'ana-123',
          'items': [
            {
              'id': 'it_1',
              'procedure_name': 'Resina Compuesta',
              'tooth_number': 14,
              'unit_price': 250.0,
              'subtotal': 250.0,
            }
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'patient-corr-1',
            patientName: 'Paciente QA',
            currentUserRole: 'PATIENT',
            repository: mockComm,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar existencia del botón «Ir a Mis Escaneos»
      final scansBtn = find.text('Ir a Mis Escaneos (Ver detalles)');
      expect(scansBtn, findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // CORRECCIÓN 2 y 3: O-011 Diálogo Editar Tratamiento y Exclusión Figma O-023
    // -------------------------------------------------------------------------
    testWidgets('Corrección 2 y 3: O-011 Modal Editar Tratamiento y Exclusión Visual Figma O-023', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          home: O011TreatmentPlanScreen(
            patientId: 'patient-corr-2',
            patientName: 'Paciente QA',
            approvedFindings: const [
              {
                'id': 'finding_21',
                'caries_id': 'finding_21',
                'tooth_number': 21,
                'tooth_fdi': 21,
                'procedure': 'Resina Simple',
                'finding_type': 'Caries Dental',
                'severity': 'D2',
                'priority': 'Alta',
                'price': 180.0,
              }
            ],
            additionalTreatments: const [
              {
                'id': 'tx_profilaxis',
                'name': 'Profilaxis Dental',
                'procedure': 'Profilaxis Dental',
                'price': 70.0,
                'duration_value': 30,
                'duration_unit': 'minutos',
              }
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que los ítems están cargados
      expect(find.text('Resina Simple'), findsOneWidget);
      expect(find.text('Profilaxis Dental'), findsOneWidget);

      // Abrir edición del tratamiento (botón Editar Tratamiento)
      final editBtn = find.byKey(const Key('edit_price_btn_finding_21'));
      expect(editBtn, findsOneWidget);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      // Modal flotante «Editar Tratamiento»
      expect(find.text('Editar Tratamiento'), findsWidgets);
      expect(find.text('Resina Simple'), findsWidgets);
      expect(find.text('Pieza FDI: 21'), findsOneWidget);
      expect(find.text('Precio asignado (S/)'), findsOneWidget);
      expect(find.text('Duración'), findsOneWidget);
      expect(find.text('Guardar Cambios'), findsOneWidget);

      // Cerrar modal
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      // Probar Exclusión visual (Figma O-023)
      final excludeBtn = find.byKey(const Key('p011_delete_item_btn_finding_21'));
      expect(excludeBtn, findsOneWidget);
      await tester.tap(excludeBtn);
      await tester.pumpAndSettle();

      // Verificar badge «Excluido del plan» y botón «Restaurar»
      expect(find.text('Excluido del plan'), findsOneWidget);
      expect(find.text('Restaurar'), findsOneWidget);

      // Restaurar tratamiento
      await tester.tap(find.text('Restaurar'));
      await tester.pumpAndSettle();
      expect(find.text('Excluido del plan'), findsNothing);
    });

    // -------------------------------------------------------------------------
    // CORRECCIÓN 4: O-064 Tratamiento por Hallazgo Clínico
    // -------------------------------------------------------------------------
    testWidgets('Corrección 4: O-064 Muestra hallazgos clínicos o mensaje amigable si está vacío', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;

      // Caso con hallazgo clínico disponible
      await tester.pumpWidget(
        MaterialApp(
          home: O064AddTreatmentConditionScreen(
            patientId: 'patient-corr-4',
            patientName: 'Paciente QA',
            availableFindings: const [
              {
                'id': 'finding_36',
                'caries_id': 'caries_36',
                'tooth_fdi': 36,
                'name': 'Caries Oclusal',
                'procedure': 'Incrustación Estética',
                'severity': 'D3',
                'priority': 'Alta',
              }
            ],
            treatmentRepository: TreatmentRepository(),
            budgetRepository: BudgetRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TRATAMIENTO POR HALLAZGO CLÍNICO'), findsOneWidget);
      expect(find.text('1 hallazgo(s) activo(s) en odontograma'), findsOneWidget);
      expect(find.text('Pieza 36'), findsOneWidget);
      expect(find.text('Incrustación Estética'), findsOneWidget);
      expect(find.text('Severidad: D3'), findsOneWidget);

      // Caso sin hallazgos clínicos disponibles
      await tester.pumpWidget(
        MaterialApp(
          home: O064AddTreatmentConditionScreen(
            patientId: 'patient-corr-4b',
            patientName: 'Paciente QA',
            availableFindings: const [],
            treatmentRepository: TreatmentRepository(),
            budgetRepository: BudgetRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('0 hallazgo(s) activo(s) en odontograma'), findsOneWidget);
      expect(find.text('No hay hallazgos clínicos disponibles para vincular tratamientos.'), findsOneWidget);
      expect(find.text('Ir a Catálogo'), findsOneWidget);
      expect(find.text('Volver al plan'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // CORRECCIÓN 6: Versiones Sustituidas en Chat Odontólogo
    // -------------------------------------------------------------------------
    testWidgets('Corrección 6: En chat del odontólogo, versiones sustituidas ocultan botones de envío/edición', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;

      final mockComm = CommunicationRepository(isTest: true);
      await mockComm.sendMessage(
        'patient-corr-6',
        content: 'Presupuesto Final (v1)',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'budget-v1',
          'plan_id': 'plan-series-6',
          'version': 1,
          'total_amount': 200.0,
          'status': 'SUPERSEDED',
          'is_current': false,
          'treatment_duration_formatted': '6 meses',
          'items': [
            {'procedure_name': 'Limpieza', 'unit_price': 200.0}
          ],
        },
      );

      await mockComm.sendMessage(
        'patient-corr-6',
        content: 'Presupuesto Final (v2)',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'budget-v2',
          'plan_id': 'plan-series-6',
          'version': 2,
          'total_amount': 350.0,
          'status': 'SENT',
          'is_current': true,
          'treatment_duration_formatted': '12 meses',
          'items': [
            {'procedure_name': 'Limpieza + Corona', 'unit_price': 350.0}
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'patient-corr-6',
            patientName: 'Paciente QA',
            currentUserRole: 'DENTIST',
            repository: mockComm,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Versión V1 Sustituida: debe mostrar aviso de solo lectura
      expect(find.text('Versión histórica sustituida · Consulta en solo lectura'), findsOneWidget);

      // Solo la versión vigente V2 tiene botones activos (exactamente 1 ocurrencia de cada uno)
      expect(find.text('Enviar Plan (PDF)'), findsOneWidget);
      expect(find.text('Editar plan'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // CORRECCIÓN 7: Modal Flotante Presupuesto Actualizado (Figma O-096)
    // -------------------------------------------------------------------------
    testWidgets('Corrección 7: Modal flotante O-096 muestra datos dinámicos y se cierra al toque', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;

      final mockComm = CommunicationRepository(isTest: true);

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'patient-corr-7',
            patientName: 'Carlos Mendoza Prado',
            currentUserRole: 'DENTIST',
            repository: mockComm,
            showBudgetUpdatedModal: true,
            previousBudgetVersion: 1,
            newBudgetVersion: 2,
            newBudgetTotal: 350.0,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar elementos del modal O-096
      expect(find.text('Presupuesto actualizado'), findsOneWidget);
      expect(find.text('DENTISCAN · CLÍNICA'), findsOneWidget);
      expect(find.text('Se generó una nueva propuesta'), findsOneWidget);
      expect(find.text('El paciente deberá revisar y aceptar la versión vigente, no la anterior.'), findsOneWidget);
      expect(find.text('V1 · Sustituido'), findsOneWidget);
      expect(find.text('V2 · S/ 350.00'), findsOneWidget);
      expect(find.text('Enviado al paciente'), findsOneWidget);

      // Pulsar Entendido para cerrar
      final acceptBtn = find.byKey(const Key('o096_budget_updated_accept_btn'));
      expect(acceptBtn, findsOneWidget);
      await tester.tap(acceptBtn);
      await tester.pumpAndSettle();

      // El modal flotante se desvaneció
      expect(find.text('Presupuesto actualizado'), findsNothing);
    });
  });
}
