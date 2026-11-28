import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/storage/token_storage.dart';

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
  final String? orderId;
  final String? orderNumber;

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
    this.orderId,
    this.orderNumber,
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
      orderId: json['order_id']?.toString(),
      orderNumber: json['order_number']?.toString(),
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

class FinancialOperationModel {
  final String id;
  final String operationType; // 'INSTALLMENT_PLAN' | 'TREATMENT' | 'CLINICAL_ORDER'
  final String patientId;
  final String patientName;
  final String? patientPhone;
  final String concept;
  final double totalAmount;
  final double paidAmount;
  final double pendingAmount;
  final String paymentMethod;
  final String status; // 'SOLICITADO' | 'EN_PROCESO' | 'PAGADO' | 'CANCELADO'
  final String? installmentProgress; // ej. "2/3"
  final int? paidInstallments;
  final int? totalInstallments;
  final bool hasOverdue;
  final String date;
  final String? referenceCode;
  final bool canCancel;
  final bool canRestore;
  final String? budgetId;
  final String? planId;
  final String? orderId;

  FinancialOperationModel({
    required this.id,
    required this.operationType,
    required this.patientId,
    required this.patientName,
    this.patientPhone,
    required this.concept,
    required this.totalAmount,
    required this.paidAmount,
    required this.pendingAmount,
    required this.paymentMethod,
    required this.status,
    this.installmentProgress,
    this.paidInstallments,
    this.totalInstallments,
    this.hasOverdue = false,
    required this.date,
    this.referenceCode,
    this.canCancel = false,
    this.canRestore = false,
    this.budgetId,
    this.planId,
    this.orderId,
  });

  factory FinancialOperationModel.fromJson(Map<String, dynamic> json) {
    return FinancialOperationModel(
      id: json['id']?.toString() ?? '',
      operationType: json['operation_type']?.toString() ?? 'TREATMENT',
      patientId: json['patient_id']?.toString() ?? '',
      patientName: json['patient_name']?.toString() ?? 'Paciente',
      patientPhone: json['patient_phone']?.toString(),
      concept: json['concept']?.toString() ?? 'Tratamiento',
      totalAmount: (json['total_amount'] as num?)?.toDouble() ?? 0.0,
      paidAmount: (json['paid_amount'] as num?)?.toDouble() ?? 0.0,
      pendingAmount: (json['pending_amount'] as num?)?.toDouble() ?? 0.0,
      paymentMethod: json['payment_method']?.toString() ?? 'Tarjeta',
      status: json['status']?.toString() ?? 'SOLICITADO',
      installmentProgress: json['installment_progress']?.toString(),
      paidInstallments: (json['paid_installments'] as num?)?.toInt(),
      totalInstallments: (json['total_installments'] as num?)?.toInt(),
      hasOverdue: json['has_overdue'] == true,
      date: json['date']?.toString() ?? '',
      referenceCode: json['reference_code']?.toString(),
      canCancel: json['can_cancel'] == true,
      canRestore: json['can_restore'] == true,
      budgetId: json['budget_id']?.toString(),
      planId: json['plan_id']?.toString(),
      orderId: json['order_id']?.toString(),
    );
  }
}

class FinancialOperationsSummaryModel {
  final double ingresosHoy;
  final double porCobrar;
  final double periodIncome;
  final String periodLabel;
  final String? filteredPatientId;
  final String? filteredPatientName;

  FinancialOperationsSummaryModel({
    required this.ingresosHoy,
    required this.porCobrar,
    required this.periodIncome,
    required this.periodLabel,
    this.filteredPatientId,
    this.filteredPatientName,
  });

  factory FinancialOperationsSummaryModel.fromJson(Map<String, dynamic> json) {
    return FinancialOperationsSummaryModel(
      ingresosHoy: (json['ingresos_hoy'] as num?)?.toDouble() ?? 0.0,
      porCobrar: (json['por_cobrar'] as num?)?.toDouble() ?? 0.0,
      periodIncome: (json['period_income'] as num?)?.toDouble() ?? 0.0,
      periodLabel: json['period_label']?.toString() ?? 'Todo el tiempo',
      filteredPatientId: json['filtered_patient_id']?.toString(),
      filteredPatientName: json['filtered_patient_name']?.toString(),
    );
  }
}

