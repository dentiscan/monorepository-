import 'package:go_router/go_router.dart';
import 'package:frontend/features/auth/presentation/screens/o001_login_screen.dart';
import 'package:frontend/features/auth/presentation/screens/o002_forgot_password_screen.dart';
import 'package:frontend/features/auth/presentation/screens/o010_verify_otp_screen.dart';
import 'package:frontend/features/auth/presentation/screens/o011_reset_password_screen.dart';
import 'package:frontend/features/auth/presentation/screens/o051_password_reset_success_screen.dart';
import 'package:frontend/features/auth/presentation/screens/o052_locked_screen.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';
import 'package:frontend/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart';
import 'package:frontend/features/registration/presentation/screens/o015_register_clinic_screen.dart';
import 'package:frontend/features/registration/presentation/screens/o015_schedules_screen.dart';
import 'package:frontend/features/registration/presentation/screens/o029_clinic_map_screen.dart';
import 'package:frontend/features/registration/presentation/screens/o046_cop_error_screen.dart';
import 'package:frontend/features/registration/presentation/screens/o047_clinic_error_screen.dart';
import 'package:frontend/features/registration/presentation/screens/o126_trial_period_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p033_patient_welcome_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p084_patient_register_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o016_patients_directory_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o090_invite_patient_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o091_linking_code_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o092_invitations_history_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o022_patient_clinical_profile_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o032_clinical_timeline_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o057_dental_evolution_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o030_upload_radiograph_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o031_radiographs_gallery_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o079_pricing_catalog_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o046_odontogram_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o050_budget_consolidation_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o051_treatment_plan_report_screen.dart';
import 'package:frontend/features/appointments/presentation/o018_appointments_agenda_screen.dart';
import 'package:frontend/features/appointments/presentation/o063_clinic_settings_screen.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/communications/presentation/o008_notifications_center_screen.dart';
import 'package:frontend/features/finances/presentation/o025_financial_dashboard_screen.dart';
import 'package:frontend/features/finances/presentation/o074_patient_payment_history_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o084_subscription_plans_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o085_subscription_checkout_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o042_add_card_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o041_link_yape_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o083_subscription_activated_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o086_payment_unauthorized_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o087_subscription_receipt_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o088_subscription_invoices_history_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o089_receipt_send_error_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o124_plans_load_error_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o133_receipt_ready_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o134_receipt_sent_screen.dart';
import 'package:frontend/features/account/presentation/o088_dentist_profile_screen.dart';
import 'package:frontend/features/account/presentation/o089_preferences_screen.dart';
import 'package:frontend/features/account/presentation/o038_professional_settings_screen.dart';
import 'package:frontend/features/account/presentation/o103_clinic_config_screen.dart';

