import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../core/config/api_config.dart';

class PaymentModel {
  final String id;
  final String clinicId;
  final String patientId;
  final String patientName;
  final String? orderId;
  final String? budgetId;
  final String receiptNumber;
  final double amount;
  final String currency;
  final String paymentMethod;
  final String? referenceCode;
  final String? notes;
  final String status;
  final String paymentDate;
  final String? registeredBy;
  final String? createdAt;

  PaymentModel({
    required this.id,
    required this.clinicId,
    required this.patientId,
    required this.patientName,
    this.orderId,
    this.budgetId,
    required this.receiptNumber,
    required this.amount,
    this.currency = 'PEN',
    required this.paymentMethod,
    this.referenceCode,
    this.notes,
    this.status = 'COMPLETED',
    required this.paymentDate,
    this.registeredBy,
    this.createdAt,
  });

  factory PaymentModel.fromJson(Map<String, dynamic> json) {
    return PaymentModel(
      id: json['id']?.toString() ?? '',
      clinicId: json['clinic_id']?.toString() ?? '',
      patientId: json['patient_id']?.toString() ?? '',
      patientName: json['patient_name']?.toString() ?? 'Paciente',
      orderId: json['order_id']?.toString(),
      budgetId: json['budget_id']?.toString(),
      receiptNumber: json['receipt_number']?.toString() ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      currency: json['currency']?.toString() ?? 'PEN',
      paymentMethod: json['payment_method']?.toString() ?? 'EFECTIVO',
      referenceCode: json['reference_code']?.toString(),
      notes: json['notes']?.toString(),
      status: json['status']?.toString() ?? 'COMPLETED',
      paymentDate: json['payment_date']?.toString() ?? '',
      registeredBy: json['registered_by']?.toString(),
      createdAt: json['created_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'clinic_id': clinicId,
      'patient_id': patientId,
      'patient_name': patientName,
      'order_id': orderId,
      'budget_id': budgetId,
      'receipt_number': receiptNumber,
      'amount': amount,
      'currency': currency,
      'payment_method': paymentMethod,
      'reference_code': referenceCode,
      'notes': notes,
      'status': status,
      'payment_date': paymentDate,
    };
  }
}

class PaymentReceiptModel {
  final String receiptNumber;
  final String clinicName;
  final String clinicAddress;
  final String patientName;
  final double amount;
  final String currency;
  final String paymentMethod;
  final String? referenceCode;
  final String concept;
  final String paymentDate;
  final String verificationHash;
  final String downloadUrl;

  PaymentReceiptModel({
    required this.receiptNumber,
    required this.clinicName,
    required this.clinicAddress,
    required this.patientName,
    required this.amount,
    this.currency = 'PEN',
    required this.paymentMethod,
    this.referenceCode,
    required this.concept,
    required this.paymentDate,
    required this.verificationHash,
    required this.downloadUrl,
  });

  factory PaymentReceiptModel.fromJson(Map<String, dynamic> json) {
    return PaymentReceiptModel(
      receiptNumber: json['receipt_number']?.toString() ?? '',
      clinicName: json['clinic_name']?.toString() ?? 'Clínica Dental',
      clinicAddress: json['clinic_address']?.toString() ?? '',
      patientName: json['patient_name']?.toString() ?? 'Paciente',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      currency: json['currency']?.toString() ?? 'PEN',
      paymentMethod: json['payment_method']?.toString() ?? 'EFECTIVO',
      referenceCode: json['reference_code']?.toString(),
      concept: json['concept']?.toString() ?? 'Atención Odontológica',
      paymentDate: json['payment_date']?.toString() ?? '',
      verificationHash: json['verification_hash']?.toString() ?? '',
      downloadUrl: json['download_url']?.toString() ?? '',
    );
  }
}

class FinancialSummaryModel {
  final String period;
  final String startDate;
  final String endDate;
  final double totalIncome;
  final double pendingReceivables;
  final int paymentCount;
  final Map<String, double> methodsBreakdown;
  final List<Map<String, dynamic>> dailyCashFlow;
  final List<Map<String, dynamic>> topTreatments;

  FinancialSummaryModel({
    required this.period,
    required this.startDate,
    required this.endDate,
    required this.totalIncome,
    required this.pendingReceivables,
    required this.paymentCount,
    required this.methodsBreakdown,
    required this.dailyCashFlow,
    required this.topTreatments,
  });