class FinancialOperationsResultModel {
  final FinancialOperationsSummaryModel summary;
  final List<FinancialOperationModel> operations;

  FinancialOperationsResultModel({
    required this.summary,
    required this.operations,
  });

  factory FinancialOperationsResultModel.fromJson(Map<String, dynamic> json) {
    final summaryJson = json['summary'] as Map<String, dynamic>? ?? {};
    final opsList = (json['operations'] as List<dynamic>? ?? [])
        .map((e) => FinancialOperationModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    return FinancialOperationsResultModel(
      summary: FinancialOperationsSummaryModel.fromJson(summaryJson),
      operations: opsList,
    );
  }
}

class PatientTreatmentPlanSummaryModel {
  final String id;
  final String title;
  final int version;
  final double totalAmount;
  final String status;
  final bool isCurrent;
  final String createdAt;

  PatientTreatmentPlanSummaryModel({
    required this.id,
    required this.title,
    required this.version,
    required this.totalAmount,
    required this.status,
    required this.isCurrent,
    required this.createdAt,
  });

  factory PatientTreatmentPlanSummaryModel.fromJson(Map<String, dynamic> json) {
    return PatientTreatmentPlanSummaryModel(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Plan Dental',
      version: (json['version'] as num?)?.toInt() ?? 1,
      totalAmount: (json['total_amount'] as num?)?.toDouble() ?? 0.0,
      status: json['status']?.toString() ?? 'DRAFT',
      isCurrent: json['is_current'] == true,
      createdAt: json['created_at']?.toString() ?? '',
    );
  }
}

class PatientInstallmentScheduleItemModel {
  final String id;
  final int installmentNumber;
  final int totalInstallments;
  final double amount;
  final String dueDate;
  final String status; // 'PAGADA' | 'SOLICITADA' | 'PENDIENTE' | 'VENCIDA'
  final String? paidAt;
  final String paymentMethod;
  final bool isOverdue;
  final bool canRemind;

  PatientInstallmentScheduleItemModel({
    required this.id,
    required this.installmentNumber,
    required this.totalInstallments,
    required this.amount,
    required this.dueDate,
    required this.status,
    this.paidAt,
    required this.paymentMethod,
    this.isOverdue = false,
    this.canRemind = false,
  });

  factory PatientInstallmentScheduleItemModel.fromJson(Map<String, dynamic> json) {
    return PatientInstallmentScheduleItemModel(
      id: json['id']?.toString() ?? '',
      installmentNumber: (json['installment_number'] as num?)?.toInt() ?? 1,
      totalInstallments: (json['total_installments'] as num?)?.toInt() ?? 1,
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      dueDate: json['due_date']?.toString() ?? '',
      status: json['status']?.toString() ?? 'PENDIENTE',
      paidAt: json['paid_at']?.toString(),
      paymentMethod: json['payment_method']?.toString() ?? 'Tarjeta',
      isOverdue: json['is_overdue'] == true,
      canRemind: json['can_remind'] == true,
    );
  }
}

class PatientInstallmentPlanDetailModel {
  final String id;
  final String? budgetId;
  final String planTitle;
  final double totalAmount;
  final double pendingBalance;
  final int numberOfInstallments;
  final String status;
  final List<PatientInstallmentScheduleItemModel> schedule;

  PatientInstallmentPlanDetailModel({
    required this.id,
    this.budgetId,
    required this.planTitle,
    required this.totalAmount,
    required this.pendingBalance,
    required this.numberOfInstallments,
    required this.status,
    required this.schedule,
  });

