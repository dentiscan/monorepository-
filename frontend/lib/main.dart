import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/constants/app_colors.dart';
import 'core/router/app_router.dart';

import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/services/notification_service.dart';
import 'core/network/api_client.dart';
import 'core/errors/app_error_handler.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Configuración de interceptor global para membresía vencida
  ApiClient.onGlobalMembershipExpired = () {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx != null && ctx.mounted) {
      AppErrorHandler.handleError(
        ctx,
        'MEMBERSHIP_EXPIRED',
        operationName: 'Operación profesional restringida',
      );
    }
  };

  // Tratamiento seguro de excepciones en Flutter para evitar pantallas rojas en producción
  if (WidgetsBinding.instance.runtimeType == WidgetsFlutterBinding) {
    ErrorWidget.builder = (FlutterErrorDetails details) {
      return Material(
        color: AppColors.lightBg,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline_rounded, size: 54, color: AppColors.errorRed),
                const SizedBox(height: 16),
                const Text(
                  'Ocurrió un problema imprevisto',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.lightTextPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'No pudimos completar tu registro. Inténtalo nuevamente o verifica tus datos.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.lightTextSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    };
  }

  // 1. Renderizado prioritario e inmediato del primer frame (Login / UI)
  runApp(const ProviderScope(child: DentiScanApp()));

  // 2. Inicialización diferida y no bloqueante de servicios secundarios
  _initializeSecondaryServices();
}

/// Inicialización defensiva de Firebase y Notificaciones en segundo plano
Future<void> _initializeSecondaryServices() async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      ).timeout(const Duration(seconds: 4));
    }
  } catch (e) {
    debugPrint('[FIREBASE_INIT] Inicialización diferida omitida o error en entorno: $e');
  }

  try {
    await NotificationService().initialize().timeout(const Duration(seconds: 5));
  } catch (e) {
    debugPrint('[NOTIFICATION_SERVICE] Error inicializando notificaciones diferidas: $e');
  }
}

class DentiScanApp extends ConsumerWidget {
  const DentiScanApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentThemeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'DentiScan',
      debugShowCheckedModeBanner: false,
      routerConfig: appRouter,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: currentThemeMode,
    );
  }
}

