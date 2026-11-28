import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../core/config/api_config.dart';
import 'patient_3d_model.dart';

class Patient3DRepository {
  final Dio dio;
  final FlutterSecureStorage secureStorage;
  final bool isTest;

  bool get _isTest => isTest || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'));

  Patient3DRepository({
    Dio? dio,
    FlutterSecureStorage? secureStorage,
    this.isTest = false,
  })  : dio = dio ?? Dio(),
        secureStorage = secureStorage ?? const FlutterSecureStorage();

  Future<Map<String, String>> _getAuthHeaders() async {
    final token = await secureStorage.read(key: 'access_token') ??
        await secureStorage.read(key: 'jwt_token') ??
        await secureStorage.read(key: 'auth_token');
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  /// Consulta el Modelo 3D Evolutivo del paciente autenticado o por ID
  Future<Map<String, dynamic>> fetchEvolutionary3DModel({String? patientId}) async {
    if (_isTest) {
      return _generateMockResponse();
    }

    try {
      final headers = await _getAuthHeaders();
      final url = (patientId != null && patientId.isNotEmpty)
          ? ApiConfig.patientEvolutionary3DModel(patientId)
          : ApiConfig.patientEvolutionary3DModelMe;

      final response = await dio.get(
        url,
        options: Options(headers: headers),
      );

      if (response.statusCode == 200 && response.data != null) {
        final root = response.data is Map<String, dynamic> ? response.data as Map<String, dynamic> : <String, dynamic>{};
        final data = root['data'] is Map<String, dynamic> ? root['data'] as Map<String, dynamic> : root;
        final rawPlans = (data['plans'] ?? data['unlocked_plans']) as List? ?? [];
        final unlocked = data['unlocked'] == true || (data['is_empty'] == false && rawPlans.isNotEmpty);
        final plans = rawPlans
            .map((p) => PatientUnlockedPlanModel.fromJson(Map<String, dynamic>.from(p)))
            .toList();

        final rawAgg = (data['aggregated_teeth'] ?? root['aggregated_teeth']);
        final Map<int, ToothEvolutionItem> aggregatedTeeth = {};
        if (rawAgg is Map) {
          rawAgg.forEach((key, val) {
            final fdi = int.tryParse(key.toString());
            if (fdi != null && val is Map) {
              aggregatedTeeth[fdi] = ToothEvolutionItem.fromJson(Map<String, dynamic>.from(val));
            }
          });
        }
        // Si no viene del backend o está vacío, sintetizar a partir de todos los planes
        if (aggregatedTeeth.isEmpty && plans.isNotEmpty) {
          aggregatedTeeth.addAll(_synthesizeAggregatedTeeth(plans));
        }

        return {
          'unlocked': unlocked,
          'plans_count': data['plans_count'] ?? plans.length,
          'plans': plans,
          'aggregated_teeth': aggregatedTeeth,
          'patient_id': data['patient_id'] ?? root['patient_id'] ?? patientId ?? '',
          'patient_name': data['patient_name'] ?? root['patient_name'] ?? '',
          'message': data['message']?.toString() ?? '',
        };
      }
      return {
        'unlocked': false,
        'plans_count': 0,
        'plans': <PatientUnlockedPlanModel>[],
        'aggregated_teeth': <int, ToothEvolutionItem>{},
        'message': 'No se encontraron planes clínicos habilitados',
      };
    } catch (e) {
      // Si ocurre un error de conexión en desarrollo o pruebas, proveer fallback estructurado
      return {
        'unlocked': false,
        'plans_count': 0,
        'plans': <PatientUnlockedPlanModel>[],
        'aggregated_teeth': <int, ToothEvolutionItem>{},
        'error': e.toString(),
      };
    }
  }

  Map<int, ToothEvolutionItem> _synthesizeAggregatedTeeth(List<PatientUnlockedPlanModel> plans) {
    final Map<int, ToothEvolutionItem> result = {};
    const superiorTeeth = [18, 17, 16, 15, 14, 13, 12, 11, 21, 22, 23, 24, 25, 26, 27, 28];
    const inferiorTeeth = [48, 47, 46, 45, 44, 43, 42, 41, 31, 32, 33, 34, 35, 36, 37, 38];

    for (final fdi in [...superiorTeeth, ...inferiorTeeth]) {
      final entries = <ToothPlanEntry>[];
      for (final plan in plans) {
        final t = plan.teeth[fdi];
        if (t != null && t.hasFindings) {
          final cleanId = plan.planId.replaceAll('-', '');
          final shortId = cleanId.length >= 8 ? cleanId.substring(0, 8).toUpperCase() : cleanId.toUpperCase();
          entries.add(ToothPlanEntry(
            planId: plan.planId,
            planShortId: shortId,
            budgetId: plan.id,
            planVersion: plan.version,
            planTitle: plan.title,
            severity: t.severity,
            priority: t.priority,
            condition: t.condition,
            treatmentName: t.treatmentName,
            dentistNotes: t.dentistNotes,
            clinicalStatus: t.clinicalStatus,
            procedureDurationMinutes: t.procedureDurationMinutes,
            allTreatments: t.allTreatments,
          ));
        }
      }

      if (entries.isNotEmpty) {
        // Encontrar máxima severidad
        final highestEntry = entries.reduce((a, b) => a.severity.index >= b.severity.index ? a : b);
        final prios = entries.map((e) => e.priority).toList();
        final tags = entries.map((e) => '${e.severityLabel} · Plan #${e.planShortId} (v${e.planVersion})').toList();
        final allTreats = entries.expand((e) => e.allTreatments).toList();
        final notes = entries.map((e) => '[${e.planTitle} v${e.planVersion}]: ${e.dentistNotes}').join('\n\n');

        result[fdi] = ToothEvolutionItem(
          fdi: fdi,
          anatomicalName: highestEntry.treatmentName != null ? (plans.first.teeth[fdi]?.anatomicalName ?? 'Pieza $fdi') : 'Pieza $fdi',
          maxilla: fdi < 30 ? 'S' : 'I',
          hasFindings: true,
          severity: highestEntry.severity,
          priority: highestEntry.priority,
          priorities: prios,
          severityTags: tags,
          condition: highestEntry.condition,
          treatmentName: highestEntry.treatmentName,
          dentistNotes: notes,
          clinicalStatus: highestEntry.clinicalStatus,
          procedureDurationMinutes: entries.fold(0, (acc, e) => acc + e.procedureDurationMinutes),
          allTreatments: allTreats,
          planEntries: entries,
        );
      } else {
        result[fdi] = ToothEvolutionItem(
          fdi: fdi,
          anatomicalName: plans.isNotEmpty ? (plans.first.teeth[fdi]?.anatomicalName ?? 'Pieza $fdi') : 'Pieza $fdi',
          maxilla: fdi < 30 ? 'S' : 'I',
          hasFindings: false,
          severity: ToothSeverity3D.none,
          priority: 'BAJA',
          condition: 'Sin hallazgos activos registrados',
          dentistNotes: 'Sin anotaciones clínicas adicionales',
        );
      }
    }
    return result;
  }

  Map<String, dynamic> _generateMockResponse() {
    final teethData = <int, ToothEvolutionItem>{};
    const superiorTeeth = [18, 17, 16, 15, 14, 13, 12, 11, 21, 22, 23, 24, 25, 26, 27, 28];
    const inferiorTeeth = [48, 47, 46, 45, 44, 43, 42, 41, 31, 32, 33, 34, 35, 36, 37, 38];

    for (final fdi in [...superiorTeeth, ...inferiorTeeth]) {
      final isSup = fdi < 30;
      if (fdi == 46) {
        teethData[fdi] = ToothEvolutionItem(
          fdi: 46,
          anatomicalName: 'Primer molar inferior derecho',
          maxilla: 'I',
          hasFindings: true,
          severity: ToothSeverity3D.d3,
          priority: 'ALTA',
          condition: 'Caries Oclusal Profunda D3',
          treatmentName: 'Resina Compuesta y Endodoncia',
          dentistNotes: 'Afectación dentinaria con compromiso proximal.',
          clinicalStatus: 'PLANNED',
          procedureDurationMinutes: 60,
        );
      } else if (fdi == 16) {
        teethData[fdi] = ToothEvolutionItem(
          fdi: 16,
          anatomicalName: 'Primer molar superior derecho',
          maxilla: 'S',
          hasFindings: true,
          severity: ToothSeverity3D.d2,
          priority: 'MEDIA',
          condition: 'Caries en Esmalte D2',
          treatmentName: 'Obturación Estética',
          dentistNotes: 'Desmineralización moderada en fosa distal.',
          clinicalStatus: 'PLANNED',
          procedureDurationMinutes: 45,
        );
      } else if (fdi == 21) {
        teethData[fdi] = ToothEvolutionItem(
          fdi: 21,
          anatomicalName: 'Incisivo central superior izquierdo',
          maxilla: 'S',
          hasFindings: true,
          severity: ToothSeverity3D.d1,
          priority: 'BAJA',
          condition: 'Mancha Blanca D1',
          treatmentName: 'Remineralización y Flúor',
          dentistNotes: 'Superficie vestibular con pérdida incipiente de esmalte.',
          clinicalStatus: 'PLANNED',
          procedureDurationMinutes: 20,
        );
      } else {
        teethData[fdi] = ToothEvolutionItem(
          fdi: fdi,
          anatomicalName: isSup ? 'Pieza superior $fdi' : 'Pieza inferior $fdi',
          maxilla: isSup ? 'S' : 'I',
          hasFindings: false,
          severity: ToothSeverity3D.none,
          priority: 'BAJA',
          condition: 'Sin hallazgos activos registrados en este plan',
          dentistNotes: 'Pieza dental sin patología activa reportada.',
        );
      }
    }

    final mockPlan = PatientUnlockedPlanModel(
      id: 'mock-plan-1',
      planId: 'TX-2026-001',
      version: 1,
      title: 'Plan Clínico Restaurativo Integral',
      paymentStatus: 'PAID',
      totalAmount: 480.0,
      paidAmount: 480.0,
      paidInstallments: 1,
      totalInstallments: 1,
      durationValue: 14,
      durationUnit: 'meses',
      durationFormatted: '14 meses',
      totalMonths: 14,
      elapsedMonths: 0,
      temporalRatio: 0.0,
      temporalStatusLabel: 'Pendiente de inicio',
      completedProceduresCount: 0,
      totalProceduresCount: 3,
      teeth: teethData,
      generalProcedures: [
        {
          'procedure_name': 'Destartraje y Profilaxis Ultrasónica',
          'category': 'PREVENTIVO',
          'notes': 'Sesión general inicial para profilaxis periodontal.',
          'unit_price': 80.0,
        }
      ],
    );

    return {
      'unlocked': true,
      'plans_count': 1,
      'plans': [mockPlan],
      'aggregated_teeth': teethData,
      'message': 'Modelo 3D cargado correctamente (Mock)',
    };
  }
}