  factory PatientInstallmentPlanDetailModel.fromJson(Map<String, dynamic> json) {
    final schedList = (json['schedule'] as List<dynamic>? ?? [])
        .map((e) => PatientInstallmentScheduleItemModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    return PatientInstallmentPlanDetailModel(
      id: json['id']?.toString() ?? '',
      budgetId: json['budget_id']?.toString(),
      planTitle: json['plan_title']?.toString() ?? 'Plan en Cuotas',
      totalAmount: (json['total_amount'] as num?)?.toDouble() ?? 0.0,
      pendingBalance: (json['pending_balance'] as num?)?.toDouble() ?? 0.0,
      numberOfInstallments: (json['number_of_installments'] as num?)?.toInt() ?? 1,
      status: json['status']?.toString() ?? 'ACTIVE',
      schedule: schedList,
    );
  }
}

class PatientOrderSummaryModel {
  final String id;
  final String? orderNumber;
  final String concept;
  final double amount;
  final String status;
  final String? paymentMethod;
  final String? receiptNumber;
  final String createdAt;
  final bool canRemind;

  PatientOrderSummaryModel({
    required this.id,
    this.orderNumber,
    required this.concept,
    required this.amount,
    required this.status,
    this.paymentMethod,
    this.receiptNumber,
    required this.createdAt,
    this.canRemind = false,
  });

  factory PatientOrderSummaryModel.fromJson(Map<String, dynamic> json) {
    return PatientOrderSummaryModel(
      id: json['id']?.toString() ?? '',
      orderNumber: json['order_number']?.toString(),
      concept: json['concept']?.toString() ?? 'Orden Clínica',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      status: json['status']?.toString() ?? 'PENDIENTE',
      paymentMethod: json['payment_method']?.toString(),
      receiptNumber: json['receipt_number']?.toString(),
      createdAt: json['created_at']?.toString() ?? '',
      canRemind: json['can_remind'] == true,
    );
  }
}

class PatientFinancialProfileModel {
  final String patientId;
  final String patientName;
  final String caseNumber;
  final double totalPaid;
  final double pendingDebt;
  final List<PatientTreatmentPlanSummaryModel> treatmentPlans;
  final List<PatientInstallmentPlanDetailModel> installmentPlans;
  final List<PatientOrderSummaryModel> clinicalOrders;
  final List<PaymentModel> transactions;

  PatientFinancialProfileModel({
    required this.patientId,
    required this.patientName,
    required this.caseNumber,
    required this.totalPaid,
    required this.pendingDebt,
    required this.treatmentPlans,
    required this.installmentPlans,
    required this.clinicalOrders,
    required this.transactions,
  });

