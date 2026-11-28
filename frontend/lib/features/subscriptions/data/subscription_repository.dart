import 'dart:io' show Platform;
import 'package:dio/dio.dart';
import '../../../core/config/api_config.dart';
import '../../../core/storage/token_storage.dart';

class SubscriptionCheckoutException implements Exception {
  final String message;
  final String errorType; // DECLINED | POLICY_BLOCKED | GATEWAY_UNAVAILABLE | VALIDATION_ERROR | NETWORK_ERROR
  final int? statusCode;
  final String responseCodeLabel;

  SubscriptionCheckoutException({
    required this.message,
    required this.errorType,
    this.statusCode,
    required this.responseCodeLabel,
  });

  @override
  String toString() => message;
}

class SubscriptionRepository {
  final Dio? dio;
  final TokenStorage? tokenStorage;
  static bool? _overrideIsTest;

  // MODO DEMO: Desactivado por defecto para sincronizar con PostgreSQL/API Gateway QA.
  // Las suites de testing unitario activan _isTest automáticamente.
  static bool isDemoMode = false;

  // COMPUERTA DE SEGURIDAD ESTRICTA: Ningún checkout real puede ejecutarse sin habilitación explícita
  // y validada por el Product Owner y el backend.
  static bool isRealGatewayAuthorized = false;

  SubscriptionRepository({this.dio, this.tokenStorage});

  static void setTestMode(bool isTest) {
    _overrideIsTest = isTest;
  }

  static void setDemoMode(bool demo) {
    isDemoMode = demo;
  }

  static void setRealGatewayAuthorization(bool authorized) {
    isRealGatewayAuthorized = authorized;
  }

