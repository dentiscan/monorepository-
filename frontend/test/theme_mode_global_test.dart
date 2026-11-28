import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/theme/theme_provider.dart';
import 'package:frontend/features/account/presentation/o038_professional_settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final storage = TokenStorage();
    await storage.savePreferencesLocal(themeMode: 'LIGHT');
  });

  group('Figma O-148 Global Dark Mode Design Tokens', () {
    test('Verificar Tokens Exactos de Figma O-148 en AppColors', () {
      expect(AppColors.figmaDarkBg, const Color(0xFF0F1A2B));
      expect(AppColors.figmaDarkCard, const Color(0xFF162336));
      expect(AppColors.figmaDarkCardElevated, const Color(0xFF1E2D42));
      expect(AppColors.figmaDarkBorder, const Color(0xFF26374D));
      expect(AppColors.figmaDarkTextPrimary, const Color(0xFFE0EBFA));
      expect(AppColors.figmaDarkTextSecondary, const Color(0xFF91A5C3));
      expect(AppColors.figmaDarkTextMuted, const Color(0xFF64748B));
      expect(AppColors.figmaPurpleButton, const Color(0xFF4F3DE8));
      expect(AppColors.figmaCyanAccent, const Color(0xFF0AA5E9));
      expect(AppColors.figmaDarkInput, const Color(0xFF121E2F));
    });

    test('Verificar AppTheme.darkTheme contra especificación Figma O-148', () {
      final dark = AppTheme.darkTheme;
      expect(dark.brightness, Brightness.dark);
      expect(dark.scaffoldBackgroundColor, AppColors.figmaDarkBg);
      expect(dark.cardColor, AppColors.figmaDarkCard);
      expect(dark.colorScheme.primary, AppColors.figmaCyanAccent);
      expect(dark.colorScheme.secondary, AppColors.figmaPurpleButton);
      expect(dark.colorScheme.surface, AppColors.figmaDarkCard);
      expect(dark.colorScheme.onSurface, AppColors.figmaDarkTextPrimary);
      expect(dark.appBarTheme.backgroundColor, AppColors.figmaDarkBg);
      expect(dark.bottomNavigationBarTheme.backgroundColor, AppColors.figmaDarkCard);
      expect(dark.bottomNavigationBarTheme.selectedItemColor, AppColors.figmaCyanAccent);
    });

    test('Verificar AppTheme.lightTheme conserva diseño claro original', () {
      final light = AppTheme.lightTheme;
      expect(light.brightness, Brightness.light);
      expect(light.scaffoldBackgroundColor, AppColors.lightBg);
      expect(light.cardColor, Colors.white);
      expect(light.colorScheme.primary, AppColors.primaryBlue);
      expect(light.appBarTheme.backgroundColor, Colors.white);
    });
  });

  group('Riverpod ThemeNotifier y Persistencia TokenStorage', () {
    test('ThemeNotifier inicia en ThemeMode.light por defecto', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final mode = container.read(themeModeProvider);
      expect(mode, ThemeMode.light);
    });

    test('ThemeNotifier.toggleTheme(true) cambia a dark y persiste en TokenStorage', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container.read(themeModeProvider.notifier).toggleTheme(true);
      expect(container.read(themeModeProvider), ThemeMode.dark);

      final storage = TokenStorage();
      final prefs = await storage.getPreferencesLocal();
      expect(prefs['theme_mode'], 'DARK');
    });

    test('ThemeNotifier.toggleTheme(false) restaura light y persiste en TokenStorage', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container.read(themeModeProvider.notifier).toggleTheme(true);
      expect(container.read(themeModeProvider), ThemeMode.dark);

      await container.read(themeModeProvider.notifier).toggleTheme(false);
      expect(container.read(themeModeProvider), ThemeMode.light);

      final storage = TokenStorage();
      final prefs = await storage.getPreferencesLocal();
      expect(prefs['theme_mode'], 'LIGHT');
    });

    test('ThemeNotifier carga preferencia previa DARK tras reabrir', () async {
      final storage = TokenStorage();
      await storage.savePreferencesLocal(themeMode: 'DARK');

      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Activar el Provider y esperar lectura asíncrona de storage
      container.read(themeModeProvider);
      await Future.delayed(const Duration(milliseconds: 50));
      expect(container.read(themeModeProvider), ThemeMode.dark);
    });
  });

  group('Widget Test: Switch Modo Oscuro en Ajustes O-038', () {
    testWidgets('Tocar switch en Ajustes O-038 actualiza ThemeMode globalmente', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final storage = TokenStorage();
      await storage.savePreferencesLocal(themeMode: 'LIGHT');

      await tester.pumpWidget(
        ProviderScope(
          child: Consumer(
            builder: (context, ref, child) {
              final mode = ref.watch(themeModeProvider);
              return MaterialApp(
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: mode,
                home: const O038ProfessionalSettingsScreen(),
              );
            },
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verificar que el switch está presente
      final switchFinder = find.byKey(const Key('settings_dark_mode_switch'));
      expect(switchFinder, findsOneWidget);

      // El switch debe estar inicialmente en false
      final initialSwitch = tester.widget<Switch>(switchFinder);
      expect(initialSwitch.value, isFalse);

      // Tocar el switch para activar Modo Oscuro
      await tester.tap(switchFinder);
      await tester.pumpAndSettle();

      // El switch ahora debe estar en true
      final updatedSwitch = tester.widget<Switch>(switchFinder);
      expect(updatedSwitch.value, isTrue);

      // Verificar que el almacenamiento persistió 'DARK'
      final prefs = await storage.getPreferencesLocal();
      expect(prefs['theme_mode'], 'DARK');
    });
  });
}
