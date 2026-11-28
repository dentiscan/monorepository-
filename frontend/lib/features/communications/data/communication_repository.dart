// ignore_for_file: use_null_aware_elements
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../core/config/api_config.dart';

class ChatThreadModel {
  final String id;
  final String clinicId;
  final String? clinicName;
  final String patientId;
  final String patientName;
  final String? dentistId;
  final String? dentistName;
  final String? recipientName;
  final String? patientPhotoUrl;
  final String? dentistPhotoUrl;
  final String? recipientPhotoUrl;
  final String? lastMessage;
  final String? lastMessageAt;
  final int unreadCountDentist;
  final int unreadCountPatient;
  final bool isActive;
  final String? createdAt;

  ChatThreadModel({
    required this.id,
    required this.clinicId,
    this.clinicName,
    required this.patientId,
    required this.patientName,
    this.dentistId,
    this.dentistName,
    this.recipientName,
    this.patientPhotoUrl,
    this.dentistPhotoUrl,
    this.recipientPhotoUrl,
    this.lastMessage,
    this.lastMessageAt,
    this.unreadCountDentist = 0,
    this.unreadCountPatient = 0,
    this.isActive = true,
    this.createdAt,
  });

  factory ChatThreadModel.fromJson(Map<String, dynamic> json) {
    return ChatThreadModel(
      id: json['id']?.toString() ?? '',
      clinicId: json['clinic_id']?.toString() ?? '',
      clinicName: json['clinic_name']?.toString(),
      patientId: json['patient_id']?.toString() ?? '',
      patientName: json['patient_name']?.toString() ?? 'Paciente',
      dentistId: json['dentist_id']?.toString(),
      dentistName: json['dentist_name']?.toString(),
      recipientName: json['recipient_name']?.toString(),
      patientPhotoUrl: json['patient_photo_url']?.toString(),
      dentistPhotoUrl: json['dentist_photo_url']?.toString(),
      recipientPhotoUrl: json['recipient_photo_url']?.toString(),
      lastMessage: json['last_message']?.toString(),
      lastMessageAt: json['last_message_at']?.toString(),
      unreadCountDentist: (json['unread_count_dentist'] as num?)?.toInt() ?? 0,
      unreadCountPatient: (json['unread_count_patient'] as num?)?.toInt() ?? 0,
      isActive: json['is_active'] != false,
      createdAt: json['created_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'clinic_id': clinicId,
      'clinic_name': clinicName,
      'patient_id': patientId,
      'patient_name': patientName,
      'dentist_id': dentistId,
      'dentist_name': dentistName,
      'recipient_name': recipientName,
      'patient_photo_url': patientPhotoUrl,
      'dentist_photo_url': dentistPhotoUrl,
      'recipient_photo_url': recipientPhotoUrl,
      'last_message': lastMessage,
      'last_message_at': lastMessageAt,
      'unread_count_dentist': unreadCountDentist,
      'unread_count_patient': unreadCountPatient,
      'is_active': isActive,
      'created_at': createdAt,
    };
  }
}

class ChatMessageModel {
  final String id;
  final String threadId;
  final String senderUserId;
  final String senderRole;
  final String senderName;
  final String messageType;
  final String content;
  final Map<String, dynamic>? metadataJson;
  final bool isRead;
  final String? createdAt;

  ChatMessageModel({
    required this.id,
    required this.threadId,
    required this.senderUserId,
    required this.senderRole,
    required this.senderName,
    required this.messageType,
    required this.content,
    this.metadataJson,
    this.isRead = false,
    this.createdAt,
  });

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? meta;
    if (json['metadata_json'] is Map) {
      meta = Map<String, dynamic>.from(json['metadata_json'] as Map);
    } else if (json['metadata_json'] is String && (json['metadata_json'] as String).isNotEmpty) {
      try {
        meta = jsonDecode(json['metadata_json'] as String) as Map<String, dynamic>?;
      } catch (_) {}
    }

