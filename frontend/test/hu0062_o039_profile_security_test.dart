import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/features/account/data/account_repository.dart';
import 'package:frontend/features/account/presentation/o088_dentist_profile_screen.dart';

void main() {
  group('HU0062 / Figma O-039: Editar Perfil Clínico y Seguridad de Contraseña', () {
    setUp(() {
      AccountRepository.resetMocks();
    });

    testWidgets('Visual elements: title, avatar with upload photo button, separated names, read-only COP, sticky button',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: O088DentistProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Title & Avatar
      expect(find.text('Editar Perfil Clínico'), findsOneWidget);
      expect(find.text('Subir nueva foto'), findsOneWidget);
      expect(find.byIcon(Icons.camera_alt), findsOneWidget);

      // Separated Nombres y Apellidos
      expect(find.widgetWithText(TextFormField, 'Nombres *'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Apellidos *'), findsOneWidget);

      // Read-only COP
      expect(find.text('Validada institucionalmente'), findsOneWidget);
      expect(find.textContaining('COP 45892'), findsWidgets);

      // Clinic and Security sections
      expect(find.text('NOMBRE Y DIRECCIÓN DE CLÍNICA'), findsOneWidget);
      expect(find.byKey(const Key('clinic_config_card')), findsOneWidget);
      expect(find.text('DentiScan Huánuco Central'), findsOneWidget);
      expect(find.textContaining('Jr. San Martín 450'), findsOneWidget);
      expect(find.text('SEGURIDAD'), findsOneWidget);
      expect(find.text('Contraseña Antigua'), findsOneWidget);
      expect(find.text('Nueva Contraseña'), findsOneWidget);
      expect(find.text('Confirmar Nueva Contraseña'), findsOneWidget);

      // Bottom Sticky Action Bar
      expect(find.byKey(const Key('save_profile_button')), findsOneWidget);
      expect(find.text('Guardar Cambios de Perfil'), findsOneWidget);
    });

    testWidgets('Security validation: rejects password change without old password',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: O088DentistProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Fill only new password without old password
      final newPassFinder = find.widgetWithText(TextFormField, 'Nueva Contraseña');
      await tester.enterText(newPassFinder, 'NuevaClaveSegura2026!');
      await tester.pumpAndSettle();

      final saveButton = find.byKey(const Key('save_profile_button'));
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('Debe ingresar su contraseña actual para establecer una nueva.'), findsOneWidget);
    });

    testWidgets('Security validation: rejects passwords shorter than 8 characters',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: O088DentistProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final oldPassFinder = find.widgetWithText(TextFormField, 'Contraseña Antigua');
      final newPassFinder = find.widgetWithText(TextFormField, 'Nueva Contraseña');
      await tester.enterText(oldPassFinder, 'OldPass123!');
      await tester.enterText(newPassFinder, 'short');
      await tester.pumpAndSettle();

      final saveButton = find.byKey(const Key('save_profile_button'));
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('La nueva contraseña debe tener al menos 8 caracteres.'), findsOneWidget);
    });

    testWidgets('Security validation: rejects password mismatch',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: O088DentistProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final oldPassFinder = find.widgetWithText(TextFormField, 'Contraseña Antigua');
      final newPassFinder = find.widgetWithText(TextFormField, 'Nueva Contraseña');
      final confirmPassFinder = find.widgetWithText(TextFormField, 'Confirmar Nueva Contraseña');

      await tester.enterText(oldPassFinder, 'OldPass123!');
      await tester.enterText(newPassFinder, 'Password12345!');
      await tester.enterText(confirmPassFinder, 'Different12345!');
      await tester.pumpAndSettle();

      final saveButton = find.byKey(const Key('save_profile_button'));
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('La nueva contraseña y su confirmación no coinciden.'), findsOneWidget);
    });

    testWidgets('Successful profile update with new password and names',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: O088DentistProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final nameFinder = find.widgetWithText(TextFormField, 'Nombres *');
      final lastNameFinder = find.widgetWithText(TextFormField, 'Apellidos *');
      final oldPassFinder = find.widgetWithText(TextFormField, 'Contraseña Antigua');
      final newPassFinder = find.widgetWithText(TextFormField, 'Nueva Contraseña');
      final confirmPassFinder = find.widgetWithText(TextFormField, 'Confirmar Nueva Contraseña');

      await tester.enterText(nameFinder, 'Dr. Roberto');
      await tester.enterText(lastNameFinder, 'Montesinos');
      await tester.enterText(oldPassFinder, 'CorrectCurrentPassword123!');
      await tester.enterText(newPassFinder, 'BrandNewSecurePassword2026!');
      await tester.enterText(confirmPassFinder, 'BrandNewSecurePassword2026!');
      await tester.pumpAndSettle();

      final saveButton = find.byKey(const Key('save_profile_button'));
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('Perfil profesional actualizado correctamente'), findsOneWidget);
    });

    testWidgets('Tapping clinic card navigates to existing /settings/clinic', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      String? pushedRoute;
      final router = GoRouter(
        initialLocation: '/settings/profile',
        routes: [
          GoRoute(
            path: '/settings/profile',
            builder: (context, state) => const O088DentistProfileScreen(),
          ),
          GoRoute(
            path: '/settings/clinic',
            builder: (context, state) {
              pushedRoute = '/settings/clinic';
              return const Scaffold(body: Text('Configurar clínica destino'));
            },
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      final clinicCard = find.byKey(const Key('clinic_config_card'));
      expect(clinicCard, findsOneWidget);

      await tester.tap(clinicCard);
      await tester.pumpAndSettle();

      expect(pushedRoute, '/settings/clinic');
      expect(find.text('Configurar clínica destino'), findsOneWidget);
    });

    testWidgets('Tapping clinic card navigates to O-103 and returning preserves unsaved form changes without auto-saving', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final router = GoRouter(
        initialLocation: '/settings/profile',
        routes: [
          GoRoute(
            path: '/settings/profile',
            builder: (context, state) => const O088DentistProfileScreen(),
          ),
          GoRoute(
            path: '/settings/clinic',
            builder: (context, state) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const Key('back_from_clinic_button'),
                  onPressed: () => context.pop(),
                  child: const Text('Volver de Configurar clínica'),
                ),
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      // 1. Verify initial loaded profile name
      final firstNameFinder = find.widgetWithText(TextFormField, 'Nombres *');
      expect(firstNameFinder, findsOneWidget);
      expect(find.descendant(of: firstNameFinder, matching: find.text('Valeria')), findsOneWidget);

      // 2. Modify temporarily without saving
      await tester.enterText(firstNameFinder, 'Valeria Modificado Temporal');
      await tester.pumpAndSettle();
      expect(find.descendant(of: firstNameFinder, matching: find.text('Valeria Modificado Temporal')), findsOneWidget);

      // 3. Tap clinic card -> opens O-103
      final clinicCard = find.byKey(const Key('clinic_config_card'));
      await tester.tap(clinicCard);
      await tester.pumpAndSettle();

      // 4. Verify O-103 destination screen is shown
      expect(find.text('Volver de Configurar clínica'), findsOneWidget);

      // 5. Return to O-039
      await tester.tap(find.byKey(const Key('back_from_clinic_button')));
      await tester.pumpAndSettle();

      // 6. Verify pending changes are preserved and NOT lost
      expect(find.text('Editar Perfil Clínico'), findsOneWidget);
      expect(find.descendant(of: firstNameFinder, matching: find.text('Valeria Modificado Temporal')), findsOneWidget);

      // Verify no auto-save occurred in backend/mock repository
      final repo = AccountRepository();
      final currentBackendProfile = await repo.getProfile();
      expect(currentBackendProfile['first_name'], 'Valeria', reason: 'Unsaved edits must NOT be persisted automatically');

      // Verify address is deduplicated (Huánuco is not duplicated)
      expect(find.text('Jr. San Martín 450, Huánuco'), findsOneWidget);
      expect(find.textContaining('Huánuco, Huánuco'), findsNothing);
    });
  });
}
