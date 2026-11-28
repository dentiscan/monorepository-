import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard/presentation/controllers/dashboard_controller.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';
import 'package:frontend/features/subscriptions/data/subscription_repository.dart';
import 'package:frontend/features/subscriptions/presentation/controllers/subscription_controller.dart';
import 'package:frontend/features/subscriptions/presentation/o083_subscription_activated_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o084_subscription_plans_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o085_subscription_checkout_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o086_payment_unauthorized_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o087_subscription_receipt_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o088_subscription_invoices_history_screen.dart';

class _StubTokenStorage extends TokenStorage {
  @override
  Future<String?> getAccessToken() async => 'qa-ephemeral-token-test';
}

typedef _RequestHandler = ResponseBody Function(RequestOptions options);

class _MockHttpClientAdapter implements HttpClientAdapter {
  final _RequestHandler handler;
  final List<RequestOptions> capturedRequests = [];

  _MockHttpClientAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    capturedRequests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

class _FakeSubscriptionNotifier extends SubscriptionNotifier {
  Map<String, dynamic> nextFetchData;
  int fetchCalls = 0;
  int reconcileCalls = 0;

  _FakeSubscriptionNotifier({
    required this.nextFetchData,
    this.initialData,
  });

  final Map<String, dynamic>? initialData;

  @override
  SubscriptionState build() {
    if (initialData != null) {
      return SubscriptionState(
        isLoading: false,
        data: Map<String, dynamic>.from(initialData!),
        lastFetched: DateTime.now(),
      );
    }
    return const SubscriptionState();
  }

  @override
  Future<void> fetchStatus({bool force = false, String? userId}) async {
    fetchCalls++;
    state = SubscriptionState(
      isLoading: false,
      data: Map<String, dynamic>.from(nextFetchData),
      lastFetched: DateTime.now(),
    );
  }

  @override
  Future<bool> reconcileAndRefresh({String? userId}) async {
    reconcileCalls++;
    await fetchStatus(force: true, userId: userId);
    return state.isActive && !state.isExpired;
  }
}

class _FakeAuthController extends AuthController {
  final Map<String, dynamic> profileUserData;
  int fetchProfileCalls = 0;

  _FakeAuthController(this.profileUserData);

  @override
  AuthState build() => AuthState(
        isAuthenticated: true,
        userData: profileUserData,
      );

  @override
  Future<void> fetchProfile() async {
    fetchProfileCalls++;
  }
}

class _FakeDashboardController extends DashboardController {
  int loadDashboardCalls = 0;

  @override
  DashboardState build() => const DashboardState();

