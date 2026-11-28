import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/features/subscriptions/presentation/o042_add_card_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o041_link_yape_screen.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';

void _setMobileViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() => tester.view.resetPhysicalSize());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    PatientPaymentRepository.setTestMode(true);
    PatientPaymentRepository.resetMocks();
  });

  tearDown(() {
    PatientPaymentRepository.resetMocks();
  });

  group('Problema 1: Edición de Métodos de Pago del Paciente (Tarjeta y Yape)', () {
    testWidgets('Prueba 1: O042AddCardScreen en modo edición muestra campos enmascarados y de solo lectura', (tester) async {
      _setMobileViewport(tester);

      final existingCardData = {
        'id': 'card_test_123',
        'brand': 'Visa',
        'last_four': '4242',
        'holder': 'Carlos Mendoza Prado',
        'exp_month': '12',
        'exp_year': '28',
      };

      await tester.pumpWidget(
        MaterialApp(
          home: O042AddCardScreen(
            isPatient: true,
            isEditing: true,
            existingCard: existingCardData,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Editar Tarjeta'), findsOneWidget);
      expect(find.text('Guardar Cambios'), findsOneWidget);

      final cardNumberTextField = tester.widget<TextField>(
        find.descendant(of: find.byKey(const Key('card_number_input')), matching: find.byType(TextField)),
      );
      expect(cardNumberTextField.readOnly, isTrue);
      expect(cardNumberTextField.controller?.text, contains('4242'));

      final cvvTextField = tester.widget<TextField>(
        find.descendant(of: find.byKey(const Key('card_cvv_input')), matching: find.byType(TextField)),
      );
      expect(cvvTextField.readOnly, isTrue);

      final holderTextField = tester.widget<TextField>(
        find.descendant(of: find.byKey(const Key('card_holder_input')), matching: find.byType(TextField)),
      );
      expect(holderTextField.controller?.text, equals('Carlos Mendoza Prado'));
    });

    testWidgets('Prueba 2: O042AddCardScreen permite guardar cambios en titular y vencimiento', (tester) async {
      _setMobileViewport(tester);

      PatientPaymentRepository.setMockState(
        card: PatientPaymentMethod(
          id: 'card_test_123',
          type: 'TARJETA',
          brand: 'Visa',
          lastFour: '4242',
          holder: 'Carlos Mendoza Prado',
          expMonth: '12',
          expYear: '28',
        ),
      );

      final existingCardData = {
        'id': 'card_test_123',
        'brand': 'Visa',
        'last_four': '4242',
        'holder': 'Carlos Mendoza Prado',
        'exp_month': '12',
        'exp_year': '28',
      };

      Map<String, dynamic>? linkedResult;

      await tester.pumpWidget(
        MaterialApp(
          home: O042AddCardScreen(
            isPatient: true,
            isEditing: true,
            existingCard: existingCardData,
            onCardLinked: (res) => linkedResult = res,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('card_holder_input')), 'Carlos Mendoza Actualizado');
      await tester.enterText(find.byKey(const Key('card_expiry_input')), '08/29');
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('link_card_button')));
      await tester.tap(find.byKey(const Key('link_card_button')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(linkedResult, isNotNull);
      expect(linkedResult?['holder'], equals('Carlos Mendoza Actualizado'));
      expect(linkedResult?['exp_month'], equals('08'));
      expect(linkedResult?['exp_year'], equals('2029'));
    });

    testWidgets('Prueba 3: O041LinkYapeScreen en modo edición permite actualizar el número celular', (tester) async {
      _setMobileViewport(tester);

      PatientPaymentRepository.setMockState(
        yape: PatientPaymentMethod(
          id: 'yape_test_123',
          type: 'YAPE',
          phoneNumber: '+51 987 654 321',
        ),
      );

      final existingYapeData = {
        'id': 'yape_test_123',
        'phone_number': '+51 987 654 321',
      };

      Map<String, dynamic>? linkedResult;

      await tester.pumpWidget(
        MaterialApp(
          home: O041LinkYapeScreen(
            isPatient: true,
            isEditing: true,
            existingYape: existingYapeData,
            onYapeLinked: (res) => linkedResult = res,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Editar Yape'), findsOneWidget);
      expect(find.text('Guardar Cambios'), findsOneWidget);

      final phoneTextField = tester.widget<TextField>(
        find.descendant(of: find.byKey(const Key('yape_phone_input')), matching: find.byType(TextField)),
      );
      expect(phoneTextField.controller?.text, equals('+51 987 654 321'));

      await tester.enterText(find.byKey(const Key('yape_phone_input')), '+51 912 345 678');
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('validate_and_link_yape_button')));
      await tester.tap(find.byKey(const Key('validate_and_link_yape_button')));
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();

      expect(linkedResult, isNotNull);
      expect(linkedResult?['phone_number'], equals('+51 912 345 678'));
    });

    testWidgets('Prueba 4: Bloqueo financiero impide edición si hay cuotas activas', (tester) async {
      PatientPaymentRepository.setMockState(
        card: PatientPaymentMethod(id: 'c-1', type: 'TARJETA', lastFour: '4242'),
        isBlocked: true,
        blockReason: 'Tienes 2 cuotas pendientes de pago en tu tratamiento.',
      );

      final repo = PatientPaymentRepository();
      final res = await repo.editPaymentMethod(
        methodId: 'c-1',
        isCard: true,
        cardHolder: 'Nuevo Titular',
      );

      expect(res['success'], isFalse);
      expect(res['message'], contains('cuotas'));
    });
  });

  group('Problema 2: Retorno al Dashboard del Odontólogo y Protección de Presupuesto', () {
    testWidgets('Prueba 5: O070PatientChatScreen con returnToDashboardOnBack navega a /dashboard', (tester) async {
      _setMobileViewport(tester);

      bool navigatedToDashboard = false;

      final router = GoRouter(
        initialLocation: '/chat',
        routes: [
          GoRoute(
            path: '/chat',
            builder: (ctx, state) => const O070PatientChatScreen(
              patientId: 'patient_qa_123',
              patientName: 'Carlos Mendoza',
              currentUserRole: 'DENTIST',
              returnToDashboardOnBack: true,
            ),
          ),
          GoRoute(
            path: '/dashboard',
            builder: (ctx, state) {
              navigatedToDashboard = true;
              return const Scaffold(body: Text('Dentist Dashboard Screen'));
            },
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_appbar_back_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('chat_appbar_back_button')));
      await tester.pumpAndSettle();

      expect(navigatedToDashboard, isTrue);
      expect(find.text('Dentist Dashboard Screen'), findsOneWidget);
    });

    testWidgets('Prueba 6: O070PatientChatScreen sin returnToDashboardOnBack realiza pop regular', (tester) async {
      _setMobileViewport(tester);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    ctx,
                    MaterialPageRoute(
                      builder: (_) => const O070PatientChatScreen(
                        patientId: 'patient_qa_123',
                        patientName: 'Carlos Mendoza',
                        currentUserRole: 'DENTIST',
                        returnToDashboardOnBack: false,
                      ),
                    ),
                  );
                },
                child: const Text('Abrir Chat Normal'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Abrir Chat Normal'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_appbar_back_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('chat_appbar_back_button')));
      await tester.pumpAndSettle();

      expect(find.text('Abrir Chat Normal'), findsOneWidget);
    });

    testWidgets('Prueba 7: O070PatientChatScreen muestra nombre del paciente y botón volver seguro', (tester) async {
      _setMobileViewport(tester);

      final commRepo = CommunicationRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'patient_qa_123',
            patientName: 'Carlos Mendoza',
            currentUserRole: 'DENTIST',
            repository: commRepo,
            returnToDashboardOnBack: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Carlos Mendoza'), findsOneWidget);
      expect(find.byKey(const Key('chat_appbar_back_button')), findsOneWidget);
    });
  });
}
