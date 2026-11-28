import 'dart:io' show Platform, Process;
import 'package:flutter/foundation.dart' show kIsWeb;

class ApiConfig {
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const String buildProfile = String.fromEnvironment('DENTISCAN_PROFILE', defaultValue: 'local');
  static bool get isCloudHttpsUrl => baseUrl.trim().toLowerCase().startsWith('https://');
  static const bool _envExperimental5iaQa = bool.fromEnvironment(
    'DENTISCAN_EXPERIMENTAL_5IA_QA',
    defaultValue: false,
  );
  static const bool _envCloudResearch5iaOptIn = bool.fromEnvironment(
    'DENTISCAN_CLOUD_RESEARCH_5IA_OPT_IN',
    defaultValue: false,
  );
  static const String mercadoPagoPublicKey = String.fromEnvironment('MERCADOPAGO_PUBLIC_KEY', defaultValue: '');
  static String? _resolvedBaseUrl;

  static const List<String> authorizedQaHosts = ['10.0.2.2', '127.0.0.1', 'localhost'];
  static const int authorizedQaPort = 8005;
  static const List<String> allowedQaEnvs = ['test', 'testing', 'qa', 'development', 'dev'];
  static const List<String> forbiddenProdEnvs = ['prod', 'production', 'live', 'clinical', 'clinical_prod', 'staging', 'release'];
  static const String _envDentiscanEnv = String.fromEnvironment('DENTISCAN_ENV', defaultValue: '');

