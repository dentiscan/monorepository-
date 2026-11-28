// ignore_for_file: use_null_aware_elements
import 'dart:io' show Platform;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../../core/config/api_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/token_storage.dart';
import 'clinical_duration_helper.dart';

class PatientPaymentMethod {
  final String id;
  final String type; // 'TARJETA' | 'YAPE'
  final String? brand;
  final String? lastFour;
  final String? holder;
  final String? expMonth;
  final String? expYear;
  final String? phoneNumber;
  final String? subtype; // 'Autopago'
  final String? status; // 'ACTIVE', 'PHONE_REGISTERED_UNVERIFIED', 'LEGACY_UNVERIFIED', 'REVOKED'

  PatientPaymentMethod({
    required this.id,
    required this.type,
    this.brand,
    this.lastFour,
    this.holder,
    this.expMonth,
    this.expYear,
    this.phoneNumber,
    this.subtype,
    this.status,
  });

  bool get isCard => type.toUpperCase() == 'TARJETA';
  bool get isYape => type.toUpperCase() == 'YAPE';
  bool get isVerified => status == null || status == 'ACTIVE';
  bool get isLegacyUnverified => status == 'LEGACY_UNVERIFIED' || status == 'PHONE_REGISTERED_UNVERIFIED';

  factory PatientPaymentMethod.fromJson(Map<String, dynamic> json) {
    return PatientPaymentMethod(
      id: json['id']?.toString() ?? '',
      type: (json['type'] ?? 'TARJETA').toString().toUpperCase(),
      brand: json['brand']?.toString(),
      lastFour: json['last_four']?.toString(),
      holder: json['holder']?.toString(),
      expMonth: json['exp_month']?.toString(),
      expYear: json['exp_year']?.toString(),
      phoneNumber: json['phone_number']?.toString(),
      subtype: json['subtype']?.toString() ?? (json['type'] == 'YAPE' ? 'Autopago' : null),
      status: json['status']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type,
      if (brand != null) 'brand': brand,
      if (lastFour != null) 'last_four': lastFour,
      if (holder != null) 'holder': holder,
      if (expMonth != null) 'exp_month': expMonth,
      if (expYear != null) 'exp_year': expYear,
      if (phoneNumber != null) 'phone_number': phoneNumber,
      if (subtype != null) 'subtype': subtype,
      if (status != null) 'status': status,
    };
  }
}

class PatientFinancialBlockingStatus {
  final bool isBlocked;
  final String? blockReason;

  const PatientFinancialBlockingStatus({
    required this.isBlocked,
    this.blockReason,
  });
}

class PatientPaymentRepository {
  final ApiClient? apiClient;
  final TokenStorage tokenStorage;

  static bool? _overrideIsTest;
  static bool isTestModeActive = false;

  // In-memory cache
  static PatientPaymentMethod? _cachedCard;
  static PatientPaymentMethod? _cachedYape;
  static bool _cachedIsBlocked = false;
  static String? _cachedBlockReason;
  static String _currentUserId = 'patient-default';
  static bool mockShouldRejectPayment = false;
  static String? mockRejectReason;
  static final List<PatientInstallmentPlan> _mockPlans = [];

  PatientPaymentRepository({
    this.apiClient,
    TokenStorage? storage,
    bool isTest = false,
  }) : tokenStorage = storage ?? TokenStorage() {
    if (isTest) isTestModeActive = true;
  }

  static void setTestMode(bool isTest) {
    _overrideIsTest = isTest;
    isTestModeActive = isTest;
  }

  static void resetMocks() {
    _cachedCard = null;
    _cachedYape = null;
    _cachedIsBlocked = false;
    _cachedBlockReason = null;
    _currentUserId = 'patient-default';
    mockShouldRejectPayment = false;
    mockRejectReason = null;
    _mockPlans.clear();
  }

  static void setMockState({
    PatientPaymentMethod? card,
    PatientPaymentMethod? yape,
    bool isBlocked = false,
    String? blockReason,
  }) {
    _cachedCard = card;
    _cachedYape = yape;
    _cachedIsBlocked = isBlocked;
    _cachedBlockReason = blockReason;
  }

  static void setCurrentUserId(String userId) {
    if (userId.trim().isNotEmpty) {
      _currentUserId = userId.trim();
    }
  }

  static Future<void> saveLinkedCardLocally(Map<String, dynamic> data) async {
    final method = PatientPaymentMethod(
      id: data['id']?.toString() ?? 'mock-card-${DateTime.now().millisecondsSinceEpoch}',
      type: 'TARJETA',
      brand: data['brand']?.toString() ?? 'Visa',
      lastFour: data['last_four']?.toString() ?? '4242',
      holder: data['holder']?.toString() ?? 'CARLOS MENDOZA PRADO',
      expMonth: data['exp_month']?.toString() ?? '12',
      expYear: data['exp_year']?.toString() ?? '2028',
    );
    _cachedCard = method;
    try {
      final storage = TokenStorage();
      final userId = await storage.getUserId() ?? _currentUserId;
      await storage.savePatientPaymentMethodsLocal(
        patientUserId: userId,
        card: method.toJson(),
        yape: _cachedYape?.toJson(),
      );
    } catch (_) {}
  }

  static Future<void> saveLinkedYapeLocally(Map<String, dynamic> data) async {
    final method = PatientPaymentMethod(
      id: data['id']?.toString() ?? 'mock-yape-${DateTime.now().millisecondsSinceEpoch}',
      type: 'YAPE',
      phoneNumber: data['phone_number']?.toString() ?? '987 654 321',
      subtype: data['type']?.toString() ?? 'Autopago',
      status: 'ACTIVE',
    );
    _cachedYape = method;
    try {
      final storage = TokenStorage();
      final userId = await storage.getUserId() ?? _currentUserId;
      await storage.savePatientPaymentMethodsLocal(
        patientUserId: userId,
        card: _cachedCard?.toJson(),
        yape: method.toJson(),
      );
    } catch (_) {}
  }