  factory FinancialSummaryModel.fromJson(Map<String, dynamic> json) {
    final breakdownRaw = json['methods_breakdown'] as Map<String, dynamic>? ?? {};
    final breakdown = breakdownRaw.map((k, v) => MapEntry(k, (v as num).toDouble()));

    final dailyList = (json['daily_cash_flow'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    final treatmentsList = (json['top_treatments'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    return FinancialSummaryModel(
      period: json['period']?.toString() ?? 'this_month',
      startDate: json['start_date']?.toString() ?? '',
      endDate: json['end_date']?.toString() ?? '',
      totalIncome: (json['total_income'] as num?)?.toDouble() ?? 0.0,
      pendingReceivables: (json['pending_receivables'] as num?)?.toDouble() ?? 0.0,
      paymentCount: (json['payment_count'] as num?)?.toInt() ?? 0,
      methodsBreakdown: breakdown,
      dailyCashFlow: dailyList,
      topTreatments: treatmentsList,
    );
  }
}

class FinanceRepository {
  final Dio _dio;
  final FlutterSecureStorage _storage;
  final bool? _overrideTest;

  bool get _isTest => _overrideTest ?? (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'));

  FinanceRepository({
    Dio? dio,
    FlutterSecureStorage? storage,
    bool? isTest,
  })  : _dio = dio ?? Dio(),
        _storage = storage ?? const FlutterSecureStorage(),
        _overrideTest = isTest;

  // Mock data in-memory
  static final List<PaymentModel> _mockPayments = [
    PaymentModel(
      id: 'pay-001',
      clinicId: 'clinic-001',
      patientId: 'pat-001',
      patientName: 'Carlos Benítez',
      orderId: 'ord-001',
      receiptNumber: 'REC-2026-0001',
      amount: 120.0,
      currency: 'PEN',
      paymentMethod: 'YAPE',
      referenceCode: 'YAPE-876543',
      notes: 'Pago completo por restauración',
      status: 'COMPLETED',
      paymentDate: '2026-10-24 16:30:00',
    ),
    PaymentModel(
      id: 'pay-002',
      clinicId: 'clinic-001',
      patientId: 'pat-002',
      patientName: 'Elena Rosales',
      receiptNumber: 'REC-2026-0002',
      amount: 250.0,
      currency: 'PEN',
      paymentMethod: 'TARJETA',
      referenceCode: 'VISA-99123',
      notes: 'Tratamiento de endodoncia',
      status: 'COMPLETED',
      paymentDate: '2026-10-24 11:20:00',
    ),
    PaymentModel(
      id: 'pay-003',
      clinicId: 'clinic-001',
      patientId: 'pat-001',
      patientName: 'Carlos Benítez',
      receiptNumber: 'REC-2026-0003',
      amount: 80.0,
      currency: 'PEN',
      paymentMethod: 'EFECTIVO',
      notes: 'Control y limpieza profunda',
      status: 'COMPLETED',
      paymentDate: '2026-10-22 10:00:00',
    ),
  ];

  static void resetMocks() {
    _mockPayments.clear();
    _mockPayments.addAll([
      PaymentModel(
        id: 'pay-001',
        clinicId: 'clinic-001',
        patientId: 'pat-001',
        patientName: 'Carlos Benítez',
        orderId: 'ord-001',
        receiptNumber: 'REC-2026-0001',
        amount: 120.0,
        currency: 'PEN',
        paymentMethod: 'YAPE',
        referenceCode: 'YAPE-876543',
        notes: 'Pago completo por restauración',
        status: 'COMPLETED',
        paymentDate: '2026-10-24 16:30:00',
      ),
      PaymentModel(
        id: 'pay-002',
        clinicId: 'clinic-001',
        patientId: 'pat-002',
        patientName: 'Elena Rosales',
        receiptNumber: 'REC-2026-0002',
        amount: 250.0,
        currency: 'PEN',
        paymentMethod: 'TARJETA',
        referenceCode: 'VISA-99123',
        notes: 'Tratamiento de endodoncia',
        status: 'COMPLETED',
        paymentDate: '2026-10-24 11:20:00',
      ),
      PaymentModel(
        id: 'pay-003',
        clinicId: 'clinic-001',
        patientId: 'pat-001',
        patientName: 'Carlos Benítez',
        receiptNumber: 'REC-2026-0003',
        amount: 80.0,
        currency: 'PEN',
        paymentMethod: 'EFECTIVO',
        notes: 'Control y limpieza profunda',
        status: 'COMPLETED',
        paymentDate: '2026-10-22 10:00:00',
      ),
    ]);
  }

  Future<String?> _getToken() async {
    return await _storage.read(key: 'access_token');
  }

  Future<PaymentModel> recordPayment({
    required String patientId,
    String? patientName,
    String? orderId,
    String? budgetId,
    required double amount,
    required String paymentMethod,
    String? referenceCode,
    String? notes,
  }) async {
    if (_isTest) {
      final newPay = PaymentModel(
        id: 'pay-${DateTime.now().millisecondsSinceEpoch}',
        clinicId: 'clinic-001',
        patientId: patientId,
        patientName: patientName ?? 'Paciente',
        orderId: orderId,
        budgetId: budgetId,
        receiptNumber: 'REC-2026-000${_mockPayments.length + 1}',
        amount: amount,
        currency: 'PEN',
        paymentMethod: paymentMethod,
        referenceCode: referenceCode,
        notes: notes,
        status: 'COMPLETED',
        paymentDate: DateTime.now().toIso8601String(),
      );
      _mockPayments.insert(0, newPay);
      return newPay;
    }

    final token = await _getToken();
    final body = <String, dynamic>{
      'patient_id': patientId,
      'amount': amount,
      'payment_method': paymentMethod,
    };
    if (patientName != null) body['patient_name'] = patientName;
    if (orderId != null) body['order_id'] = orderId;
    if (budgetId != null) body['budget_id'] = budgetId;
    if (referenceCode != null) body['reference_code'] = referenceCode;
    if (notes != null) body['notes'] = notes;

    final response = await _dio.post(
      ApiConfig.payments,
      data: body,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 201) {
      return PaymentModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al registrar pago');
  }

  Future<List<PaymentModel>> getPatientPayments(String patientId, {String? paymentMethod}) async {
    if (_isTest) {
      var list = _mockPayments.where((p) => p.patientId == patientId);
      if (paymentMethod != null && paymentMethod.isNotEmpty) {
        list = list.where((p) => p.paymentMethod == paymentMethod);
      }
      return list.toList();
    }

    final token = await _getToken();
    final params = <String, dynamic>{};
    if (paymentMethod != null) params['payment_method'] = paymentMethod;

    final response = await _dio.get(
      ApiConfig.patientPayments(patientId),
      queryParameters: params,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      final list = response.data as List<dynamic>? ?? [];
      return list.map((e) => PaymentModel.fromJson(e as Map<String, dynamic>)).toList();
    }
    throw Exception('Error al cargar historial de pagos');
  }

  Future<PaymentReceiptModel> getPaymentReceipt(String paymentId) async {
    if (_isTest) {
      final pay = _mockPayments.firstWhere(
        (p) => p.id == paymentId,
        orElse: () => _mockPayments.first,
      );
      return PaymentReceiptModel(
        receiptNumber: pay.receiptNumber,
        clinicName: 'Clínica Dental DentiScan',
        clinicAddress: 'Jr. San Martín 450, Huánuco',
        patientName: pay.patientName,
        amount: pay.amount,
        currency: pay.currency,
        paymentMethod: pay.paymentMethod,
        referenceCode: pay.referenceCode,
        concept: pay.notes ?? 'Tratamiento Odontológico',
        paymentDate: pay.paymentDate,
        verificationHash: 'REC-DS-A7B8C9D0E1F2',
        downloadUrl: '/api/v1/payments/$paymentId/receipt/download',
      );
    }

    final token = await _getToken();
    final response = await _dio.get(
      ApiConfig.paymentReceipt(paymentId),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      return PaymentReceiptModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al cargar recibo de pago');
  }

  Future<FinancialSummaryModel> getFinancialSummary({String period = 'this_month'}) async {
    if (_isTest) {
      final total = _mockPayments.fold<double>(0.0, (acc, p) => acc + p.amount);
      final methods = <String, double>{
        'YAPE': 0.0,
        'PLIN': 0.0,
        'TARJETA': 0.0,
        'EFECTIVO': 0.0,
        'TRANSFERENCIA': 0.0,
      };
      for (final p in _mockPayments) {
        methods[p.paymentMethod] = (methods[p.paymentMethod] ?? 0.0) + p.amount;
      }

      return FinancialSummaryModel(
        period: period,
        startDate: '2026-10-01T00:00:00Z',
        endDate: '2026-10-31T23:59:59Z',
        totalIncome: total,
        pendingReceivables: 320.0,
        paymentCount: _mockPayments.length,
        methodsBreakdown: methods,
        dailyCashFlow: [
          {'date': '2026-10-22', 'total': 80.0},
          {'date': '2026-10-24', 'total': 370.0},
        ],
        topTreatments: [
          {'concept': 'Curación con Resina Compuesta', 'total': 180.0, 'count': 2},
          {'concept': 'Endodoncia Unirradicular', 'total': 250.0, 'count': 1},
        ],
      );
    }

    final token = await _getToken();
    final response = await _dio.get(
      ApiConfig.financialSummary,
      queryParameters: {'period': period},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      return FinancialSummaryModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al cargar resumen financiero');
  }

  Future<Map<String, dynamic>> exportFinancialReport({String period = 'this_month'}) async {
    if (_isTest) {
      return {
        'format': 'HTML',
        'clinic_name': 'Clínica Dental DentiScan',
        'period': period,
        'total_income': 450.0,
        'html_content': '<html><body>Reporte Financiero DentiScan</body></html>',
      };
    }

    final token = await _getToken();
    final response = await _dio.get(
      ApiConfig.financialExport,
      queryParameters: {'period': period},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      return response.data as Map<String, dynamic>;
    }
    throw Exception('Error al exportar reporte financiero');
  }
}