    return ChatMessageModel(
      id: json['id']?.toString() ?? '',
      threadId: json['thread_id']?.toString() ?? '',
      senderUserId: (json['sender_user_id'] ?? json['sender_id'])?.toString() ?? '',
      senderRole: (json['sender_role'] ?? json['sender_type'])?.toString() ?? 'DENTIST',
      senderName: json['sender_name']?.toString() ?? 'Usuario',
      messageType: json['message_type']?.toString() ?? 'TEXT',
      content: json['content']?.toString() ?? '',
      metadataJson: meta,
      isRead: json['is_read'] == true,
      createdAt: json['created_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'thread_id': threadId,
      'sender_user_id': senderUserId,
      'sender_role': senderRole,
      'sender_name': senderName,
      'message_type': messageType,
      'content': content,
      'metadata_json': metadataJson,
      'is_read': isRead,
      'created_at': createdAt,
    };
  }
}

class ClinicalOrderModel {
  final String id;
  final String clinicId;
  final String patientId;
  final String dentistId;
  final String orderNumber;
  final String concept;
  final String? procedureName;
  final String? modality;
  final String? description;
  final double amount;
  final String status;
  final String? paidAt;
  final String? paymentMethod;
  final String? createdAt;

  ClinicalOrderModel({
    required this.id,
    required this.clinicId,
    required this.patientId,
    required this.dentistId,
    required this.orderNumber,
    required this.concept,
    this.procedureName,
    this.modality,
    this.description,
    required this.amount,
    required this.status,
    this.paidAt,
    this.paymentMethod,
    this.createdAt,
  });

  factory ClinicalOrderModel.fromJson(Map<String, dynamic> json) {
    return ClinicalOrderModel(
      id: json['id']?.toString() ?? '',
      clinicId: json['clinic_id']?.toString() ?? '',
      patientId: json['patient_id']?.toString() ?? '',
      dentistId: json['dentist_id']?.toString() ?? '',
      orderNumber: json['order_number']?.toString() ?? '',
      concept: json['concept']?.toString() ?? '',
      procedureName: json['procedure_name']?.toString() ?? 'Radiografía Panorámica',
      modality: json['modality']?.toString() ?? 'Toma presencial en clínica',
      description: json['description']?.toString(),
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      status: json['status']?.toString() ?? 'PENDING',
      paidAt: json['paid_at']?.toString(),
      paymentMethod: json['payment_method']?.toString(),
      createdAt: json['created_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'clinic_id': clinicId,
      'patient_id': patientId,
      'dentist_id': dentistId,
      'order_number': orderNumber,
      'concept': concept,
      if (procedureName != null) 'procedure_name': procedureName,
      if (modality != null) 'modality': modality,
      if (description != null) 'description': description,
      'amount': amount,
      'status': status,
      if (paidAt != null) 'paid_at': paidAt,
      if (paymentMethod != null) 'payment_method': paymentMethod,
      if (createdAt != null) 'created_at': createdAt,
    };
  }
}

class UserNotificationModel {
  final String id;
  final String clinicId;
  final String recipientUserId;
  final String recipientRole;
  final String notificationType;
  final String title;
  final String body;
  final String? resourceType;
  final String? resourceId;
  final bool isRead;
  final String? createdAt;

  UserNotificationModel({
    required this.id,
    required this.clinicId,
    required this.recipientUserId,
    required this.recipientRole,
    required this.notificationType,
    required this.title,
    required this.body,
    this.resourceType,
    this.resourceId,
    this.isRead = false,
    this.createdAt,
  });

  factory UserNotificationModel.fromJson(Map<String, dynamic> json) {
    return UserNotificationModel(
      id: json['id']?.toString() ?? '',
      clinicId: json['clinic_id']?.toString() ?? '',
      recipientUserId: json['recipient_user_id']?.toString() ?? '',
      recipientRole: json['recipient_role']?.toString() ?? 'DENTIST',
      notificationType: json['notification_type']?.toString() ?? 'SYSTEM',
      title: json['title']?.toString() ?? '',
      body: (json['body'] ?? json['message'])?.toString() ?? '',
      resourceType: json['resource_type']?.toString(),
      resourceId: json['resource_id']?.toString(),
      isRead: json['is_read'] == true,
      createdAt: json['created_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'clinic_id': clinicId,
      'recipient_user_id': recipientUserId,
      'recipient_role': recipientRole,
      'notification_type': notificationType,
      'title': title,
      'body': body,
      'resource_type': resourceType,
      'resource_id': resourceId,
      'is_read': isRead,
      'created_at': createdAt,
    };
  }
}

class CommunicationRepository {
  final Dio _dio;
  final FlutterSecureStorage _storage;
  final bool? _overrideTest;