  /// Validador puro (fail-closed): exige simultáneamente bandera explícita,
  /// host QA autorizado (no cualquiera en 8005), puerto QA exacto (8005), esquema HTTP
  /// y entorno no productivo/no contradictorio.
  static bool isExperimental5iaQaAllowedForConfig({
    required bool flagEnabled,
    required String url,
    String? envName,
  }) {
    if (!flagEnabled) return false;
    final cleanEnv = (envName ?? '').trim().toLowerCase();
    if (cleanEnv.isNotEmpty) {
      if (forbiddenProdEnvs.contains(cleanEnv) || !allowedQaEnvs.contains(cleanEnv)) {
        return false;
      }
    }
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasAuthority) return false;
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    final isAuthorizedQaHost = authorizedQaHosts.contains(host);
    final isCorrectQaPort = uri.hasPort && uri.port == authorizedQaPort;
    if (scheme != 'http' || !isAuthorizedQaHost || !isCorrectQaPort) {
      return false;
    }
    return true;
  }

  /// Habilita el modo experimental 5-IA Doble-ROI SOLO bajo bandera explícita de QA,
  /// host QA autorizado y puerto QA 8005 simultáneamente.
  static bool get experimental5iaQaEnabled {
    return isExperimental5iaQaAllowedForConfig(
      flagEnabled: _envExperimental5iaQa,
      url: baseUrl,
      envName: _envDentiscanEnv,
    );
  }

  /// Validador de opt-in UI para perfil cloud de investigación (`cloud-demo-5ia`).
  /// Este flag por sí solo NUNCA habilita 5-IA sin autorización explícita del servidor
  /// (usuario investigador en lista blanca, clínica y datos autorizados en Gateway + AI).
  static bool isCloudResearch5iaOptInAllowedForConfig({
    required bool flagEnabled,
    required String profile,
    required String url,
    String? envName,
  }) {
    if (!flagEnabled) return false;
    if (profile.trim().toLowerCase() != 'cloud-demo-5ia') return false;
    final cleanEnv = (envName ?? '').trim().toLowerCase();
    if (cleanEnv.isNotEmpty && allowedQaEnvs.contains(cleanEnv)) {
      return false; // No mezclar perfil cloud-research con entorno QA
    }
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasAuthority) return false;
    if (uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.toLowerCase();
    if (host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '10.0.2.2' ||
        host.startsWith('10.') ||
        host.startsWith('192.168.') ||
        host.endsWith('.local') ||
        host.endsWith('.invalid')) {
      return false;
    }
    return true;
  }

  static bool get cloudResearch5iaOptInEnabled {
    return isCloudResearch5iaOptInAllowedForConfig(
      flagEnabled: _envCloudResearch5iaOptIn,
      profile: buildProfile,
      url: baseUrl,
      envName: _envDentiscanEnv,
    );
  }

  static bool get experimental5iaAnyOptInEnabled =>
      experimental5iaQaEnabled || cloudResearch5iaOptInEnabled;

  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) {
      return _envBaseUrl;
    }
    if (_resolvedBaseUrl != null && _resolvedBaseUrl!.isNotEmpty) {
      return _resolvedBaseUrl!;
    }
    if (kIsWeb) {
      return 'http://localhost:8000';
    }
    if (Platform.isAndroid) {
      if (_isAndroidEmulator()) {
        // Entorno Principal habitual: Android Emulator apunta a Gateway Principal (:8000)
        return 'http://10.0.2.2:8000';
      } else {
        // Dispositivo Android Físico USB apuntando a Gateway Principal (adb reverse tcp:8000 tcp:8000)
        return 'http://127.0.0.1:8000';
      }
    }
    return 'http://localhost:8000';
  }

  static void setResolvedBaseUrl(String url) {
    _resolvedBaseUrl = url;
  }

  /// Detecta si el entorno actual es un emulador de Android (QEMU/Goldfish/Ranchu)
  static bool _isAndroidEmulator() {
    try {
      final qemu = Process.runSync('getprop', ['ro.kernel.qemu']).stdout.toString().trim();
      if (qemu == '1') return true;
      final hardware = Process.runSync('getprop', ['ro.hardware']).stdout.toString().trim().toLowerCase();
      if (hardware.contains('ranchu') || hardware.contains('goldfish')) return true;
      final model = Process.runSync('getprop', ['ro.product.model']).stdout.toString().trim().toLowerCase();
      if (model.contains('sdk') || model.contains('emulator')) return true;
    } catch (_) {}
    return true; // En caso de duda o restricción, fallback seguro a emulador
  }

  // Endpoints públicos del API Gateway
  static String get dentistRegistration => '$baseUrl/api/v1/registration/dentist';
  static String get patientRegistration => '$baseUrl/api/v1/registration/patient';
  static String registrationStatus(String idempotencyKey) =>
      '$baseUrl/api/v1/registration/status/$idempotencyKey';
  static String get login => '$baseUrl/api/v1/auth/login';
  static String get me => '$baseUrl/api/v1/auth/me';
  static String get refreshToken => '$baseUrl/api/v1/auth/refresh';
  static String get forgotPassword => '$baseUrl/api/v1/auth/forgot-password';
  static String get verifyOtp => '$baseUrl/api/v1/auth/verify-otp';
  static String get resetPassword => '$baseUrl/api/v1/auth/reset-password';
  static String get patientDirectory => '$baseUrl/api/v1/patients/directory';
  static String get sharedInvitation => '$baseUrl/api/v1/clinics/invitations/shared';
  static String get individualInvitation => '$baseUrl/api/v1/clinics/invitations/individual';
  static String get clinicInvitations => '$baseUrl/api/v1/clinics/invitations';
  static String get redeemInvitation => '$baseUrl/api/v1/invitations/redeem';
  static String validateInvitation(String code) => '$baseUrl/api/v1/invitations/validate/$code';
  static String get linkAuthenticatedPatient => '$baseUrl/api/v1/patients/me/link-invitation';
  static String get clinicDashboard => '$baseUrl/api/v1/clinics/dashboard';
  static String patientProfile(String id) => '$baseUrl/api/v1/patients/$id/profile';
  static String patientTimeline(String id) => '$baseUrl/api/v1/patients/$id/timeline';
  static String patientDentalEvolution(String id) => '$baseUrl/api/v1/patients/$id/dental-evolution';
  static String patientToothState(String id, int toothNumber) => '$baseUrl/api/v1/patients/$id/teeth/$toothNumber';
  static String get radiographUpload => '$baseUrl/api/v1/radiographs/upload';
  static String get radiographPreview => '$baseUrl/api/v1/radiographs/preview';
  static String patientRadiographs(String id) => '$baseUrl/api/v1/patients/$id/radiographs';
  static String radiographDetail(String id) => '$baseUrl/api/v1/radiographs/$id';
  static String reassignRadiograph(String id) => '$baseUrl/api/v1/radiographs/$id/reassign';
  static String radiographAnalyze(String id) => '$baseUrl/api/v1/radiographs/$id/analyze';
  static String get research5iaCapability => '$baseUrl/api/v1/radiographs/research-5ia-capability';
  static String radiographAnalyzeAsync(String id) => '$baseUrl/api/v1/radiographs/$id/analyze-async';
  static String radiographJobStatus(String id) => '$baseUrl/api/v1/radiographs/$id/job-status';
  static String radiographAnalysis(String id) => '$baseUrl/api/v1/radiographs/$id/analysis';
  static String radiographReview(String id) => '$baseUrl/api/v1/radiographs/$id/review';
  static String get panoramicAnalyzeDirect => '$baseUrl/api/v1/panoramic/analyze';
  static String get procedures => '$baseUrl/api/v1/procedures';
  static String procedure(String id) => '$baseUrl/api/v1/procedures/$id';
  static String patientTreatments(String patientId) => '$baseUrl/api/v1/patients/$patientId/treatments';
  static String treatment(String id) => '$baseUrl/api/v1/treatments/$id';
  static String patientBudgets(String patientId) => '$baseUrl/api/v1/patients/$patientId/budgets';
  static String budget(String id) => '$baseUrl/api/v1/budgets/$id';
  static String currentBudgetVersion(String id) => '$baseUrl/api/v1/budgets/$id/current-version';
  static String sendBudget(String id) => '$baseUrl/api/v1/budgets/$id/send';
  static String budgetStatus(String id) => '$baseUrl/api/v1/budgets/$id/status';
  static String budgetReport(String id) => '$baseUrl/api/v1/budgets/$id/report';
  static String budgetExport(String id) => '$baseUrl/api/v1/budgets/$id/export';
  static String radiographReport(String id) => '$baseUrl/api/v1/radiographs/$id/report';
  static String radiographReportDownload(String id) => '$baseUrl/api/v1/radiographs/$id/report/download';
  static String get appointments => '$baseUrl/api/v1/appointments';
  static String get appointmentAvailableSlots => '$baseUrl/api/v1/appointments/available-slots';
  static String get appointmentReasons => '$baseUrl/api/v1/appointments/reasons';
  static String appointment(String id) => '$baseUrl/api/v1/appointments/$id';
  static String appointmentCancel(String id) => '$baseUrl/api/v1/appointments/$id/cancel';
  static String appointmentStatus(String id) => '$baseUrl/api/v1/appointments/$id/status';
  static String appointmentConfirm(String id) => '$baseUrl/api/v1/appointments/$id/confirm';
  static String get myClinicSettings => '$baseUrl/api/v1/clinics/my-clinic';
  static String get myClinicSchedules => '$baseUrl/api/v1/clinics/my-clinic/schedules';
  static String get chatThreads => '$baseUrl/api/v1/chat/threads';
  static String patientChat(String patientId) => '$baseUrl/api/v1/patients/$patientId/chat';
  static String patientChatMessages(String patientId) => '$baseUrl/api/v1/patients/$patientId/chat/messages';
  static String patientChatAttachments(String patientId) => '$baseUrl/api/v1/patients/$patientId/chat/attachments';
  static String chatThreadRead(String threadId) => '$baseUrl/api/v1/chat/threads/$threadId/read';
  static String patientOrders(String patientId) => '$baseUrl/api/v1/patients/$patientId/orders';
  static String order(String orderId) => '$baseUrl/api/v1/orders/$orderId';
  static String orderStatus(String orderId) => '$baseUrl/api/v1/orders/$orderId/status';
  static String orderPayAndSchedule(String orderId) => '$baseUrl/api/v1/orders/$orderId/pay-and-schedule';
  static String get notifications => '$baseUrl/api/v1/notifications';
  static String notificationRead(String notificationId) => '$baseUrl/api/v1/notifications/$notificationId/read';
  static String get notificationsReadAll => '$baseUrl/api/v1/notifications/read-all';
  static String get payments => '$baseUrl/api/v1/payments';
  static String patientPayments(String patientId) => '$baseUrl/api/v1/patients/$patientId/payments';
  static String paymentReceipt(String paymentId) => '$baseUrl/api/v1/payments/$paymentId/receipt';
  static String get financialSummary => '$baseUrl/api/v1/finances/summary';
  static String get financialExport => '$baseUrl/api/v1/finances/export';
  static String get financialOperations => '$baseUrl/api/v1/finances/operations';
  static String patientFinancialProfile(String patientId) => '$baseUrl/api/v1/patients/$patientId/finances';
  static String cancelFinancialOperation(String operationId) => '$baseUrl/api/v1/finances/operations/$operationId/cancel';
  static String restoreFinancialOperation(String operationId) => '$baseUrl/api/v1/finances/operations/$operationId/restore';
  static String remindPayment(String patientId) => '$baseUrl/api/v1/patients/$patientId/remind-payment';
  static String get subscriptionConfig => '$baseUrl/api/v1/subscriptions/config';
  static String get subscriptionStatus => '$baseUrl/api/v1/subscriptions/status';
  static String get subscriptionPlans => '$baseUrl/api/v1/subscriptions/plans';
  static String get subscriptionCheckout => '$baseUrl/api/v1/subscriptions/checkout';
  static String get subscriptionReconcile => '$baseUrl/api/v1/subscriptions/reconcile';
  static String get subscriptionCancel => '$baseUrl/api/v1/subscriptions/cancel';
  static String get subscriptionInvoices => '$baseUrl/api/v1/subscriptions/invoices';
  static String subscriptionInvoice(String id) => '$baseUrl/api/v1/subscriptions/invoices/$id';
  static String subscriptionInvoiceDownload(String id) => '$baseUrl/api/v1/subscriptions/invoices/$id/download';
  static String get dentistProfile => '$baseUrl/api/v1/dentist/profile';
  static String get dentistProfilePhoto => '$baseUrl/api/v1/dentist/profile/photo';
  static String get changePassword => '$baseUrl/api/v1/dentist/change-password';
  static String get patientMyProfile => '$baseUrl/api/v1/patient/profile';
  static String get patientMyProfilePhoto => '$baseUrl/api/v1/patient/profile/photo';
  static String get patientChangePassword => '$baseUrl/api/v1/patient/change-password';
  static String fullMediaUrl(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    if (path.startsWith('/')) return '$baseUrl$path';
    return '$baseUrl/$path';
  }
  static String get userPreferences => '$baseUrl/api/v1/settings/preferences';
  static String get userPreferencesReset => '$baseUrl/api/v1/settings/preferences/reset';
  static String get deviceRegister => '$baseUrl/api/v1/devices/register';
  static String get deviceUnregister => '$baseUrl/api/v1/devices/unregister';
  static String get pendingDeviceNotifications => '$baseUrl/api/v1/devices/notifications/pending';
  static String get patientPaymentMethods => '$baseUrl/api/v1/patient/payment-methods';
  static String patientPaymentMethodDetail(String id) => '$baseUrl/api/v1/patient/payment-methods/$id';
  static String get patientInstallmentPlans => '$baseUrl/api/v1/patient/installment-plans';
  static String patientInstallmentPlanDetail(String id) => '$baseUrl/api/v1/patient/installment-plans/$id';
  static String patientPayInstallment(String installmentId) => '$baseUrl/api/v1/patient/installments/$installmentId/pay';
  static String analyzeIntraoral(String patientId) => '$baseUrl/api/v1/patients/$patientId/intraoral-photos/analyze';
  static String patientIntraoralEvaluations(String patientId) => '$baseUrl/api/v1/patients/$patientId/intraoral-evaluations';
  static String patientIntraoralEvaluationDetail(String patientId, String evaluationId) => '$baseUrl/api/v1/patients/$patientId/intraoral-evaluations/$evaluationId';
  static String shareIntraoralEvaluation(String patientId, String evaluationId) => '$baseUrl/api/v1/patients/$patientId/intraoral-evaluations/$evaluationId/share-dentist';
  static String reviewIntraoralEvaluation(String patientId, String evaluationId) => '$baseUrl/api/v1/patients/$patientId/intraoral-evaluations/$evaluationId/review';
  static String get patientEvolutionary3DModelMe => '$baseUrl/api/v1/patient/evolutionary-3d-model';
  static String patientEvolutionary3DModel(String patientId) => '$baseUrl/api/v1/patients/$patientId/evolutionary-3d-model';
  static String get health => '$baseUrl/health';
}



