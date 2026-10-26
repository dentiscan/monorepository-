import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

class ApiConfig {
  static String get baseUrl {
    if (kIsWeb) {
      return 'http://localhost:8000';
    }
    if (Platform.isAndroid) {
      // Android Emulator maps 10.0.2.2 to host machine's localhost
      return 'http://10.0.2.2:8000';
    }
    return 'http://localhost:8000';
  }

  // Endpoints públicos del API Gateway
  static String get dentistRegistration => '$baseUrl/api/v1/registration/dentist';
  static String get patientRegistration => '$baseUrl/api/v1/registration/patient';
  static String registrationStatus(String idempotencyKey) =>
      '$baseUrl/api/v1/registration/status/$idempotencyKey';
  static String get login => '$baseUrl/api/v1/auth/login';
  static String get me => '$baseUrl/api/v1/auth/me';
  static String get forgotPassword => '$baseUrl/api/v1/auth/forgot-password';
  static String get verifyOtp => '$baseUrl/api/v1/auth/verify-otp';
  static String get resetPassword => '$baseUrl/api/v1/auth/reset-password';
  static String get patientDirectory => '$baseUrl/api/v1/patients/directory';
  static String get sharedInvitation => '$baseUrl/api/v1/clinics/invitations/shared';
  static String get individualInvitation => '$baseUrl/api/v1/clinics/invitations/individual';
  static String get clinicInvitations => '$baseUrl/api/v1/clinics/invitations';
  static String get redeemInvitation => '$baseUrl/api/v1/invitations/redeem';
  static String get clinicDashboard => '$baseUrl/api/v1/clinics/dashboard';
  static String patientProfile(String id) => '$baseUrl/api/v1/patients/$id/profile';
  static String patientTimeline(String id) => '$baseUrl/api/v1/patients/$id/timeline';
  static String patientDentalEvolution(String id) => '$baseUrl/api/v1/patients/$id/dental-evolution';
  static String patientToothState(String id, int toothNumber) => '$baseUrl/api/v1/patients/$id/teeth/$toothNumber';
  static String get radiographUpload => '$baseUrl/api/v1/radiographs/upload';
  static String patientRadiographs(String id) => '$baseUrl/api/v1/patients/$id/radiographs';
  static String reassignRadiograph(String id) => '$baseUrl/api/v1/radiographs/$id/reassign';
  static String get procedures => '$baseUrl/api/v1/procedures';
  static String procedure(String id) => '$baseUrl/api/v1/procedures/$id';
  static String patientTreatments(String patientId) => '$baseUrl/api/v1/patients/$patientId/treatments';
  static String treatment(String id) => '$baseUrl/api/v1/treatments/$id';
  static String patientBudgets(String patientId) => '$baseUrl/api/v1/patients/$patientId/budgets';
  static String budget(String id) => '$baseUrl/api/v1/budgets/$id';
  static String sendBudget(String id) => '$baseUrl/api/v1/budgets/$id/send';
  static String budgetStatus(String id) => '$baseUrl/api/v1/budgets/$id/status';
  static String budgetReport(String id) => '$baseUrl/api/v1/budgets/$id/report';
  static String budgetExport(String id) => '$baseUrl/api/v1/budgets/$id/export';
  static String radiographReport(String id) => '$baseUrl/api/v1/radiographs/$id/report';
  static String radiographReportDownload(String id) => '$baseUrl/api/v1/radiographs/$id/report/download';
  static String get appointments => '$baseUrl/api/v1/appointments';
  static String appointment(String id) => '$baseUrl/api/v1/appointments/$id';
  static String appointmentCancel(String id) => '$baseUrl/api/v1/appointments/$id/cancel';
  static String appointmentStatus(String id) => '$baseUrl/api/v1/appointments/$id/status';
  static String get myClinicSettings => '$baseUrl/api/v1/clinics/my-clinic';
  static String get myClinicSchedules => '$baseUrl/api/v1/clinics/my-clinic/schedules';
  static String get chatThreads => '$baseUrl/api/v1/chat/threads';
  static String patientChat(String patientId) => '$baseUrl/api/v1/patients/$patientId/chat';
  static String patientChatMessages(String patientId) => '$baseUrl/api/v1/patients/$patientId/chat/messages';
  static String chatThreadRead(String threadId) => '$baseUrl/api/v1/chat/threads/$threadId/read';
  static String patientOrders(String patientId) => '$baseUrl/api/v1/patients/$patientId/orders';
  static String order(String orderId) => '$baseUrl/api/v1/orders/$orderId';
  static String orderStatus(String orderId) => '$baseUrl/api/v1/orders/$orderId/status';
  static String get notifications => '$baseUrl/api/v1/notifications';
  static String notificationRead(String notificationId) => '$baseUrl/api/v1/notifications/$notificationId/read';
  static String get notificationsReadAll => '$baseUrl/api/v1/notifications/read-all';
  static String get payments => '$baseUrl/api/v1/payments';
  static String patientPayments(String patientId) => '$baseUrl/api/v1/patients/$patientId/payments';
  static String paymentReceipt(String paymentId) => '$baseUrl/api/v1/payments/$paymentId/receipt';
  static String get financialSummary => '$baseUrl/api/v1/finances/summary';
  static String get financialExport => '$baseUrl/api/v1/finances/export';
  static String get subscriptionStatus => '$baseUrl/api/v1/subscriptions/status';
  static String get subscriptionPlans => '$baseUrl/api/v1/subscriptions/plans';
  static String get subscriptionCheckout => '$baseUrl/api/v1/subscriptions/checkout';
  static String get subscriptionInvoices => '$baseUrl/api/v1/subscriptions/invoices';
  static String subscriptionInvoice(String id) => '$baseUrl/api/v1/subscriptions/invoices/$id';
  static String subscriptionInvoiceDownload(String id) => '$baseUrl/api/v1/subscriptions/invoices/$id/download';
  static String get dentistProfile => '$baseUrl/api/v1/dentist/profile';
  static String get dentistProfilePhoto => '$baseUrl/api/v1/dentist/profile/photo';
  static String get changePassword => '$baseUrl/api/v1/dentist/change-password';
  static String fullMediaUrl(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    if (path.startsWith('/')) return '$baseUrl$path';
    return '$baseUrl/$path';
  }
  static String get userPreferences => '$baseUrl/api/v1/settings/preferences';
  static String get userPreferencesReset => '$baseUrl/api/v1/settings/preferences/reset';
  static String get health => '$baseUrl/health';
}