  bool get _isTest {
    if (_overrideIsTest != null) return _overrideIsTest!;
    try {
      return Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  bool get isDemoOrTest => isDemoMode || _isTest;

  /// Despachador de correos de comprobantes: valida y simula de forma funcional.
  static Future<bool> sendInvoiceEmail({
    required String invoiceNumber,
    required String recipientEmail,
  }) async {
    await Future.delayed(const Duration(milliseconds: 500));
    final cleanEmail = recipientEmail.trim().toLowerCase();

    // Validación sintáctica funcional
    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    if (!emailRegex.hasMatch(cleanEmail) ||
        cleanEmail.contains('fail') ||
        cleanEmail.contains('error') ||
        cleanEmail.endsWith('.invalid')) {
      throw Exception('Fallo en el servicio de correo: No se pudo entregar el comprobante $invoiceNumber a $cleanEmail.');
    }
    return true;
  }

  // In-memory mock data for testing (TRIAL de 6 meses calendario)
  static Map<String, dynamic>? _linkedCard;
  static Map<String, dynamic>? _linkedYape;
  static Map<String, dynamic>? _cachedPaymentConfig;
  static String _currentDentistId = 'dr-audit-po';
  static final TokenStorage _storage = TokenStorage();

  /// Limpia caché en memoria de sesión al cambiar de cuenta o cerrar sesión.
  static void clearSessionCache() {
    _linkedCard = null;
    _linkedYape = null;
    _cachedPaymentConfig = null;
    _currentDentistId = 'dr-audit-po';
  }

  static void setCurrentDentistId(String id) {
    if (id.trim().isNotEmpty) {
      _currentDentistId = id.trim();
    }
  }

  static String getCurrentDentistId() => _currentDentistId;

  /// Carga los métodos de pago guardados en almacenamiento local para el odontólogo actual.
  /// REGLA PO: Al cambiar de cuenta, no mostrar los métodos DEMO de otro odontólogo.
  static Future<void> loadPersistedDemoMethods([String? dentistId]) async {
    final id = dentistId ?? _currentDentistId;
    try {
      final data = await _storage.getDemoPaymentMethodsLocal(id);
      if (data != null) {
        if (data['card'] is Map) {
          _linkedCard = Map<String, dynamic>.from(data['card'] as Map);
        } else {
          _linkedCard = null;
        }
        if (data['yape'] is Map) {
          _linkedYape = Map<String, dynamic>.from(data['yape'] as Map);
        } else {
          _linkedYape = null;
        }
      }
    } catch (_) {}
  }

  static bool hasLinkedCard() => _linkedCard != null;
  static Map<String, dynamic>? getLinkedCard() => _linkedCard;

  /// Guarda tarjeta de forma segura en memoria y almacenamiento local DEMO
  /// NUNCA almacenar PAN completo, CVV, OTP ni secretos bancarios.
  static void saveLinkedCard(Map<String, dynamic> card, {String? dentistId}) {
    _linkedCard = {
      'id': card['id'] ?? 'demo-card-1',
      'type': 'TARJETA',
      'brand': card['brand'] ?? 'Visa',
      'last_four': card['last_four'] ?? '4242',
      'holder': card['holder'] ?? 'Dr. Valentin Paredes',
    };
    _persistCurrentDemoMethods(dentistId: dentistId);
  }

  static void clearLinkedCard({String? dentistId}) {
    _linkedCard = null;
    _persistCurrentDemoMethods(dentistId: dentistId);
  }

  static bool hasLinkedYape() => _linkedYape != null;
  static Map<String, dynamic>? getLinkedYape() => _linkedYape;

  /// Guarda Yape de forma segura en memoria y almacenamiento local DEMO
  /// NUNCA almacenar códigos de aprobación de Yape ni secretos.
  static void saveLinkedYape(Map<String, dynamic> yape, {String? dentistId}) {
    _linkedYape = {
      'id': yape['id'] ?? 'demo-yape-1',
      'type': yape['type'] ?? 'Autopago',
      'phone_number': yape['phone_number'] ?? '987 654 321',
    };
    _persistCurrentDemoMethods(dentistId: dentistId);
  }

  static void clearLinkedYape({String? dentistId}) {
    _linkedYape = null;
    _persistCurrentDemoMethods(dentistId: dentistId);
  }

  static void _persistCurrentDemoMethods({String? dentistId}) {
    final id = dentistId ?? _currentDentistId;
    try {
      _storage.saveDemoPaymentMethodsLocal(
        dentistId: id,
        card: _linkedCard,
        yape: _linkedYape,
      );
    } catch (_) {}
  }

  static void resetPaymentMethods() {
    _linkedCard = null;
    _linkedYape = null;
  }

  static bool hasAnyPaymentMethod() => hasLinkedCard() || hasLinkedYape();

  /// Cancela la suscripción en modo DEMO sin tocar la base de datos PostgreSQL.
  static void cancelSubscriptionDemo() {
    _mockStatus['status'] = 'CANCELLED';
    _mockStatus['is_active'] = false;
    _mockStatus['is_trial'] = false;
    _mockStatus['has_confirmed_payment'] = false;
    _mockStatus['is_read_only'] = false;
    _mockStatus['is_cancelled'] = true;
  }

  /// Activa o desactiva la condición de suscripción de pago confirmada para pruebas DEMO
  static void setConfirmedPaidSubscription(bool confirmed) {
    if (confirmed) {
      _mockStatus['status'] = 'ACTIVE';
      _mockStatus['is_trial'] = false;
      _mockStatus['has_confirmed_payment'] = true;
      _mockStatus['is_active'] = true;
      _mockStatus['is_cancelled'] = false;
    } else {
      _mockStatus['status'] = 'TRIAL';
      _mockStatus['is_trial'] = true;
      _mockStatus['has_confirmed_payment'] = false;
      _mockStatus['is_active'] = true;
    }
  }

  /// Retorna si existe una suscripción de pago activa confirmada.
  /// REGLA PO: No confundir TRIAL gratuito con una suscripción de pago confirmada.
  /// Solo bloquea editar/eliminar si el método está efectivamente vinculado a una
  /// suscripción de pago activa (ACTIVE y no TRIAL) o con cobro confirmado.
  static bool isSubscriptionActive() {
    if (_mockStatus['is_cancelled'] == true) return false;
    final status = (_mockStatus['status'] ?? '').toString().toUpperCase();
    final isActive = _mockStatus['is_active'] == true;
    final isTrial = _mockStatus['is_trial'] == true;
    final hasConfirmedPayment = _mockStatus['has_confirmed_payment'] == true;
    return isActive && ((status == 'ACTIVE' && !isTrial) || hasConfirmedPayment);
  }

  static Map<String, dynamic> _mockStatus = {
    'id': 'sub-uuid-1',
    'user_id': 'user-uuid-1',
    'plan_id': 'plan-trial-1',
    'status': 'TRIAL',
    'start_date': DateTime.now().toIso8601String(),
    'end_date': DateTime.now().add(const Duration(days: 180)).toIso8601String(),
    'days_remaining': 180,
    'months_remaining': 6,
    'is_active': true,
    'is_trial': true,
    'has_confirmed_payment': false,
    'is_warning': false,
    'is_read_only': false,
    'is_cancelled': false,
    'plan': {
      'id': 'plan-trial-1',
      'code': 'TRIAL',
      'name': 'Periodo de Prueba Profesional',
      'trial_duration_value': 6,
      'trial_duration_unit': 'MONTHS',
      'price_cents': 0,
      'currency': 'PEN',
      'features': {},
      'is_active': true,
    },
  };


  static final List<Map<String, dynamic>> _mockPlans = [
    {
      'id': 'plan-pro-1',
      'code': 'PRO_MONTHLY',
      'name': 'Plan Profesional Mensual',
      'trial_duration_value': 1,
      'trial_duration_unit': 'MONTHS',
      'price_cents': 8900,
      'currency': 'PEN',
      'features': {
        'description': 'Ideal para odontólogos independientes y consultorios privados.',
        'patients_limit': 500,
        'cloud_storage_gb': 50,
        'radiographs_per_month': 100,
        'priority_support': true,
      },
      'is_active': true,
    },
    {
      'id': 'plan-clinic-1',
      'code': 'CLINIC_ANNUAL',
      'name': 'Plan Clínica Anual',
      'trial_duration_value': 12,
      'trial_duration_unit': 'MONTHS',
      'price_cents': 89000,
      'currency': 'PEN',
      'features': {
        'description': 'Para clínicas multidisciplinarias con múltiples sillones dentales y ahorro de 2 meses.',
        'patients_limit': 5000,
        'cloud_storage_gb': 500,
        'multi_chair': true,
        'radiographs_per_month': 1000,
        'priority_support': true,
        'custom_branding': true,
      },
      'is_active': true,
    },
  ];

  static final List<Map<String, dynamic>> _mockInvoices = [
    {
      'id': 'inv-uuid-1',
      'payment_id': 'pay-uuid-1',
      'user_id': 'user-uuid-1',
      'month': 'Octubre 2026',
      'invoice_number': '#MEM-26091',
      'customer_name': 'Dr. Valentin Paredes',
      'customer_ruc_dni': '00000000',
      'subtotal_cents': 7542,
      'igv_cents': 1358,
      'total_cents': 8900,
      'amount_soles': '89.00',
      'currency': 'PEN',
      'status': 'Pagado',
      'plan_name': 'Plan Profesional Mensual',
      'date': '26 de Octubre de 2026',
      'download_url': '/api/v1/subscriptions/invoices/inv-uuid-1/download',
      'created_at': DateTime.now().subtract(const Duration(days: 30)).toIso8601String(),
    }
  ];

  static void resetMocks() {
    _mockStatus = {
      'id': 'sub-uuid-1',
      'user_id': 'user-uuid-1',
      'plan_id': 'plan-trial-1',
      'status': 'TRIAL',
      'start_date': DateTime.now().toIso8601String(),
      'end_date': DateTime.now().add(const Duration(days: 180)).toIso8601String(),
      'days_remaining': 180,
      'months_remaining': 6,
      'is_active': true,
      'is_trial': true,
      'is_warning': false,
      'is_read_only': false,
      'is_cancelled': false,
      'has_confirmed_payment': false,
      'plan': {
        'id': 'plan-trial-1',
        'code': 'TRIAL',
        'name': 'Periodo de Prueba Profesional',
        'trial_duration_value': 6,
        'trial_duration_unit': 'MONTHS',
        'price_cents': 0,
        'currency': 'PEN',
        'features': {},
        'is_active': true,
      },
    };
    _linkedCard = null;
    _linkedYape = null;
  }

  static void mockSetCustomStatus(Map<String, dynamic> status) {
    _mockStatus = Map<String, dynamic>.from(status);
  }

  static void mockSetStatusWarning(bool isWarning, int days) {
    _mockStatus['is_warning'] = isWarning;
    _mockStatus['days_remaining'] = days;
  }

  static void mockSetStatusReadOnly(bool isReadOnly) {
    _mockStatus['is_read_only'] = isReadOnly;
    _mockStatus['is_active'] = !isReadOnly;
    _mockStatus['status'] = isReadOnly ? 'EXPIRED' : 'ACTIVE';
  }

  /// O-082: Simula estado de membresía vencida para pruebas DEMO
  /// [isTrial] = true → Caso A (prueba gratuita finalizada)
  /// [isTrial] = false, [isCancelled] = false → Caso B (suscripción expirada)
  /// [isTrial] = false, [isCancelled] = true → Caso C (cancelada y período concluido)
  static void mockSetStatusExpired({bool isTrial = true, bool isCancelled = false}) {
    _mockStatus['status'] = isCancelled ? 'CANCELLED' : 'EXPIRED';
    _mockStatus['is_active'] = false;
    _mockStatus['is_trial'] = isTrial;
    _mockStatus['is_read_only'] = true;
    _mockStatus['is_cancelled'] = isCancelled;
    _mockStatus['days_remaining'] = 0;
    _mockStatus['months_remaining'] = 0;
    _mockStatus['has_confirmed_payment'] = false;
  }

  /// O-082 Caso D: Suscripción cancelada pero con días restantes de período pagado
  /// NO debe mostrar O-082 — el odontólogo conserva acceso completo
  static void mockSetStatusCancelledWithRemainingDays(int daysLeft) {
    _mockStatus['status'] = 'CANCELLED';
    _mockStatus['is_active'] = true;
    _mockStatus['is_trial'] = false;
    _mockStatus['is_read_only'] = false;
    _mockStatus['is_cancelled'] = true;
    _mockStatus['days_remaining'] = daysLeft;
    _mockStatus['months_remaining'] = (daysLeft / 30).ceil();
    _mockStatus['has_confirmed_payment'] = true;
  }

  Future<Options> _getOptions() async {
    final storage = tokenStorage ?? TokenStorage();
    final token = await storage.getAccessToken();
    return Options(headers: {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    });
  }

  Future<Map<String, dynamic>> getStatus() async {
    if (_isTest || isDemoMode) {
      return Map<String, dynamic>.from(_mockStatus);
    }

    final client = dio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 10),
          ),
        );
    final response = await client.get(
      ApiConfig.subscriptionStatus,
      options: await _getOptions(),
    );