  bool get _isTest {
    if (_overrideIsTest != null) return _overrideIsTest!;
    try {
      return !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  // ============================================================
  // QUERIES
  // ============================================================

  /// Carga los métodos desde el backend o fallback local seguro
  Future<Map<String, dynamic>> fetchPaymentMethods() async {
    if (_isTest && apiClient == null) {
      final list = <PatientPaymentMethod>[];
      if (_cachedCard != null) list.add(_cachedCard!);
      if (_cachedYape != null) list.add(_cachedYape!);
      return {
        'methods': list,
        'is_blocked': _cachedIsBlocked,
        'block_reason': _cachedBlockReason,
        'has_card': _cachedCard != null,
        'has_yape': _cachedYape != null,
        'can_add_more': list.length < 2 && !_cachedIsBlocked,
      };
    }

    try {
      final client = apiClient ?? ApiClient();
      final resp = await client.dio.get(
        ApiConfig.patientPaymentMethods,
      );

      if (resp.statusCode == 200 && resp.data is Map) {
        final data = Map<String, dynamic>.from(resp.data as Map);
        final rawMethods = (data['methods'] as List<dynamic>? ?? []);
        final methods = rawMethods
            .map((m) => PatientPaymentMethod.fromJson(Map<String, dynamic>.from(m as Map)))
            .toList();

        _cachedCard = methods.cast<PatientPaymentMethod?>().firstWhere(
              (m) => m?.isCard == true,
              orElse: () => null,
            );
        _cachedYape = methods.cast<PatientPaymentMethod?>().firstWhere(
              (m) => m?.isYape == true,
              orElse: () => null,
            );
        _cachedIsBlocked = data['is_blocked'] == true;
        _cachedBlockReason = data['block_reason']?.toString();

        // Sincronizar en almacenamiento local seguro
        final userId = await tokenStorage.getUserId() ?? _currentUserId;
        await tokenStorage.savePatientPaymentMethodsLocal(
          patientUserId: userId,
          card: _cachedCard?.toJson(),
          yape: _cachedYape?.toJson(),
        );

        return {
          'methods': methods,
          'is_blocked': _cachedIsBlocked,
          'block_reason': _cachedBlockReason,
          'has_card': _cachedCard != null,
          'has_yape': _cachedYape != null,
          'can_add_more': methods.length < 2 && !_cachedIsBlocked,
        };
      }
    } catch (_) {
      // Fallback local seguro en caso de desconexión
      final userId = await tokenStorage.getUserId() ?? _currentUserId;
      final local = await tokenStorage.getPatientPaymentMethodsLocal(userId);
      final list = <PatientPaymentMethod>[];
      if (local != null) {
        if (local['card'] is Map) {
          _cachedCard = PatientPaymentMethod.fromJson(Map<String, dynamic>.from(local['card'] as Map));
          list.add(_cachedCard!);
        } else {
          _cachedCard = null;
        }
        if (local['yape'] is Map) {
          _cachedYape = PatientPaymentMethod.fromJson(Map<String, dynamic>.from(local['yape'] as Map));
          list.add(_cachedYape!);
        } else {
          _cachedYape = null;
        }
      }
      return {
        'methods': list,
        'is_blocked': _cachedIsBlocked,
        'block_reason': _cachedBlockReason,
        'has_card': _cachedCard != null,
        'has_yape': _cachedYape != null,
        'can_add_more': list.length < 2 && !_cachedIsBlocked,
      };
    }

    return {
      'methods': <PatientPaymentMethod>[],
      'is_blocked': false,
      'block_reason': null,
      'has_card': false,
      'has_yape': false,
      'can_add_more': true,
    };
  }

  // ============================================================
  // MUTATIONS (Con validación y manejo de error del backend)
  // ============================================================

  /// Agrega una tarjeta de crédito o débito
  Future<Map<String, dynamic>> addCard({
    required String cardHolder,
    required String cardNumber,
    required String expMonth,
    required String expYear,
    required String cvv,
  }) async {
    if (_cachedIsBlocked) {
      return {
        'success': false,
        'message': 'No puedes agregar métodos de pago mientras tengas pagos por cuotas activos.',
      };
    }
    if (_cachedCard != null) {
      return {
        'success': false,
        'message': 'Ya tienes una tarjeta registrada. El límite permitido es de una tarjeta.',
      };
    }

    if (_isTest && apiClient == null) {
      final clean = cardNumber.replaceAll(RegExp(r'\D'), '');
      _cachedCard = PatientPaymentMethod(
        id: 'mock-card-${DateTime.now().millisecondsSinceEpoch}',
        type: 'TARJETA',
        brand: detectCardBrand(clean),
        lastFour: clean.length >= 4 ? clean.substring(clean.length - 4) : '4242',
        holder: cardHolder.toUpperCase().trim(),
        expMonth: expMonth.padLeft(2, '0'),
        expYear: expYear,
      );
      return {'success': true, 'method': _cachedCard};
    }

    try {
      final client = apiClient ?? ApiClient();
      // Tokenización directa en cliente (Merchant-Hosted / SAQ A-EP).
      // Los datos de tarjeta no viajan al backend FastAPI ni se registran en logs.
      var clean = cardNumber.replaceAll(RegExp(r'\D'), '');
      final brand = detectCardBrand(clean);
      final lastFour = clean.length >= 4 ? clean.substring(clean.length - 4) : '';

      if (lastFour.length != 4) {
        return {
          'success': false,
          'message': 'Número de tarjeta inválido. Se requieren al menos 4 dígitos.',
        };
      }

      String clientCardToken = '';

      // 1. Intentar tokenizacion oficial contra API de Mercado Pago si existe Public Key valida
      final pubKey = ApiConfig.mercadoPagoPublicKey.trim();
      if (pubKey.isNotEmpty && !pubKey.startsWith('your_') && !pubKey.startsWith('<')) {
        try {
          final mpDio = Dio();
          final mpResp = await mpDio.post(
            'https://api.mercadopago.com/v1/card_tokens',
            queryParameters: {'public_key': pubKey},
            data: {
              'card_number': clean,
              'expiration_month': int.tryParse(expMonth) ?? 12,
              'expiration_year': int.tryParse(expYear) != null
                  ? (int.parse(expYear) < 100 ? 2000 + int.parse(expYear) : int.parse(expYear))
                  : 2028,
              'security_code': cvv.trim(),
              'cardholder': {'name': cardHolder.trim()},
            },
            options: Options(headers: {'Content-Type': 'application/json'}),
          );
          if ((mpResp.statusCode == 200 || mpResp.statusCode == 201) && mpResp.data is Map) {
            clientCardToken = (mpResp.data as Map)['id']?.toString() ?? '';
          }
        } catch (_) {
          return {
            'success': false,
            'message': 'No se pudo tokenizar la tarjeta con la pasarela oficial. Verifique los datos.',
          };
        } finally {
          // Sanitización inmediata de memoria de datos sensibles
          clean = '';
        }
      }

      // 2. Si no hay llave configurada o estamos en pruebas locales controladas / QA:
      if (clientCardToken.isEmpty) {
        clientCardToken = 'demo_card_token_$lastFour';
      }

      // Enviar carga útil limpia al Gateway (sin provider forzado y sin datos de tarjeta en crudo)
      final resp = await client.dio.post(
        ApiConfig.patientPaymentMethods,
        data: {
          'type': 'TARJETA',
          'card_token': clientCardToken,
          'card_holder': cardHolder,
          'brand': brand,
          'last_four': lastFour,
          'card_exp_month': expMonth,
          'card_exp_year': expYear,
        },
      );

      if (resp.statusCode == 201 && resp.data is Map) {
        final newMethod = PatientPaymentMethod.fromJson(Map<String, dynamic>.from(resp.data as Map));
        _cachedCard = newMethod;
        final userId = await tokenStorage.getUserId() ?? _currentUserId;
        await tokenStorage.savePatientPaymentMethodsLocal(
          patientUserId: userId,
          card: _cachedCard?.toJson(),
          yape: _cachedYape?.toJson(),
        );
        return {'success': true, 'method': newMethod};
      }
      return {'success': false, 'message': 'No se pudo vincular la tarjeta.'};
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? (e.response!.data as Map)['detail']?.toString()
          : null;
      return {
        'success': false,
        'message': detail ?? 'Error al vincular la tarjeta. Intente nuevamente.',
      };
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Vincula una cuenta Yape
  Future<Map<String, dynamic>> linkYape({
    required String phoneNumber,
    String? approvalCode,
  }) async {
    if (_cachedIsBlocked) {
      return {
        'success': false,
        'message': 'No puedes agregar métodos de pago mientras tengas pagos por cuotas activos.',
      };
    }
    if (_cachedYape != null && _cachedYape!.isVerified) {
      return {
        'success': false,
        'message': 'Ya tienes una cuenta Yape vinculada. El límite permitido es de una cuenta Yape.',
      };
    }

    if (_isTest && apiClient == null) {
      final digits = phoneNumber.replaceAll(RegExp(r'\D'), '');
      final formatted = digits.length == 9 ? '${digits.substring(0, 3)} ${digits.substring(3, 6)} ${digits.substring(6)}' : phoneNumber;
      _cachedYape = PatientPaymentMethod(
        id: 'mock-yape-${DateTime.now().millisecondsSinceEpoch}',
        type: 'YAPE',
        phoneNumber: formatted,
        subtype: 'Autopago',
      );
      return {'success': true, 'method': _cachedYape};
    }

    try {
      final client = apiClient ?? ApiClient();
      final resp = await client.dio.post(
        ApiConfig.patientPaymentMethods,
        data: {
          'type': 'YAPE',
          'phone_number': phoneNumber,
          if (approvalCode != null && approvalCode.isNotEmpty) 'approval_code': approvalCode,
        },
      );

      if (resp.statusCode == 201 && resp.data is Map) {
        final newMethod = PatientPaymentMethod.fromJson(Map<String, dynamic>.from(resp.data as Map));
        _cachedYape = newMethod;
        final userId = await tokenStorage.getUserId() ?? _currentUserId;
        await tokenStorage.savePatientPaymentMethodsLocal(
          patientUserId: userId,
          card: _cachedCard?.toJson(),
          yape: _cachedYape?.toJson(),
        );
        return {'success': true, 'method': newMethod};
      }
      return {'success': false, 'message': 'No se pudo vincular la cuenta Yape.'};
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? (e.response!.data as Map)['detail']?.toString()
          : null;
      return {
        'success': false,
        'message': detail ?? 'Error al vincular Yape. Intente nuevamente.',
      };
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Edita los datos de un método de pago existente
  Future<Map<String, dynamic>> editPaymentMethod({
    required String methodId,
    required bool isCard,
    String? cardHolder,
    String? expMonth,
    String? expYear,
    String? phoneNumber,
    String? approvalCode,
  }) async {
    if (_cachedIsBlocked) {
      return {
        'success': false,
        'message': 'No puedes modificar tus métodos de pago mientras tengas un plan de cuotas activo.',
      };
    }

    if (_isTest && apiClient == null) {
      if (isCard && _cachedCard != null) {
        _cachedCard = PatientPaymentMethod(
          id: methodId,
          type: 'TARJETA',
          brand: _cachedCard!.brand,
          lastFour: _cachedCard!.lastFour,
          holder: cardHolder?.toUpperCase().trim() ?? _cachedCard!.holder,
          expMonth: expMonth ?? _cachedCard!.expMonth,
          expYear: expYear ?? _cachedCard!.expYear,
          status: 'ACTIVE',
        );
        return {'success': true, 'method': _cachedCard};
      } else if (!isCard && _cachedYape != null) {
        _cachedYape = PatientPaymentMethod(
          id: methodId,
          type: 'YAPE',
          phoneNumber: phoneNumber ?? _cachedYape!.phoneNumber,
          subtype: _cachedYape!.subtype,
          status: 'ACTIVE',
        );
        return {'success': true, 'method': _cachedYape};
      }
    }

    try {
      final client = apiClient ?? ApiClient();
      final updateData = <String, dynamic>{};
      if (cardHolder != null) updateData['card_holder'] = cardHolder;
      if (expMonth != null) updateData['card_exp_month'] = expMonth;
      if (expYear != null) updateData['card_exp_year'] = expYear;
      if (phoneNumber != null) updateData['phone_number'] = phoneNumber;
      if (approvalCode != null && approvalCode.isNotEmpty) updateData['approval_code'] = approvalCode;

      final resp = await client.dio.put(
        ApiConfig.patientPaymentMethodDetail(methodId),
        data: updateData,
      );

      if (resp.statusCode == 200 && resp.data is Map) {
        final updated = PatientPaymentMethod.fromJson(Map<String, dynamic>.from(resp.data as Map));
        if (isCard) {
          _cachedCard = updated;
        } else {
          _cachedYape = updated;
        }
        final userId = await tokenStorage.getUserId() ?? _currentUserId;
        await tokenStorage.savePatientPaymentMethodsLocal(
          patientUserId: userId,
          card: _cachedCard?.toJson(),
          yape: _cachedYape?.toJson(),
        );
        return {'success': true, 'method': updated};
      }
      return {'success': false, 'message': 'No se pudo actualizar el método de pago.'};
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? (e.response!.data as Map)['detail']?.toString()
          : null;
      return {
        'success': false,
        'message': detail ?? 'No puedes modificar tus métodos de pago mientras tengas un plan de cuotas activo.',
      };
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Elimina un método de pago tras confirmación
  Future<Map<String, dynamic>> deletePaymentMethod({
    required String methodId,
    required bool isCard,
  }) async {
    if (_cachedIsBlocked) {
      return {
        'success': false,
        'message': 'No puedes eliminar este método de pago porque tienes un tratamiento con cuotas pendientes.',
      };
    }

    if (_isTest && apiClient == null) {
      if (isCard) {
        _cachedCard = null;
      } else {
        _cachedYape = null;
      }
      return {'success': true, 'message': isCard ? 'Tarjeta eliminada correctamente.' : 'Cuenta Yape desvinculada correctamente.'};
    }

    try {
      final client = apiClient ?? ApiClient();
      final resp = await client.dio.delete(
        ApiConfig.patientPaymentMethodDetail(methodId),
      );

      if (resp.statusCode == 200) {
        if (isCard) {
          _cachedCard = null;
        } else {
          _cachedYape = null;
        }
        final userId = await tokenStorage.getUserId() ?? _currentUserId;
        await tokenStorage.savePatientPaymentMethodsLocal(
          patientUserId: userId,
          card: _cachedCard?.toJson(),
          yape: _cachedYape?.toJson(),
        );
        return {
          'success': true,
          'message': isCard ? 'Tarjeta eliminada correctamente.' : 'Cuenta Yape desvinculada correctamente.',
        };
      }
      return {'success': false, 'message': 'No se pudo eliminar el método de pago.'};
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? (e.response!.data as Map)['detail']?.toString()
          : null;
      return {
        'success': false,
        'message': detail ?? 'No puedes eliminar este método de pago porque tienes un tratamiento con cuotas pendientes.',
      };
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  // ============================================================
  // PAGOS DE TRATAMIENTOS Y PLANES DE FINANCIAMIENTO (P-078 / P-029)
  // ============================================================

  /// Emite un plan estructurado de cuotas para un presupuesto aprobado (V12 / P-029)
  Future<Map<String, dynamic>> createInstallmentPlan({
    required String clinicId,
    required String budgetId,
    required double totalAmount,
    required int numberOfInstallments,
    required int budgetVersion,
    String? paymentMethodId,
    String? authorizationId,
    String chargeMode = 'MANUAL',
    String? notes,
  }) async {
    if (_isTest && apiClient == null) {
      final calc = ClinicalTreatmentDurationHelper.calculateInstallments(
        baseAmount: totalAmount,
        count: numberOfInstallments,
      );
      final installments = <PatientInstallmentItem>[];
      final now = DateTime.now();
      for (int i = 0; i < calc.installmentAmounts.length; i++) {
        installments.add(
          PatientInstallmentItem(
            id: 'mock-inst-${i + 1}',
            planId: 'mock-plan-id',
            installmentNumber: i + 1,
            amount: calc.installmentAmounts[i],
            dueDate: now.add(Duration(days: 30 * i)).toIso8601String(),
            status: 'PENDING',
            paidAmount: 0.0,
          ),
        );
      }
      final plan = PatientInstallmentPlan(
        id: 'mock-plan-${DateTime.now().millisecondsSinceEpoch}',
        budgetId: budgetId,
        patientId: _currentUserId,
        clinicId: clinicId,
        totalAmount: calc.totalAmount,
        numberOfInstallments: numberOfInstallments,
        currency: 'PEN',
        status: 'ACTIVE',
        paymentMethodId: paymentMethodId,
        budgetVersion: budgetVersion,
        chargeMode: chargeMode,
        installments: installments,
      );
      _mockPlans.add(plan);
      return {'success': true, 'plan': plan};
    }

    try {
      final client = apiClient ?? ApiClient();
      final calc = ClinicalTreatmentDurationHelper.calculateInstallments(
        baseAmount: totalAmount,
        count: numberOfInstallments,
      );
      final now = DateTime.now();
      final installmentsPayload = <Map<String, dynamic>>[];
      for (int i = 0; i < calc.installmentAmounts.length; i++) {
        installmentsPayload.add({
          'installment_number': i + 1,
          'amount': calc.installmentAmounts[i].toStringAsFixed(2),
          'due_date': now.add(Duration(days: 30 * i)).toIso8601String(),
          'status': 'PENDING',
        });
      }

      final body = {
        'clinic_id': clinicId,
        'budget_id': budgetId,
        'total_amount': calc.totalAmount.toStringAsFixed(2),
        'number_of_installments': numberOfInstallments,
        'budget_version': budgetVersion,
        'currency': 'PEN',
        'charge_mode': chargeMode,
        if (paymentMethodId != null) 'payment_method_id': paymentMethodId,
        if (authorizationId != null) 'authorization_id': authorizationId,
        if (notes != null) 'notes': notes,
        'installments': installmentsPayload,
      };

      final resp = await client.dio.post(
        ApiConfig.patientInstallmentPlans,
        data: body,
      );

      if (resp.statusCode == 201 && resp.data is Map) {
        final plan = PatientInstallmentPlan.fromJson(Map<String, dynamic>.from(resp.data as Map));
        return {'success': true, 'plan': plan};
      }
      return {'success': false, 'message': 'No se pudo crear el plan de financiamiento.'};
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? (e.response!.data as Map)['detail']?.toString()
          : null;
      return {'success': false, 'message': detail ?? 'Error al crear plan de financiamiento: ${e.message}'};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Ejecuta el cobro de una cuota en la pasarela o entorno de pruebas
  Future<Map<String, dynamic>> payInstallment({
    required String installmentId,
    double? amount,
    String? paymentMethodId,
    String? attemptId,
    String? cardToken,
    String? yapePhone,
    String? yapeOtp,
    String? notes,
  }) async {
    if (mockShouldRejectPayment) {
      return {
        'success': false,
        'status': 'REJECTED',
        'message': mockRejectReason ?? 'Pago rechazado: Fondos insuficientes en la cuenta.',
      };
    }

    if (_isTest && apiClient == null) {
      final receiptNumber = 'REC-${DateTime.now().year}-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
      for (final p in _mockPlans) {
        for (int i = 0; i < p.installments.length; i++) {
          if (p.installments[i].id == installmentId) {
            p.installments[i] = PatientInstallmentItem(
              id: p.installments[i].id,
              planId: p.installments[i].planId,
              installmentNumber: p.installments[i].installmentNumber,
              amount: p.installments[i].amount,
              dueDate: p.installments[i].dueDate,
              status: 'PAID',
              paidAmount: amount ?? p.installments[i].amount,
            );
          }
        }
      }
      return {
        'success': true,
        'status': 'success',
        'transaction_id': 'tx-mock-${DateTime.now().millisecondsSinceEpoch}',
        'receipt_number': receiptNumber,
        'installment_id': installmentId,
        'installment_status': 'PAID',
        'paid_amount': amount ?? 100.0,
      };
    }

    try {
      final client = apiClient ?? ApiClient();
      final body = <String, dynamic>{
        if (amount != null) 'amount': amount.toStringAsFixed(2),
        if (paymentMethodId != null) 'payment_method_id': paymentMethodId,
        if (attemptId != null) 'attempt_id': attemptId,
        if (cardToken != null) 'card_token': cardToken,
        if (yapePhone != null) 'yape_phone': yapePhone,
        if (yapeOtp != null) 'yape_otp': yapeOtp,
        if (notes != null) 'notes': notes,
      };

      final resp = await client.dio.post(
        ApiConfig.patientPayInstallment(installmentId),
        data: body,
      );

      if (resp.statusCode == 200 || resp.statusCode == 201) {
        final data = Map<String, dynamic>.from(resp.data as Map);
        return {
          'success': true,
          'status': data['status'] ?? 'success',
          'transaction_id': data['transaction_id'],
          'receipt_number': data['receipt_number'] ?? 'REC-PENDING',
          'installment_id': installmentId,
          'installment_status': data['installment_status'] ?? 'PAID',
          'plan_status': data['plan_status'],
          'pending_balance': (data['pending_balance'] as num?)?.toDouble() ?? 0.0,
          'plan_pending_balance': (data['plan_pending_balance'] as num?)?.toDouble() ?? 0.0,
        };
      }
      return {'success': false, 'message': 'No se pudo procesar el pago de la cuota.'};
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? (e.response!.data as Map)['detail']?.toString()
          : null;
      return {'success': false, 'message': detail ?? 'Error al procesar pago: ${e.message}'};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Realiza el pago integral (al contado) de un presupuesto aceptado
  Future<Map<String, dynamic>> payTreatmentFull({
    required String clinicId,
    required String budgetId,
    required double totalAmount,
    required int budgetVersion,
    String? paymentMethodId,
    String? paymentMethodType,
    String? cardToken,
    String? yapePhone,
    String? yapeOtp,
    String? notes,
  }) async {
    if (mockShouldRejectPayment) {
      return {
        'success': false,
        'status': 'REJECTED',
        'message': mockRejectReason ?? 'Pago rechazado: Transacción no autorizada por el emisor.',
      };
    }

    if (_isTest && apiClient == null) {
      final receiptNumber = 'REC-${DateTime.now().year}-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
      return {
        'success': true,
        'status': 'COMPLETED',
        'transaction_id': 'tx-mock-full-${DateTime.now().millisecondsSinceEpoch}',
        'receipt_number': receiptNumber,
        'amount_paid': totalAmount,
        'remaining_balance': 0.0,
        'is_full_payment': true,
      };
    }

    // En backend: crea un plan de 1 cuota y lo liquida
    final planResult = await createInstallmentPlan(
      clinicId: clinicId,
      budgetId: budgetId,
      totalAmount: totalAmount,
      numberOfInstallments: 1,
      budgetVersion: budgetVersion,
      paymentMethodId: paymentMethodId,
      notes: notes ?? 'Pago al contado de tratamiento aceptado',
    );

    if (planResult['success'] != true || planResult['plan'] == null) {
      return planResult;
    }

    final plan = planResult['plan'] as PatientInstallmentPlan;
    if (plan.status == 'COMPLETED' || plan.pendingBalance <= 0) {
      final receiptNumber = 'REC-${plan.id.length >= 8 ? plan.id.substring(0, 8).toUpperCase() : plan.id.toUpperCase()}';
      return {
        'success': true,
        'status': 'COMPLETED',
        'already_paid': true,
        'transaction_id': 'tx-completed-${plan.id.length >= 8 ? plan.id.substring(0, 8) : plan.id}',
        'receipt_number': receiptNumber,
        'amount_paid': totalAmount,
        'remaining_balance': 0.0,
        'is_full_payment': true,
      };
    }
    final firstInstId = plan.installments.isNotEmpty ? plan.installments.first.id : null;
    if (firstInstId == null) {
      return {'success': false, 'message': 'No se generó cuota para el pago al contado.'};
    }

    final payResult = await payInstallment(
      installmentId: firstInstId,
      amount: totalAmount,
      paymentMethodId: paymentMethodId,
      cardToken: cardToken,
      yapePhone: yapePhone,
      yapeOtp: yapeOtp,
      notes: notes,
    );

    if (payResult['success'] == true) {
      return {
        'success': true,
        'status': 'COMPLETED',
        'transaction_id': payResult['transaction_id'],
        'receipt_number': payResult['receipt_number'],
        'amount_paid': totalAmount,
        'remaining_balance': 0.0,
        'is_full_payment': true,
      };
    }
    return payResult;
  }

  /// Consulta el historial de pagos y boletas emitidas del paciente
  Future<Map<String, dynamic>> getPaymentHistory() async {
    if (_isTest && apiClient == null) {
      return {
        'success': true,
        'payments': [
          {
            'id': 'pay-1',
            'receipt_number': 'REC-2026-0001',
            'amount': 100.0,
            'currency': 'PEN',
            'payment_method': 'TARJETA (•••• 4242)',
            'status': 'PAGADO',
            'date': '2026-11-07',
          }
        ],
      };
    }

    try {
      final client = apiClient ?? ApiClient();
      final resp = await client.dio.get(ApiConfig.patientInstallmentPlans);
      if (resp.statusCode == 200 && resp.data is List) {
        final list = <Map<String, dynamic>>[];
        for (final plan in (resp.data as List)) {
          for (final inst in (plan['installments'] as List? ?? [])) {
            if (inst['status'] == 'PAID' || ((inst['paid_amount'] as num?) ?? 0) > 0) {
              list.add({
                'id': inst['id']?.toString() ?? '',
                'receipt_number': inst['receipt_number']?.toString() ?? 'REC-TX-${inst['installment_number']}',
                'amount': (inst['paid_amount'] as num?)?.toDouble() ?? (inst['amount'] as num?)?.toDouble() ?? 0.0,
                'currency': plan['currency']?.toString() ?? 'PEN',
                'payment_method': plan['payment_method_id'] != null ? 'Tarjeta de Crédito' : 'Yape / Débito',
                'status': 'PAGADO',
                'date': inst['paid_at']?.toString() ?? inst['due_date']?.toString() ?? DateTime.now().toIso8601String().substring(0, 10),
              });
            }
          }
        }
        return {'success': true, 'payments': list};
      }
    } catch (_) {}

    return {'success': true, 'payments': <Map<String, dynamic>>[]};
  }

  /// Consulta todos los planes de cuotas del paciente autenticado
  Future<List<PatientInstallmentPlan>> getInstallmentPlans() async {
    if (_isTest && apiClient == null) {
      return List.unmodifiable(_mockPlans);
    }
    try {
      final client = apiClient ?? ApiClient();
      final resp = await client.dio.get(ApiConfig.patientInstallmentPlans);
      if (resp.statusCode == 200 && resp.data is List) {
        return (resp.data as List)
            .map((item) => PatientInstallmentPlan.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  /// Evalúa el estado financiero exacto de un presupuesto
  Future<Map<String, dynamic>> getBudgetFinancialState(String budgetId) async {
    try {
      final plans = await getInstallmentPlans();
      final plan = plans.where((p) => p.budgetId == budgetId).firstOrNull;
      if (plan == null) {
        return {'state': 'NONE'};
      }

      final insts = plan.installments;
      final paidCount = insts.where((i) => i.status == 'PAID' || i.paidAmount > 0).length;
      final hasInProcess = insts.where((i) => i.status == 'IN_PROCESS' || i.status == 'PROCESSING').isNotEmpty;
      final hasRejected = insts.where((i) => i.status == 'REJECTED' || i.status == 'FAILED').isNotEmpty;
      final lastPaid = insts.where((i) => i.status == 'PAID').lastOrNull;

      if (plan.status == 'COMPLETED' || plan.pendingBalance <= 0 || (paidCount == plan.numberOfInstallments && paidCount > 0)) {
        return {
          'state': 'PAID',
          'total_amount': plan.totalAmount,
          'paid_amount': plan.totalAmount,
          'paid_installments': paidCount,
          'total_installments': plan.numberOfInstallments,
          'receipt_number': 'REC-TX-${lastPaid?.installmentNumber ?? 1}',
          'date': lastPaid?.dueDate ?? DateTime.now().toIso8601String().substring(0, 10),
          'plan_id': plan.id,
        };
      }

      if (hasInProcess) {
        return {
          'state': 'IN_PROCESS',
          'plan_id': plan.id,
          'total_amount': plan.totalAmount,
          'pending_balance': plan.pendingBalance,
        };
      }

      if (hasRejected) {
        return {
          'state': 'REJECTED',
          'plan_id': plan.id,
          'total_amount': plan.totalAmount,
          'pending_balance': plan.pendingBalance,
        };
      }

      if (paidCount > 0 && plan.pendingBalance > 0) {
        return {
          'state': 'ACTIVE_INSTALLMENTS',
          'plan_id': plan.id,
          'total_amount': plan.totalAmount,
          'paid_installments': paidCount,
          'total_installments': plan.numberOfInstallments,
          'pending_balance': plan.pendingBalance,
          'next_installment_number': paidCount + 1,
        };
      }

      return {
        'state': 'PENDING_PAYMENT',
        'plan_id': plan.id,
        'total_amount': plan.totalAmount,
        'pending_balance': plan.pendingBalance,
      };
    } catch (_) {
      return {'state': 'NONE'};
    }
  }

  // ============================================================
  // REUSABLE VALIDATORS (Compartidos con Odontólogo y P-025/P-026)
  // ============================================================

  static String? validateCardHolder(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Ingresa el nombre del titular de la tarjeta';
    }
    final clean = value.trim();
    if (clean.length < 3) {
      return 'El nombre debe contener al menos 3 caracteres';
    }
    if (!RegExp(r'^[A-Za-zÁÉÍÓÚáéíóúñÑüÜ\s\.\-]+$').hasMatch(clean)) {
      return 'El nombre contiene caracteres inválidos';
    }
    return null;
  }

  static String? validateCardNumber(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Ingresa el número de tarjeta';
    }
    final clean = value.replaceAll(RegExp(r'\D'), '');
    if (clean.length < 13 || clean.length > 19) {
      return 'El número debe contener entre 13 y 19 dígitos';
    }
    // Algoritmo de Luhn
    if (!validateLuhn(clean)) {
      return 'El número de tarjeta ingresado no es válido';
    }
    return null;
  }

  static bool validateLuhn(String cardNumberClean) {
    if (cardNumberClean.isEmpty) return false;
    int checksum = 0;
    final reverse = cardNumberClean.split('').reversed.toList();
    for (int i = 0; i < reverse.length; i++) {
      int d = int.tryParse(reverse[i]) ?? 0;
      if (i % 2 == 1) {
        int doubled = d * 2;
        checksum += doubled > 9 ? doubled - 9 : doubled;
      } else {
        checksum += d;
      }
    }
    return checksum % 10 == 0;
  }

  static String detectCardBrand(String cardNumberClean) {
    if (cardNumberClean.startsWith('4')) return 'Visa';
    if (cardNumberClean.startsWith(RegExp(r'^(5[1-5]|222[1-9]|22[3-9]|2[3-6]|27[0-1]|2720)'))) {
      return 'Mastercard';
    }
    if (cardNumberClean.startsWith(RegExp(r'^(34|37)'))) return 'American Express';
    if (cardNumberClean.startsWith(RegExp(r'^(36|38)'))) return 'Diners Club';
    return 'Visa';
  }

  static String? validateCardExpiry(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Ingresa la fecha de vencimiento (MM/AA)';
    }
    final parts = value.trim().split('/');
    if (parts.length != 2) {
      return 'Formato inválido. Usa MM/AA';
    }
    final month = int.tryParse(parts[0].trim());
    final year = int.tryParse(parts[1].trim());

    if (month == null || month < 1 || month > 12) {
      return 'Mes inválido (01 - 12)';
    }
    if (year == null) {
      return 'Año inválido';
    }

    final fullYear = year < 100 ? 2000 + year : year;
    final now = DateTime.now();
    if (fullYear < now.year || (fullYear == now.year && month < now.month)) {
      return 'La tarjeta está vencida';
    }
    return null;
  }

  static String? validateCardCvv(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Ingresa el código CVV';
    }
    final clean = value.trim();
    if (clean.length < 3 || clean.length > 4 || !RegExp(r'^\d+$').hasMatch(clean)) {
      return 'El CVV debe tener 3 o 4 dígitos';
    }
    return null;
  }

  static String? validateYapePhone(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Ingresa tu número de celular registrado en Yape';
    }
    var clean = value.replaceAll(RegExp(r'\D'), '');
    if (clean.startsWith('51') && clean.length == 11) {
      clean = clean.substring(2);
    }
    if (clean.length != 9 || !clean.startsWith('9')) {
      return 'El número debe tener 9 dígitos y comenzar con 9';
    }
    return null;
  }

  static String? validateYapeCode(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Ingresa el código de aprobación de Yape';
    }
    final clean = value.trim();
    if (clean.length != 6 || !RegExp(r'^\d{6}$').hasMatch(clean)) {
      return 'El código debe tener exactamente 6 dígitos numéricos';
    }
    return null;
  }
}


// ============================================================
// V12 FINANCIAL EXTENSIONS: INSTALLMENT PLANS & AUTHORIZATIONS
// ============================================================

class PatientInstallmentItem {
  final String id;
  final String planId;
  final int installmentNumber;
  final double amount;
  final String dueDate;
  final String status;
  final double paidAmount;

  double get pendingBalance => (amount - paidAmount) > 0 ? (amount - paidAmount) : 0.0;

  PatientInstallmentItem({
    required this.id,
    required this.planId,
    required this.installmentNumber,
    required this.amount,
    required this.dueDate,
    required this.status,
    this.paidAmount = 0.0,
  });

  factory PatientInstallmentItem.fromJson(Map<String, dynamic> json) {
    return PatientInstallmentItem(
      id: json['id']?.toString() ?? '',
      planId: json['plan_id']?.toString() ?? '',
      installmentNumber: (json['installment_number'] as num?)?.toInt() ?? 1,
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      dueDate: json['due_date']?.toString() ?? '',
      status: json['status']?.toString() ?? 'PENDING',
      paidAmount: (json['paid_amount'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'plan_id': planId,
      'installment_number': installmentNumber,
      'amount': amount,
      'due_date': dueDate,
      'status': status,
      'paid_amount': paidAmount,
    };
  }
}

class PatientInstallmentPlan {
  final String id;
  final String budgetId;
  final String patientId;
  final String clinicId;
  final String chargeMode; // 'MANUAL' | 'AUTO_DEBIT'
  final double totalAmount;
  final double pendingBalance;
  final int numberOfInstallments;
  final String currency;
  final String status;
  final String? paymentMethodId;
  final String? authorizationId;
  final int budgetVersion;
  final List<PatientInstallmentItem> installments;

  PatientInstallmentPlan({
    required this.id,
    required this.budgetId,
    required this.patientId,
    required this.clinicId,
    this.chargeMode = 'MANUAL',
    required this.totalAmount,
    this.pendingBalance = 0.0,
    required this.numberOfInstallments,
    this.currency = 'PEN',
    this.status = 'ACTIVE',
    this.paymentMethodId,
    this.authorizationId,
    this.budgetVersion = 1,
    this.installments = const [],
  });

  bool get isAutoDebit => chargeMode == 'AUTO_DEBIT';
  bool get isManual => chargeMode == 'MANUAL';

  factory PatientInstallmentPlan.fromJson(Map<String, dynamic> json) {
    final rawInst = json['installments'] as List<dynamic>? ?? [];
    return PatientInstallmentPlan(
      id: json['id']?.toString() ?? '',
      budgetId: json['budget_id']?.toString() ?? '',
      patientId: json['patient_id']?.toString() ?? '',
      clinicId: json['clinic_id']?.toString() ?? '',
      chargeMode: json['charge_mode']?.toString() ?? 'MANUAL',
      totalAmount: (json['total_amount'] as num?)?.toDouble() ?? 0.0,
      pendingBalance: (json['pending_balance'] as num?)?.toDouble() ?? (json['total_amount'] as num?)?.toDouble() ?? 0.0,
      numberOfInstallments: (json['number_of_installments'] as num?)?.toInt() ?? 1,
      currency: json['currency']?.toString() ?? 'PEN',
      status: json['status']?.toString() ?? 'ACTIVE',
      paymentMethodId: json['payment_method_id']?.toString(),
      authorizationId: json['authorization_id']?.toString(),
      budgetVersion: (json['budget_version'] as num?)?.toInt() ?? 1,
      installments: rawInst
          .map((i) => PatientInstallmentItem.fromJson(Map<String, dynamic>.from(i as Map)))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'budget_id': budgetId,
      'patient_id': patientId,
      'clinic_id': clinicId,
      'charge_mode': chargeMode,
      'total_amount': totalAmount,
      'pending_balance': pendingBalance,
      'number_of_installments': numberOfInstallments,
      'currency': currency,
      'status': status,
      if (paymentMethodId != null) 'payment_method_id': paymentMethodId,
      if (authorizationId != null) 'authorization_id': authorizationId,
      'budget_version': budgetVersion,
      'installments': installments.map((i) => i.toJson()).toList(),
    };
  }
}

class PatientMerchantAuthorizationModel {
  final String id;
  final String patientId;
  final String clinicId;
  final String status; // 'PENDING' | 'AUTHORIZED' | 'REVOKED'
  final bool consentGiven;
  final String? termsVersion;
  final String? termsHash;
  final String channel;

  PatientMerchantAuthorizationModel({
    required this.id,
    required this.patientId,
    required this.clinicId,
    required this.status,
    required this.consentGiven,
    this.termsVersion,
    this.termsHash,
    this.channel = 'MOBILE_APP',
  });

  bool get isAuthorized => status == 'AUTHORIZED' && consentGiven;
  bool get isRevoked => status == 'REVOKED' || !consentGiven;

  factory PatientMerchantAuthorizationModel.fromJson(Map<String, dynamic> json) {
    return PatientMerchantAuthorizationModel(
      id: json['id']?.toString() ?? '',
      patientId: json['patient_id']?.toString() ?? '',
      clinicId: json['clinic_id']?.toString() ?? '',
      status: json['status']?.toString() ?? 'PENDING',
      consentGiven: json['consent_given'] == true,
      termsVersion: json['terms_version']?.toString(),
      termsHash: json['terms_hash']?.toString(),
      channel: json['channel']?.toString() ?? 'MOBILE_APP',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'patient_id': patientId,
      'clinic_id': clinicId,
      'status': status,
      'consent_given': consentGiven,
      if (termsVersion != null) 'terms_version': termsVersion,
      if (termsHash != null) 'terms_hash': termsHash,
      'channel': channel,
    };
  }
}

class FinancialDecimalHelper {
  /// Valida que el monto tenga a lo sumo 2 decimales y sea mayor a 0
  static bool isValidMonetaryInput(String input) {
    final clean = input.trim();
    if (clean.isEmpty) return false;
    final regex = RegExp(r'^\d+(\.\d{1,2})?$');
    if (!regex.hasMatch(clean)) return false;
    final parsed = double.tryParse(clean);
    return parsed != null && parsed > 0 && parsed <= 9999999999.99;
  }

  /// Formatea un monto a 2 decimales exactos con separador
  static String formatCurrency(double amount, {String currency = 'S/'}) {
    return '$currency ${amount.toStringAsFixed(2)}';
  }
}
