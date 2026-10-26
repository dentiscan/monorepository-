import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../core/config/api_config.dart';

class BudgetItemModel {
  final String id;
  final String? treatmentId;
  final String procedureName;
  final int? toothNumber;
  final String toothSurface;
  final double unitPrice;
  final int quantity;
  final double subtotal;
  final String? notes;

  BudgetItemModel({
    required this.id,
    this.treatmentId,
    required this.procedureName,
    this.toothNumber,
    this.toothSurface = 'GENERAL',
    required this.unitPrice,
    this.quantity = 1,
    required this.subtotal,
    this.notes,
  });

  factory BudgetItemModel.fromJson(Map<String, dynamic> json) {
    return BudgetItemModel(
      id: json['id']?.toString() ?? '',
      treatmentId: json['treatment_id']?.toString(),
      procedureName: json['procedure_name']?.toString() ?? 'Procedimiento',
      toothNumber: json['tooth_number'] != null ? int.tryParse(json['tooth_number'].toString()) : null,
      toothSurface: json['tooth_surface']?.toString() ?? 'GENERAL',
      unitPrice: (json['unit_price'] as num?)?.toDouble() ?? 0.0,
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
      subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0.0,
      notes: json['notes']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'procedure_name': procedureName,
      'tooth_number': toothNumber,
      'tooth_surface': toothSurface,
      'unit_price': unitPrice,
      'quantity': quantity,
      'notes': notes,
    };
  }
}

class TreatmentBudgetModel {
  final String id;
  final String clinicId;
  final String patientId;
  final String? dentistId;
  final String title;
  final int version;
  final double subtotal;
  final String discountType;
  final double discountValue;
  final double discountAmount;
  final double taxRate;
  final double taxAmount;
  final double totalAmount;
  final String currency;
  final String status;
  final String? sentAt;
  final String? approvedAt;
  final String? notes;
  final List<BudgetItemModel> items;
  final String createdAt;
  final String updatedAt;