  bool get _isTest => _overrideTest ?? (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'));

  CommunicationRepository({
    Dio? dio,
    FlutterSecureStorage? storage,
    bool? isTest,
  })  : _dio = dio ?? Dio(),
        _storage = storage ?? const FlutterSecureStorage(),
        _overrideTest = isTest;

  // Mock data for tests
  static final List<ChatThreadModel> _mockThreads = [
    ChatThreadModel(
      id: 'thread-001',
      clinicId: 'clinic-001',
      clinicName: 'Clínica Dental DentiScan',
      patientId: 'pat-001',
      patientName: 'Carlos Benítez',
      dentistName: 'Dr. Carlos Valdivia QA',
      recipientName: 'Dr. Carlos Valdivia QA',
      lastMessage: 'Doctor, ya realicé el pago de la orden',
      lastMessageAt: '2026-10-24 16:30:00',
      unreadCountDentist: 1,
      unreadCountPatient: 0,
    ),
    ChatThreadModel(
      id: 'thread-002',
      clinicId: 'clinic-001',
      clinicName: 'Clínica Dental DentiScan',
      patientId: 'pat-002',
      patientName: 'Elena Rosales',
      dentistName: 'Dr. Carlos Valdivia QA',
      recipientName: 'Dr. Carlos Valdivia QA',
      lastMessage: 'Muchas gracias por la atención',
      lastMessageAt: '2026-10-24 14:10:00',
      unreadCountDentist: 0,
      unreadCountPatient: 0,
    ),
  ];

  static final Map<String, List<ChatMessageModel>> _mockMessages = {
    'pat-001': [
      ChatMessageModel(
        id: 'msg-001',
        threadId: 'thread-001',
        senderUserId: 'pat-user-001',
        senderRole: 'PATIENT',
        senderName: 'Carlos Benítez',
        messageType: 'TEXT',
        content: 'Buenas tardes Dr., tengo una consulta sobre mi cita.',
        isRead: true,
        createdAt: '2026-10-24 15:00:00',
      ),
      ChatMessageModel(
        id: 'msg-002',
        threadId: 'thread-001',
        senderUserId: 'dentist-user-001',
        senderRole: 'DENTIST',
        senderName: 'Dr. Alejandro Morales',
        messageType: 'TEXT',
        content: 'Hola Carlos, cuéntame en qué te puedo ayudar.',
        isRead: true,
        createdAt: '2026-10-24 15:05:00',
      ),
      ChatMessageModel(
        id: 'msg-003',
        threadId: 'thread-001',
        senderUserId: 'dentist-user-001',
        senderRole: 'DENTIST',
        senderName: 'Dr. Alejandro Morales',
        messageType: 'CLINICAL_ORDER',
        content: 'Orden de pago emitida: Curación Simple Resina (S/. 120.00)',
        metadataJson: {
          'order_id': 'ord-001',
          'order_number': 'ORD-2026-0001',
          'concept': 'Curación Simple Resina',
          'amount': 120.0,
          'status': 'PENDING',
        },
        isRead: true,
        createdAt: '2026-10-24 15:10:00',
      ),
      ChatMessageModel(
        id: 'msg-004',
        threadId: 'thread-001',
        senderUserId: 'pat-user-001',
        senderRole: 'PATIENT',
        senderName: 'Carlos Benítez',
        messageType: 'TEXT',
        content: 'Doctor, ya realicé el pago de la orden',
        isRead: false,
        createdAt: '2026-10-24 16:30:00',
      ),
    ],
  };

  static final List<ClinicalOrderModel> _mockOrders = [
    ClinicalOrderModel(
      id: 'ord-001',
      clinicId: 'clinic-001',
      patientId: 'pat-001',
      dentistId: 'dentist-user-001',
      orderNumber: 'ORD-2026-0001',
      concept: 'Curación Simple Resina',
      description: 'Restauración oclusal pieza 16',
      amount: 120.0,
      status: 'PENDING',
      createdAt: '2026-10-24 15:10:00',
    ),
  ];

  static final List<UserNotificationModel> _mockNotifications = [
    UserNotificationModel(
      id: 'notif-001',
      clinicId: 'clinic-001',
      recipientUserId: 'dentist-user-001',
      recipientRole: 'DENTIST',
      notificationType: 'CHAT_MESSAGE',
      title: 'Nuevo mensaje de Carlos Benítez',
      body: 'Doctor, ya realicé el pago de la orden',
      resourceType: 'CHAT',
      resourceId: 'pat-001',
      isRead: false,
      createdAt: '2026-10-24 16:30:00',
    ),
    UserNotificationModel(
      id: 'notif-002',
      clinicId: 'clinic-001',
      recipientUserId: 'dentist-user-001',
      recipientRole: 'DENTIST',
      notificationType: 'APPOINTMENT_REMINDER',
      title: 'Cita programada para mañana',
      body: 'Cita con Elena Rosales a las 15:00',
      resourceType: 'APPOINTMENT',
      resourceId: 'app-002',
      isRead: true,
      createdAt: '2026-10-24 09:00:00',
    ),
  ];

  static void resetMocks() {
    _mockThreads.clear();
    _mockThreads.addAll([
      ChatThreadModel(
        id: 'thread-001',
        clinicId: 'clinic-001',
        clinicName: 'Clínica Dental DentiScan',
        patientId: 'pat-001',
        patientName: 'Carlos Benítez',
        dentistName: 'Dr. Carlos Valdivia QA',
        recipientName: 'Dr. Carlos Valdivia QA',
        lastMessage: 'Doctor, ya realicé el pago de la orden',
        lastMessageAt: '2026-10-24 16:30:00',
        unreadCountDentist: 1,
        unreadCountPatient: 0,
      ),
      ChatThreadModel(
        id: 'thread-002',
        clinicId: 'clinic-001',
        clinicName: 'Clínica Dental DentiScan',
        patientId: 'pat-002',
        patientName: 'Elena Rosales',
        dentistName: 'Dr. Carlos Valdivia QA',
        recipientName: 'Dr. Carlos Valdivia QA',
        lastMessage: 'Muchas gracias por la atención',
        lastMessageAt: '2026-10-24 14:10:00',
        unreadCountDentist: 0,
        unreadCountPatient: 0,
      ),
    ]);

    _mockMessages.clear();
    _mockMessages['pat-001'] = [
      ChatMessageModel(
        id: 'msg-001',
        threadId: 'thread-001',
        senderUserId: 'pat-user-001',
        senderRole: 'PATIENT',
        senderName: 'Carlos Benítez',
        messageType: 'TEXT',
        content: 'Buenas tardes Dr., tengo una consulta sobre mi cita.',
        isRead: true,
        createdAt: '2026-10-24 15:00:00',
      ),
      ChatMessageModel(
        id: 'msg-002',
        threadId: 'thread-001',
        senderUserId: 'dentist-user-001',
        senderRole: 'DENTIST',
        senderName: 'Dr. Alejandro Morales',
        messageType: 'TEXT',
        content: 'Hola Carlos, cuéntame en qué te puedo ayudar.',
        isRead: true,
        createdAt: '2026-10-24 15:05:00',
      ),
      ChatMessageModel(
        id: 'msg-003',
        threadId: 'thread-001',
        senderUserId: 'dentist-user-001',
        senderRole: 'DENTIST',
        senderName: 'Dr. Alejandro Morales',
        messageType: 'CLINICAL_ORDER',
        content: 'Orden de pago emitida: Curación Simple Resina (S/. 120.00)',
        metadataJson: {
          'order_id': 'ord-001',
          'order_number': 'ORD-2026-0001',
          'concept': 'Curación Simple Resina',
          'amount': 120.0,
          'status': 'PENDING',
        },
        isRead: true,
        createdAt: '2026-10-24 15:10:00',
      ),
      ChatMessageModel(
        id: 'msg-004',
        threadId: 'thread-001',
        senderUserId: 'pat-user-001',
        senderRole: 'PATIENT',
        senderName: 'Carlos Benítez',
        messageType: 'TEXT',
        content: 'Doctor, ya realicé el pago de la orden',
        isRead: false,
        createdAt: '2026-10-24 16:30:00',
      ),
    ];

    _mockOrders.clear();
    _mockOrders.add(
      ClinicalOrderModel(
        id: 'ord-001',
        clinicId: 'clinic-001',
        patientId: 'pat-001',
        dentistId: 'dentist-user-001',
        orderNumber: 'ORD-2026-0001',
        concept: 'Curación Simple Resina',
        description: 'Restauración oclusal pieza 16',
        amount: 120.0,
        status: 'PENDING',
        createdAt: '2026-10-24 15:10:00',
      ),
    );

    _mockNotifications.clear();
    _mockNotifications.addAll([
      UserNotificationModel(
        id: 'notif-001',
        clinicId: 'clinic-001',
        recipientUserId: 'dentist-user-001',
        recipientRole: 'DENTIST',
        notificationType: 'CHAT_MESSAGE',
        title: 'Nuevo mensaje de Carlos Benítez',
        body: 'Doctor, ya realicé el pago de la orden',
        resourceType: 'CHAT',
        resourceId: 'pat-001',
        isRead: false,
        createdAt: '2026-10-24 16:30:00',
      ),
      UserNotificationModel(
        id: 'notif-002',
        clinicId: 'clinic-001',
        recipientUserId: 'dentist-user-001',
        recipientRole: 'DENTIST',
        notificationType: 'APPOINTMENT_REMINDER',
        title: 'Cita programada para mañana',
        body: 'Cita con Elena Rosales a las 15:00',
        resourceType: 'APPOINTMENT',
        resourceId: 'app-002',
        isRead: true,
        createdAt: '2026-10-24 09:00:00',
      ),
    ]);
  }

  Future<String?> _getToken() async {
    return await _storage.read(key: 'access_token');
  }

  Future<List<ChatThreadModel>> getChatThreads() async {
    if (_isTest) {
      return List.from(_mockThreads);
    }

    final token = await _getToken();
    final response = await _dio.get(
      ApiConfig.chatThreads,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      final list = response.data['threads'] as List<dynamic>? ?? [];
      return list.map((e) => ChatThreadModel.fromJson(e as Map<String, dynamic>)).toList();
    }
    throw Exception('Error al cargar conversaciones de chat');
  }

  Future<Map<String, dynamic>> getPatientChat(String patientId) async {
    if (_isTest) {
      final thread = _mockThreads.firstWhere(
        (t) => t.patientId == patientId,
        orElse: () => ChatThreadModel(
          id: 'thread-new',
          clinicId: 'clinic-001',
          clinicName: 'Clínica Dental DentiScan',
          patientId: patientId,
          patientName: 'Paciente',
          dentistName: 'Dr. Carlos Valdivia QA',
          recipientName: 'Dr. Carlos Valdivia QA',
        ),
      );
      final messages = _mockMessages[patientId] ?? [];
      return {
        'thread': thread,
        'messages': List<ChatMessageModel>.from(messages),
      };
    }

    final token = await _getToken();
    final response = await _dio.get(
      ApiConfig.patientChat(patientId),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      final data = response.data as Map<String, dynamic>;
      final threadJson = Map<String, dynamic>.from(data['thread'] as Map<String, dynamic>);
      if (data.containsKey('patient_name') && !threadJson.containsKey('patient_name')) {
        threadJson['patient_name'] = data['patient_name'];
      }
      if (data.containsKey('dentist_name') && !threadJson.containsKey('dentist_name')) {
        threadJson['dentist_name'] = data['dentist_name'];
      }
      if (data.containsKey('clinic_name') && !threadJson.containsKey('clinic_name')) {
        threadJson['clinic_name'] = data['clinic_name'];
      }
      if (data.containsKey('recipient_name') && !threadJson.containsKey('recipient_name')) {
        threadJson['recipient_name'] = data['recipient_name'];
      }
      if (data.containsKey('recipient_photo_url') && !threadJson.containsKey('recipient_photo_url')) {
        threadJson['recipient_photo_url'] = data['recipient_photo_url'];
      }
      if (data.containsKey('patient_photo_url') && !threadJson.containsKey('patient_photo_url')) {
        threadJson['patient_photo_url'] = data['patient_photo_url'];
      }
      if (data.containsKey('dentist_photo_url') && !threadJson.containsKey('dentist_photo_url')) {
        threadJson['dentist_photo_url'] = data['dentist_photo_url'];
      }
      final msgList = data['messages'] as List<dynamic>? ?? [];
      return {
        'thread': ChatThreadModel.fromJson(threadJson),
        'messages': msgList.map((e) => ChatMessageModel.fromJson(e as Map<String, dynamic>)).toList(),
        'patient_name': data['patient_name']?.toString(),
        'dentist_name': data['dentist_name']?.toString(),
        'clinic_name': data['clinic_name']?.toString(),
        'recipient_name': data['recipient_name']?.toString(),
        'recipient_photo_url': data['recipient_photo_url']?.toString(),
      };
    }
    throw Exception('Error al cargar chat con el paciente');
  }

  Future<ChatMessageModel> sendMessage(
    String patientId, {
    required String content,
    String messageType = 'TEXT',
    String senderRole = 'DENTIST',
    Map<String, dynamic>? metadata,
  }) async {
    if (_isTest) {
      final newMsg = ChatMessageModel(
        id: 'msg-${DateTime.now().millisecondsSinceEpoch}',
        threadId: 'thread-001',
        senderUserId: senderRole == 'PATIENT' ? 'patient-user-001' : 'dentist-user-001',
        senderRole: senderRole,
        senderName: senderRole == 'PATIENT' ? 'Carlos Mendoza Prado' : 'Dr. Alejandro Morales',
        messageType: messageType,
        content: content,
        metadataJson: metadata,
        isRead: false,
        createdAt: DateTime.now().toIso8601String(),
      );
      final list = _mockMessages[patientId] ?? [];
      list.add(newMsg);
      _mockMessages[patientId] = list;
      return newMsg;
    }

    final token = await _getToken();
    final response = await _dio.post(
      ApiConfig.patientChatMessages(patientId),
      data: {
        'content': content,
        'message_type': messageType,
        'sender_role': senderRole,
        'metadata_json': metadata != null ? jsonEncode(metadata) : null,
      },
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 201) {
      return ChatMessageModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al enviar mensaje');
  }

  Future<Map<String, dynamic>> uploadChatAttachment(
    String patientId,
    List<int> fileBytes,
    String filename,
  ) async {
    if (_isTest) {
      return {
        'document_url': '/api/v1/media/documents/doc_test_$filename',
        'filename': filename,
        'size_bytes': fileBytes.length,
        'mime': 'application/pdf',
        'sha256': 'mock_sha256_${DateTime.now().millisecondsSinceEpoch}',
      };
    }

    final token = await _getToken();
    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(
        fileBytes,
        filename: filename,
      ),
    });

    final response = await _dio.post(
      ApiConfig.patientChatAttachments(patientId),
      data: formData,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 201 || response.statusCode == 200) {
      return response.data as Map<String, dynamic>;
    }
    throw Exception('Error al subir adjunto de chat');
  }

