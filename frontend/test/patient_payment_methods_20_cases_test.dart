import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';
import 'package:frontend/features/finances/presentation/p025_link_yape_screen.dart';
import 'package:frontend/features/finances/presentation/p026_add_card_screen.dart';

class FakePatientAuthRepo extends AuthRepository {
  @override
  Future<Map<String, dynamic>> getCurrentUser() async {
    return {
      'user': {
        'id': 'user-carlos-mendoza-1',
        'email': 'paciente.demo.2e00@dentiscan.pe',
        'role': 'PATIENT',
        'status': 'ACTIVE',
      },
      'patient': {
        'id': 'patient-carlos-1',
        'full_name': 'Carlos Mendoza Prado',
        'first_name': 'Carlos Mendoza',
        'last_name': 'Prado',
        'phone': '+51999888777',
      },
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget buildTestApp({PatientPaymentMethod? initialCard, PatientPaymentMethod? initialYape, bool isBlocked = false, String? blockReason}) {
    PatientPaymentRepository.setTestMode(true);
    PatientPaymentRepository.setMockState(
      card: initialCard,
      yape: initialYape,
      isBlocked: isBlocked,
      blockReason: blockReason,
    );

    final router = GoRouter(
      initialLocation: '/dashboard',
      routes: [
        GoRoute(
          path: '/dashboard',
          builder: (_, __) => const P007PatientDashboardScreen(),
        ),
        GoRoute(
          path: '/patient/payments/add-card',
          builder: (_, state) {
            final extra = state.extra as Map<String, dynamic>?;
            return P026AddCardScreen(
              isEditing: extra?['isEditing'] == true,
              existingCard: extra?['existingCard'] as PatientPaymentMethod?,
            );
          },
        ),
        GoRoute(
          path: '/patient/payments/link-yape',
          builder: (_, state) {
            final extra = state.extra as Map<String, dynamic>?;
            return P025LinkYapeScreen(
              isEditing: extra?['isEditing'] == true,
              existingYape: extra?['existingYape'] as PatientPaymentMethod?,
            );
          },
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakePatientAuthRepo()),
      ],
      child: MaterialApp.router(
        routerConfig: router,
      ),
    );
  }

  group('Módulo Métodos de Pago del Paciente - 20 Casos PO', () {
    setUp(() {
      PatientPaymentRepository.resetMocks();
      PatientPaymentRepository.setTestMode(true);
    });

    testWidgets('CASO 1: Paciente sin métodos muestra estado vacío y permite agregar tarjeta', (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1600));

      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      // Navegar a pestaña Ajustes (P-030)
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();

      // Verificar estado vacío
      expect(find.text('MÉTODOS DE PAGO'), findsOneWidget);
      expect(find.text('No tienes métodos de pago registrados'), findsOneWidget);
      expect(find.byKey(const Key('p030_card_payment_tile')), findsNothing);
      expect(find.byKey(const Key('p030_yape_payment_tile')), findsNothing);

      // Tocar "+ Agregar" -> abre bottom sheet con opciones
      await tester.tap(find.byKey(const Key('p030_add_payment_method_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('p030_sheet_option_card')), findsOneWidget);
      expect(find.byKey(const Key('p030_sheet_option_yape')), findsOneWidget);

      // Seleccionar Tarjeta
      await tester.tap(find.byKey(const Key('p030_sheet_option_card')));
      await tester.pumpAndSettle();

      // En P-026 Agregar Tarjeta
      expect(find.text('Agregar Tarjeta'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('p026_card_holder_field')), 'CARLOS MENDOZA PRADO');
      await tester.enterText(find.byKey(const Key('p026_card_number_field')), '4242424242424242');
      await tester.enterText(find.byKey(const Key('p026_expiry_field')), '12/29');
      await tester.enterText(find.byKey(const Key('p026_cvv_field')), '888');

      await tester.tap(find.byKey(const Key('p026_save_card_button')));
      await tester.pumpAndSettle();

      // De vuelta en P-030: ahora se renderiza la tarjeta real
      expect(find.text('No tienes métodos de pago registrados'), findsNothing);
      expect(find.byKey(const Key('p030_card_payment_tile')), findsOneWidget);
      expect(find.text('Tarjeta Visa **** 4242'), findsOneWidget);
    });

    testWidgets('CASO 2 y 3: Paciente con tarjeta agrega Yape y límite de 2 métodos se aplica', (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1600));

      final card = PatientPaymentMethod(
        id: 'card-1',
        type: 'TARJETA',
        brand: 'Visa',
        lastFour: '4242',
        holder: 'Carlos Mendoza',
      );

      await tester.pumpWidget(buildTestApp(initialCard: card));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();

      // Tarjeta presente, Yape ausente
      expect(find.byKey(const Key('p030_card_payment_tile')), findsOneWidget);
      expect(find.byKey(const Key('p030_yape_payment_tile')), findsNothing);

      // CASO 2: Tocar "+ Agregar" cuando ya tiene tarjeta navega DIRECTAMENTE a Yape (sin permitir 2da tarjeta)
      await tester.tap(find.byKey(const Key('p030_add_payment_method_button')));
      await tester.pumpAndSettle();

      expect(find.text('Vincular Yape'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('p025_yape_phone_field')), '999 888 777');
      await tester.enterText(find.byKey(const Key('p025_yape_code_field')), '123456');

      await tester.tap(find.byKey(const Key('p025_link_yape_button')));
      await tester.pumpAndSettle();

      // Ahora ambos métodos se muestran simultáneamente en P-030
      expect(find.byKey(const Key('p030_card_payment_tile')), findsOneWidget);
      expect(find.byKey(const Key('p030_yape_payment_tile')), findsOneWidget);

      // CASO 3: Con ambos registrados, tocar "+ Agregar" informa límite alcanzado
      await tester.tap(find.byKey(const Key('p030_add_payment_method_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('máximo 1 tarjeta y 1 Yape'), findsOneWidget);
    });

    testWidgets('CASO 4: Paciente sin cuotas edita tarjeta exitosamente', (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1600));

      final card = PatientPaymentMethod(
        id: 'card-edit-1',
        type: 'TARJETA',
        brand: 'Visa',
        lastFour: '4242',
        holder: 'Carlos Mendoza',
        expMonth: '10',
        expYear: '2028',
      );

      await tester.pumpWidget(buildTestApp(initialCard: card));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();

      // Tocar editar tarjeta
      await tester.tap(find.byKey(const Key('p030_edit_card_button')));
      await tester.pumpAndSettle();

      expect(find.text('Editar Tarjeta'), findsOneWidget);
      expect(find.text('•••• •••• •••• 4242'), findsAtLeastNWidgets(1));

      await tester.enterText(find.byKey(const Key('p026_card_holder_field')), 'CARLOS M. PRADO');
      await tester.enterText(find.byKey(const Key('p026_expiry_field')), '11/31');

      await tester.tap(find.byKey(const Key('p026_save_card_button')));
      await tester.pumpAndSettle();

      expect(find.text('Tarjeta actualizada correctamente'), findsOneWidget);
    });

    testWidgets('CASO 5: Paciente sin cuotas edita Yape exitosamente', (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1600));

      final yape = PatientPaymentMethod(
        id: 'yape-edit-1',
        type: 'YAPE',
        phoneNumber: '999 888 777',
        subtype: 'Autopago',
      );

      await tester.pumpWidget(buildTestApp(initialYape: yape));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();

      // Tocar editar Yape
      await tester.tap(find.byKey(const Key('p030_edit_yape_button')));
      await tester.pumpAndSettle();

      expect(find.text('Editar Yape'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('p025_yape_phone_field')), '912 345 678');

      await tester.tap(find.byKey(const Key('p025_link_yape_button')));
      await tester.pumpAndSettle();

      expect(find.text('Cuenta Yape actualizada correctamente'), findsOneWidget);
    });

    testWidgets('CASO 6, 7 y 8: Eliminar con confirmación y cancelar eliminación', (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1600));

      final card = PatientPaymentMethod(
        id: 'card-del-1',
        type: 'TARJETA',
        brand: 'Visa',
        lastFour: '4242',
        holder: 'Carlos Mendoza',
      );

      await tester.pumpWidget(buildTestApp(initialCard: card));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();

      // CASO 8: Tocar eliminar y CANCELAR en el diálogo -> no elimina
      await tester.tap(find.byKey(const Key('p030_delete_card_button')));
      await tester.pumpAndSettle();

      expect(find.text('Eliminar método de pago'), findsOneWidget);
      expect(find.textContaining('¿Deseas eliminar esta tarjeta'), findsOneWidget);

      await tester.tap(find.byKey(const Key('p030_cancel_delete_method_button')));
      await tester.pumpAndSettle();

      // El método sigue presente
      expect(find.byKey(const Key('p030_card_payment_tile')), findsOneWidget);

      // CASO 6: Tocar eliminar y CONFIRMAR -> elimina
      await tester.tap(find.byKey(const Key('p030_delete_card_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('p030_confirm_delete_method_button')));
      await tester.pumpAndSettle();

      // Tarjeta eliminada y estado vacío
      expect(find.byKey(const Key('p030_card_payment_tile')), findsNothing);
      expect(find.text('No tienes métodos de pago registrados'), findsOneWidget);
      expect(find.text('Tarjeta eliminada correctamente.'), findsOneWidget);
    });

    testWidgets('CASO 13, 14, 16: Tratamiento con cuotas activas bloquea eliminar y editar con advertencia', (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1600));

      final card = PatientPaymentMethod(
        id: 'card-blocked-1',
        type: 'TARJETA',
        brand: 'Visa',
        lastFour: '4242',
        holder: 'Carlos Mendoza',
      );

      // Simular paciente con cuotas activas (CASO 13/14)
      await tester.pumpWidget(buildTestApp(
        initialCard: card,
        isBlocked: true,
        blockReason: 'Tienes un plan de cuotas activo con saldo pendiente.',
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();

      // 1. Tocar eliminar tarjeta con bloqueo activo -> Modal de advertencia
      await tester.tap(find.byKey(const Key('p030_delete_card_button')));
      await tester.pumpAndSettle();

      expect(find.text('Método de pago vinculado'), findsOneWidget);
      expect(find.textContaining('No puedes eliminar este método de pago porque tienes un tratamiento con cuotas pendientes.'), findsOneWidget);
      expect(find.byKey(const Key('p030_close_warning_modal_button')), findsOneWidget);

      // Cerrar modal
      await tester.tap(find.byKey(const Key('p030_close_warning_modal_button')));
      await tester.pumpAndSettle();

      // Tarjeta sigue intacta
      expect(find.byKey(const Key('p030_card_payment_tile')), findsOneWidget);

      // 2. Tocar editar tarjeta con bloqueo activo -> Modal de advertencia
      await tester.tap(find.byKey(const Key('p030_edit_card_button')));
      await tester.pumpAndSettle();

      expect(find.text('Método de pago vinculado'), findsOneWidget);
      expect(find.textContaining('No puedes modificar tus métodos de pago mientras tengas un plan de cuotas activo.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('p030_close_warning_modal_button')));
      await tester.pumpAndSettle();
    });

    testWidgets('CASO 20: Persistencia de métodos en almacenamiento local tras reinicio', (tester) async {
      final storage = PatientPaymentRepository().tokenStorage;
      await storage.savePatientPaymentMethodsLocal(
        patientUserId: 'user-carlos-1',
        card: {
          'id': 'card-persisted',
          'type': 'TARJETA',
          'brand': 'Visa',
          'last_four': '4242',
          'holder': 'Carlos Mendoza Prado',
        },
        yape: {
          'id': 'yape-persisted',
          'type': 'YAPE',
          'phone_number': '999 888 777',
          'subtype': 'Autopago',
        },
      );

      final recovered = await storage.getPatientPaymentMethodsLocal('user-carlos-1');
      expect(recovered, isNotNull);
      expect(recovered!['card']['last_four'], '4242');
      expect(recovered['yape']['phone_number'], '999 888 777');
    });
  });
}
