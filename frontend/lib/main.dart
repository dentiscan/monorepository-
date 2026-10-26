import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/constants/app_colors.dart';
import 'core/router/app_router.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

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

  runApp(const ProviderScope(child: DentiScanApp()));
}

class DentiScanApp extends StatelessWidget {
  const DentiScanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'DentiScan',
      debugShowCheckedModeBanner: false,
      routerConfig: appRouter,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: AppColors.lightBg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primaryBlue,
          primary: AppColors.primaryBlue,
        ),
      ),
    );
  }
}
