import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../core/config/api_config.dart';

class IntraoralFindingModel {
  final String label;
  final String labelEs;
  final double confidence;
  final List<int> box;
  final Map<String, dynamic> boxNormalized;
  final List<dynamic> polygonsPixel;
  final List<dynamic> polygonsNormalized;
  final String sourceModel;

  IntraoralFindingModel({
    required this.label,
    required this.labelEs,
    required this.confidence,
    required this.box,
    required this.boxNormalized,
    this.polygonsPixel = const [],
    this.polygonsNormalized = const [],
    required this.sourceModel,
  });

  factory IntraoralFindingModel.fromJson(Map<String, dynamic> json) {
    return IntraoralFindingModel(
      label: json['label']?.toString() ?? 'Hallazgo',
      labelEs:
          json['label_es']?.toString() ??
          json['label']?.toString() ??
          'Hallazgo preliminar',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      box:
          (json['box'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          [0, 0, 0, 0],
      boxNormalized: json['box_normalized'] is Map
          ? Map<String, dynamic>.from(json['box_normalized'] as Map)
          : {},
      polygonsPixel: (json['polygons_pixel'] as List<dynamic>?) ?? [],
      polygonsNormalized: (json['polygons_normalized'] as List<dynamic>?) ?? [],
      sourceModel: json['source_model']?.toString() ?? 'yolo11n',
    );
  }

  Map<String, dynamic> toJson() => {
    'label': label,
    'label_es': labelEs,
    'confidence': confidence,
    'box': box,
    'box_normalized': boxNormalized,
    'polygons_pixel': polygonsPixel,
    'polygons_normalized': polygonsNormalized,
    'source_model': sourceModel,
  };
}

class IntraoralToothSegmentationModel {
  final String label;
  final String labelEs;
  final double confidence;
  final List<int> box;
  final Map<String, dynamic> boxNormalized;
  final List<dynamic> polygonsPixel;
  final List<dynamic> polygonsNormalized;
  final String sourceModel;

  IntraoralToothSegmentationModel({
    required this.label,
    required this.labelEs,
    required this.confidence,
    required this.box,
    required this.boxNormalized,
    this.polygonsPixel = const [],
    this.polygonsNormalized = const [],
    required this.sourceModel,
  });

  factory IntraoralToothSegmentationModel.fromJson(Map<String, dynamic> json) {
    return IntraoralToothSegmentationModel(
      label: json['label']?.toString() ?? 'Tooth',
      labelEs: json['label_es']?.toString() ?? 'Pieza dental',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      box:
          (json['box'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          [0, 0, 0, 0],
      boxNormalized: json['box_normalized'] is Map
          ? Map<String, dynamic>.from(json['box_normalized'] as Map)
          : {},
      polygonsPixel: (json['polygons_pixel'] as List<dynamic>?) ?? [],
      polygonsNormalized: (json['polygons_normalized'] as List<dynamic>?) ?? [],
      sourceModel: json['source_model']?.toString() ?? 'yolo11n_seg',
    );
  }

  Map<String, dynamic> toJson() => {
    'label': label,
    'label_es': labelEs,
    'confidence': confidence,
    'box': box,
    'box_normalized': boxNormalized,
    'polygons_pixel': polygonsPixel,
    'polygons_normalized': polygonsNormalized,
    'source_model': sourceModel,
  };
}

class IntraoralViewResultModel {
  final String photoView;
  final String imageUrl;
  final String analysisId;
  final Map<String, dynamic> imageQuality;
  final Map<String, dynamic> triage;
  final List<IntraoralFindingModel> findings;
  final List<IntraoralToothSegmentationModel> toothSegmentations;
  final Map<String, dynamic> summary;

  int? get imageWidth =>
      (imageQuality['width'] as num?)?.toInt() ??
      (imageQuality['original_width'] as num?)?.toInt();
  int? get imageHeight =>
      (imageQuality['height'] as num?)?.toInt() ??
      (imageQuality['original_height'] as num?)?.toInt();

  IntraoralViewResultModel({
    required this.photoView,
    required this.imageUrl,
    required this.analysisId,
    required this.imageQuality,
    required this.triage,
    required this.findings,
    required this.toothSegmentations,
    required this.summary,
  });

  factory IntraoralViewResultModel.fromJson(Map<String, dynamic> json) {
    return IntraoralViewResultModel(
      photoView: json['photo_view']?.toString() ?? 'unspecified',
      imageUrl: json['image_url']?.toString() ?? '',
      analysisId: json['analysis_id']?.toString() ?? '',
      imageQuality: json['image_quality'] is Map
          ? Map<String, dynamic>.from(json['image_quality'] as Map)
          : {},
      triage: json['triage_classification'] is Map
          ? Map<String, dynamic>.from(json['triage_classification'] as Map)
          : {},
      findings:
          (json['findings'] as List<dynamic>?)
              ?.map(
                (f) => IntraoralFindingModel.fromJson(
                  Map<String, dynamic>.from(f as Map),
                ),
              )
              .toList() ??
          [],
      toothSegmentations:
          (json['tooth_segmentations'] as List<dynamic>?)
              ?.map(
                (t) => IntraoralToothSegmentationModel.fromJson(
                  Map<String, dynamic>.from(t as Map),
                ),
              )
              .toList() ??
          [],
      summary: json['summary'] is Map
          ? Map<String, dynamic>.from(json['summary'] as Map)
          : {},
    );
  }

  Map<String, dynamic> toJson() => {
    'photo_view': photoView,
    'image_url': imageUrl,
    'analysis_id': analysisId,
    'image_quality': imageQuality,
    'triage_classification': triage,
    'findings': findings.map((f) => f.toJson()).toList(),
    'tooth_segmentations': toothSegmentations.map((t) => t.toJson()).toList(),
    'summary': summary,
  };
}

class IntraoralEvaluationModel {
  final String evaluationId;
  final String patientId;
  final String? clinicId;
  final String createdAt;
  final String status;
  final String reviewStatus; // 'DRAFT', 'PENDING_REVIEW', 'REVIEWED'
  final String? dentistNotes;
  final String? reviewedAt;
  final String? patientNotes;
  final Map<String, IntraoralViewResultModel> views;
  final Map<String, dynamic> summary;
  final Map<String, dynamic> clinicalGovernance;

  IntraoralEvaluationModel({
    required this.evaluationId,
    required this.patientId,
    this.clinicId,
    required this.createdAt,
    required this.status,
    required this.reviewStatus,
    this.dentistNotes,
    this.reviewedAt,
    this.patientNotes,
    required this.views,
    required this.summary,
    required this.clinicalGovernance,
  });

  factory IntraoralEvaluationModel.fromJson(Map<String, dynamic> json) {
    final rawViews = json['views'] is Map ? (json['views'] as Map) : {};
    final viewsMap = <String, IntraoralViewResultModel>{};
    rawViews.forEach((k, v) {
      if (v is Map) {
        viewsMap[k.toString()] = IntraoralViewResultModel.fromJson(
          Map<String, dynamic>.from(v),
        );
      }
    });

    return IntraoralEvaluationModel(
      evaluationId: json['evaluation_id']?.toString() ?? '',
      patientId: json['patient_id']?.toString() ?? '',
      clinicId: json['clinic_id']?.toString(),
      createdAt:
          json['created_at']?.toString() ?? DateTime.now().toIso8601String(),
      status: json['status']?.toString() ?? 'COMPLETED',
      reviewStatus: json['review_status']?.toString() ?? 'DRAFT',
      dentistNotes: json['dentist_notes']?.toString(),
      reviewedAt: json['reviewed_at']?.toString(),
      patientNotes: json['patient_notes']?.toString(),
      views: viewsMap,
      summary: json['summary'] is Map
          ? Map<String, dynamic>.from(json['summary'] as Map)
          : {},
      clinicalGovernance: json['clinical_governance'] is Map
          ? Map<String, dynamic>.from(json['clinical_governance'] as Map)
          : {},
    );
  }

  Map<String, dynamic> toJson() => {
    'evaluation_id': evaluationId,
    'patient_id': patientId,
    'clinic_id': clinicId,
    'created_at': createdAt,
    'status': status,
    'review_status': reviewStatus,
    'dentist_notes': dentistNotes,
    'reviewed_at': reviewedAt,
    'patient_notes': patientNotes,
    'views': views.map((k, v) => MapEntry(k, v.toJson())),
    'summary': summary,
    'clinical_governance': clinicalGovernance,
  };
}

class IntraoralRepository {
  final Dio dio;
  final FlutterSecureStorage secureStorage;
  final bool isTest;

  final List<IntraoralEvaluationModel> _mockEvaluations = [];

  IntraoralRepository({
    required this.dio,
    required this.secureStorage,
    this.isTest = false,
  }) {
    if (isTest) {
      _mockEvaluations.add(
        _generateMockEvaluation('pat-mock-01', 'eval-mock-initial'),
      );
    }
  }

  Future<Map<String, String>> _getAuthHeaders() async {
    final token =
        await secureStorage.read(key: 'access_token') ??
        await secureStorage.read(key: 'jwt_token') ??
        await secureStorage.read(key: 'auth_token');
    return {'Authorization': 'Bearer $token'};
  }

  Future<IntraoralEvaluationModel> submitEvaluation({
    required String patientId,
    required dynamic frontalFile, // File or bytes
    required dynamic superiorFile,
    required dynamic inferiorFile,
    String? notes,
    bool allowResearchMode = false,
    bool roiApplied = true,
    String imageCoordinateSpace = 'CLINICAL_CROP',
    Map<String, String>? photoOrigins,
    Map<String, dynamic>? customRois,
    Map<String, dynamic>? photoTransformations,
  }) async {
    if (isTest) {
      final mock = _generateMockEvaluation(
        patientId,
        'eval-${DateTime.now().millisecondsSinceEpoch}',
        notes: notes,
      );
      _mockEvaluations.insert(0, mock);
      return mock;
    }

    final headers = await _getAuthHeaders();
    final formData = FormData();

    if (frontalFile is File) {
      formData.files.add(
        MapEntry(
          'file_frontal',
          await MultipartFile.fromFile(
            frontalFile.path,
            filename: 'frontal.jpg',
          ),
        ),
      );
    } else if (frontalFile is List<int>) {
      formData.files.add(
        MapEntry(
          'file_frontal',
          MultipartFile.fromBytes(frontalFile, filename: 'frontal.jpg'),
        ),
      );
    }

    if (superiorFile is File) {
      formData.files.add(
        MapEntry(
          'file_superior',
          await MultipartFile.fromFile(
            superiorFile.path,
            filename: 'superior.jpg',
          ),
        ),
      );
    } else if (superiorFile is List<int>) {
      formData.files.add(
        MapEntry(
          'file_superior',
          MultipartFile.fromBytes(superiorFile, filename: 'superior.jpg'),
        ),
      );
    }

    if (inferiorFile is File) {
      formData.files.add(
        MapEntry(
          'file_inferior',
          await MultipartFile.fromFile(
            inferiorFile.path,
            filename: 'inferior.jpg',
          ),
        ),
      );
    } else if (inferiorFile is List<int>) {
      formData.files.add(
        MapEntry(
          'file_inferior',
          MultipartFile.fromBytes(inferiorFile, filename: 'inferior.jpg'),
        ),
      );
    }

    if (notes != null) formData.fields.add(MapEntry('notes', notes));
    formData.fields.add(
      MapEntry('allow_research_mode', allowResearchMode ? 'true' : 'false'),
    );
    if (photoOrigins != null) {
      formData.fields.add(MapEntry('photo_origins', jsonEncode(photoOrigins)));
    }
    if (customRois != null) {
      formData.fields.add(MapEntry('custom_rois', jsonEncode(customRois)));
    }
    if (photoTransformations != null) {
      formData.fields.add(
        MapEntry('photo_transformations', jsonEncode(photoTransformations)),
      );
    }
    formData.fields.add(MapEntry('roi_applied', roiApplied ? 'true' : 'false'));
    formData.fields.add(
      MapEntry('image_coordinate_space', imageCoordinateSpace),
    );

    final response = await dio.post(
      ApiConfig.patientIntraoralEvaluations(patientId),
      data: formData,
      options: Options(headers: headers),
    );

    final dynamic raw = response.data;
    final Map<String, dynamic> dataMap;
    if (raw is Map<String, dynamic>) {
      dataMap = raw;
    } else if (raw is Map) {
      dataMap = Map<String, dynamic>.from(raw);
    } else if (raw is String) {
      dataMap = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } else {
      throw Exception('Respuesta no válida del servidor: $raw');
    }

    return IntraoralEvaluationModel.fromJson(dataMap);
  }

  Future<List<IntraoralEvaluationModel>> getPatientEvaluations(
    String patientId,
  ) async {
    if (isTest) {
      return _mockEvaluations
          .where((e) => e.patientId == patientId || patientId == 'all')
          .toList();
    }

    final headers = await _getAuthHeaders();
    final response = await dio.get(
      ApiConfig.patientIntraoralEvaluations(patientId),
      options: Options(headers: headers),
    );

    final list = response.data as List<dynamic>;
    return list
        .map(
          (json) =>
              IntraoralEvaluationModel.fromJson(json as Map<String, dynamic>),
        )
        .toList();
  }

  Future<IntraoralEvaluationModel> getEvaluationDetail(
    String patientId,
    String evaluationId,
  ) async {
    if (isTest) {
      final ev = _mockEvaluations.firstWhere(
        (e) => e.evaluationId == evaluationId,
        orElse: () => _mockEvaluations.first,
      );
      return ev;
    }

    final headers = await _getAuthHeaders();
    final response = await dio.get(
      ApiConfig.patientIntraoralEvaluationDetail(patientId, evaluationId),
      options: Options(headers: headers),
    );

    return IntraoralEvaluationModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<bool> shareEvaluationWithDentist(
    String patientId,
    String evaluationId,
  ) async {
    if (isTest) {
      final idx = _mockEvaluations.indexWhere(
        (e) => e.evaluationId == evaluationId,
      );
      if (idx != -1) {
        final cur = _mockEvaluations[idx];
        _mockEvaluations[idx] = IntraoralEvaluationModel(
          evaluationId: cur.evaluationId,
          patientId: cur.patientId,
          clinicId: cur.clinicId ?? 'mock-clinic',
          createdAt: cur.createdAt,
          status: cur.status,
          reviewStatus: 'PENDING_REVIEW',
          dentistNotes: cur.dentistNotes,
          reviewedAt: cur.reviewedAt,
          patientNotes: cur.patientNotes,
          views: cur.views,
          summary: cur.summary,
          clinicalGovernance: cur.clinicalGovernance,
        );
      }
      return true;
    }

    final headers = await _getAuthHeaders();
    final response = await dio.post(
      ApiConfig.shareIntraoralEvaluation(patientId, evaluationId),
      options: Options(headers: headers),
    );
    return response.statusCode == 200;
  }

  Future<bool> reviewEvaluation({
    required String patientId,
    required String evaluationId,
    required String dentistNotes,
    String reviewStatus = 'REVIEWED',
  }) async {
    if (isTest) {
      final idx = _mockEvaluations.indexWhere(
        (e) => e.evaluationId == evaluationId,
      );
      if (idx != -1) {
        final cur = _mockEvaluations[idx];
        _mockEvaluations[idx] = IntraoralEvaluationModel(
          evaluationId: cur.evaluationId,
          patientId: cur.patientId,
          clinicId: cur.clinicId,
          createdAt: cur.createdAt,
          status: cur.status,
          reviewStatus: reviewStatus,
          dentistNotes: dentistNotes,
          reviewedAt: DateTime.now().toIso8601String(),
          patientNotes: cur.patientNotes,
          views: cur.views,
          summary: cur.summary,
          clinicalGovernance: cur.clinicalGovernance,
        );
      }
      return true;
    }

    final headers = await _getAuthHeaders();
    final response = await dio.post(
      ApiConfig.reviewIntraoralEvaluation(patientId, evaluationId),
      data: {'dentist_notes': dentistNotes, 'review_status': reviewStatus},
      options: Options(headers: headers),
    );
    return response.statusCode == 200;
  }

  IntraoralEvaluationModel _generateMockEvaluation(
    String patientId,
    String evaluationId, {
    String? notes,
  }) {
    return IntraoralEvaluationModel(
      evaluationId: evaluationId,
      patientId: patientId,
      clinicId: 'mock-clinic-1',
      createdAt: DateTime.now().toIso8601String(),
      status: 'COMPLETED',
      reviewStatus: 'DRAFT',
      patientNotes: notes ?? 'Evaluación inicial preventiva',
      summary: {
        'total_findings_count': 2,
        'total_teeth_segmented': 6,
        'views_analyzed': ['frontal', 'superior', 'inferior'],
      },
      clinicalGovernance: {
        'requires_odontological_review': true,
        'preliminary_screening_only': true,
        'disclaimer':
            'Inferencia preliminar preventiva por visión artificial. No constituye diagnóstico definitivo.',
      },
      views: {
        'frontal': IntraoralViewResultModel(
          photoView: 'frontal',
          imageUrl: '/api/v1/media/intraoral/mock_frontal.png',
          analysisId: 'anal-f-01',
          imageQuality: {
            'quality_grade': 'DIAGNOSTIC_ACCEPTABLE',
            'width': 1280,
            'height': 960,
          },
          triage: {
            'top_prediction': 'Caries',
            'top_prediction_es': 'Posible caries',
            'confidence': 0.84,
          },
          findings: [
            IntraoralFindingModel(
              label: 'Caries',
              labelEs: 'Posible caries',
              confidence: 0.84,
              box: [450, 310, 560, 430],
              boxNormalized: {
                'x1_norm': 0.35,
                'y1_norm': 0.32,
                'x2_norm': 0.44,
                'y2_norm': 0.45,
              },
              sourceModel: 'yolo11n_intraoral_cam',
            ),
            IntraoralFindingModel(
              label: 'Plaque',
              labelEs: 'Placa bacteriana',
              confidence: 0.62,
              box: [620, 390, 710, 480],
              boxNormalized: {
                'x1_norm': 0.48,
                'y1_norm': 0.41,
                'x2_norm': 0.55,
                'y2_norm': 0.50,
              },
              sourceModel: 'yolo11n_intraoral_cam',
            ),
          ],
          toothSegmentations: [
            IntraoralToothSegmentationModel(
              label: 'Tooth',
              labelEs: 'Pieza dental',
              confidence: 0.92,
              box: [410, 280, 580, 520],
              boxNormalized: {
                'x1_norm': 0.32,
                'y1_norm': 0.29,
                'x2_norm': 0.45,
                'y2_norm': 0.54,
              },
              polygonsNormalized: [
                [
                  [0.32, 0.30],
                  [0.44, 0.30],
                  [0.45, 0.53],
                  [0.32, 0.52],
                ],
              ],
              sourceModel: 'yolo11n_seg_caries_tooth',
            ),
          ],
          summary: {'findings_count': 2, 'teeth_segmented_count': 1},
        ),
        'superior': IntraoralViewResultModel(
          photoView: 'superior',
          imageUrl: '/api/v1/media/intraoral/mock_superior.png',
          analysisId: 'anal-s-01',
          imageQuality: {
            'quality_grade': 'DIAGNOSTIC_ACCEPTABLE',
            'width': 1280,
            'height': 960,
          },
          triage: {
            'top_prediction': 'Normal',
            'top_prediction_es': 'Aspecto general normal',
            'confidence': 0.79,
          },
          findings: [],
          toothSegmentations: [
            IntraoralToothSegmentationModel(
              label: 'Tooth',
              labelEs: 'Pieza dental',
              confidence: 0.88,
              box: [300, 200, 450, 400],
              boxNormalized: {
                'x1_norm': 0.23,
                'y1_norm': 0.21,
                'x2_norm': 0.35,
                'y2_norm': 0.42,
              },
              sourceModel: 'yolo11n_seg_caries_tooth',
            ),
          ],
          summary: {'findings_count': 0, 'teeth_segmented_count': 1},
        ),
        'inferior': IntraoralViewResultModel(
          photoView: 'inferior',
          imageUrl: '/api/v1/media/intraoral/mock_inferior.png',
          analysisId: 'anal-i-01',
          imageQuality: {
            'quality_grade': 'DIAGNOSTIC_ACCEPTABLE',
            'width': 1280,
            'height': 960,
          },
          triage: {
            'top_prediction': 'Calculus',
            'top_prediction_es': 'Cálculo / Sarro dental',
            'confidence': 0.91,
          },
          findings: [
            IntraoralFindingModel(
              label: 'calculus',
              labelEs: 'Cálculo / Sarro dental',
              confidence: 0.91,
              box: [500, 350, 600, 460],
              boxNormalized: {
                'x1_norm': 0.39,
                'y1_norm': 0.36,
                'x2_norm': 0.47,
                'y2_norm': 0.48,
              },
              sourceModel: 'yolo11n_oral_disease',
            ),
          ],
          toothSegmentations: [],
          summary: {'findings_count': 1, 'teeth_segmented_count': 0},
        ),
      },
    );
  }
}