  Future<bool> markThreadAsRead(String threadId) async {
    if (_isTest) {
      return true;
    }

    final token = await _getToken();
    final response = await _dio.patch(
      ApiConfig.chatThreadRead(threadId),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return response.statusCode == 200;
  }

  Future<ClinicalOrderModel> createClinicalOrder(
    String patientId, {
    required String concept,
    required double amount,
    String? patientName,
    String? description,
    bool sendToChat = true,
  }) async {
    if (_isTest) {
      final newOrder = ClinicalOrderModel(
        id: 'ord-${DateTime.now().millisecondsSinceEpoch}',
        clinicId: 'clinic-001',
        patientId: patientId,
        dentistId: 'dentist-user-001',
        orderNumber: 'ORD-2026-${_mockOrders.length + 1}',
        concept: concept,
        description: description,
        amount: amount,
        status: 'PENDING',
        createdAt: DateTime.now().toIso8601String(),
      );
      _mockOrders.add(newOrder);

      if (sendToChat) {
        await sendMessage(
          patientId,
          content: 'Orden de pago emitida: $concept (S/. ${amount.toStringAsFixed(2)})',
          messageType: 'CLINICAL_ORDER',
          metadata: {
            'order_id': newOrder.id,
            'order_number': newOrder.orderNumber,
            'concept': newOrder.concept,
            'amount': newOrder.amount,
            'status': newOrder.status,
          },
        );
      }

      return newOrder;
    }

    final token = await _getToken();
    final response = await _dio.post(
      ApiConfig.patientOrders(patientId),
      data: {
        'patient_name': patientName ?? 'Paciente',
        'concept': concept,
        'amount': amount,
        'description': description,
        'send_to_chat': sendToChat,
      },
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 201) {
      return ClinicalOrderModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al emitir orden clínica');
  }

  Future<List<ClinicalOrderModel>> getPatientOrders(String patientId) async {
    if (_isTest) {
      return _mockOrders.where((o) => o.patientId == patientId).toList();
    }

    final token = await _getToken();
    final response = await _dio.get(
      ApiConfig.patientOrders(patientId),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      final dynamic raw = response.data;
      final List<dynamic> list = raw is List ? raw : (raw is Map ? (raw['orders'] as List<dynamic>? ?? []) : []);
      return list.map((e) => ClinicalOrderModel.fromJson(e as Map<String, dynamic>)).toList();
    }
    throw Exception('Error al obtener órdenes del paciente');
  }

  Future<ClinicalOrderModel> updateClinicalOrder(
    String orderId, {
    double? amount,
    String? concept,
    String? description,
  }) async {
    if (_isTest) {
      final idx = _mockOrders.indexWhere((o) => o.id == orderId);
      if (idx >= 0) {
        final current = _mockOrders[idx];
        final updated = ClinicalOrderModel(
          id: current.id,
          clinicId: current.clinicId,
          patientId: current.patientId,
          dentistId: current.dentistId,
          orderNumber: current.orderNumber,
          concept: concept ?? current.concept,
          description: description ?? current.description,
          amount: amount ?? current.amount,
          status: current.status,
          paidAt: current.paidAt,
          paymentMethod: current.paymentMethod,
          createdAt: current.createdAt,
        );
        _mockOrders[idx] = updated;
        return updated;
      }
      throw Exception('Orden no encontrada');
    }

    final token = await _getToken();
    final body = <String, dynamic>{};
    if (amount != null) body['amount'] = amount;
    if (concept != null) body['concept'] = concept;
    if (description != null) body['description'] = description;

    final response = await _dio.put(
      ApiConfig.order(orderId),
      data: body,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      return ClinicalOrderModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al actualizar orden clínica');
  }

  Future<ClinicalOrderModel> updateOrderStatus(
    String orderId,
    String status, {
    String? paymentMethod,
  }) async {
    if (_isTest) {
      final idx = _mockOrders.indexWhere((o) => o.id == orderId);
      if (idx >= 0) {
        final current = _mockOrders[idx];
        final updated = ClinicalOrderModel(
          id: current.id,
          clinicId: current.clinicId,
          patientId: current.patientId,
          dentistId: current.dentistId,
          orderNumber: current.orderNumber,
          concept: current.concept,
          description: current.description,
          amount: current.amount,
          status: status,
          paidAt: status == 'PAID' ? DateTime.now().toIso8601String() : current.paidAt,
          paymentMethod: paymentMethod ?? current.paymentMethod,
          createdAt: current.createdAt,
        );
        _mockOrders[idx] = updated;
        return updated;
      }
      throw Exception('Orden no encontrada');
    }

    final token = await _getToken();
    final body = <String, dynamic>{'status': status};
    if (paymentMethod != null) body['payment_method'] = paymentMethod;

    final response = await _dio.patch(
      ApiConfig.orderStatus(orderId),
      data: body,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      return ClinicalOrderModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al actualizar estado de la orden');
  }

  Future<ClinicalOrderModel> getClinicalOrder(String orderId) async {
    if (_isTest) {
      final order = _mockOrders.firstWhere(
        (o) => o.id == orderId,
        orElse: () => _mockOrders.isNotEmpty
            ? _mockOrders.first
            : ClinicalOrderModel(
                id: orderId,
                clinicId: 'mock-clinic',
                patientId: 'mock-patient',
                dentistId: 'mock-dentist',
                orderNumber: 'ORD-2026-0001',
                concept: 'Evaluación Inicial Completa',
                procedureName: 'Radiografía Panorámica',
                modality: 'Toma presencial en clínica',
                amount: 60.0,
                status: 'PENDIENTE',
              ),
      );
      return order;
    }

    final token = await _getToken();
    final response = await _dio.get(
      ApiConfig.order(orderId),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      return ClinicalOrderModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al obtener orden clínica');
  }

  Future<Map<String, dynamic>> payAndScheduleOrder(
    String orderId, {
    required String appointmentDate,
    required String startTime,
    String? endTime,
    String paymentMethod = 'YAPE',
    String? yapePhone,
    String? yapeApprovalCode,
    String? cardLastFour,
    String? cardBrand,
    String? notes,
  }) async {
    if (_isTest) {
      final idx = _mockOrders.indexWhere((o) => o.id == orderId);
      if (idx >= 0) {
        final current = _mockOrders[idx];
        _mockOrders[idx] = ClinicalOrderModel(
          id: current.id,
          clinicId: current.clinicId,
          patientId: current.patientId,
          dentistId: current.dentistId,
          orderNumber: current.orderNumber,
          concept: current.concept,
          description: current.description,
          amount: current.amount,
          status: 'PAGADA',
          paidAt: DateTime.now().toIso8601String(),
        );
      }
      return {
        'success': true,
        'order_id': orderId,
        'order_number': 'ORD-2026-0001',
        'appointment_id': 'mock-appt-1',
        'appointment_date': appointmentDate,
        'start_time': startTime,
        'end_time': endTime ?? '11:00',
        'amount': 60.0,
        'currency': 'PEN',
        'payment_id': 'mock-pay-1',
        'receipt_number': 'REC-2026-00001',
        'status': 'CONFIRMED',
      };
    }

    final token = await _getToken();
    final body = <String, dynamic>{
      'appointment_date': appointmentDate,
      'start_time': startTime,
      if (endTime != null) 'end_time': endTime,
      'payment_method': paymentMethod,
      if (yapePhone != null) 'yape_phone': yapePhone,
      if (yapeApprovalCode != null) 'yape_approval_code': yapeApprovalCode,
      if (cardLastFour != null) 'card_last_four': cardLastFour,
      if (cardBrand != null) 'card_brand': cardBrand,
      if (notes != null) 'notes': notes,
    };

    final response = await _dio.post(
      ApiConfig.orderPayAndSchedule(orderId),
      data: body,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      return Map<String, dynamic>.from(response.data as Map);
    }
    throw Exception('Error al procesar pago y agendamiento');
  }

  Future<Map<String, dynamic>> getNotifications({bool unreadOnly = false}) async {
    if (_isTest) {
      final list = unreadOnly
          ? _mockNotifications.where((n) => !n.isRead).toList()
          : List<UserNotificationModel>.from(_mockNotifications);
      final unreadCount = _mockNotifications.where((n) => !n.isRead).length;
      return {
        'notifications': list,
        'unread_count': unreadCount,
      };
    }

    final token = await _getToken();
    final response = await _dio.get(
      ApiConfig.notifications,
      queryParameters: {'unread_only': unreadOnly},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      final notifList = (response.data['notifications'] as List<dynamic>? ?? [])
          .map((e) => UserNotificationModel.fromJson(e as Map<String, dynamic>))
          .toList();
      return {
        'notifications': notifList,
        'unread_count': response.data['unread_count'] ?? 0,
      };
    }
    throw Exception('Error al obtener notificaciones');
  }

  Future<bool> markNotificationAsRead(String notificationId) async {
    if (_isTest) {
      final idx = _mockNotifications.indexWhere((n) => n.id == notificationId);
      if (idx >= 0) {
        final curr = _mockNotifications[idx];
        _mockNotifications[idx] = UserNotificationModel(
          id: curr.id,
          clinicId: curr.clinicId,
          recipientUserId: curr.recipientUserId,
          recipientRole: curr.recipientRole,
          notificationType: curr.notificationType,
          title: curr.title,
          body: curr.body,
          resourceType: curr.resourceType,
          resourceId: curr.resourceId,
          isRead: true,
          createdAt: curr.createdAt,
        );
      }
      return true;
    }

    final token = await _getToken();
    final response = await _dio.patch(
      ApiConfig.notificationRead(notificationId),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return response.statusCode == 200;
  }

  Future<bool> markAllNotificationsAsRead() async {
    if (_isTest) {
      for (int i = 0; i < _mockNotifications.length; i++) {
        final curr = _mockNotifications[i];
        _mockNotifications[i] = UserNotificationModel(
          id: curr.id,
          clinicId: curr.clinicId,
          recipientUserId: curr.recipientUserId,
          recipientRole: curr.recipientRole,
          notificationType: curr.notificationType,
          title: curr.title,
          body: curr.body,
          resourceType: curr.resourceType,
          resourceId: curr.resourceId,
          isRead: true,
          createdAt: curr.createdAt,
        );
      }
      return true;
    }

    final token = await _getToken();
    final response = await _dio.post(
      ApiConfig.notificationsReadAll,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return response.statusCode == 200;
  }
}