  @override
  Future<void> loadDashboard({bool silent = false}) async {
    loadDashboardCalls++;
  }
}

ResponseBody _jsonResponse(Map<String, dynamic> body, int statusCode) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    SubscriptionRepository.resetMocks();
    SubscriptionRepository.setTestMode(true);
    SubscriptionRepository.isDemoMode = false;
    SubscriptionRepository.setRealGatewayAuthorization(false);
    O005ClinicDashboardScreen.fromExpiredScreen = false;
  });

  group('SubscriptionRepository real HTTP contract & PO policy gate', () {
    test('Bloquea checkout si PO policy deshabilitada y QA Sandbox deshabilitado', () async {
      SubscriptionRepository.setTestMode(false);
      SubscriptionRepository.isDemoMode = false;
      SubscriptionRepository.setRealGatewayAuthorization(false);

      final adapter = _MockHttpClientAdapter((options) {
        return _jsonResponse({'detail': 'unexpected'}, 500);
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final repo = SubscriptionRepository(
        dio: dio,
        tokenStorage: _StubTokenStorage(),
      );

      await expectLater(
        () => repo.checkout(
          {
            'plan_code': 'PRO_MONTHLY',
            'payment_method': 'TARJETA',
            'card_token': 'tok_1234567890abcdef12345678',
          },
          allowQaSandboxFromConfig: false,
        ),
        throwsA(isA<UnsupportedError>()),
      );
      expect(adapter.capturedRequests, isEmpty);
    });

    test('YAPE QA Sandbox llama POST checkout sin PAN/CVV y retorna activación del backend', () async {
      SubscriptionRepository.setTestMode(false);
      SubscriptionRepository.isDemoMode = false;

      final adapter = _MockHttpClientAdapter((options) {
        expect(options.path, equals(ApiConfig.subscriptionCheckout));
        expect(options.method, equals('POST'));
        final body = options.data as Map<String, dynamic>;
        expect(body['payment_method'], equals('YAPE'));
        expect(body['yape_phone'], equals('987654321'));
        expect(body['yape_approval_code'], equals('654321'));
        expect(body['attempt_id'], equals('att_yape_qa_01'));
        expect(body.containsKey('card_number'), isFalse);
        expect(body.containsKey('card_cvv'), isFalse);
        return _jsonResponse({
          'payment_origin': 'QA_SANDBOX',
          'is_qa_sandbox_payment': true,
          'is_simulated': true,
          'has_real_payment': false,
          'requires_confirmation': false,
          'subscription': {
            'id': 'sub-razputia',
            'user_id': 'user-razputia',
            'clinic_id': 'clinic-razputia',
            'status': 'ACTIVE',
            'is_active': true,
            'is_trial': false,
            'is_read_only': false,
            'payment_origin': 'QA_SANDBOX',
            'is_qa_sandbox_payment': true,
            'plan': {
              'code': 'PRO_MONTHLY',
              'name': 'Plan Profesional Mensual',
              'price_cents': 7900,
            },
          },
          'payment': {
            'id': 'pay-yape-001',
            'amount_cents': 7900,
            'status': 'PAID',
            'payment_method': 'YAPE',
            'transaction_id': 'QA-SBX-YAPE-001',
          },
          'invoice': {
            'id': 'inv-yape-001',
            'invoice_number': 'QA-MEM-2026-000101',
            'total_cents': 7900,
            'subtotal_cents': 6695,
            'igv_cents': 1205,
            'customer_name': 'Marit Razputia Martineez',
          },
        }, 200);
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final repo = SubscriptionRepository(
        dio: dio,
        tokenStorage: _StubTokenStorage(),
      );

      final result = await repo.checkout(
        {
          'plan_code': 'PRO_MONTHLY',
          'payment_method': 'YAPE',
          'yape_phone': '987654321',
          'yape_approval_code': '654321',
          'customer_name': 'Marit Razputia Martineez',
          'attempt_id': 'att_yape_qa_01',
        },
        allowQaSandboxFromConfig: true,
      );

      expect(result['payment_origin'], equals('QA_SANDBOX'));
      expect(result['subscription']['is_active'], isTrue);
      expect(result['subscription']['is_read_only'], isFalse);
      expect(result['invoice']['invoice_number'], equals('QA-MEM-2026-000101'));
      expect(result['invoice']['total_cents'], equals(7900));
    });

    test('Mapea correctamente HTTP 402 DECLINED, 403 POLICY_BLOCKED, 503 GATEWAY_UNAVAILABLE y red', () async {
      SubscriptionRepository.setTestMode(false);
      SubscriptionRepository.isDemoMode = false;

      Future<SubscriptionCheckoutException> runWithStatus(int code, String msg) async {
        final adapter = _MockHttpClientAdapter((options) {
          return _jsonResponse({'detail': msg}, code);
        });
        final dio = Dio()..httpClientAdapter = adapter;
        final repo = SubscriptionRepository(
          dio: dio,
          tokenStorage: _StubTokenStorage(),
        );
        try {
          await repo.checkout(
            {
              'plan_code': 'PRO_MONTHLY',
              'payment_method': 'TARJETA',
              'card_token': 'tok_1234567890abcdef12345678',
              'last_four': '0002',
              'brand': 'VISA',
            },
            allowQaSandboxFromConfig: true,
          );
          fail('Debió lanzar SubscriptionCheckoutException para HTTP $code');
        } on SubscriptionCheckoutException catch (e) {
          return e;
        }
      }

      final declined = await runWithStatus(402, 'Tarjeta rechazada');
      expect(declined.errorType, equals('DECLINED'));
      expect(declined.responseCodeLabel, equals('HTTP 402 - DECLINED'));

      final blocked = await runWithStatus(403, 'Operación bloqueada por política de seguridad del Product Owner.');
      expect(blocked.errorType, equals('POLICY_BLOCKED'));
      expect(blocked.responseCodeLabel, equals('HTTP 403 - POLÍTICA PO'));

      final unavailable = await runWithStatus(503, 'Pasarela no configurada en este entorno.');
      expect(unavailable.errorType, equals('GATEWAY_UNAVAILABLE'));
      expect(unavailable.responseCodeLabel, equals('HTTP 503 - NO DISPONIBLE'));

      // Connection timeout -> NETWORK_ERROR
      final timeoutAdapter = _MockHttpClientAdapter((options) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionTimeout,
          message: 'timeout',
        );
      });
      final timeoutRepo = SubscriptionRepository(
        dio: Dio()..httpClientAdapter = timeoutAdapter,
        tokenStorage: _StubTokenStorage(),
      );
      await expectLater(
        () => timeoutRepo.checkout(
          {
            'plan_code': 'PRO_MONTHLY',
            'payment_method': 'YAPE',
            'yape_phone': '987654321',
            'yape_approval_code': '654321',
          },
          allowQaSandboxFromConfig: true,
        ),
        throwsA(
          isA<SubscriptionCheckoutException>()
              .having((e) => e.errorType, 'errorType', 'NETWORK_ERROR')
              .having((e) => e.responseCodeLabel, 'label', 'ERROR DE CONEXIÓN'),
        ),
      );
    });

    test('reconcileSubscription y getPaymentConfig consumen endpoints backend reales', () async {
      SubscriptionRepository.setTestMode(false);
      SubscriptionRepository.isDemoMode = false;

      final adapter = _MockHttpClientAdapter((options) {
        if (options.path == ApiConfig.subscriptionConfig) {
          return _jsonResponse({
            'environment': 'testing',
            'is_qa_env': true,
            'real_payments_enabled': false,
            'qa_sandbox_enabled': true,
            'card_flow_mode': 'QA_SANDBOX_TOKENIZED',
            'yape_flow_mode': 'QA_SANDBOX_VERIFIED',
          }, 200);
        }
        if (options.path == ApiConfig.subscriptionReconcile) {
          return _jsonResponse({
            'reconciled': true,
            'subscription': {
              'status': 'ACTIVE',
              'is_active': true,
              'is_read_only': false,
            },
          }, 200);
        }
        return _jsonResponse({'detail': 'not found'}, 404);
      });

      final repo = SubscriptionRepository(
        dio: Dio()..httpClientAdapter = adapter,
        tokenStorage: _StubTokenStorage(),
      );

      final cfg = await repo.getPaymentConfig(force: true);
      expect(cfg['qa_sandbox_enabled'], isTrue);
      expect(cfg['real_payments_enabled'], isFalse);

      final rec = await repo.reconcileSubscription();
      expect(rec['reconciled'], isTrue);
      expect(rec['subscription']['is_active'], isTrue);
    });
  });

  group('Pantallas de Renovación, Errores Diferenciados, Precios Dinámicos y Aislamiento', () {
    testWidgets('O-086 diferencia POLICY_BLOCKED de HTTP 402 DECLINED y GATEWAY_UNAVAILABLE', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: O086PaymentUnauthorizedScreen(
            data: {
              'plan': {'name': 'Plan Profesional Mensual', 'price_cents': 7900},
              'method': 'TARJETA (VISA •••• 4242)',
              'error_type': 'POLICY_BLOCKED',
              'response_code': 'BLOQUEO POLÍTICA PO',
              'error_message': 'Pagos reales deshabilitados por política del Product Owner.',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Restringido PO'), findsOneWidget);
      expect(find.text('BLOQUEO POLÍTICA PO'), findsOneWidget);
      expect(find.text('S/ 79.00'), findsOneWidget);
      expect(find.text('HTTP 402 - DECLINED'), findsNothing);
      expect(find.text('S/ 89.00'), findsNothing);

      await tester.pumpWidget(
        const MaterialApp(
          home: O086PaymentUnauthorizedScreen(
            data: {
              'plan': {'name': 'Plan Profesional Mensual', 'price_cents': 7900},
              'method': 'YAPE (987654321)',
              'error_type': 'GATEWAY_UNAVAILABLE',
              'response_code': 'HTTP 503 - PASARELA NO DISPONIBLE',
              'error_message': 'Pasarela externa sin credenciales sandbox.',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Disponible'), findsOneWidget);
      expect(find.text('HTTP 503 - PASARELA NO DISPONIBLE'), findsOneWidget);
      expect(find.text('HTTP 402 - DECLINED'), findsNothing);
    });

    testWidgets('O-083 muestra "Pago pendiente de confirmación" y oculta "Consultar comprobante" si no está activo', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: O083SubscriptionActivatedScreen(
            data: {
              'plan': {'name': 'Plan Profesional Mensual', 'price_cents': 7900},
              'payment_method': 'YAPE (987654321)',
              'checkout_result': {
                'requires_confirmation': true,
                'payment_origin': 'MERCADOPAGO_SANDBOX',
                'status_message': 'Esperando acreditación del webhook de pasarela.',
                'subscription': {
                  'status': 'EXPIRED',
                  'is_active': false,
                  'is_read_only': true,
                },
                'payment': {
                  'amount_cents': 7900,
                  'status': 'AUTHORIZED_PENDING_PAYMENT',
                },
              },
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pago pendiente de confirmación'), findsWidgets);
      expect(find.text('Pendiente'), findsOneWidget);
      expect(find.text('¡Suscripción Activada!'), findsNothing);
      expect(find.byKey(const Key('view_receipt_button')), findsNothing);
      expect(find.byKey(const Key('back_to_dashboard_button')), findsOneWidget);
    });

    testWidgets('O-083 "Volver al panel" desbloquea O-005 solo si backend confirma ACTIVE y bloquea si sigue vencido', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeSub = _FakeSubscriptionNotifier(
        initialData: {
          'user_id': 'u-razputia',
          'status': 'EXPIRED',
          'is_active': false,
          'is_read_only': true,
        },
        nextFetchData: {
          'user_id': 'u-razputia',
          'status': 'EXPIRED',
          'is_active': false,
          'is_read_only': true,
        },
      );
      final fakeAuth = _FakeAuthController({
        'user': {'id': 'u-razputia', 'email': 'dr.razputia.qa@dentiscan.pe'},
        'professional': {'first_name': 'Marit', 'last_name': 'Razputia Martineez'},
      });
      final fakeDash = _FakeDashboardController();

      O005ClinicDashboardScreen.fromExpiredScreen = true;

      final router = GoRouter(
        initialLocation: '/activated',
        routes: [
          GoRoute(
            path: '/activated',
            builder: (_, _) => const O083SubscriptionActivatedScreen(
              data: {
                'plan': {'name': 'Plan Profesional Mensual', 'price_cents': 7900},
                'payment_method': 'YAPE (987654321)',
                'customer_name': 'Marit Razputia Martineez',
                'checkout_result': {
                  'payment_origin': 'QA_SANDBOX',
                  'is_qa_sandbox_payment': true,
                  'is_simulated': true,
                  'requires_confirmation': false,
                  'subscription': {
                    'user_id': 'u-razputia',
                    'status': 'ACTIVE',
                    'is_active': true,
                    'is_read_only': false,
                    'payment_origin': 'QA_SANDBOX',
                  },
                  'invoice': {
                    'invoice_number': 'QA-MEM-2026-000888',
                    'total_cents': 7900,
                    'customer_name': 'Marit Razputia Martineez',
                  },
                },
              },
            ),
          ),
          GoRoute(
            path: '/subscription/expired',
            builder: (_, _) => const Scaffold(body: Text('O-082 Membresía Vencida')),
          ),
          GoRoute(
            path: '/dashboard',
            builder: (_, _) => const Scaffold(body: Text('Dashboard Desbloqueado')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            subscriptionControllerProvider.overrideWith(() => fakeSub),
            authControllerProvider.overrideWith(() => fakeAuth),
            dashboardControllerProvider.overrideWith(() => fakeDash),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      // Precio dinámico S/ 79.00 y etiqueta QA No SUNAT
      expect(find.text('S/ 79.00'), findsOneWidget);
      expect(find.text('Mensual'), findsOneWidget);
      expect(find.text('Comprobante QA (No SUNAT)'), findsOneWidget);
      expect(find.text('Activa (Prueba QA)'), findsOneWidget);
      expect(find.text('QA-MEM-2026-000888'), findsOneWidget);

      // Caso 1: backend sigue EXPIRED -> redirige a O-082, NO navega al dashboard y mantiene fromExpiredScreen = true
      await tester.ensureVisible(find.byKey(const Key('back_to_dashboard_button')));
      await tester.tap(find.byKey(const Key('back_to_dashboard_button')));
      await tester.pumpAndSettle();

      expect(find.text('Dashboard Desbloqueado'), findsNothing);
      expect(find.text('O-082 Membresía Vencida'), findsOneWidget);
      expect(O005ClinicDashboardScreen.fromExpiredScreen, isTrue);

      // Volver a O-083 y ahora backend confirma ACTIVE -> limpia fromExpiredScreen, recarga perfil/dashboard y navega
      router.go('/activated');
      await tester.pumpAndSettle();

      fakeSub.nextFetchData = {
        'user_id': 'u-razputia',
        'status': 'ACTIVE',
        'is_active': true,
        'is_trial': false,
        'is_read_only': false,
        'payment_origin': 'QA_SANDBOX',
        'is_qa_sandbox_payment': true,
      };
      await tester.ensureVisible(find.byKey(const Key('back_to_dashboard_button')));
      await tester.tap(find.byKey(const Key('back_to_dashboard_button')));
      await tester.pumpAndSettle();

      expect(O005ClinicDashboardScreen.fromExpiredScreen, isFalse);
      expect(fakeAuth.fetchProfileCalls, equals(1));
      expect(fakeDash.loadDashboardCalls, equals(1));
      expect(find.text('Dashboard Desbloqueado'), findsOneWidget);
    });

    testWidgets('O-084 y O-085 y O-087 usan precio dinámico 7900 (S/ 79.00) y datos del odontólogo real', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final proPlan79 = <String, dynamic>{
        'id': 'plan-pro-79',
        'code': 'PRO_MONTHLY',
        'name': 'Plan Profesional Mensual',
        'price_cents': 7900,
        'currency': 'PEN',
      };

      await tester.pumpWidget(
        MaterialApp(
          home: O085SubscriptionCheckoutScreen(initialPlan: proPlan79),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('S/ 79.00'), findsOneWidget);
      expect(find.text('S/ 89.00'), findsNothing);

      // O-087 Comprobante QA (sin Carlos Valdivia, sin Valentin Paredes, sin 26 Oct 2026)
      await tester.pumpWidget(
        MaterialApp(
          home: O087SubscriptionReceiptScreen(
            data: {
              'invoice_number': 'QA-MEM-2026-000777',
              'customer_name': 'Marit Razputia Martineez',
              'customer_email': 'dr.razputia.qa@dentiscan.pe',
              'payment_method': 'YAPE (987654321)',
              'total_cents': 7900,
              'subtotal_cents': 6695,
              'igv_cents': 1205,
              'payment_origin': 'QA_SANDBOX',
              'plan_name': 'Plan Profesional Mensual',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Marit Razputia Martineez'), findsOneWidget);
      expect(find.textContaining('DOCUMENTO DE PRUEBA QA'), findsOneWidget);
      expect(find.textContaining('Subtotal S/ 66.95 + I.G.V. 18% S/ 12.05'), findsOneWidget);
      expect(find.textContaining('Valentin Paredes'), findsNothing);
      expect(find.textContaining('Carlos Valdivia'), findsNothing);
      expect(find.textContaining('26 de Octubre de 2026'), findsNothing);
    });

    testWidgets('O-088 sin modo DEMO no muestra _demoInvoices falsas cuando lista backend está vacía', (tester) async {
      SubscriptionRepository.setTestMode(false);
      SubscriptionRepository.isDemoMode = false;

      final adapter = _MockHttpClientAdapter((options) {
        return ResponseBody.fromString(
          '[]',
          200,
          headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
        );
      });
      final repo = SubscriptionRepository(
        dio: Dio()..httpClientAdapter = adapter,
        tokenStorage: _StubTokenStorage(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O088SubscriptionInvoicesHistoryScreen(repository: repo),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aún no tienes comprobantes registrados en tu cuenta.'), findsOneWidget);
      expect(find.textContaining('#MEM-26091'), findsNothing);
    });

    test('Aislamiento de caché entre cuentas QA (reset + clearSessionCache)', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      SubscriptionRepository.saveLinkedYape(
        {'phone_number': '987654321'},
        dentistId: 'user-a',
      );
      container.read(subscriptionControllerProvider.notifier).setSubscriptionData(
        {
          'user_id': 'user-a',
          'status': 'ACTIVE',
          'is_active': true,
          'is_read_only': false,
        },
        userId: 'user-a',
      );
      expect(container.read(subscriptionControllerProvider).isActive, isTrue);

      SubscriptionRepository.clearSessionCache();
      container.read(subscriptionControllerProvider.notifier).reset();

      expect(container.read(subscriptionControllerProvider).data, isNull);
      expect(SubscriptionRepository.hasLinkedYape(), isFalse);
      expect(SubscriptionRepository.hasLinkedCard(), isFalse);
    });

    testWidgets('O-084 muestra precio dinámico del plan backend sin sobreescribir a 8900', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SubscriptionRepository.setTestMode(false);
      SubscriptionRepository.isDemoMode = false;

      final adapter = _MockHttpClientAdapter((options) {
        if (options.path == ApiConfig.subscriptionPlans) {
          return ResponseBody.fromString(
            jsonEncode([
              {
                'id': 'plan-pro-real',
                'code': 'PRO_MONTHLY',
                'name': 'Plan Profesional Mensual',
                'price_cents': 7900,
                'currency': 'PEN',
              },
            ]),
            200,
            headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
          );
        }
        return _jsonResponse({
          'status': 'EXPIRED',
          'is_active': false,
          'is_read_only': true,
        }, 200);
      });
      final repo = SubscriptionRepository(
        dio: Dio()..httpClientAdapter = adapter,
        tokenStorage: _StubTokenStorage(),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: O084SubscriptionPlansScreen(repository: repo)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('S/ 79.00'), findsOneWidget);
      expect(find.text('S/ 89.00'), findsNothing);
    });
  });
}
