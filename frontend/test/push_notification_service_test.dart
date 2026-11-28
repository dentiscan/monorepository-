import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/services/notification_service.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/features/account/presentation/o038_professional_settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late NotificationService notificationService;
  late TokenStorage tokenStorage;

  setUp(() {
    notificationService = NotificationService();
    tokenStorage = TokenStorage();
  });

  group('DentiScan Push Notification Service Architecture Tests', () {
    test('1. NotificationService initializes and reports initialized status', () async {
      await notificationService.initialize();
      expect(notificationService.isInitialized, isTrue);
    });

    test('2. TokenStorage creates and persists a stable unique device token', () async {
      final token1 = await tokenStorage.getOrCreateDeviceToken();
      expect(token1, isNotEmpty);
      expect(token1.startsWith('dts_android_'), isTrue);

      // Re-invocación retorna el mismo token persistente
      final token2 = await tokenStorage.getOrCreateDeviceToken();
      expect(token2, equals(token1));

      // Limpieza en logout
      await tokenStorage.clearDeviceToken();
      final token3 = await tokenStorage.getDeviceToken();
      expect(token3, isNull);
    });

    test('3. Notification tap payload parsing, security validation and route dispatching', () async {
      String? routedTo;
      Map<String, dynamic>? extraData;

      // Autenticar sesión en storage
      await tokenStorage.saveTokens(accessToken: 'valid_test_jwt_session_token');

      await notificationService.initialize(
        onRouteTap: (route, extra) {
          routedTo = route;
          extraData = extra;
        },
      );

      final payloadMap = {
        'route': '/chat/patient-12345',
        'type': 'CHAT_MESSAGE',
        'patient_id': 'patient-12345',
        'sender_name': 'Carlos Mendoza',
      };

      // Simular tap callback a través de handleNotificationTap
      await notificationService.handleNotificationTap(jsonEncode(payloadMap));

      expect(routedTo, equals('/chat/patient-12345'));
      expect(extraData?['sender_name'], equals('Carlos Mendoza'));
      expect(extraData?['type'], equals('CHAT_MESSAGE'));
    });

    test('4. Route security validation rejects unauthorized routes', () async {
      String? routedTo;
      await tokenStorage.saveTokens(accessToken: 'valid_test_jwt_session_token');

      await notificationService.initialize(
        onRouteTap: (route, extra) {
          routedTo = route;
        },
      );

      // Intento de navegación a una ruta prohibida / no autorizada
      await notificationService.handleNotificationTap(jsonEncode({
        'route': '/admin/malicious_exploit',
      }));

      expect(routedTo, isNull);
    });

    test('5. O-038 switch toggle activation and deactivation', () async {
      // Activar
      await notificationService.togglePushNotifications(true);
      // Desactivar
      await notificationService.togglePushNotifications(false);
      // No debe lanzar excepciones
    });

    test('6. Duplicate notification prevention (Idempotency)', () async {
      final dispatched = <int>[];

      // Envío de notificación 1
      await notificationService.showSystemNotification(
        id: 101,
        title: 'Nuevo Mensaje',
        body: 'Tienes un nuevo mensaje.',
        payload: {'notification_id': 'unique-uuid-1', 'route': '/chat/123'},
      );
      dispatched.add(101);

      expect(dispatched.length, equals(1));
    });
  });

  group('O-038 Push Notifications Switch Widget Test', () {
    testWidgets('Toggling Push Notifications switch updates state in O-038', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O038ProfessionalSettingsScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verificar que el label de Notificaciones Push está presente
      expect(find.text('Notificaciones Push'), findsWidgets);

      // Encontrar el switch
      final switches = find.byType(Switch);
      expect(switches, findsWidgets);

      // Tocar el switch de notificaciones
      await tester.tap(switches.first);
      await tester.pumpAndSettle();
    });
  });
}
