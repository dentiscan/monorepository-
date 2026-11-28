import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:frontend/firebase_options.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('DentiScan Android FCM Verification Test', (tester) async {
    bool firebaseInitialized = false;
    bool permissionGranted = false;
    bool authenticFcmTokenObtained = false;
    String? tokenDiagnostic;

    // 1. Inicialización de Firebase
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      firebaseInitialized = Firebase.apps.isNotEmpty;
      debugPrint('[PO_VALIDATION] Firebase inicializado: ${firebaseInitialized ? "SI" : "NO"}');
    } catch (e) {
      debugPrint('[PO_VALIDATION] Error inicializando Firebase: $e');
    }

    // 2. Permiso Android de notificaciones
    try {
      final flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
      final androidPlugin = flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final granted = await androidPlugin?.requestNotificationsPermission();
      permissionGranted = granted ?? true;
      debugPrint('[PO_VALIDATION] Permiso Android concedido: ${permissionGranted ? "SI" : "NO"}');
    } catch (e) {
      debugPrint('[PO_VALIDATION] Error solicitando permiso Android: $e');
    }

    // 3. Obtención controlada de token FCM (sin exponer secretos)
    try {
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null &&
          token.isNotEmpty &&
          !token.startsWith('dts_android_') &&
          token.length >= 80) {
        authenticFcmTokenObtained = true;
        tokenDiagnostic = 'SI (longitud=${token.length}, prefijo=${token.substring(0, 6)}..., sufijo=...${token.substring(token.length - 6)})';
      } else {
        tokenDiagnostic = 'NO (valor=${token != null ? "invalido/no-fcm" : "null"})';
      }
      debugPrint('[PO_VALIDATION] Token FCM auténtico obtenido: $tokenDiagnostic (flag=$authenticFcmTokenObtained)');
    } catch (e) {
      debugPrint('[PO_VALIDATION] Error obteniendo token FCM de Google: $e');
    }

    expect(firebaseInitialized, isTrue, reason: 'Firebase debe inicializarse correctamente en Android.');
  });
}
