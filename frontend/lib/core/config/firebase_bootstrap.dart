import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Inicializa Firebase sin acoplar el código fuente público al archivo
/// local `.gitignored` (`lib/firebase_options.dart`).
///
/// En builds Android locales/CI con `android/app/google-services.json`,
/// `Firebase.initializeApp()` carga la configuración nativa de Firebase.
/// Opcionalmente admite `--dart-define=FIREBASE_*` para inicialización explícita.
Future<bool> initializeFirebaseSafely({
  Duration timeout = const Duration(seconds: 4),
}) async {
  if (Firebase.apps.isNotEmpty) {
    return true;
  }

  const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  const appId = String.fromEnvironment('FIREBASE_APP_ID');
  const messagingSenderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  const storageBucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');

  try {
    if (apiKey.isNotEmpty &&
        appId.isNotEmpty &&
        messagingSenderId.isNotEmpty &&
        projectId.isNotEmpty) {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: apiKey,
          appId: appId,
          messagingSenderId: messagingSenderId,
          projectId: projectId,
          storageBucket: storageBucket.isNotEmpty ? storageBucket : null,
        ),
      ).timeout(timeout);
    } else {
      await Firebase.initializeApp().timeout(timeout);
    }
    return Firebase.apps.isNotEmpty;
  } catch (e) {
    debugPrint('[FIREBASE_INIT] Inicialización omitida o entorno sin configuración Firebase: $e');
    return false;
  }
}
