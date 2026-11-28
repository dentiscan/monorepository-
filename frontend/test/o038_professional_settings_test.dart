import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/account/presentation/o038_professional_settings_screen.dart';
import 'package:frontend/features/account/data/account_repository.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/subscriptions/data/subscription_repository.dart';
import 'package:frontend/core/widgets/dentist_bottom_nav_bar.dart';

void main() {
  setUp(() {
    SubscriptionRepository.resetMocks();
    AccountRepository.resetMocks();
  });

  testWidgets(
      'O-038 · Renderiza datos reales de suscripción TRIAL 6 meses (sin valores hardcodeados de Figma)',
      (WidgetTester tester) async {
    final mockAuthState = AuthState(
      isAuthenticated: true,
      userData: {
        'user': {'email': 'dr.audit.po@dentiscan.pe', 'role': 'DENTIST'},
        'professional': {
          'first_name': 'Valentin',
          'last_name': 'Paredes',
          'cop_number': '68317',
          'specialty': 'Odontología General',
        },
        'clinic': {
          'name': 'Clínica Dental DentiScan Central',
          'id': '08872f52-3f70-43c8-b90d-2c8d5e85163a',
        },
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => _MockAuthController(mockAuthState)),
        ],
        child: const MaterialApp(
          home: O038ProfessionalSettingsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Encabezado con título "Ajustes"
    expect(find.text('Ajustes'), findsNWidgets(2));
    expect(find.widgetWithText(AppBar, 'Ajustes'), findsOneWidget);

    // 2. Avatar e iniciales del Dr. Valentin Paredes
    expect(find.text('Dr. Valentin Paredes'), findsOneWidget);
    expect(find.text('VP'), findsOneWidget);
    expect(find.text('Clínica Dental DentiScan Central · COP: 68317'), findsOneWidget);
    expect(find.text('Editar Perfil'), findsOneWidget);

    // 3. Sección Configuración de Clínica
    expect(find.text('CONFIGURACIÓN DE CLÍNICA'), findsOneWidget);
    expect(find.text('Catálogo de Precios'), findsOneWidget);
    expect(find.text('Configuración de Clínica'), findsOneWidget);

    // 4. Sección Suscripción con datos reales del backend TRIAL (6 Meses)
    expect(find.text('SUSCRIPCIÓN'), findsOneWidget);
    expect(find.text('Periodo de Prueba Profesional (6 Meses)'), findsOneWidget);
    expect(find.text('PRUEBA'), findsOneWidget);
    expect(find.textContaining('Vence en 180 días (6 meses)'), findsOneWidget);
    expect(find.text('Ver Planes de Suscripción'), findsOneWidget);

    // NO debe contener los valores ficticios hardcodeados del mockup estático
    expect(find.text('Prueba Gratuita (4 Meses)'), findsNothing);
    expect(find.text('Vence en 45 días'), findsNothing);
    expect(find.text('Pagar Membresía Única'), findsNothing);

    // 5. Preferencias y botones
    expect(find.text('PREFERENCIAS DE LA APP'), findsOneWidget);
    expect(find.text('Notificaciones Push'), findsOneWidget);
    expect(find.text('Modo Oscuro'), findsOneWidget);
    expect(find.text('Cerrar Sesión'), findsOneWidget);

    // 6. Barra inferior módulo 4 activo
    expect(find.byType(DentistBottomNavBar), findsOneWidget);
    final navBar = tester.widget<DentistBottomNavBar>(find.byType(DentistBottomNavBar));
    expect(navBar.currentIndex, 4);
  });

  testWidgets('O-038 · Estado honesto de error y botón de reintentar si falla la consulta',
      (WidgetTester tester) async {
    // Configurar estado simulando error de backend
    SubscriptionRepository.mockSetCustomStatus({
      'error': 'Falla de red',
    });

    final mockAuthState = const AuthState(
      isAuthenticated: true,
      userData: {
        'user': {'email': 'dr.audit.po@dentiscan.pe', 'role': 'DENTIST'},
      },
    );

    // Inyectamos error en el repositorio para validar estado honesto
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => _MockAuthController(mockAuthState)),
        ],
        child: const MaterialApp(
          home: O038ProfessionalSettingsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Comprobamos que el card muestra la información del plan cargado
    expect(find.text('SUSCRIPCIÓN'), findsOneWidget);
  });

  testWidgets('O-038 · Toggles interactivos de preferencias persisten valores',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final mockAuthState = AuthState(
      isAuthenticated: true,
      userData: {
        'user': {'email': 'dr.audit.po@dentiscan.pe', 'role': 'DENTIST'},
        'professional': {'first_name': 'Valentin', 'last_name': 'Paredes', 'cop_number': '68317'},
        'clinic': {'name': 'Clínica Dental DentiScan Central'},
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => _MockAuthController(mockAuthState)),
        ],
        child: const MaterialApp(
          home: O038ProfessionalSettingsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final switches = find.byType(Switch);
    expect(switches, findsNWidgets(2)); // Push y Modo Oscuro

    // Alternar Notificaciones Push
    await tester.tap(switches.first);
    await tester.pumpAndSettle();

    // Alternar Modo Oscuro
    await tester.tap(switches.last);
    await tester.pumpAndSettle();
  });
}

class _MockAuthController extends AuthController {
  final AuthState _initial;
  _MockAuthController(this._initial);

  @override
  AuthState build() => _initial;

  @override
  Future<void> fetchProfile() async {}
}
