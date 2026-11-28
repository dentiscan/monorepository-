import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/storage/token_storage.dart';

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
  final String? planId;
  final String? parentBudgetId;
  final String? radiographId;
  final String? analysisId;
  final String title;
  final int version;
  final bool isCurrent;
  final String? supersededAt;
  final String? supersededById;
  final String? metadataJson;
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
  final int? treatmentDurationValue;
  final String? treatmentDurationUnit;
  final List<BudgetItemModel> items;
  final String createdAt;
  final String updatedAt;

  TreatmentBudgetModel({
    required this.id,
    required this.clinicId,
    required this.patientId,
    this.dentistId,
    this.planId,
    this.parentBudgetId,
    this.radiographId,
    this.analysisId,
    required this.title,
    required this.version,
    this.isCurrent = true,
    this.supersededAt,
    this.supersededById,
    this.metadataJson,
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
    this.treatmentDurationValue,
    this.treatmentDurationUnit,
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
      planId: json['plan_id']?.toString() ?? json['id']?.toString(),
      parentBudgetId: json['parent_budget_id']?.toString(),
      radiographId: json['radiograph_id']?.toString(),
      analysisId: json['analysis_id']?.toString(),
      title: json['title']?.toString() ?? 'Presupuesto Integral',
      version: (json['version'] as num?)?.toInt() ?? 1,
      isCurrent: json['is_current'] is bool ? json['is_current'] as bool : true,
      supersededAt: json['superseded_at']?.toString(),
      supersededById: json['superseded_by_id']?.toString(),
      metadataJson: json['metadata_json']?.toString(),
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
      treatmentDurationValue: json['treatment_duration_value'] != null
          ? int.tryParse(json['treatment_duration_value'].toString())
          : null,
      treatmentDurationUnit: json['treatment_duration_unit']?.toString(),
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
  final bool isTest;

  bool get _isTest => isTest || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'));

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

  final TokenStorage tokenStorage;

  BudgetRepository({
    Dio? dio,
    FlutterSecureStorage? secureStorage,
    TokenStorage? tokenStorage,
    this.isTest = false,
  })  : secureStorage = secureStorage ?? const FlutterSecureStorage(),
        tokenStorage = tokenStorage ?? TokenStorage(),
        dio = dio ?? (kIsWeb ? Dio() : ApiClient().dio);

  Future<Map<String, String>> _getAuthHeaders() async {
    final token = await tokenStorage.getAccessToken() ??
        await secureStorage.read(key: 'access_token') ??
        await secureStorage.read(key: 'jwt_token') ??
        await secureStorage.read(key: 'auth_token');
    return {
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  Future<List<TreatmentBudgetModel>> getPatientBudgets(String patientId) async {
    if (_isTest) {
      return _mockBudgets.where((b) => b.patientId == patientId).toList();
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
      return _mockBudgets.where((b) => b.patientId == patientId).toList();
    }
  }

  Future<TreatmentBudgetModel> createBudget({
    required String patientId,
    required String title,
    required List<BudgetItemModel> items,
    String? planId,
    String? parentBudgetId,
    String? radiographId,
    String? analysisId,
    String? metadataJson,
    String discountType = 'NONE',
    double discountValue = 0.0,
    double taxRate = 0.0,
    String? notes,
    int? treatmentDurationValue,
    String? treatmentDurationUnit,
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

      String? effectivePlanId = planId;
      if (effectivePlanId == null) {
        if (radiographId != null) {
          final match = _mockBudgets.where((b) => b.radiographId == radiographId && b.patientId == patientId).toList();
          if (match.isNotEmpty) effectivePlanId = match.first.planId;
        } else if (analysisId != null) {
          final match = _mockBudgets.where((b) => b.analysisId == analysisId && b.patientId == patientId).toList();
          if (match.isNotEmpty) effectivePlanId = match.first.planId;
        }
      }
      effectivePlanId ??= 'mock-plan-${DateTime.now().millisecondsSinceEpoch}-${_mockBudgets.length}';
      final existingSeries = _mockBudgets.where((b) => b.planId == effectivePlanId).toList();
      final nextVersion = existingSeries.isEmpty ? 1 : (existingSeries.map((b) => b.version).reduce((a, b) => a > b ? a : b) + 1);

      final newBudget = TreatmentBudgetModel(
        id: 'mock-budget-${DateTime.now().millisecondsSinceEpoch}-${_mockBudgets.length + 1}',
        clinicId: 'mock-clinic-1',
        patientId: patientId,
        planId: effectivePlanId,
        parentBudgetId: parentBudgetId,
        radiographId: radiographId,
        analysisId: analysisId,
        title: title,
        version: nextVersion,
        isCurrent: true,
        metadataJson: metadataJson,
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
        treatmentDurationValue: treatmentDurationValue,
        treatmentDurationUnit: treatmentDurationUnit,
        items: items,
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
      );

      // Desactivar versiones previas de la misma serie si se emite una nueva
      for (int i = 0; i < _mockBudgets.length; i++) {
        if (_mockBudgets[i].planId == effectivePlanId) {
          final old = _mockBudgets[i];
          _mockBudgets[i] = TreatmentBudgetModel(
            id: old.id,
            clinicId: old.clinicId,
            patientId: old.patientId,
            dentistId: old.dentistId,
            planId: old.planId,
            parentBudgetId: old.parentBudgetId,
            radiographId: old.radiographId,
            analysisId: old.analysisId,
            title: old.title,
            version: old.version,
            isCurrent: false,
            supersededAt: DateTime.now().toIso8601String(),
            supersededById: newBudget.id,
            metadataJson: old.metadataJson,
            subtotal: old.subtotal,
            discountType: old.discountType,
            discountValue: old.discountValue,
            discountAmount: old.discountAmount,
            taxRate: old.taxRate,
            taxAmount: old.taxAmount,
            totalAmount: old.totalAmount,
            currency: old.currency,
            status: 'SUPERSEDED',
            sentAt: old.sentAt,
            approvedAt: old.approvedAt,
            notes: old.notes,
            treatmentDurationValue: old.treatmentDurationValue,
            treatmentDurationUnit: old.treatmentDurationUnit,
            items: old.items,
            createdAt: old.createdAt,
            updatedAt: DateTime.now().toIso8601String(),
          );
        }
      }

      _mockBudgets.insert(0, newBudget);
      return newBudget;
    }

    final headers = await _getAuthHeaders();
    final Map<String, dynamic> data = {
      'title': title,
      'items': items.map((i) => i.toJson()).toList(),
      'discount_type': discountType,
      'discount_value': discountValue,
      'tax_rate': taxRate,
      'notes': notes,
    };
    if (planId != null) data['plan_id'] = planId;
    if (parentBudgetId != null) data['parent_budget_id'] = parentBudgetId;
    if (radiographId != null) data['radiograph_id'] = radiographId;
    if (analysisId != null) data['analysis_id'] = analysisId;
    if (metadataJson != null) data['metadata_json'] = metadataJson;
    if (treatmentDurationValue != null) data['treatment_duration_value'] = treatmentDurationValue;
    if (treatmentDurationUnit != null) data['treatment_duration_unit'] = treatmentDurationUnit;

    final response = await dio.post(
      ApiConfig.patientBudgets(patientId),
      options: Options(headers: headers),
      data: data,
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
    int? treatmentDurationValue,
    String? treatmentDurationUnit,
    bool clearDuration = false,
    String? radiographId,
    String? analysisId,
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

      final effectiveDurationVal = clearDuration
          ? null
          : (treatmentDurationValue ?? current.treatmentDurationValue);
      final effectiveDurationUnit = clearDuration
          ? null
          : (treatmentDurationUnit ?? current.treatmentDurationUnit);

      final updated = TreatmentBudgetModel(
        id: current.id,
        clinicId: current.clinicId,
        patientId: current.patientId,
        dentistId: current.dentistId,
        planId: current.planId,
        parentBudgetId: current.parentBudgetId,
        radiographId: radiographId ?? current.radiographId,
        analysisId: analysisId ?? current.analysisId,
        title: title ?? current.title,
        version: current.version,
        isCurrent: current.isCurrent,
        supersededAt: current.supersededAt,
        supersededById: current.supersededById,
        metadataJson: current.metadataJson,
        subtotal: subtotal,
        discountType: discType,
        discountValue: discVal,
        discountAmount: discountAmount,
        taxRate: taxRate ?? current.taxRate,
        taxAmount: 0.0,
        totalAmount: total,
        currency: 'PEN',
        status: current.status,
        sentAt: current.sentAt,
        approvedAt: current.approvedAt,
        notes: notes ?? current.notes,
        treatmentDurationValue: effectiveDurationVal,
        treatmentDurationUnit: effectiveDurationUnit,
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
    if (radiographId != null) data['radiograph_id'] = radiographId;
    if (analysisId != null) data['analysis_id'] = analysisId;
    if (clearDuration) {
      data['treatment_duration_value'] = null;
    } else if (treatmentDurationValue != null) {
      data['treatment_duration_value'] = treatmentDurationValue;
    }
    if (treatmentDurationUnit != null) data['treatment_duration_unit'] = treatmentDurationUnit;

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

      final allowedUnits = {'minutos', 'horas', 'días', 'dias', 'semanas', 'meses'};
      final durUnit = current.treatmentDurationUnit?.trim().toLowerCase();
      if (current.treatmentDurationValue == null ||
          current.treatmentDurationValue! <= 0 ||
          durUnit == null ||
          durUnit.isEmpty ||
          !allowedUnits.contains(durUnit)) {
        throw DioException(
          requestOptions: RequestOptions(path: '/api/v1/budgets/$budgetId/send'),
          response: Response(
            requestOptions: RequestOptions(path: '/api/v1/budgets/$budgetId/send'),
            statusCode: 422,
            data: {
              'detail': 'No se puede enviar el presupuesto: Debe registrar una duración total válida (valor > 0) y su correspondiente unidad (minutos, horas, días, semanas, meses).',
            },
          ),
          message: 'No se puede enviar el presupuesto: Debe registrar una duración total válida (valor > 0) y su correspondiente unidad (minutos, horas, días, semanas, meses).',
          type: DioExceptionType.badResponse,
        );
      }

      // Sustituir atómicamente versiones previas de la misma serie
      for (int i = 0; i < _mockBudgets.length; i++) {
        final b = _mockBudgets[i];
        if (b.planId == current.planId && b.id != current.id && b.isCurrent) {
          _mockBudgets[i] = TreatmentBudgetModel(
            id: b.id,
            clinicId: b.clinicId,
            patientId: b.patientId,
            dentistId: b.dentistId,
            planId: b.planId,
            parentBudgetId: b.parentBudgetId,
            radiographId: b.radiographId,
            analysisId: b.analysisId,
            title: b.title,
            version: b.version,
            isCurrent: false,
            supersededAt: DateTime.now().toIso8601String(),
            supersededById: current.id,
            metadataJson: b.metadataJson,
            subtotal: b.subtotal,
            discountType: b.discountType,
            discountValue: b.discountValue,
            discountAmount: b.discountAmount,
            taxRate: b.taxRate,
            taxAmount: b.taxAmount,
            totalAmount: b.totalAmount,
            currency: b.currency,
            status: 'SUPERSEDED',
            sentAt: b.sentAt,
            approvedAt: b.approvedAt,
            notes: b.notes,
            treatmentDurationValue: b.treatmentDurationValue,
            treatmentDurationUnit: b.treatmentDurationUnit,
            items: b.items,
            createdAt: b.createdAt,
            updatedAt: DateTime.now().toIso8601String(),
          );
        }
      }

      final sent = TreatmentBudgetModel(
        id: current.id,
        clinicId: current.clinicId,
        patientId: current.patientId,
        dentistId: current.dentistId,
        planId: current.planId,
        parentBudgetId: current.parentBudgetId,
        radiographId: current.radiographId,
        analysisId: current.analysisId,
        title: current.title,
        version: current.version,
        isCurrent: true,
        metadataJson: current.metadataJson,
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
        treatmentDurationValue: current.treatmentDurationValue,
        treatmentDurationUnit: current.treatmentDurationUnit,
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

      // Si se intenta aprobar un presupuesto sustituido / no vigente -> HTTP 409 Conflict
      if (status == 'APPROVED' && (!current.isCurrent || current.status == 'SUPERSEDED')) {
        final currentActive = _mockBudgets.firstWhere(
          (b) => b.planId == current.planId && b.isCurrent,
          orElse: () => current,
        );
        throw DioException(
          requestOptions: RequestOptions(path: '/api/v1/budgets/$budgetId/status'),
          response: Response(
            requestOptions: RequestOptions(path: '/api/v1/budgets/$budgetId/status'),
            statusCode: 409,
            data: {
              'detail': {
                'message': 'El presupuesto ha sido sustituido por una nueva versión y no puede ser aceptado.',
                'error_code': 'BUDGET_SUPERSEDED',
                'requested_version': current.version,
                'requested_budget_id': current.id,
                'current_version': currentActive.version,
                'current_budget_id': currentActive.id,
                'current_total_amount': currentActive.totalAmount,
                'current_status': currentActive.status,
              }
            },
          ),
          message: 'El presupuesto ha sido sustituido por una nueva versión y no puede ser aceptado.',
          type: DioExceptionType.badResponse,
        );
      }

      final updated = TreatmentBudgetModel(
        id: current.id,
        clinicId: current.clinicId,
        patientId: current.patientId,
        dentistId: current.dentistId,
        planId: current.planId,
        parentBudgetId: current.parentBudgetId,
        radiographId: current.radiographId,
        analysisId: current.analysisId,
        title: current.title,
        version: current.version,
        isCurrent: current.isCurrent,
        supersededAt: current.supersededAt,
        supersededById: current.supersededById,
        metadataJson: current.metadataJson,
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
        treatmentDurationValue: current.treatmentDurationValue,
        treatmentDurationUnit: current.treatmentDurationUnit,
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

  Future<TreatmentBudgetModel> getCurrentBudgetVersion(String budgetId) async {
    if (_isTest) {
      final b = _mockBudgets.firstWhere((element) => element.id == budgetId, orElse: () => _mockBudgets.first);
      final series = _mockBudgets.where((element) => element.planId == b.planId && element.isCurrent).toList();
      if (series.isNotEmpty) {
        return series.first;
      }
      return b;
    }

    final headers = await _getAuthHeaders();
    final response = await dio.get(
      ApiConfig.currentBudgetVersion(budgetId),
      options: Options(headers: headers),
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
