import 'dart:io' show Platform;
import 'package:dio/dio.dart';
import '../../../core/config/api_config.dart';
import '../../../core/storage/token_storage.dart';

class SubscriptionRepository {
  final Dio? dio;
  final TokenStorage? tokenStorage;
  static bool? _overrideIsTest;

  // MODO DEMO: Activo por defecto en todos los entornos para proteger PostgreSQL y aislar las pruebas.
  static bool isDemoMode = true;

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
  static String _currentDentistId = 'dr-audit-po';
  static final TokenStorage _storage = TokenStorage();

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
      'customer_ruc_dni': '20608976543',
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

  Future<Options> _getOptions() async {
    final storage = tokenStorage ?? TokenStorage();
    final token = await storage.getAccessToken();
    return Options(headers: {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    });
  }

  Future<Map<String, dynamic>> getStatus() async {
    if (isDemoMode || _isTest || _mockStatus['is_cancelled'] == true) {
      return Map<String, dynamic>.from(_mockStatus);
    }

    final client = dio ?? Dio();
    final response = await client.get(
      ApiConfig.subscriptionStatus,
      options: await _getOptions(),
    );

    if (response.statusCode == 200) {
      return response.data as Map<String, dynamic>;
    }
    throw Exception(response.data['detail'] ?? 'Error obteniendo estado de suscripción');
  }

  Future<List<Map<String, dynamic>>> getPlans() async {
    if (isDemoMode || _isTest) {
      return List<Map<String, dynamic>>.from(_mockPlans);
    }

    final client = dio ?? Dio();
    final response = await client.get(
      ApiConfig.subscriptionPlans,
      options: await _getOptions(),
    );

    if (response.statusCode == 200) {
      final list = response.data as List;
      return list.cast<Map<String, dynamic>>();
    }
    throw Exception(response.data['detail'] ?? 'Error obteniendo catálogo de planes');
  }

  Future<Map<String, dynamic>> checkout(Map<String, dynamic> request) async {
    if (isDemoMode || _isTest) {
      final cardNumber = (request['card_number'] as String? ?? '').replaceAll(' ', '');
      if (cardNumber.endsWith('0002') || (request['card_holder'] as String? ?? '').toLowerCase().contains('declined')) {
        throw Exception('La tarjeta fue rechazada por la entidad bancaria. Por favor intente con otra tarjeta.');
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
        'customer_name': request['card_holder'] ?? 'Dr. Valentin Paredes',
        'customer_ruc_dni': request['customer_ruc_dni'] ?? '20608976543 (DEMO)',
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
      _mockStatus['is_demo'] = true;
      _mockStatus['plan'] = plan;

      return {
        'is_demo': true,
        'subscription': _mockStatus,
        'payment': {
          'id': 'pay-demo-new',
          'amount_cents': totalCents,
          'status': 'PAID (DEMO)',
          'is_demo': true,
          'payment_method': request['payment_method'] ?? 'TARJETA',
          'card_last_four': cardNumber.length >= 4 ? cardNumber.substring(cardNumber.length - 4) : '4242',
        },
        'invoice': newInvoice,
      };
    }

    // Modo REAL (Integración Backend disponible para pasarela autorizada)
    if (!isRealGatewayAuthorized) {
      throw UnsupportedError(
        'El procesamiento de pagos reales no está autorizado en este entorno. '
        'Operación bloqueada por política de seguridad del Product Owner.',
      );
    }

    final client = dio ?? Dio();
    final response = await client.post(
      ApiConfig.subscriptionCheckout,
      options: await _getOptions(),
      data: request,
    );

    if (response.statusCode == 200) {
      return response.data as Map<String, dynamic>;
    }
    throw Exception(response.data['detail'] ?? 'Error en el pago de suscripción');
  }

  Future<List<Map<String, dynamic>>> getInvoices() async {
    if (_isTest) {
      return List<Map<String, dynamic>>.from(_mockInvoices);
    }

    final client = dio ?? Dio();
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