  factory PatientFinancialProfileModel.fromJson(Map<String, dynamic> json) {
    final tPlans = (json['treatment_plans'] as List<dynamic>? ?? [])
        .map((e) => PatientTreatmentPlanSummaryModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    final iPlans = (json['installment_plans'] as List<dynamic>? ?? [])
        .map((e) => PatientInstallmentPlanDetailModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    final orders = (json['clinical_orders'] as List<dynamic>? ?? [])
        .map((e) => PatientOrderSummaryModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    final txs = (json['transactions'] as List<dynamic>? ?? [])
        .map((e) => PaymentModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    return PatientFinancialProfileModel(
      patientId: json['patient_id']?.toString() ?? '',
      patientName: json['patient_name']?.toString() ?? 'Paciente',
      caseNumber: json['case_number']?.toString() ?? 'CC-0000',
      totalPaid: (json['total_paid'] as num?)?.toDouble() ?? 0.0,
      pendingDebt: (json['pending_debt'] as num?)?.toDouble() ?? 0.0,
      treatmentPlans: tPlans,
      installmentPlans: iPlans,
      clinicalOrders: orders,
      transactions: txs,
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
    ApiClient? apiClient,
    bool? isTest,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _dio = dio ?? (apiClient?.dio ?? ApiClient(tokenStorage: TokenStorage(storage: storage)).dio),
        _overrideTest = isTest;

  // Mock data in-memory
  static final List<FinancialOperationModel> _mockOperations = _initialMockOperations();

  static List<FinancialOperationModel> _initialMockOperations() => [
    FinancialOperationModel(
      id: 'op-001',
      operationType: 'INSTALLMENT_PLAN',
      patientId: 'pat-anthony-001',
      patientName: 'Anthony Loarte',
      patientPhone: '+51 987 654 321',
      concept: 'Tratamiento de Ortodoncia Invisible',
      totalAmount: 1200.0,
      paidAmount: 800.0,
      pendingAmount: 400.0,
      paymentMethod: 'Cuotas (Tarjeta)',
      status: 'EN_PROCESO',
      installmentProgress: '2/3',
      paidInstallments: 2,
      totalInstallments: 3,
      hasOverdue: false,
      date: '2026-10-24 16:30:00',
      referenceCode: 'PLAN-94821',
      canCancel: true,
      canRestore: false,
      planId: 'op-001',
    ),
    FinancialOperationModel(
      id: 'op-002',
      operationType: 'CLINICAL_ORDER',
      patientId: 'pat-anthony-001',
      patientName: 'Anthony Loarte',
      patientPhone: '+51 987 654 321',
      concept: 'Radiografía Panorámica Digital',
      totalAmount: 45.0,
      paidAmount: 0.0,
      pendingAmount: 45.0,
      paymentMethod: 'Tarjeta',
      status: 'SOLICITADO',
      date: '2026-10-24 14:15:00',
      referenceCode: 'ORD-84920',
      canCancel: true,
      canRestore: false,
      orderId: 'op-002',
    ),
    FinancialOperationModel(
      id: 'op-003',
      operationType: 'TREATMENT',
      patientId: 'pat-carlos-002',
      patientName: 'Carlos Benítez',
      patientPhone: '+51 912 345 678',
      concept: 'Curación con Resina Compuesta',
      totalAmount: 120.0,
      paidAmount: 120.0,
      pendingAmount: 0.0,
      paymentMethod: 'Yape',
      status: 'PAGADO',
      date: '2026-10-23 11:00:00',
      referenceCode: 'TRX-77120',
      canCancel: false,
      canRestore: false,
    ),
    FinancialOperationModel(
      id: 'op-004',
      operationType: 'TREATMENT',
      patientId: 'pat-maria-003',
      patientName: 'María Vargas',
      patientPhone: '+51 933 221 100',
      concept: 'Profilaxis y Destartraje',
      totalAmount: 90.0,
      paidAmount: 0.0,
      pendingAmount: 90.0,
      paymentMethod: 'Efectivo',
      status: 'CANCELADO',
      date: '2026-10-20 09:30:00',
      referenceCode: 'TRX-55310',
      canCancel: false,
      canRestore: true,
    ),
  ];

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
    _mockOperations.clear();
    _mockOperations.addAll(_initialMockOperations());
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

  Future<FinancialOperationsResultModel> getFinancialOperations({
    String? search,
    String? dateRange,
    DateTime? fromDate,
    DateTime? toDate,
    String? statusFilter,
    String? paymentMethod,
  }) async {
    if (_isTest) {
      var ops = List<FinancialOperationModel>.from(_mockOperations);

      String? filteredPatientId;
      String? filteredPatientName;

      if (search != null && search.trim().isNotEmpty) {
        final s = search.trim().toLowerCase();
        ops = ops.where((op) =>
          op.patientName.toLowerCase().contains(s) ||
          op.concept.toLowerCase().contains(s) ||
          (op.referenceCode != null && op.referenceCode!.toLowerCase().contains(s))
        ).toList();

        final match = _mockOperations.where(
          (op) => op.patientName.toLowerCase().contains(s),
        ).toList();
        if (match.isNotEmpty) {
          filteredPatientId = match.first.patientId;
          filteredPatientName = match.first.patientName;
        }
      }

      if (dateRange == 'hoy') {
        ops = ops.where((op) => op.date.contains('2026-10-24')).toList();
      }

      if (statusFilter != null && statusFilter.toUpperCase() != 'TODOS') {
        ops = ops.where((op) => op.status.toUpperCase() == statusFilter.toUpperCase()).toList();
      }

      if (paymentMethod != null && paymentMethod.toUpperCase() != 'TODOS') {
        final pm = paymentMethod.toUpperCase();
        ops = ops.where((op) => op.paymentMethod.toUpperCase().contains(pm)).toList();
      }

      final double ingresosHoy = filteredPatientId != null ? 800.0 : 920.0;
      final double porCobrar = filteredPatientId != null
          ? 445.0
          : ops.fold<double>(0.0, (acc, op) => acc + (op.status != 'PAGADO' && op.status != 'CANCELADO' ? op.pendingAmount : 0.0));
      final double periodIncome = ops.fold<double>(0.0, (acc, op) => acc + op.paidAmount);

      return FinancialOperationsResultModel(
        summary: FinancialOperationsSummaryModel(
          ingresosHoy: ingresosHoy,
          porCobrar: porCobrar,
          periodIncome: periodIncome,
          periodLabel: dateRange ?? 'Todo el tiempo',
          filteredPatientId: filteredPatientId,
          filteredPatientName: filteredPatientName,
        ),
        operations: ops,
      );
    }

    final token = await _getToken();
    final queryParams = <String, dynamic>{};
    if (search != null && search.trim().isNotEmpty) queryParams['search'] = search.trim();
    if (dateRange != null && dateRange.isNotEmpty) queryParams['date_range'] = dateRange;
    if (fromDate != null) {
      queryParams['from_date'] = '${fromDate.year}-${fromDate.month.toString().padLeft(2, '0')}-${fromDate.day.toString().padLeft(2, '0')}';
    }
    if (toDate != null) {
      queryParams['to_date'] = '${toDate.year}-${toDate.month.toString().padLeft(2, '0')}-${toDate.day.toString().padLeft(2, '0')}';
    }
    if (statusFilter != null && statusFilter != 'TODOS') queryParams['status_filter'] = statusFilter;
    if (paymentMethod != null && paymentMethod != 'TODOS') queryParams['payment_method'] = paymentMethod;

    final response = await _dio.get(
      ApiConfig.financialOperations,
      queryParameters: queryParams,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      return FinancialOperationsResultModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al cargar operaciones financieras');
  }

  Future<PatientFinancialProfileModel> getPatientFinancialProfile(String patientId) async {
    if (_isTest) {
      return PatientFinancialProfileModel(
        patientId: patientId,
        patientName: 'Anthony Loarte',
        caseNumber: 'CC-84920',
        totalPaid: 800.0,
        pendingDebt: 445.0,
        treatmentPlans: [
          PatientTreatmentPlanSummaryModel(
            id: 'plan-001',
            title: 'Plan de Ortodoncia Invisible',
            version: 1,
            totalAmount: 1200.0,
            status: 'APPROVED',
            isCurrent: true,
            createdAt: '2026-10-15 10:00:00',
          ),
        ],
        installmentPlans: [
          PatientInstallmentPlanDetailModel(
            id: 'inst-plan-001',
            planTitle: 'Plan de Ortodoncia Invisible',
            totalAmount: 1200.0,
            pendingBalance: 400.0,
            numberOfInstallments: 3,
            status: 'ACTIVE',
            schedule: [
              PatientInstallmentScheduleItemModel(
                id: 'ins-001',
                installmentNumber: 1,
                totalInstallments: 3,
                amount: 400.0,
                dueDate: '2026-09-15 00:00:00',
                status: 'PAGADA',
                paymentMethod: 'Tarjeta',
                canRemind: false,
              ),
              PatientInstallmentScheduleItemModel(
                id: 'ins-002',
                installmentNumber: 2,
                totalInstallments: 3,
                amount: 400.0,
                dueDate: '2026-10-15 00:00:00',
                status: 'PAGADA',
                paymentMethod: 'Tarjeta',
                canRemind: false,
              ),
              PatientInstallmentScheduleItemModel(
                id: 'ins-003',
                installmentNumber: 3,
                totalInstallments: 3,
                amount: 400.0,
                dueDate: '2026-11-15 00:00:00',
                status: 'SOLICITADA',
                paymentMethod: 'Tarjeta',
                canRemind: true,
              ),
            ],
          ),
        ],
        clinicalOrders: [
          PatientOrderSummaryModel(
            id: 'ord-001',
            orderNumber: 'ORD-84920',
            concept: 'Radiografía Panorámica Digital',
            amount: 45.0,
            status: 'PENDIENTE',
            createdAt: '2026-10-24 14:15:00',
            canRemind: true,
          ),
        ],
        transactions: _mockPayments,
      );
    }

    final token = await _getToken();
    final response = await _dio.get(
      ApiConfig.patientFinancialProfile(patientId),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      return PatientFinancialProfileModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al cargar perfil financiero del paciente');
  }

  Future<void> cancelOperation({
    required String operationId,
    required String operationType,
    String? reason,
  }) async {
    if (_isTest) {
      final idx = _mockOperations.indexWhere((o) => o.id == operationId);
      if (idx != -1) {
        final old = _mockOperations[idx];
        _mockOperations[idx] = FinancialOperationModel(
          id: old.id,
          operationType: old.operationType,
          patientId: old.patientId,
          patientName: old.patientName,
          patientPhone: old.patientPhone,
          concept: old.concept,
          totalAmount: old.totalAmount,
          paidAmount: old.paidAmount,
          pendingAmount: 0.0,
          paymentMethod: old.paymentMethod,
          status: 'CANCELADO',
          installmentProgress: old.installmentProgress,
          paidInstallments: old.paidInstallments,
          totalInstallments: old.totalInstallments,
          hasOverdue: false,
          date: old.date,
          referenceCode: old.referenceCode,
          canCancel: false,
          canRestore: true,
          budgetId: old.budgetId,
          planId: old.planId,
          orderId: old.orderId,
        );
      }
      return;
    }

    final token = await _getToken();
    final response = await _dio.post(
      ApiConfig.cancelFinancialOperation(operationId),
      data: {'operation_type': operationType, 'reason': reason},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode != 200) {
      throw Exception('Error al cancelar operación');
    }
  }

  Future<void> restoreOperation({
    required String operationId,
    required String operationType,
  }) async {
    if (_isTest) {
      final idx = _mockOperations.indexWhere((o) => o.id == operationId);
      if (idx != -1) {
        final old = _mockOperations[idx];
        _mockOperations[idx] = FinancialOperationModel(
          id: old.id,
          operationType: old.operationType,
          patientId: old.patientId,
          patientName: old.patientName,
          patientPhone: old.patientPhone,
          concept: old.concept,
          totalAmount: old.totalAmount,
          paidAmount: old.paidAmount,
          pendingAmount: old.totalAmount - old.paidAmount,
          paymentMethod: old.paymentMethod,
          status: old.paidAmount > 0 ? 'EN_PROCESO' : 'SOLICITADO',
          installmentProgress: old.installmentProgress,
          paidInstallments: old.paidInstallments,
          totalInstallments: old.totalInstallments,
          hasOverdue: false,
          date: old.date,
          referenceCode: old.referenceCode,
          canCancel: true,
          canRestore: false,
          budgetId: old.budgetId,
          planId: old.planId,
          orderId: old.orderId,
        );
      }
      return;
    }

    final token = await _getToken();
    final response = await _dio.post(
      ApiConfig.restoreFinancialOperation(operationId),
      data: {'operation_type': operationType},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode != 200) {
      throw Exception('Error al restaurar operación');
    }
  }

  Future<void> remindPayment({
    required String patientId,
    required String itemType,
    required String itemId,
    required double amount,
    required String concept,
  }) async {
    if (_isTest) {
      return;
    }

    final token = await _getToken();
    final response = await _dio.post(
      ApiConfig.remindPayment(patientId),
      data: {
        'patient_id': patientId,
        'item_type': itemType,
        'item_id': itemId,
        'amount': amount,
        'concept': concept,
      },
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode != 200) {
      throw Exception('Error al enviar recordatorio de pago');
    }
  }
}
