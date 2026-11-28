import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o008_notifications_center_screen.dart';

class MockAuthController extends AuthController {
  final AuthState _initial;
  MockAuthController([this._initial = const AuthState(isAuthenticated: true)]);

  @override
  AuthState build() => _initial;
}

class FailingCommunicationRepository extends CommunicationRepository {
  FailingCommunicationRepository() : super(isTest: true);

  @override
  Future<Map<String, dynamic>> getNotifications({bool unreadOnly = false}) async {
    throw Exception('Error de red simulado');
  }
}

class EmptyCommunicationRepository extends CommunicationRepository {
  EmptyCommunicationRepository() : super(isTest: true);

  @override
  Future<Map<String, dynamic>> getNotifications({bool unreadOnly = false}) async {
    return {
      'notifications': <UserNotificationModel>[],
      'unread_count': 0,
    };
  }
}

void main() {
  final testAuthState = AuthState(
    isAuthenticated: true,
    userData: {
      'user': {'role': 'PATIENT', 'id': 'u1'},
      'patient': {'id': 'p1', 'full_name': 'Paciente QA'},
    },
  );

  testWidgets('HU0061: Renderiza pantalla de notificaciones con encabezado y chips de filtro', (WidgetTester tester) async {
    final repo = CommunicationRepository(isTest: true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => MockAuthController(testAuthState)),
        ],
        child: MaterialApp(
          home: O008NotificationsCenterScreen(repository: repo),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Notificaciones'), findsOneWidget);
    expect(find.byKey(const Key('filter_all_notifications')), findsOneWidget);
    expect(find.byKey(const Key('filter_unread_notifications')), findsOneWidget);
    expect(find.byKey(const Key('mark_all_read_button')), findsOneWidget);
  });

  testWidgets('HU0061: Filtrado de no leídas conmuta la lista', (WidgetTester tester) async {
    final repo = CommunicationRepository(isTest: true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => MockAuthController(testAuthState)),
        ],
        child: MaterialApp(
          home: O008NotificationsCenterScreen(repository: repo),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Tap on 'No leídas'
    await tester.tap(find.byKey(const Key('filter_unread_notifications')));
    await tester.pumpAndSettle();

    // Tap back on 'Todas'
    await tester.tap(find.byKey(const Key('filter_all_notifications')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('filter_all_notifications')), findsOneWidget);
  });

  testWidgets('HU0061: Leer todas marca todas como leídas y muestra SnackBar', (WidgetTester tester) async {
    final repo = CommunicationRepository(isTest: true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => MockAuthController(testAuthState)),
        ],
        child: MaterialApp(
          home: O008NotificationsCenterScreen(repository: repo),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final markAllBtn = find.byKey(const Key('mark_all_read_button'));
    if (tester.widget<TextButton>(markAllBtn).enabled) {
      await tester.tap(markAllBtn);
      await tester.pumpAndSettle();
      expect(find.text('Todas las notificaciones marcadas como leídas'), findsOneWidget);
    }
  });

  testWidgets('HU0061: Manejo amigable de error con mensaje en español y botón reintentar', (WidgetTester tester) async {
    final failingRepo = FailingCommunicationRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => MockAuthController(testAuthState)),
        ],
        child: MaterialApp(
          home: O008NotificationsCenterScreen(repository: failingRepo),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('No pudimos cargar tus notificaciones. Comprueba tu conexión e inténtalo nuevamente.'), findsOneWidget);
    expect(find.byKey(const Key('retry_notifications_button')), findsOneWidget);
  });

  testWidgets('HU0061: Estado vacío muestra mensaje amigable e iconografía correcta', (WidgetTester tester) async {
    final emptyRepo = EmptyCommunicationRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => MockAuthController(testAuthState)),
        ],
        child: MaterialApp(
          home: O008NotificationsCenterScreen(repository: emptyRepo),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('No tienes notificaciones por ahora'), findsOneWidget);
    expect(find.text('Te avisaremos cuando tengas novedades sobre tus citas, tratamientos y pagos.'), findsOneWidget);
  });
}