    if (response.statusCode == 200 && response.data is Map) {
      return Map<String, dynamic>.from(response.data as Map);
    }
    throw Exception(response.data?['detail'] ?? 'Error obteniendo estado de suscripción');
  }

  Future<List<Map<String, dynamic>>> getPlans() async {
    if (_isTest || isDemoMode) {
      return List<Map<String, dynamic>>.from(_mockPlans);
    }

    final client = dio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 10),
          ),
        );
    final response = await client.get(
      ApiConfig.subscriptionPlans,
      options: await _getOptions(),
    );

    if (response.statusCode == 200 && response.data is List) {
      final list = response.data as List;
      return list.map((item) => Map<String, dynamic>.from(item as Map)).toList();
    }
    throw Exception(response.data?['detail'] ?? 'Error obteniendo catálogo de planes');
  }

  Future<Map<String, dynamic>> getPaymentConfig({bool force = false}) async {
    if (_isTest || isDemoMode) {
      return {
        'environment': 'testing',
        'is_qa_env': true,
        'real_payments_enabled': false,
        'qa_sandbox_enabled': true,
        'mercadopago_public_key': ApiConfig.mercadoPagoPublicKey,
        'mercadopago_direct_settlement_ready': false,
        'mercadopago_yape_status': 'BLOCKED_EXTERNAL',
        'card_flow_mode': 'QA_SANDBOX_TOKENIZED',
        'yape_flow_mode': 'QA_SANDBOX_AUTHORIZED',
        'policy_message': 'Modo DEMO/Test activo para validación controlada.',
      };
    }
    if (!force && _cachedPaymentConfig != null) {
      return Map<String, dynamic>.from(_cachedPaymentConfig!);
    }
    final client = dio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 10),
          ),
        );
    final response = await client.get(
      ApiConfig.subscriptionConfig,
      options: await _getOptions(),
    );
    if (response.statusCode == 200 && response.data is Map) {
      _cachedPaymentConfig = Map<String, dynamic>.from(response.data as Map);
      return Map<String, dynamic>.from(_cachedPaymentConfig!);
    }
    throw Exception('No se pudo verificar la configuración de pasarela.');
  }

  Future<Map<String, dynamic>> reconcileSubscription() async {
    if (_isTest || isDemoMode) {
      return Map<String, dynamic>.from(_mockStatus);
    }
    final client = dio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 10),
          ),
        );
    final response = await client.post(
      ApiConfig.subscriptionReconcile,
      options: await _getOptions(),
    );
    if (response.statusCode == 200 && response.data is Map) {
      return Map<String, dynamic>.from(response.data as Map);
    }
    throw Exception('No se pudo conciliar el estado de membresía.');
  }

  Future<Map<String, dynamic>> cancelSubscription({String? reason}) async {
    if (_isTest || isDemoMode) {
      cancelSubscriptionDemo();
      return Map<String, dynamic>.from(_mockStatus);
    }
    final client = dio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 10),
          ),
        );
    final response = await client.post(
      ApiConfig.subscriptionCancel,
      options: await _getOptions(),
      data: {'reason': reason ?? 'Cancelación voluntaria por el odontólogo'},
    );
    if (response.statusCode == 200 && response.data is Map) {
      return Map<String, dynamic>.from(response.data as Map);
    }
    throw Exception('Error cancelando la suscripción');
  }

  Future<Map<String, dynamic>> checkout(
    Map<String, dynamic> request, {
    bool allowQaSandboxFromConfig = false,
  }) async {
    if (isDemoMode || _isTest) {
      final paymentMethod = (request['payment_method'] as String? ?? 'TARJETA').toUpperCase();
      final cardNumber = (request['card_number'] as String? ?? '').replaceAll(' ', '');
      final yapeCode = (request['yape_approval_code'] as String? ?? '').trim();
      if (cardNumber.endsWith('0002') ||
          (request['card_holder'] as String? ?? '').toLowerCase().contains('declined') ||
          (paymentMethod == 'YAPE' && yapeCode == '000000')) {
        throw SubscriptionCheckoutException(
          message: paymentMethod == 'YAPE'
              ? 'El código de aprobación de Yape ha expirado o es incorrecto (DECLINED).'
              : 'La tarjeta fue rechazada por la entidad bancaria. Por favor intente con otra tarjeta.',
          errorType: 'DECLINED',
          statusCode: 402,
          responseCodeLabel: 'HTTP 402 - DECLINED',
        );
      }

      final planCode = request['plan_code'] as String? ?? 'PRO_MONTHLY';
      final plan = _mockPlans.firstWhere(
        (p) => p['code'] == planCode,
        orElse: () => _mockPlans.first,
      );

      final totalCents = plan['price_cents'] as int;
      final subtotalCents = (totalCents / 1.18).round();
      final igvCents = totalCents - subtotalCents;

      final newInvoice = {
        'id': 'inv-demo-${DateTime.now().millisecondsSinceEpoch}',
        'payment_id': 'pay-demo-${DateTime.now().millisecondsSinceEpoch}',
        'user_id': 'user-audit-demo',
        'month': 'Octubre 2026',
        'invoice_number': 'FAC-2026-000${_mockInvoices.length + 1}-DEMO',
        'customer_name': request['customer_name'] ?? request['card_holder'] ?? 'Dr. Valentin Paredes',
        'customer_ruc_dni': request['customer_ruc_dni'] ?? '00000000 (DEMO)',
        'subtotal_cents': subtotalCents,
        'igv_cents': igvCents,
        'total_cents': totalCents,
        'currency': 'PEN',
        'status': 'EMITTED (DEMO)',
        'is_demo': true,
        'download_url': '/api/v1/subscriptions/invoices/demo/download',
        'created_at': DateTime.now().toIso8601String(),
      };
      _mockInvoices.insert(0, newInvoice);

      // NO muta PostgreSQL. Solo mantiene el estado simulado en memoria
      _mockStatus['status'] = 'ACTIVE';
      _mockStatus['is_trial'] = false;
      _mockStatus['is_active'] = true;
      _mockStatus['is_read_only'] = false;
      _mockStatus['is_cancelled'] = false;
      _mockStatus['has_confirmed_payment'] = true;
      _mockStatus['is_demo'] = true;
      _mockStatus['plan'] = plan;

      return {
        'is_demo': true,
        'payment_origin': 'DEMO',
        'requires_confirmation': false,
        'subscription': _mockStatus,
        'payment': {
          'id': 'pay-demo-new',
          'amount_cents': totalCents,
          'status': 'PAID (DEMO)',
          'is_demo': true,
          'payment_method': paymentMethod,
          'card_last_four': cardNumber.length >= 4 ? cardNumber.substring(cardNumber.length - 4) : '4242',
        },
        'invoice': newInvoice,
      };
    }

    // Modo REAL / QA SANDBOX: mantiene compuerta estricta de seguridad del PO
    if (!isRealGatewayAuthorized && !allowQaSandboxFromConfig) {
      throw UnsupportedError(
        'El procesamiento de pagos reales no está autorizado en este entorno. '
        'Operación bloqueada por política de seguridad del Product Owner.',
      );
    }

    final paymentMethod = (request['payment_method'] as String? ?? 'TARJETA').trim().toUpperCase();
    final customerName = (request['customer_name'] as String? ?? request['card_holder'] as String? ?? 'Odontólogo Titular').trim();
    final customerRucDni = (request['customer_ruc_dni'] as String? ?? '00000000').trim();

    late final Map<String, dynamic> gatewayPayload;

    if (paymentMethod == 'YAPE') {
      final yapePhone = (request['yape_phone'] as String? ?? '').trim();
      final yapeCode = (request['yape_approval_code'] as String? ?? '').trim();
      gatewayPayload = <String, dynamic>{
        'plan_code': request['plan_code'] ?? 'PRO_MONTHLY',
        'customer_name': customerName.isNotEmpty ? customerName : 'Odontólogo Titular',
        'customer_ruc_dni': customerRucDni,
        'payment_method': 'YAPE',
        'yape_phone': yapePhone,
        'yape_approval_code': yapeCode,
        if (request['attempt_id'] != null) 'attempt_id': request['attempt_id'],
      };
    } else {
      // V5 (ALTO V4-06): Tokenización estricta de tarjeta de odontólogo antes del Gateway
      // Prohibido enviar PAN (card_number) y CVV (card_cvv) al Gateway Backend
      String cardToken = (request['card_token'] as String? ?? '').trim();
      final rawCardNumber = (request['card_number'] as String? ?? '').replaceAll(' ', '').trim();
      final rawCvv = (request['card_cvv'] as String? ?? '').trim();
      final cardHolder = (request['card_holder'] as String? ?? customerName).trim();
      final expMonth = (request['card_exp_month'] as String? ?? '12').trim();
      final expYear = (request['card_exp_year'] as String? ?? '2028').trim();
      final lastFour = rawCardNumber.length >= 4
          ? rawCardNumber.substring(rawCardNumber.length - 4)
          : (request['last_four'] as String? ?? '4242');
      final brand = (request['brand'] as String? ?? 'VISA').toUpperCase();

      if (cardToken.isEmpty && rawCardNumber.isNotEmpty) {
        final envPubKey = const String.fromEnvironment('MERCADOPAGO_PUBLIC_KEY', defaultValue: '').trim();
        final cfgPubKey = (request['mercadopago_public_key'] as String? ?? '').trim();
        final mpPubKey = cfgPubKey.isNotEmpty ? cfgPubKey : envPubKey;
        if (mpPubKey.isNotEmpty) {
          try {
            final fullYear = (int.tryParse(expYear) ?? 2028) < 100
                ? 2000 + (int.tryParse(expYear) ?? 28)
                : (int.tryParse(expYear) ?? 2028);
            final dioTokenizer = Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 12),
            ));
            final mpResp = await dioTokenizer.post(
              'https://api.mercadopago.com/v1/card_tokens',
              queryParameters: {'public_key': mpPubKey},
              data: {
                'card_number': rawCardNumber,
                'expiration_month': int.tryParse(expMonth) ?? 12,
                'expiration_year': fullYear,
                'security_code': rawCvv,
                'cardholder': {'name': cardHolder.isNotEmpty ? cardHolder : 'Odontologo Titular'},
              },
              options: Options(headers: {'Content-Type': 'application/json'}),
            );
            if ((mpResp.statusCode == 200 || mpResp.statusCode == 201) && mpResp.data is Map) {
              cardToken = (mpResp.data as Map)['id']?.toString() ?? '';
            }
          } on DioException catch (e) {
            final mpMsg = (e.response?.data is Map)
                ? ((e.response!.data as Map)['message']?.toString() ?? 'Datos de tarjeta inválidos para tokenización.')
                : 'No se pudo conectar con Mercado Pago para tokenizar la tarjeta.';
            throw SubscriptionCheckoutException(
              message: 'No se pudo tokenizar la tarjeta en Mercado Pago: $mpMsg',
              errorType: 'VALIDATION_ERROR',
              statusCode: e.response?.statusCode,
              responseCodeLabel: 'HTTP ${e.response?.statusCode ?? 400} - TOKENIZACIÓN',
            );
          } catch (_) {
            throw SubscriptionCheckoutException(
              message: 'No se pudo tokenizar la tarjeta con la pasarela oficial. Verifique los datos.',
              errorType: 'VALIDATION_ERROR',
              statusCode: 400,
              responseCodeLabel: 'ERROR TOKENIZACIÓN',
            );
          }
        }
      }

      if (cardToken.isEmpty) {
        throw SubscriptionCheckoutException(
          message: 'No se pudo tokenizar la tarjeta con la pasarela bancaria oficial. Se requiere un card_token válido emitido por Mercado Pago.',
          errorType: 'GATEWAY_UNAVAILABLE',
          statusCode: 503,
          responseCodeLabel: 'HTTP 503 - SIN TOKEN DE PASARELA',
        );
      }

      gatewayPayload = <String, dynamic>{
        'plan_code': request['plan_code'] ?? 'PRO_MONTHLY',
        'customer_name': cardHolder.isNotEmpty ? cardHolder : 'Odontólogo Titular',
        'customer_ruc_dni': customerRucDni,
        'payment_method': 'TARJETA',
        'card_token': cardToken,
        'card_holder': cardHolder,
        'card_exp_month': expMonth,
        'card_exp_year': expYear,
        'last_four': lastFour,
        'brand': brand,
        if (request['attempt_id'] != null) 'attempt_id': request['attempt_id'],
      };
    }

    // Asegurar 0 PAN y 0 CVV transmitidos
    assert(!gatewayPayload.containsKey('card_number'));
    assert(!gatewayPayload.containsKey('card_cvv'));

    final client = dio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(seconds: 20),
          ),
        );
    try {
      final response = await client.post(
        ApiConfig.subscriptionCheckout,
        options: await _getOptions(),
        data: gatewayPayload,
      );

      if (response.statusCode == 200 && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
      throw SubscriptionCheckoutException(
        message: (response.data is Map ? response.data['detail']?.toString() : null) ?? 'Error en el pago de suscripción',
        errorType: 'GATEWAY_UNAVAILABLE',
        statusCode: response.statusCode,
        responseCodeLabel: 'HTTP ${response.statusCode ?? 500}',
      );
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      final detail = (e.response?.data is Map) ? e.response!.data['detail']?.toString() : null;
      if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout) {
        throw SubscriptionCheckoutException(
          message: 'Error de conexión con el servidor al procesar el pago. Puedes reintentar sin generar cobros duplicados.',
          errorType: 'NETWORK_ERROR',
          statusCode: code,
          responseCodeLabel: 'ERROR DE CONEXIÓN',
        );
      }
      if (code == 402) {
        throw SubscriptionCheckoutException(
          message: detail ?? 'Pago rechazado por la entidad emisora.',
          errorType: 'DECLINED',
          statusCode: 402,
          responseCodeLabel: 'HTTP 402 - DECLINED',
        );
      }
      if (code == 403) {
        throw SubscriptionCheckoutException(
          message: detail ?? 'Operación bloqueada por política de seguridad del Product Owner.',
          errorType: 'POLICY_BLOCKED',
          statusCode: 403,
          responseCodeLabel: 'HTTP 403 - POLÍTICA PO',
        );
      }
      if (code == 503) {
        throw SubscriptionCheckoutException(
          message: detail ?? 'Pasarela de pagos no disponible en este entorno.',
          errorType: 'GATEWAY_UNAVAILABLE',
          statusCode: 503,
          responseCodeLabel: 'HTTP 503 - NO DISPONIBLE',
        );
      }
      throw SubscriptionCheckoutException(
        message: detail ?? 'No se pudo procesar el pago (${code ?? 'error'}).',
        errorType: code == 400 ? 'VALIDATION_ERROR' : 'GATEWAY_UNAVAILABLE',
        statusCode: code,
        responseCodeLabel: code != null ? 'HTTP $code' : 'ERROR EN PASARELA',
      );
    }
  }

  Future<List<Map<String, dynamic>>> getInvoices() async {
    if (_isTest || isDemoMode) {
      return List<Map<String, dynamic>>.from(_mockInvoices);
    }

    final client = dio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 10),
          ),
        );
    final response = await client.get(
      ApiConfig.subscriptionInvoices,
      options: await _getOptions(),
    );

    if (response.statusCode == 200) {
      final list = response.data as List;
      return list.cast<Map<String, dynamic>>();
    }
    throw Exception(response.data['detail'] ?? 'Error obteniendo historial de facturas');
  }
}