final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      name: 'login',
      builder: (context, state) => const O001LoginScreen(),
    ),
    // Dentist Account Recovery flow (HU0006)
    GoRoute(
      path: '/forgot-password',
      name: 'forgot_password',
      builder: (context, state) => const O002ForgotPasswordScreen(),
    ),
    GoRoute(
      path: '/verify-otp',
      name: 'verify_otp',
      builder: (context, state) => const O010VerifyOtpScreen(),
    ),
    GoRoute(
      path: '/reset-password',
      name: 'reset_password',
      builder: (context, state) => const O011ResetPasswordScreen(),
    ),
    GoRoute(
      path: '/reset-success',
      name: 'reset_success',
      builder: (context, state) => const O051PasswordResetSuccessScreen(),
    ),
    GoRoute(
      path: '/account-locked',
      name: 'account_locked',
      builder: (context, state) => const O052LockedScreen(),
    ),
    // Patient registration flow (HU0001)
    GoRoute(
      path: '/patient/register',
      name: 'patient_register',
      builder: (context, state) => const P084PatientRegisterScreen(),
    ),
    GoRoute(
      path: '/patient/welcome',
      name: 'patient_welcome',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P033PatientWelcomeScreen(
          patientName: extra?['patient_name'] as String? ?? 'Anthony Loarte',
          clinicName: extra?['clinic_name'] as String?,
          email: extra?['email'] as String?,
        );
      },
    ),
    // Patient dashboard / medical portal (HU0003)
    GoRoute(
      path: '/patient/dashboard',
      name: 'patient_dashboard',
      builder: (context, state) => const P007PatientDashboardScreen(),
    ),
    // Dentist registration flow (HU0002)
    GoRoute(
      path: '/register',
      name: 'register',
      builder: (context, state) => const O015RegisterClinicScreen(),
      routes: [
        GoRoute(
          path: 'map',
          name: 'register_map',
          builder: (context, state) => const O029ClinicMapScreen(),
        ),
        GoRoute(
          path: 'schedules',
          name: 'register_schedules',
          builder: (context, state) => const O015SchedulesScreen(),
        ),
        GoRoute(
          path: 'cop-error',
          name: 'cop_error',
          builder: (context, state) => const O046CopErrorScreen(),
        ),
        GoRoute(
          path: 'clinic-error',
          name: 'clinic_error',
          builder: (context, state) => const O047ClinicErrorScreen(),
        ),
        GoRoute(
          path: 'trial-success',
          name: 'trial_success',
          builder: (context, state) => const O126TrialPeriodScreen(),
        ),
      ],
    ),
    // Dentist dashboard (HU0002)
    GoRoute(
      path: '/dashboard',
      name: 'dashboard',
      builder: (context, state) => const O005ClinicDashboardScreen(),
    ),
    // Patients Directory and Invitations (HU0026, HU0039 - Checkpoint 02)
    GoRoute(
      path: '/patients',
      name: 'patients_directory',
      builder: (context, state) => const O016PatientsDirectoryScreen(),
    ),
    GoRoute(
      path: '/patients/invite',
      name: 'patients_invite',
      builder: (context, state) => const O090InvitePatientScreen(),
    ),
    GoRoute(
      path: '/patients/qr',
      name: 'patients_qr',
      builder: (context, state) => const O091LinkingCodeScreen(),
    ),
    GoRoute(
      path: '/patients/history',
      name: 'patients_history',
      builder: (context, state) => const O092InvitationsHistoryScreen(),
    ),
    GoRoute(
      path: '/patients/:id',
      name: 'patient_profile',
      builder: (context, state) => O022PatientClinicalProfileScreen(
        patientId: state.pathParameters['id'] ?? '',
      ),
    ),
    GoRoute(
      path: '/patients/:id/timeline',
      name: 'patient_timeline',
      builder: (context, state) => O032ClinicalTimelineScreen(
        patientId: state.pathParameters['id'] ?? '',
      ),
    ),
    GoRoute(
      path: '/patients/:id/dental-evolution',
      name: 'patient_dental_evolution',
      builder: (context, state) => O057DentalEvolutionScreen(
        patientId: state.pathParameters['id'] ?? '',
      ),
    ),
    GoRoute(
      path: '/patients/:id/radiographs',
      name: 'patient_radiographs',
      builder: (context, state) => O031RadiographsGalleryScreen(
        patientId: state.pathParameters['id'] ?? '',
      ),
    ),
    GoRoute(
      path: '/patients/:id/radiographs/new',
      name: 'patient_radiographs_new',
      builder: (context, state) => O030UploadRadiographScreen(
        patientId: state.pathParameters['id'] ?? '',
      ),
    ),
    GoRoute(
      path: '/procedures/pricing',
      name: 'procedures_pricing',
      builder: (context, state) => const O079PricingCatalogScreen(),
    ),
    GoRoute(
      path: '/patients/:id/odontogram',
      name: 'patient_odontogram',
      builder: (context, state) => O046OdontogramScreen(
        patientId: state.pathParameters['id'] ?? '',
      ),
    ),
    GoRoute(
      path: '/patients/:id/budget',
      name: 'patient_budget',
      builder: (context, state) => O050BudgetConsolidationScreen(
        patientId: state.pathParameters['id'] ?? '',
      ),
    ),
    GoRoute(
      path: '/patients/:id/reports/treatment-plan/:budgetId',
      name: 'patient_treatment_plan_report',
      builder: (context, state) => O051TreatmentPlanReportScreen(
        patientId: state.pathParameters['id'] ?? '',
        budgetId: state.pathParameters['budgetId'],
      ),
    ),
    GoRoute(
      path: '/patients/:id/reports/radiograph/:radId',
      name: 'patient_radiograph_report',
      builder: (context, state) => O051TreatmentPlanReportScreen(
        patientId: state.pathParameters['id'] ?? '',
        radiographId: state.pathParameters['radId'],
      ),
    ),
    // Checkpoint 08: Appointments agenda & Clinic settings (HU0030, HU0056, HU0063)
    GoRoute(
      path: '/appointments',
      name: 'appointments_agenda',
      builder: (context, state) => const O018AppointmentsAgendaScreen(),
    ),
    GoRoute(
      path: '/settings/clinic',
      name: 'clinic_settings',
      builder: (context, state) => const O103ClinicConfigScreen(),
    ),
    GoRoute(
      path: '/settings/clinic/tabs',
      name: 'clinic_settings_tabs',
      builder: (context, state) => const O063ClinicSettingsScreen(),
    ),
    // Checkpoint 09: Communications, Chat, Orders & Notifications (HU0028, HU0054, HU0061)
    GoRoute(
      path: '/chat/:patientId',
      name: 'patient_chat',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return O070PatientChatScreen(
          patientId: state.pathParameters['patientId'] ?? '',
          patientName: extra?['patient_name'] as String? ?? 'Paciente',
        );
      },
    ),
    GoRoute(
      path: '/notifications',
      name: 'notifications_center',
      builder: (context, state) => const O008NotificationsCenterScreen(),
    ),
    // Checkpoint 10: Finances & Patient Payments (HU0058, HU0059)
    GoRoute(
      path: '/finances',
      name: 'financial_dashboard',
      builder: (context, state) => const O025FinancialDashboardScreen(),
    ),
    GoRoute(
      path: '/patients/:id/payments',
      name: 'patient_payments',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return O074PatientPaymentHistoryScreen(
          patientId: state.pathParameters['id'] ?? '',
          patientName: extra?['patient_name'] as String? ?? 'Paciente',
        );
      },
    ),
    // Checkpoint 11: Subscriptions & Account Settings (HU0034-HU0038, HU0062, HU0064)
    GoRoute(
      path: '/settings',
      name: 'settings',
      builder: (context, state) => const O038ProfessionalSettingsScreen(),
    ),
    GoRoute(
      path: '/settings/subscription/plans',
      name: 'subscription_plans',
      builder: (context, state) => const O084SubscriptionPlansScreen(),
    ),
    GoRoute(
      path: '/settings/subscription/checkout',
      name: 'subscription_checkout',
      builder: (context, state) => O085SubscriptionCheckoutScreen(
        initialPlan: state.extra as Map<String, dynamic>?,
      ),
    ),
    GoRoute(
      path: '/settings/subscription/card',
      name: 'subscription_card',
      builder: (context, state) => O042AddCardScreen(
        initialPlan: state.extra as Map<String, dynamic>?,
      ),
    ),
    GoRoute(
      path: '/settings/subscription/yape',
      name: 'subscription_yape',
      builder: (context, state) => O041LinkYapeScreen(
        initialPlan: state.extra as Map<String, dynamic>?,
      ),
    ),
    GoRoute(
      path: '/settings/subscription/activated',
      name: 'subscription_activated',
      builder: (context, state) => O083SubscriptionActivatedScreen(
        data: state.extra as Map<String, dynamic>?,
      ),
    ),
    GoRoute(
      path: '/settings/subscription/unauthorized',
      name: 'subscription_unauthorized',
      builder: (context, state) => O086PaymentUnauthorizedScreen(
        data: state.extra as Map<String, dynamic>?,
      ),
    ),
    GoRoute(
      path: '/settings/subscription/receipt',
      name: 'subscription_receipt',
      builder: (context, state) => O087SubscriptionReceiptScreen(
        data: state.extra as Map<String, dynamic>?,
      ),
    ),
    GoRoute(
      path: '/settings/subscription/receipt-ready',
      name: 'subscription_receipt_ready',
      builder: (context, state) => O133ReceiptReadyScreen(
        data: state.extra as Map<String, dynamic>?,
      ),
    ),
    GoRoute(
      path: '/settings/subscription/receipt-sent',
      name: 'subscription_receipt_sent',
      builder: (context, state) => O134ReceiptSentScreen(
        data: state.extra as Map<String, dynamic>?,
      ),
    ),
    GoRoute(
      path: '/settings/subscription/receipt-error',
      name: 'subscription_receipt_error',
      builder: (context, state) => O089ReceiptSendErrorScreen(
        data: state.extra as Map<String, dynamic>?,
      ),
    ),
    GoRoute(
      path: '/settings/subscription/invoices-history',
      name: 'subscription_invoices_history',
      builder: (context, state) => const O088SubscriptionInvoicesHistoryScreen(),
    ),
    GoRoute(
      path: '/settings/subscription/invoices',
      name: 'subscription_invoices',
      builder: (context, state) => const O088SubscriptionInvoicesHistoryScreen(),
    ),
    GoRoute(
      path: '/settings/subscription/load-error',
      name: 'subscription_load_error',
      builder: (context, state) => const O124PlansLoadErrorScreen(),
    ),
    GoRoute(
      path: '/settings/profile',
      name: 'dentist_profile',
      builder: (context, state) => const O088DentistProfileScreen(),
    ),
    GoRoute(
      path: '/settings/preferences',
      name: 'user_preferences',
      builder: (context, state) => const O089PreferencesScreen(),
    ),
  ],
);