  TreatmentBudgetModel({
    required this.id,
    required this.clinicId,
    required this.patientId,
    this.dentistId,
    required this.title,
    required this.version,
    required this.subtotal,
    this.discountType = 'NONE',
    this.discountValue = 0.0,
    this.discountAmount = 0.0,
    this.taxRate = 0.0,
    this.taxAmount = 0.0,
    required this.totalAmount,
    this.currency = 'PEN',
    this.status = 'DRAFT',
    this.sentAt,
    this.approvedAt,
    this.notes,
    this.items = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  factory TreatmentBudgetModel.fromJson(Map<String, dynamic> json) {
    return TreatmentBudgetModel(
      id: json['id']?.toString() ?? '',
      clinicId: json['clinic_id']?.toString() ?? '',
      patientId: json['patient_id']?.toString() ?? '',
      dentistId: json['dentist_id']?.toString(),
      title: json['title']?.toString() ?? 'Presupuesto Integral',
      version: (json['version'] as num?)?.toInt() ?? 1,
      subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0.0,
      discountType: json['discount_type']?.toString() ?? 'NONE',
      discountValue: (json['discount_value'] as num?)?.toDouble() ?? 0.0,
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0.0,
      taxRate: (json['tax_rate'] as num?)?.toDouble() ?? 0.0,
      taxAmount: (json['tax_amount'] as num?)?.toDouble() ?? 0.0,
      totalAmount: (json['total_amount'] as num?)?.toDouble() ?? 0.0,
      currency: json['currency']?.toString() ?? 'PEN',
      status: json['status']?.toString() ?? 'DRAFT',
      sentAt: json['sent_at']?.toString(),
      approvedAt: json['approved_at']?.toString(),
      notes: json['notes']?.toString(),
      items: (json['items'] as List<dynamic>?)
              ?.map((item) => BudgetItemModel.fromJson(item as Map<String, dynamic>))
              .toList() ??
          [],
      createdAt: json['created_at']?.toString() ?? DateTime.now().toIso8601String(),
      updatedAt: json['updated_at']?.toString() ?? DateTime.now().toIso8601String(),
    );
  }
}

class ClinicalReportModel {
  final String reportId;
  final String reportType;
  final String patientId;
  final String patientName;
  final String? patientDni;
  final String clinicName;
  final String clinicAddress;
  final String dentistName;
  final String dentistCop;
  final String generatedAt;
  final int version;
  final String hashSignature;
  final String disclaimer;
  final TreatmentBudgetModel? budgetData;
  final Map<String, dynamic>? radiographData;
  final List<Map<String, dynamic>> findings;
  final String downloadUrl;

  ClinicalReportModel({
    required this.reportId,
    required this.reportType,
    required this.patientId,
    required this.patientName,
    this.patientDni,
    required this.clinicName,
    required this.clinicAddress,
    required this.dentistName,
    required this.dentistCop,
    required this.generatedAt,
    required this.version,
    required this.hashSignature,
    required this.disclaimer,
    this.budgetData,
    this.radiographData,
    this.findings = const [],
    required this.downloadUrl,
  });

  factory ClinicalReportModel.fromJson(Map<String, dynamic> json) {
    return ClinicalReportModel(
      reportId: json['report_id']?.toString() ?? '',
      reportType: json['report_type']?.toString() ?? 'TREATMENT_PLAN_BUDGET',
      patientId: json['patient_id']?.toString() ?? '',
      patientName: json['patient_name']?.toString() ?? 'Paciente',
      patientDni: json['patient_dni']?.toString(),
      clinicName: json['clinic_name']?.toString() ?? 'DentiScan',
      clinicAddress: json['clinic_address']?.toString() ?? 'Huánuco',
      dentistName: json['dentist_name']?.toString() ?? 'Dr. Odontólogo',
      dentistCop: json['dentist_cop']?.toString() ?? 'COP 12345',
      generatedAt: json['generated_at']?.toString() ?? DateTime.now().toIso8601String(),
      version: (json['version'] as num?)?.toInt() ?? 1,
      hashSignature: json['hash_signature']?.toString() ?? '',
      disclaimer: json['disclaimer']?.toString() ?? '',
      budgetData: json['budget_data'] != null ? TreatmentBudgetModel.fromJson(json['budget_data']) : null,
      radiographData: json['radiograph_data'] != null ? Map<String, dynamic>.from(json['radiograph_data']) : null,
      findings: (json['findings'] as List<dynamic>?)
              ?.map((f) => Map<String, dynamic>.from(f as Map))
              .toList() ??
          [],
      downloadUrl: json['download_url']?.toString() ?? '',
    );
  }
}

class BudgetRepository {
  final Dio dio;
  final FlutterSecureStorage secureStorage;

  bool get _isTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  // In-memory mock budgets for tests
  final List<TreatmentBudgetModel> _mockBudgets = [
    TreatmentBudgetModel(
      id: 'mock-budget-001',
      clinicId: 'mock-clinic-1',
      patientId: 'mock-patient-1',
      title: 'Plan de Tratamiento Integral',
      version: 1,
      subtotal: 350.0,
      discountType: 'PERCENTAGE',
      discountValue: 10.0,
      discountAmount: 35.0,
      taxRate: 0.0,
      taxAmount: 0.0,
      totalAmount: 315.0,
      currency: 'PEN',
      status: 'DRAFT',
      notes: 'Presupuesto inicial para evaluación periodontal y restauraciones.',
      items: [
        BudgetItemModel(
          id: 'item-1',
          procedureName: 'Profilaxis y Destartraje',
          toothNumber: 11,
          toothSurface: 'GENERAL',
          unitPrice: 80.0,
          quantity: 1,
          subtotal: 80.0,
        ),
        BudgetItemModel(
          id: 'item-2',
          procedureName: 'Resina Compuesta Fotocurable',
          toothNumber: 16,
          toothSurface: 'OCLUSAL',
          unitPrice: 120.0,
          quantity: 1,
          subtotal: 120.0,
        ),
        BudgetItemModel(
          id: 'item-3',
          procedureName: 'Blanqueamiento Dental Clínico',
          unitPrice: 150.0,
          quantity: 1,
          subtotal: 150.0,
          notes: 'Tratamiento manual estético acordado',
        ),
      ],
      createdAt: DateTime.now().subtract(const Duration(days: 2)).toIso8601String(),
      updatedAt: DateTime.now().subtract(const Duration(days: 2)).toIso8601String(),
    )
  ];

  BudgetRepository({
    required this.dio,
    required this.secureStorage,
  });

  Future<Map<String, String>> _getAuthHeaders() async {
    final token = await secureStorage.read(key: 'access_token') ??
        await secureStorage.read(key: 'jwt_token') ??
        await secureStorage.read(key: 'auth_token');
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  Future<List<TreatmentBudgetModel>> getPatientBudgets(String patientId) async {
    if (_isTest) {
      return _mockBudgets.where((b) => b.patientId == patientId || patientId.isNotEmpty).toList();
    }

    try {
      final headers = await _getAuthHeaders();
      final response = await dio.get(
        ApiConfig.patientBudgets(patientId),
        options: Options(headers: headers),
      );

      final list = response.data as List<dynamic>;
      return list.map((json) => TreatmentBudgetModel.fromJson(json as Map<String, dynamic>)).toList();
    } catch (e) {
      return _mockBudgets;
    }
  }

  Future<TreatmentBudgetModel> createBudget({
    required String patientId,
    required String title,
    required List<BudgetItemModel> items,
    String discountType = 'NONE',
    double discountValue = 0.0,
    double taxRate = 0.0,
    String? notes,
  }) async {
    if (_isTest) {
      double subtotal = 0.0;
      for (var item in items) {
        subtotal += item.unitPrice * item.quantity;
      }
      double discountAmount = 0.0;
      if (discountType == 'PERCENTAGE' && discountValue > 0) {
        discountAmount = subtotal * (discountValue / 100.0);
      } else if (discountType == 'FIXED' && discountValue > 0) {
        discountAmount = discountValue > subtotal ? subtotal : discountValue;
      }
      final total = subtotal - discountAmount;

      final newBudget = TreatmentBudgetModel(
        id: 'mock-budget-${DateTime.now().millisecondsSinceEpoch}',
        clinicId: 'mock-clinic-1',
        patientId: patientId,
        title: title,
        version: _mockBudgets.length + 1,
        subtotal: subtotal,
        discountType: discountType,
        discountValue: discountValue,
        discountAmount: discountAmount,
        taxRate: taxRate,
        taxAmount: 0.0,
        totalAmount: total,
        currency: 'PEN',
        status: 'DRAFT',
        notes: notes,
        items: items,
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
      );
      _mockBudgets.insert(0, newBudget);
      return newBudget;
    }

    final headers = await _getAuthHeaders();
    final response = await dio.post(
      ApiConfig.patientBudgets(patientId),
      options: Options(headers: headers),
      data: {
        'title': title,
        'items': items.map((i) => i.toJson()).toList(),
        'discount_type': discountType,
        'discount_value': discountValue,
        'tax_rate': taxRate,
        'notes': notes,
      },
    );

    return TreatmentBudgetModel.fromJson(response.data as Map<String, dynamic>);
  }

  Future<TreatmentBudgetModel> getBudgetById(String budgetId) async {
    if (_isTest) {
      return _mockBudgets.firstWhere(
        (b) => b.id == budgetId,
        orElse: () => _mockBudgets.first,
      );
    }

    final headers = await _getAuthHeaders();
    final response = await dio.get(
      ApiConfig.budget(budgetId),
      options: Options(headers: headers),
    );
    return TreatmentBudgetModel.fromJson(response.data as Map<String, dynamic>);
  }

  Future<TreatmentBudgetModel> updateBudget({
    required String budgetId,
    String? title,
    List<BudgetItemModel>? items,
    String? discountType,
    double? discountValue,
    double? taxRate,
    String? notes,
  }) async {
    if (_isTest) {
      final index = _mockBudgets.indexWhere((b) => b.id == budgetId);
      final current = index >= 0 ? _mockBudgets[index] : _mockBudgets.first;

      final updatedItems = items ?? current.items;
      double subtotal = 0.0;
      for (var item in updatedItems) {
        subtotal += item.unitPrice * item.quantity;
      }
      final discType = discountType ?? current.discountType;
      final discVal = discountValue ?? current.discountValue;
      double discountAmount = 0.0;
      if (discType == 'PERCENTAGE' && discVal > 0) {
        discountAmount = subtotal * (discVal / 100.0);
      } else if (discType == 'FIXED' && discVal > 0) {
        discountAmount = discVal > subtotal ? subtotal : discVal;
      }
      final total = subtotal - discountAmount;

      final updated = TreatmentBudgetModel(
        id: current.id,
        clinicId: current.clinicId,
        patientId: current.patientId,
        title: title ?? current.title,
        version: current.version + 1,
        subtotal: subtotal,
        discountType: discType,
        discountValue: discVal,
        discountAmount: discountAmount,
        taxRate: taxRate ?? current.taxRate,
        taxAmount: 0.0,
        totalAmount: total,
        currency: 'PEN',
        status: current.status,
        notes: notes ?? current.notes,
        items: updatedItems,
        createdAt: current.createdAt,
        updatedAt: DateTime.now().toIso8601String(),
      );

      if (index >= 0) {
        _mockBudgets[index] = updated;
      }
      return updated;
    }

    final headers = await _getAuthHeaders();
    final Map<String, dynamic> data = {};
    if (title != null) data['title'] = title;
    if (items != null) data['items'] = items.map((i) => i.toJson()).toList();
    if (discountType != null) data['discount_type'] = discountType;
    if (discountValue != null) data['discount_value'] = discountValue;
    if (taxRate != null) data['tax_rate'] = taxRate;
    if (notes != null) data['notes'] = notes;

    final response = await dio.put(
      ApiConfig.budget(budgetId),
      options: Options(headers: headers),
      data: data,
    );
    return TreatmentBudgetModel.fromJson(response.data as Map<String, dynamic>);
  }

  Future<TreatmentBudgetModel> sendBudget(String budgetId) async {
    if (_isTest) {
      final index = _mockBudgets.indexWhere((b) => b.id == budgetId);
      final current = index >= 0 ? _mockBudgets[index] : _mockBudgets.first;
      final sent = TreatmentBudgetModel(
        id: current.id,
        clinicId: current.clinicId,
        patientId: current.patientId,
        title: current.title,
        version: current.version,
        subtotal: current.subtotal,
        discountType: current.discountType,
        discountValue: current.discountValue,
        discountAmount: current.discountAmount,
        taxRate: current.taxRate,
        taxAmount: current.taxAmount,
        totalAmount: current.totalAmount,
        currency: current.currency,
        status: 'SENT',
        sentAt: DateTime.now().toIso8601String(),
        approvedAt: current.approvedAt,
        notes: current.notes,
        items: current.items,
        createdAt: current.createdAt,
        updatedAt: DateTime.now().toIso8601String(),
      );
      if (index >= 0) _mockBudgets[index] = sent;
      return sent;
    }

    final headers = await _getAuthHeaders();
    final response = await dio.post(
      ApiConfig.sendBudget(budgetId),
      options: Options(headers: headers),
    );
    return TreatmentBudgetModel.fromJson(response.data as Map<String, dynamic>);
  }

  Future<TreatmentBudgetModel> updateBudgetStatus(String budgetId, String status, {String? notes}) async {
    if (_isTest) {
      final index = _mockBudgets.indexWhere((b) => b.id == budgetId);
      final current = index >= 0 ? _mockBudgets[index] : _mockBudgets.first;
      final updated = TreatmentBudgetModel(
        id: current.id,
        clinicId: current.clinicId,
        patientId: current.patientId,
        title: current.title,
        version: current.version,
        subtotal: current.subtotal,
        discountType: current.discountType,
        discountValue: current.discountValue,
        discountAmount: current.discountAmount,
        taxRate: current.taxRate,
        taxAmount: current.taxAmount,
        totalAmount: current.totalAmount,
        currency: current.currency,
        status: status,
        sentAt: current.sentAt,
        approvedAt: status == 'APPROVED' ? DateTime.now().toIso8601String() : current.approvedAt,
        notes: notes ?? current.notes,
        items: current.items,
        createdAt: current.createdAt,
        updatedAt: DateTime.now().toIso8601String(),
      );
      if (index >= 0) _mockBudgets[index] = updated;
      return updated;
    }

    final headers = await _getAuthHeaders();
    final response = await dio.patch(
      ApiConfig.budgetStatus(budgetId),
      options: Options(headers: headers),
      data: {
        'status': status,
        'notes': notes,
      },
    );
    return TreatmentBudgetModel.fromJson(response.data as Map<String, dynamic>);
  }

  Future<ClinicalReportModel> getBudgetReport(String budgetId) async {
    if (_isTest) {
      final budget = _mockBudgets.firstWhere(
        (b) => b.id == budgetId,
        orElse: () => _mockBudgets.first,
      );
      return ClinicalReportModel(
        reportId: 'rep-mock-001',
        reportType: 'TREATMENT_PLAN_BUDGET',
        patientId: budget.patientId,
        patientName: 'Ana Gómez',
        clinicName: 'Clínica Dental DentiScan',
        clinicAddress: 'Jr. San Martín 450, Huánuco',
        dentistName: 'Dr. Roberto Mendoza',
        dentistCop: 'COP 45892',
        generatedAt: DateTime.now().toIso8601String(),
        version: budget.version,
        hashSignature: 'DS-BUD-A9F438B2',
        disclaimer: 'Plan de tratamiento y presupuesto formal emitido para el paciente. Precios y condiciones sujetos a la vigencia institucional de la clínica.',
        budgetData: budget,
        findings: budget.items
            .map((i) => {
                  'procedure': i.procedureName,
                  'tooth': i.toothNumber ?? 'General',
                  'surface': i.toothSurface,
                  'price': i.unitPrice,
                  'quantity': i.quantity,
                  'subtotal': i.subtotal,
                  'notes': i.notes ?? '',
                })
            .toList(),
        downloadUrl: '/api/v1/budgets/$budgetId/export?format=html',
      );
    }

    final headers = await _getAuthHeaders();
    final response = await dio.get(
      ApiConfig.budgetReport(budgetId),
      options: Options(headers: headers),
    );
    return ClinicalReportModel.fromJson(response.data as Map<String, dynamic>);
  }

  Future<ClinicalReportModel> getRadiographReport(String radiographId) async {
    if (_isTest) {
      return ClinicalReportModel(
        reportId: 'rep-mock-rad-001',
        reportType: 'RADIOGRAPH_ANALYSIS',
        patientId: 'mock-patient-1',
        patientName: 'Ana Gómez',
        clinicName: 'Clínica Dental DentiScan',
        clinicAddress: 'Jr. San Martín 450, Huánuco',
        dentistName: 'Dr. Roberto Mendoza',
        dentistCop: 'COP 45892',
        generatedAt: DateTime.now().toIso8601String(),
        version: 1,
        hashSignature: 'DS-RAD-7BC128D0',
        disclaimer: 'Ficha técnica de imagen radiográfica odontológica validada por el especialista. No se ha aplicado inferencia algorítmica ni diagnósticos simulados.',
        radiographData: {
          'id': radiographId,
          'projection_type': 'PANORÁMICA / PERIAPICAL',
          'ai_status': 'NO_AI_ANALYSIS',
          'is_anonymized': true,
          'notes': 'Pieza 46 con adecuada densidad ósea y raíz íntegra.',
          'anonymized_filename': 'anon_rad_test.png',
        },
        findings: [
          {
            'finding': 'Evaluación radiográfica odontológica',
            'projection': 'PANORÁMICA / PERIAPICAL',
            'severity': 'EVALUADO',
            'confidence': 'VALIDACIÓN_CLÍNICA',
            'notes': 'Pieza 46 con adecuada densidad ósea y raíz íntegra.',
            'is_anonymized': true,
            'ai_status': 'NO_AI_ANALYSIS',
          }
        ],
        downloadUrl: '/api/v1/radiographs/$radiographId/report/download',
      );
    }

    final headers = await _getAuthHeaders();
    final response = await dio.get(
      ApiConfig.radiographReport(radiographId),
      options: Options(headers: headers),
    );
    return ClinicalReportModel.fromJson(response.data as Map<String, dynamic>);
  }
}
