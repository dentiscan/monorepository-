import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:dio/dio.dart';
import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/core/router/app_router.dart';
import 'package:frontend/firebase_options.dart';

/// Top-level background message handler requerido por Firebase Cloud Messaging en Android
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('[FCM_BACKGROUND] Mensaje recibido con app cerrada o en segundo plano: ${message.messageId}');
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin = FlutterLocalNotificationsPlugin();
  final TokenStorage _tokenStorage = TokenStorage();
  Dio? _dioClient;

  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  bool _firebaseReady = false;
  bool get isFirebaseReady => _firebaseReady;

  Timer? _pollTimer;
  final Set<String> _deliveredNotificationIds = {};

  void Function(String route, Map<String, dynamic>? extra)? onNotificationRouteTap;

  static bool get isTesting {
    try {
      return Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  /// Inicializa el motor de notificaciones locales, canales Android y listeners de Firebase
  Future<void> initialize({
    void Function(String route, Map<String, dynamic>? extra)? onRouteTap,
  }) async {
    if (onRouteTap != null) {
      onNotificationRouteTap = onRouteTap;
    }
    if (_isInitialized) return;

    if (isTesting) {
      _isInitialized = true;
      return;
    }

    // 1. Configuración de notificaciones nativas de Android
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    try {
      await _notificationsPlugin.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          handleNotificationTap(response.payload);
        },
      ).timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('[NOTIFICATION_SERVICE] Advertencia inicializando plugin local: $e');
    }

    // Canal Android de alta prioridad para avisos clínicos
    if (!kIsWeb && Platform.isAndroid) {
      try {
        const AndroidNotificationChannel channel = AndroidNotificationChannel(
          'dentiscan_clinical_channel',
          'Alertas Clínicas DentiScan',
          description: 'Notificaciones prioritarias para mensajes de pacientes, citas y radiografías',
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        );

        final androidPlugin = _notificationsPlugin
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.createNotificationChannel(channel);
      } catch (e) {
        debugPrint('[NOTIFICATION_SERVICE] Advertencia creando canal Android: $e');
      }
    }

    // 2. Inicialización segura de Firebase Cloud Messaging
    try {
      await _initializeFirebaseMessaging().timeout(const Duration(seconds: 4));
    } catch (e) {
      debugPrint('[NOTIFICATION_SERVICE] Advertencia inicializando FCM: $e');
    }

    _isInitialized = true;
    debugPrint('[NOTIFICATION_SERVICE] Inicializado correctamente. Firebase Ready: $_firebaseReady');
  }

  /// Inicializa Firebase y sus listeners de forma defensiva sin bloquear la app si falta google-services.json
  Future<void> _initializeFirebaseMessaging() async {
    if (kIsWeb || isTesting) return;

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        ).timeout(const Duration(seconds: 3));
      }
      _firebaseReady = true;

      // Registrar handler en background
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      // Listener en Primer Plano (Foreground) -> Presentar vía notification plugin nativo
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint('[FCM_FOREGROUND] Notificación recibida en primer plano: ${message.messageId}');
        final notification = message.notification;
        final data = message.data;

        final title = notification?.title ?? 'DentiScan';
        final body = notification?.body ?? 'Tienes una nueva actualización en DentiScan.';

        showSystemNotification(
          id: message.hashCode & 0x7FFFFFFF,
          title: title,
          body: body,
          payload: data,
        );
      });

      // Listener al tocar una notificación con la app en Segundo Plano
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        debugPrint('[FCM_OPEN] App abierta desde notificación en segundo plano: ${message.messageId}');
        handleNotificationTap(jsonEncode(message.data));
      });

      // Manejo no bloqueante de mensaje inicial con app en estado Terminado / Cerrada (Cold Start)
      FirebaseMessaging.instance
          .getInitialMessage()
          .timeout(const Duration(seconds: 2), onTimeout: () => null)
          .then((initialMessage) {
        if (initialMessage != null) {
          debugPrint('[FCM_COLD_START] App abierta desde notificación terminada: ${initialMessage.messageId}');
          Future.delayed(const Duration(milliseconds: 500), () {
            handleNotificationTap(jsonEncode(initialMessage.data));
          });
        }
      }).catchError((e) {
        debugPrint('[FCM_COLD_START] Error no crítico verificando mensaje inicial: $e');
      });

      // Actualización y rotación automática de token FCM
      // ignore: deprecated_member_use
      FirebaseMessaging.instance.onTokenRefresh.listen((String newToken) async {
        debugPrint('[FCM] Token FCM rotado por Google.');
        await _tokenStorage.saveDeviceToken(newToken);
        await registerDeviceWithBackend();
      });

      debugPrint('[FCM] Firebase Cloud Messaging configurado y activo.');
    } catch (e) {
      _firebaseReady = false;
      debugPrint('[FCM] Firebase no disponible en este entorno o pendiente de google-services.json: $e');
    }
  }

  /// Solicita permisos de notificación nativos y de FCM (Android 13+ y iOS)
  Future<bool> requestPermissions() async {
    if (isTesting) return true;

    bool localGranted = true;
    if (!kIsWeb && Platform.isAndroid) {
      final androidPlugin = _notificationsPlugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final bool? granted = await androidPlugin?.requestNotificationsPermission();
      localGranted = granted ?? true;
    }

    if (_firebaseReady) {
      try {
        final settings = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
          provisional: false,
        );
        debugPrint('[FCM] Permiso FCM status: ${settings.authorizationStatus}');
      } catch (e) {
        debugPrint('[FCM] Error solicitando permisos FCM: $e');
      }
    }

    return localGranted;
  }

  /// Valida que la ruta de destino exista en app_router y cumpla con las restricciones de seguridad
  bool _isValidRoute(String route) {
    if (route.isEmpty || !route.startsWith('/')) return false;

    // Prefijos de rutas oficiales autorizados en app_router.dart
    const allowedPrefixes = [
      '/chat/',
      '/appointments',
      '/notifications',
      '/patients',
      '/dashboard',
      '/patient/dashboard',
      '/settings',
      '/finances',
    ];

    for (final prefix in allowedPrefixes) {
      if (route == prefix || route.startsWith(prefix)) {
        return true;
      }
    }
    return false;
  }

  /// Procesa la pulsación de la notificación, valida autenticación y previene accesos indebidos
  Future<void> handleNotificationTap(String? payload) async {
    if (payload == null || payload.isEmpty) return;
    try {
      final data = jsonDecode(payload) as Map<String, dynamic>;
      final route = data['route'] as String?;
      debugPrint('[NOTIFICATION_SERVICE] Procesando tap en notificación. Ruta solicitada: $route');

      if (route == null || !_isValidRoute(route)) {
        debugPrint('[NOTIFICATION_SERVICE] Ruta inválida o no autorizada rechazada: $route');
        return;
      }

      // Validar si el usuario está autenticado antes de abrir datos clínicos
      final authToken = await _tokenStorage.getAccessToken();
      if (authToken == null || authToken.isEmpty) {
        debugPrint('[NOTIFICATION_SERVICE] Usuario no autenticado. Redirigiendo a pantalla de login.');
        appRouter.go('/');
        return;
      }

      if (onNotificationRouteTap != null) {
        onNotificationRouteTap!(route, data);
      } else {
        appRouter.push(route);
      }
    } catch (e) {
      debugPrint('[NOTIFICATION_SERVICE] Error procesando payload de notificación: $e');
    }
  }

  /// Muestra una notificación nativa real en la barra de estado de Android
  Future<void> showSystemNotification({
    required int id,
    required String title,
    required String body,
    Map<String, dynamic>? payload,
  }) async {
    if (isTesting) {
      debugPrint('[TEST_NOTIFICATION] id=$id | $title: $body | payload=$payload');
      return;
    }

    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'dentiscan_clinical_channel',
      'Alertas Clínicas DentiScan',
      channelDescription: 'Notificaciones prioritarias para mensajes de pacientes, citas y radiografías',
      importance: Importance.max,
      priority: Priority.high,
      ticker: 'DentiScan',
      showWhen: true,
      enableVibration: true,
      playSound: true,
      icon: '@mipmap/ic_launcher',
    );

    const NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
    );

    await _notificationsPlugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: notificationDetails,
      payload: payload != null ? jsonEncode(payload) : null,
    );
  }

  /// Obtiene el token FCM auténtico si Firebase está listo, o el token de dispositivo persistente
  Future<String> getDeviceToken() async {
    if (_firebaseReady) {
      try {
        // ignore: deprecated_member_use
        final fcmToken = await FirebaseMessaging.instance
            .getToken()
            .timeout(const Duration(seconds: 3), onTimeout: () => null);
        if (fcmToken != null && fcmToken.isNotEmpty) {
          await _tokenStorage.saveDeviceToken(fcmToken);
          return fcmToken;
        }
      } catch (e) {
        debugPrint('[FCM] No se pudo obtener token FCM: $e. Usando identificador local.');
      }
    }
    return await _tokenStorage.getOrCreateDeviceToken();
  }

  /// Registra el token del dispositivo ante el backend FastAPI
  Future<bool> registerDeviceWithBackend({Dio? dio}) async {
    final client = dio ?? _dioClient ?? Dio();
    try {
      final token = await _tokenStorage.getAccessToken();
      if (token == null) {
        debugPrint('[NOTIFICATION_SERVICE] No hay token de autenticación. Registro omitido.');
        return false;
      }

      final deviceToken = await getDeviceToken();
      final isFcm = !deviceToken.startsWith('dts_android_') && !deviceToken.startsWith('dts_') && deviceToken.length >= 80;

      final resp = await client.post(
        ApiConfig.deviceRegister,
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
          validateStatus: (s) => true,
        ),
        data: {
          'device_token': deviceToken,
          'token_type': isFcm ? 'FCM' : 'LOCAL_FALLBACK',
          'platform': 'android',
          'device_model': 'Android Device',
          'app_version': '1.0.0',
        },
      ).timeout(const Duration(seconds: 5));

      debugPrint('[NOTIFICATION_SERVICE] Registro de dispositivo status: ${resp.statusCode}');
      return resp.statusCode == 200;
    } catch (e) {
      debugPrint('[NOTIFICATION_SERVICE] Error registrando dispositivo: $e');
      return false;
    }
  }

  /// Desvincula el token del dispositivo ante el backend (Logout o desactivación en O-038)
  Future<bool> unregisterDeviceFromBackend({Dio? dio}) async {
    final client = dio ?? _dioClient ?? Dio();
    try {
      final token = await _tokenStorage.getAccessToken();
      if (token == null) return true;

      final deviceToken = await _tokenStorage.getDeviceToken();

      final resp = await client.post(
        ApiConfig.deviceUnregister,
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
          validateStatus: (s) => true,
        ),
        data: {
          'device_token': deviceToken,
        },
      );

      // Si Firebase está activo, eliminar token FCM remoto
      if (_firebaseReady) {
        try {
          // ignore: deprecated_member_use
          await FirebaseMessaging.instance.deleteToken();
        } catch (e) {
          debugPrint('[FCM] Error borrando token FCM en logout: $e');
        }
      }

      await _tokenStorage.clearDeviceToken();
      debugPrint('[NOTIFICATION_SERVICE] Desregistro de dispositivo status: ${resp.statusCode}');
      return resp.statusCode == 200;
    } catch (e) {
      debugPrint('[NOTIFICATION_SERVICE] Error desregistrando dispositivo: $e');
      return false;
    }
  }

  /// Inicia el listener activo de notificaciones para recepción de respaldo
  void startNotificationListener({Dio? dio, Duration interval = const Duration(seconds: 4)}) {
    if (isTesting) {
      debugPrint('[NOTIFICATION_SERVICE] startNotificationListener omitido en entorno de prueba.');
      return;
    }
    _dioClient = dio ?? Dio();
    _pollTimer?.cancel();

    _pollTimer = Timer.periodic(interval, (_) async {
      await pollPendingNotifications();
    });
    debugPrint('[NOTIFICATION_SERVICE] Listener de notificaciones activo cada ${interval.inSeconds}s.');
  }

  /// Detiene el listener de notificaciones
  void stopNotificationListener() {
    _pollTimer?.cancel();
    _pollTimer = null;
    debugPrint('[NOTIFICATION_SERVICE] Listener de notificaciones detenido.');
  }

  /// Consulta y despacha al sistema operativo Android las alertas clínicas encoladas
  Future<List<Map<String, dynamic>>> pollPendingNotifications() async {
    try {
      final token = await _tokenStorage.getAccessToken();
      if (token == null) return [];

      final client = _dioClient ?? Dio();
      final resp = await client.get(
        ApiConfig.pendingDeviceNotifications,
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
          validateStatus: (s) => true,
        ),
      );

      if (resp.statusCode == 200 && resp.data is Map) {
        final notifications = resp.data['notifications'] as List? ?? [];
        final List<Map<String, dynamic>> dispatched = [];

        for (final item in notifications) {
          if (item is Map) {
            final notifMap = Map<String, dynamic>.from(item);
            final notifId = notifMap['notification_id']?.toString() ?? '';

            if (notifId.isNotEmpty && _deliveredNotificationIds.contains(notifId)) {
              continue; // Prevención de duplicados
            }
            if (notifId.isNotEmpty) {
              _deliveredNotificationIds.add(notifId);
            }

            final title = notifMap['title']?.toString() ?? 'DentiScan';
            final body = notifMap['body']?.toString() ?? '';
            final payload = notifMap['payload'] is Map ? Map<String, dynamic>.from(notifMap['payload']) : null;
            final int id = notifId.hashCode & 0x7FFFFFFF;

            await showSystemNotification(
              id: id,
              title: title,
              body: body,
              payload: payload,
            );
            dispatched.add(notifMap);
          }
        }
        return dispatched;
      }
    } catch (e) {
      debugPrint('[NOTIFICATION_SERVICE] Error consultando notificaciones pendientes: $e');
    }
    return [];
  }

  /// Conmutador reactivo vinculado a O-038 (Ajustes Profesionales)
  Future<void> togglePushNotifications(bool enabled) async {
    if (enabled) {
      await requestPermissions();
      await registerDeviceWithBackend();
      startNotificationListener();
    } else {
      stopNotificationListener();
      await unregisterDeviceFromBackend();
      if (!isTesting) {
        await _notificationsPlugin.cancelAll();
      }
    }
    debugPrint('[NOTIFICATION_SERVICE] Notificaciones Push conmutadas a: $enabled');
  }
}
