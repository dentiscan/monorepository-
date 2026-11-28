import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import '../storage/token_storage.dart';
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
import 'package:frontend/features/patients/presentation/screens/o122_patient_state_summary_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o032_clinical_timeline_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o033_intraoral_evaluation_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o034_clinical_order_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o035_radiographs_reception_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o036_treatment_plan_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o037_accepted_budget_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o057_dental_evolution_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o163_expanded_radiograph_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o030_upload_radiograph_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o031_radiographs_gallery_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o079_pricing_catalog_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o046_odontogram_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o050_budget_consolidation_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o051_treatment_plan_report_screen.dart';
import 'package:frontend/features/appointments/presentation/o018_appointments_agenda_screen.dart';
import 'package:frontend/features/appointments/presentation/o019_agenda_filters_screen.dart';
import 'package:frontend/features/appointments/presentation/o020_schedule_appointment_screen.dart';
import 'package:frontend/features/appointments/presentation/o063_clinic_settings_screen.dart';
import 'package:frontend/features/appointments/presentation/o015_clinic_schedules_screen.dart';
import 'package:frontend/features/appointments/presentation/p013_patient_agenda_screen.dart';
import 'package:frontend/features/appointments/presentation/p024_schedule_and_pay_screen.dart';
import 'package:frontend/features/appointments/presentation/p066_slot_occupied_screen.dart';
import 'package:frontend/features/appointments/presentation/p067_appointment_confirmed_screen.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/communications/presentation/o008_notifications_center_screen.dart';
import 'package:frontend/features/finances/presentation/o025_financial_dashboard_screen.dart';
import 'package:frontend/features/finances/presentation/o044_payment_history_screen.dart';
import 'package:frontend/features/finances/presentation/o030_patient_finances_screen.dart';
import 'package:frontend/features/finances/presentation/o074_patient_payment_history_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o084_subscription_plans_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/subscriptions/presentation/controllers/subscription_controller.dart';
import 'package:frontend/features/subscriptions/presentation/o082_membership_expired_screen.dart';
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
import 'package:frontend/features/finances/data/patient_payment_repository.dart';
import 'package:frontend/features/account/presentation/o038_professional_settings_screen.dart';
import 'package:frontend/features/account/presentation/o103_clinic_config_screen.dart';
import 'package:frontend/features/account/presentation/p031_patient_edit_profile_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p032_privacy_policy_screen.dart';
import 'package:frontend/features/auth/presentation/screens/p077_session_closed_screen.dart';
import 'package:frontend/features/auth/presentation/screens/p001_patient_login_screen.dart';
import 'package:frontend/features/auth/presentation/screens/p037_patient_wrong_password_screen.dart';
import 'package:frontend/features/auth/presentation/screens/p038_patient_account_locked_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p002_clinic_code_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p003_qr_scanner_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p057_linking_success_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p058_invalid_code_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p035_email_duplicate_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p042_camera_permission_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p095_invitation_landing_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p021_intraoral_preliminary_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p059_share_evaluation_screen.dart';
import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p015_patient_recovery_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o027_dental_treatment_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p020_evolutionary_3d_model_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p049_tooth_clinical_detail_screen.dart';
import 'package:frontend/features/patients/data/patient_3d_model.dart';
import 'package:frontend/features/finances/presentation/p078_treatment_payment_screen.dart';
import 'package:frontend/features/finances/presentation/p029_installment_plan_screen.dart';
import 'package:frontend/features/finances/presentation/p082_payment_approved_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p014_clinic_info_screen.dart';
import 'package:frontend/features/account/presentation/p070_dentist_public_profile_screen.dart';
import 'package:frontend/features/account/presentation/o127_profile_updated_screen.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/splash/presentation/denti_scan_splash_screen.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/splash',
  routes: [
    GoRoute(
      path: '/splash',
      name: 'splash',
      builder: (context, state) => const DentiScanSplashScreen(),
    ),
    GoRoute(
      path: '/',
      name: 'login',
      builder: (context, state) => const O001LoginScreen(),
    ),
    GoRoute(
      path: '/login',
      name: 'login_alias',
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
    // Patient entry and login (P-001)
    GoRoute(
      path: '/patient/login',
      name: 'patient_login',
      builder: (context, state) => const P001PatientLoginScreen(),
    ),
    // Patient registration and clinic linking flow (HU0001, Figma P-002, P-003, P-057, P-084)
    GoRoute(
      path: '/patient/clinic-code',
      name: 'patient_clinic_code',
      builder: (context, state) => const P002ClinicCodeScreen(),
    ),
    GoRoute(
      path: '/patient/scan-qr',
      name: 'patient_scan_qr',
      builder: (context, state) => const P003QrScannerScreen(),
    ),
    GoRoute(
      path: '/patient/clinic-confirmation',
      name: 'patient_clinic_confirmation',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P057LinkingSuccessScreen(
          clinicId: extra?['clinicId'] as String? ?? '',
          clinicName: extra?['clinicName'] as String? ?? 'Clínica Odontológica',
          clinicCity: extra?['clinicCity'] as String? ?? 'Huánuco, Perú',
          invitationCode: extra?['invitationCode'] as String? ?? '',
          codeType: extra?['codeType'] as String? ?? 'SHARED',
          isPreRegistration: extra?['isPreRegistration'] as bool? ?? true,
        );
      },
    ),
    GoRoute(
      path: '/patient/linking-success',
      name: 'patient_linking_success',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P057LinkingSuccessScreen(
          clinicId: extra?['clinicId'] as String? ?? '',
          clinicName: extra?['clinicName'] as String? ?? 'Clínica Odontológica',
          clinicCity: extra?['clinicCity'] as String? ?? 'Huánuco, Perú',
          invitationCode: extra?['invitationCode'] as String? ?? '',
          codeType: extra?['codeType'] as String? ?? 'SHARED',
          isPreRegistration: extra?['isPreRegistration'] as bool? ?? false,
        );
      },
    ),
    GoRoute(
      path: '/patient/register',
      name: 'patient_register',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P084PatientRegisterScreen(
          invitationCode: extra?['invitationCode'] as String?,
          clinicName: extra?['clinicName'] as String?,
          clinicId: extra?['clinicId'] as String?,
        );
      },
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
    // Patient registration error & feedback routes (P-058, P-035, P-037, P-038)
    GoRoute(
      path: '/patient/error/invalid-code',
      name: 'patient_error_invalid_code',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P058InvalidCodeScreen(
          code: extra?['code'] as String? ?? 'CÓDIGO NO RECONOCIDO',
          title: extra?['title'] as String?,
          reason: extra?['reason'] as String?,
        );
      },
    ),
    GoRoute(
      path: '/patient/error/duplicate-email',
      name: 'patient_error_duplicate_email',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P035EmailDuplicateScreen(
          email: extra?['email'] as String? ?? '',
          pendingInvitationCode: extra?['pending_invitation_code'] as String?,
          pendingClinicName: extra?['clinic_name'] as String?,
        );
      },
    ),
    GoRoute(
      path: '/patient/error/wrong-password',
      name: 'patient_error_wrong_password',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P037PatientWrongPasswordScreen(
          email: extra?['email'] as String?,
          attemptsLeft: extra?['attemptsLeft'] as int? ?? 3,
        );
      },
    ),
    GoRoute(
      path: '/patient/error/account-locked',
      name: 'patient_error_account_locked',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P038PatientAccountLockedScreen(
          email: extra?['email'] as String?,
          lockDurationMinutes: extra?['lockDurationMinutes'] as int? ?? 15,
        );
      },
    ),
    GoRoute(
      path: '/patient/camera-permission',
      name: 'patient_camera_permission',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final mode = extra?['mode'] as String?;
        final purpose = mode == 'intraoral'
            ? 'INTRAORAL'
            : (extra?['purpose'] as String? ?? 'QR');
        final origin = extra?['origin'] as String? ?? 'scans';
        return P042CameraPermissionScreen(purpose: purpose, origin: origin);
      },
    ),
    // Patient invitation deep links (P-095)
    GoRoute(
      path: '/patient/invitation/:code',
      name: 'patient_invitation_deep_link',
      builder: (context, state) {
        final code = state.pathParameters['code'] ?? '';
        return P095InvitationLandingScreen(code: code);
      },
    ),
    GoRoute(
      path: '/patient/invitation',
      name: 'patient_invitation_query',
      builder: (context, state) {
        final code = state.uri.queryParameters['code'] ?? '';
        return P095InvitationLandingScreen(code: code);
      },
    ),
    GoRoute(
      path: '/patient/recover-password',
      name: 'patient_recover_password_alias',
      redirect: (context, state) => '/forgot-password',
    ),
    // Patient photographic evaluation flow (P-005, P-021, P-059)
    GoRoute(
      path: '/patient/evaluation/capture-frontal',
      name: 'patient_evaluation_capture_frontal',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P005FrontalCaptureScreen(
          patientId: extra?['patientId'] as String?,
          origin: extra?['origin'] as String? ?? 'scans',
        );
      },
    ),
    GoRoute(
      path: '/patient/evaluation/preliminary',
      name: 'patient_evaluation_preliminary',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final eval = extra?['evaluation'] as IntraoralEvaluationModel?;
        if (eval == null) {
          return const P007PatientDashboardScreen();
        }
        return P021IntraoralPreliminaryScreen(
          evaluation: eval,
          localPhotoPaths: extra?['localPhotoPaths'] as Map<String, dynamic>?,
          origin: extra?['origin'] as String? ?? 'scans',
        );
      },
    ),
    GoRoute(
      path: '/patient/evaluation/share',
      name: 'patient_evaluation_share',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final eval = extra?['evaluation'] as IntraoralEvaluationModel?;
        final repo = extra?['repository'] as IntraoralRepository?;
        if (eval == null || repo == null) {
          return const P007PatientDashboardScreen();
        }
        return P059ShareEvaluationScreen(
          evaluation: eval,
          repository: repo,
          localPhotoPaths: extra?['localPhotoPaths'] as Map<String, dynamic>?,
          origin: extra?['origin'] as String? ?? 'scans',
        );
      },
    ),
    // Patient dashboard / medical portal (HU0003)
    GoRoute(
      path: '/patient/dashboard',
      name: 'patient_dashboard',
      builder: (context, state) {
        final tabStr = state.uri.queryParameters['tab'];
        final initialIndex = tabStr != null ? (int.tryParse(tabStr) ?? 0) : 0;
        return P007PatientDashboardScreen(
          key: ValueKey('patient_dashboard_tab_$initialIndex'),
          initialIndex: initialIndex,
        );
      },
    ),
    GoRoute(
      path: '/patient/home',
      name: 'patient_home_alias',
      redirect: (context, state) => '/patient/dashboard',
    ),
    // Patient Profile Edit (P-031 - Figma 1984:39501)
    GoRoute(
      path: '/patient/profile/edit',
      name: 'patient_profile_edit',
      builder: (context, state) => const P031PatientEditProfileScreen(),
    ),
    GoRoute(
      path: '/patient/edit-profile',
      name: 'patient_edit_profile_alias',
      redirect: (context, state) => '/patient/profile/edit',
    ),
    // Patient Privacy Policy (P-032 - Figma 1984:762)
    GoRoute(
      path: '/patient/privacy-policy',
      name: 'patient_privacy_policy',
      builder: (context, state) => const P032PrivacyPolicyScreen(),
    ),
    GoRoute(
      path: '/privacy-policy',
      name: 'privacy_policy_alias',
      redirect: (context, state) => '/patient/privacy-policy',
    ),
    // Patient Recovery & Interactive Treatment Plan (P-015 - Figma 1984:48451)
    GoRoute(
      path: '/patient/recovery',
      name: 'patient_recovery',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P015PatientRecoveryScreen(
          patientId: extra?['patient_id'] as String? ?? '',
          patientName: extra?['patient_name'] as String? ?? 'Paciente',
          planId: extra?['plan_id'] as String? ?? 'TX-01',
          version: (extra?['version'] as num?)?.toInt() ?? 1,
          totalAmount: (extra?['total_amount'] as num?)?.toDouble() ?? 0.0,
          items: (extra?['items'] as List?)?.cast<Map<String, dynamic>>() ?? [],
          clinicName: extra?['clinic_name'] as String?,
          upcomingAppointment:
              extra?['upcoming_appointment'] as Map<String, dynamic>?,
          treatments: (extra?['treatments'] as List?)
              ?.cast<Map<String, dynamic>>(),
          reviewedFindings: (extra?['reviewed_findings'] as List?)
              ?.cast<Map<String, dynamic>>(),
        );
      },
    ),
    // Patient Evolutionary 3D Model (P-020 - Figma 1984:3883)
    GoRoute(
      path: '/patient/3d',
      name: 'patient_3d_model',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P020Evolutionary3DModelScreen(
          patientId: extra?['patient_id'] as String?,
        );
      },
    ),
    // Patient Tooth Clinical Detail (P-049 - Figma 1984:17265)
    GoRoute(
      path: '/patient/tooth-detail',
      name: 'patient_tooth_detail',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final rawTooth = extra?['tooth'];
        final tooth = rawTooth is ToothEvolutionItem
            ? rawTooth
            : (rawTooth is Map<String, dynamic>
                  ? ToothEvolutionItem.fromJson(rawTooth)
                  : ToothEvolutionItem(
                      fdi: (extra?['fdi'] as num?)?.toInt() ?? 11,
                      anatomicalName:
                          extra?['anatomical_name'] as String? ??
                          'Pieza Dental',
                      maxilla: extra?['maxilla'] as String? ?? 'S',
                      condition:
                          extra?['condition'] as String? ??
                          'Sin hallazgos activos',
                    ));
        return P049ToothClinicalDetailScreen(
          tooth: tooth,
          planId: extra?['plan_id'] as String? ?? '',
          budgetId: extra?['budget_id'] as String? ?? '',
          patientId: extra?['patient_id'] as String? ?? '',
        );
      },
    ),
    // Patient Add Card (reutiliza O-042 para paciente)
    GoRoute(
      path: '/patient/payments/add-card',
      name: 'patient_payments_add_card',
      builder: (context, state) {
        final extra = state.extra is Map<String, dynamic>
            ? state.extra as Map<String, dynamic>
            : null;
        final rawCard = extra?['existingCard'];
        Map<String, dynamic>? cardMap;
        if (rawCard is Map<String, dynamic>) {
          cardMap = rawCard;
        } else if (rawCard is PatientPaymentMethod) {
          cardMap = rawCard.toJson();
        } else if (rawCard != null) {
          try {
            cardMap = (rawCard as dynamic).toJson() as Map<String, dynamic>;
          } catch (_) {}
        }
        final isEdit =
            extra?['isEditing'] == true ||
            state.uri.queryParameters['isEditing'] == 'true';
        if (cardMap == null && state.uri.queryParameters['last_four'] != null) {
          cardMap = {
            'last_four': state.uri.queryParameters['last_four'],
            'holder':
                state.uri.queryParameters['holder'] ?? 'Carlos Mendoza Prado',
            'exp_month': state.uri.queryParameters['exp_month'] ?? '12',
            'exp_year': state.uri.queryParameters['exp_year'] ?? '28',
          };
        }
        return O042AddCardScreen(
          isPatient: true,
          patientName:
              (extra?['patientName'] as String?) ??
              state.uri.queryParameters['patientName'],
          treatmentAmount: (extra?['treatmentAmount'] as num?)?.toDouble(),
          planTitle: extra?['planTitle'] as String?,
          isEditing: isEdit,
          existingCard: cardMap,
        );
      },
    ),
    // Patient Link Yape (reutiliza O-041 para paciente)
    GoRoute(
      path: '/patient/payments/link-yape',
      name: 'patient_payments_link_yape',
      builder: (context, state) {
        final extra = state.extra is Map<String, dynamic>
            ? state.extra as Map<String, dynamic>
            : null;
        final rawYape = extra?['existingYape'];
        Map<String, dynamic>? yapeMap;
        if (rawYape is Map<String, dynamic>) {
          yapeMap = rawYape;
        } else if (rawYape is PatientPaymentMethod) {
          yapeMap = rawYape.toJson();
        } else if (rawYape != null) {
          try {
            yapeMap = (rawYape as dynamic).toJson() as Map<String, dynamic>;
          } catch (_) {}
        }
        final isEdit =
            extra?['isEditing'] == true ||
            state.uri.queryParameters['isEditing'] == 'true';
        if (yapeMap == null && state.uri.queryParameters['phone'] != null) {
          yapeMap = {'phone_number': state.uri.queryParameters['phone']};
        }
        return O041LinkYapeScreen(
          isPatient: true,
          patientName:
              (extra?['patientName'] as String?) ??
              state.uri.queryParameters['patientName'],
          treatmentAmount: (extra?['treatmentAmount'] as num?)?.toDouble(),
          planTitle: extra?['planTitle'] as String?,
          isEditing: isEdit,
          existingYape: yapeMap,
        );
      },
    ),
    // Patient Treatment Payment (P-078 - Figma 1984:1054)
    GoRoute(
      path: '/patient/payments/treatment-payment',
      name: 'patient_payments_treatment_payment',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P078TreatmentPaymentScreen(
          budgetId: extra?['budgetId'] as String? ?? '',
          planId: extra?['planId'] as String? ?? 'TX-01',
          version: (extra?['version'] as num?)?.toInt() ?? 1,
          patientId: extra?['patientId'] as String? ?? '',
          patientName: extra?['patientName'] as String? ?? 'Paciente',
          totalAmount: (extra?['totalAmount'] as num?)?.toDouble() ?? 0.0,
          procedureCount: (extra?['procedureCount'] as num?)?.toInt() ?? 1,
          items:
              (extra?['items'] as List?)?.cast<Map<String, dynamic>>() ??
              const [],
          treatmentDurationValue: (extra?['treatmentDurationValue'] as num?)
              ?.toInt(),
          treatmentDurationUnit: extra?['treatmentDurationUnit'] as String?,
          clinicId: extra?['clinicId'] as String?,
          clinicName: extra?['clinicName'] as String?,
        );
      },
    ),
    // Patient Installment Plan (P-029 - Figma 1984:48900)
    GoRoute(
      path: '/patient/payments/installments',
      name: 'patient_payments_installments',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P029InstallmentPlanScreen(
          planId: extra?['planId'] as String? ?? 'TX-01',
          version: (extra?['version'] as num?)?.toInt() ?? 1,
          totalAmount: (extra?['totalAmount'] as num?)?.toDouble() ?? 0.0,
          durationValue: (extra?['durationValue'] as num?)?.toInt(),
          durationUnit: extra?['durationUnit'] as String?,
          initiallySelectedCount: (extra?['initiallySelectedCount'] as num?)
              ?.toInt(),
        );
      },
    ),
    // Patient Payment Approved (P-082 - Figma 1984:1054)
    GoRoute(
      path: '/patient/payments/approved',
      name: 'patient_payments_approved',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P082PaymentApprovedScreen(
          planId: extra?['planId'] as String? ?? 'TX-01',
          version: (extra?['version'] as num?)?.toInt() ?? 1,
          amountPaid: (extra?['amountPaid'] as num?)?.toDouble() ?? 0.0,
          remainingBalance:
              (extra?['remainingBalance'] as num?)?.toDouble() ?? 0.0,
          totalInstallments:
              (extra?['totalInstallments'] as num?)?.toInt() ?? 1,
          paidInstallmentNumber:
              (extra?['paidInstallmentNumber'] as num?)?.toInt() ?? 1,
          receiptNumber: extra?['receiptNumber'] as String? ?? '',
          paymentMethodTitle:
              extra?['paymentMethodTitle'] as String? ?? 'Tarjeta de Crédito',
          patientName: extra?['patientName'] as String? ?? 'Paciente',
          clinicName: extra?['clinicName'] as String?,
          transactionId: extra?['transactionId'] as String?,
        );
      },
    ),
    // Patient Payment Unauthorized (O-086 adaptado)
    GoRoute(
      path: '/patient/payments/unauthorized',
      name: 'patient_payments_unauthorized',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return O086PaymentUnauthorizedScreen(data: extra);
      },
    ),
    // Patient Agenda Screen (P-013 - Figma 1984:38835)
    GoRoute(
      path: '/patient/agenda',
      name: 'patient_agenda',
      builder: (context, state) {
        DateTime? initialDate;
        String? patientId;
        String? patientName;
        bool isDentistView = false;

        if (state.extra is Map<String, dynamic>) {
          final map = state.extra as Map<String, dynamic>;
          final raw = map['initialDate'];
          if (raw is DateTime) {
            initialDate = raw;
          } else if (raw is String) {
            initialDate = DateTime.tryParse(raw);
          }
          patientId =
              map['patientId'] as String? ?? map['patient_id'] as String?;
          patientName =
              map['patientName'] as String? ?? map['patient_name'] as String?;
          isDentistView = map['isDentistView'] as bool? ?? false;
        } else if (state.extra is DateTime) {
          initialDate = state.extra as DateTime;
        } else if (state.uri.queryParameters['date'] != null) {
          initialDate = DateTime.tryParse(state.uri.queryParameters['date']!);
        }

        if (state.uri.queryParameters['patientId'] != null) {
          patientId = state.uri.queryParameters['patientId'];
        }
        if (state.uri.queryParameters['isDentistView'] == 'true') {
          isDentistView = true;
        }

        return P013PatientAgendaScreen(
          initialDate: initialDate,
          patientId: patientId,
          patientName: patientName,
          isDentistView: isDentistView,
        );
      },
    ),
    // Patient Schedule and Pay (P-024 - Figma 1984:47741)
    GoRoute(
      path: '/patient/orders/:orderId/schedule-and-pay',
      name: 'patient_order_schedule_and_pay',
      builder: (context, state) {
        final orderId = state.pathParameters['orderId'] ?? '';
        final extra = state.extra as Map<String, dynamic>?;
        return P024ScheduleAndPayScreen(
          orderId: orderId,
          patientId: extra?['patient_id'] as String?,
          patientName: extra?['patient_name'] as String?,
          initialAmount: (extra?['amount'] as num?)?.toDouble() ?? 60.0,
          clinicName:
              extra?['clinic_name'] as String? ??
              'Clínica Dental Controlada QA',
        );
      },
    ),
    // Slot Conflict (P-066 - Figma 1984:47829)
    GoRoute(
      path: '/patient/orders/:orderId/slot-conflict',
      name: 'patient_order_slot_conflict',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P066SlotOccupiedScreen(
          requestedDate: extra?['requestedDate'] as String? ?? 'Hoy',
          requestedTime: extra?['requestedTime'] as String? ?? '10:00',
          reason: extra?['reason'] as String? ?? 'Radiografía Panorámica',
        );
      },
    ),
    // Appointment Confirmed (P-067 - Figma 1984:47810)
    GoRoute(
      path: '/patient/orders/:orderId/confirmed',
      name: 'patient_order_confirmed',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P067AppointmentConfirmedScreen(
          date: extra?['date'] as String? ?? 'Hoy',
          time: extra?['time'] as String? ?? '10:00 - 11:00 (60 min)',
          reason: extra?['reason'] as String? ?? 'Radiografía Panorámica',
          status: extra?['status'] as String? ?? 'Confirmada',
          clinicName:
              extra?['clinicName'] as String? ?? 'Clínica Dental Controlada QA',
          orderNumber: extra?['orderNumber'] as String? ?? 'ORD',
          amount: (extra?['amount'] as num?)?.toDouble() ?? 60.0,
        );
      },
    ),
    // Session Closed (P-077 - Figma 1984:39608)
    GoRoute(
      path: '/session-closed',
      name: 'session_closed',
      builder: (context, state) => const P077SessionClosedScreen(),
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
    // O-122: Resumen del Estado del Paciente (Figma Node ID: 1984:53142)
    GoRoute(
      path: '/patients/:id/summary',
      name: 'patient_summary',
      builder: (context, state) => O122PatientStateSummaryScreen(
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
    // O-026: Modelo Dental 3D del Paciente desde Perfil Clínico del Odontólogo (Figma 1984:66241)
    GoRoute(
      path: '/patients/:id/3d-model',
      name: 'dentist_patient_3d_model',
      builder: (context, state) {
        final patientId = state.pathParameters['id'] ?? '';
        final extra = state.extra as Map<String, dynamic>?;
        final patientName =
            extra?['patient_name'] as String? ??
            state.uri.queryParameters['patient_name'];
        return P020Evolutionary3DModelScreen(
          patientId: patientId,
          patientName: patientName,
          isDentistView: true,
        );
      },
    ),
    GoRoute(
      path: '/patients/:id/dental-evolution',
      name: 'patient_dental_evolution',
      builder: (context, state) {
        final patientId = state.pathParameters['id'] ?? '';
        final extra = state.extra as Map<String, dynamic>?;
        final patientName =
            extra?['patient_name'] as String? ??
            state.uri.queryParameters['patient_name'];
        return P020Evolutionary3DModelScreen(
          patientId: patientId,
          patientName: patientName,
          isDentistView: true,
        );
      },
    ),
    GoRoute(
      path: '/patients/:id/dental-evolution-2d',
      name: 'patient_dental_evolution_2d',
      builder: (context, state) => O057DentalEvolutionScreen(
        patientId: state.pathParameters['id'] ?? '',
      ),
    ),
    GoRoute(
      path: '/radiographs/upload',
      name: 'radiographs_upload',
      redirect: _guardRadiographUploadRoute,
      builder: (context, state) => _buildUploadRadiographRoute(state),
    ),
    GoRoute(
      path: '/patients/:id/radiographs',
      name: 'patient_radiographs',
      builder: (context, state) => O031RadiographsGalleryScreen(
        patientId: state.pathParameters['id'] ?? '',
        patientName: _extractOptionalRouteField(
          state,
          const ['patient_name', 'patientName'],
        ),
      ),
    ),
    GoRoute(
      path: '/patients/:id/radiographs/new',
      name: 'patient_radiographs_new',
      redirect: _guardRadiographUploadRoute,
      builder: (context, state) => _buildUploadRadiographRoute(
        state,
        pathPatientId: state.pathParameters['id'],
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
      builder: (context, state) =>
          O046OdontogramScreen(patientId: state.pathParameters['id'] ?? ''),
    ),
    GoRoute(
      path: '/patients/:id/budget',
      name: 'patient_budget',
      builder: (context, state) => O050BudgetConsolidationScreen(
        patientId: state.pathParameters['id'] ?? '',
      ),
    ),
    GoRoute(
      path: '/patients/:id/treatment-plan/:planId',
      name: 'dentist_patient_treatment_plan',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final patientId =
            state.pathParameters['id'] ?? extra?['patient_id'] as String? ?? '';
        final planId =
            state.pathParameters['planId'] ??
            extra?['plan_id'] as String? ??
            '';
        final patientName = extra?['patient_name'] as String? ?? 'Paciente';
        final version = extra?['version'] as int? ?? 1;
        final totalAmount = (extra?['total_amount'] as num?)?.toDouble() ?? 0.0;
        final items =
            (extra?['items'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ??
            const <Map<String, dynamic>>[];
        final budgetId = extra?['budgetId'] as String?;
        final clinicName = extra?['clinicName'] as String?;
        final treatmentDurationValue = extra?['treatmentDurationValue'] as int?;
        final treatmentDurationUnit =
            extra?['treatmentDurationUnit'] as String?;
        final treatmentDurationFormatted =
            extra?['treatmentDurationFormatted'] as String?;
        final upcomingAppointment =
            extra?['upcomingAppointment'] as Map<String, dynamic>?;
        final reviewedFindings = (extra?['reviewedFindings'] as List<dynamic>?)
            ?.cast<Map<String, dynamic>>();
        final treatments = (extra?['treatments'] as List<dynamic>?)
            ?.cast<Map<String, dynamic>>();

        return O027DentalTreatmentScreen(
          patientId: patientId,
          patientName: patientName,
          planId: planId,
          version: version,
          totalAmount: totalAmount,
          items: items,
          budgetId: budgetId,
          clinicName: clinicName,
          treatmentDurationValue: treatmentDurationValue,
          treatmentDurationUnit: treatmentDurationUnit,
          treatmentDurationFormatted: treatmentDurationFormatted,
          upcomingAppointment: upcomingAppointment,
          reviewedFindings: reviewedFindings,
          treatments: treatments,
        );
      },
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
    GoRoute(
      path: '/patients/:id/evaluations/:evalId',
      name: 'patient_intraoral_evaluation',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return O033IntraoralEvaluationScreen(
          patientId: state.pathParameters['id'] ?? '',
          evaluationId: state.pathParameters['evalId'] ?? '',
          initialData: extra,
        );
      },
    ),
    GoRoute(
      path: '/patients/:id/orders/:orderId',
      name: 'patient_clinical_order',
      builder: (context, state) => O034ClinicalOrderScreen(
        patientId: state.pathParameters['id'] ?? '',
        orderId: state.pathParameters['orderId'] ?? '',
      ),
    ),
    GoRoute(
      path: '/patients/:id/radiographs-reception',
      name: 'patient_radiographs_reception',
      builder: (context, state) {
        final radId = state.uri.queryParameters['radId'] ??
            state.uri.queryParameters['radiograph_id'] ??
            (state.extra is Map ? (state.extra as Map)['radiograph_id'] : null)?.toString();
        return O035RadiographsReceptionScreen(
          patientId: state.pathParameters['id'] ?? '',
          radiographId: radId,
        );
      },
    ),
    GoRoute(
      path: '/patients/:id/radiographs/:radId/expanded',
      name: 'patient_radiograph_expanded',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return O163ExpandedRadiographScreen(
          patientId: state.pathParameters['id'] ?? '',
          radiographId: state.pathParameters['radId'] ?? '',
          patientName: extra?['patient_name'] as String?,
          imageUrl: extra?['image_url'] as String?,
          dentistName: extra?['dentist_name'] as String?,
          studyDate: extra?['study_date'] as String?,
        );
      },
    ),
    GoRoute(
      path: '/patients/:id/plans/:planId',
      name: 'patient_treatment_plan_series',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return O036TreatmentPlanScreen(
          patientId: state.pathParameters['id'] ?? '',
          planId: state.pathParameters['planId'] ?? '',
          initialData: extra,
        );
      },
    ),
    GoRoute(
      path: '/patients/:id/plans',
      name: 'patient_treatment_plan_series_default',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return O036TreatmentPlanScreen(
          patientId: state.pathParameters['id'] ?? '',
          planId: state.uri.queryParameters['plan_id'] ?? 'PLAN-2026-001',
          initialData: extra,
        );
      },
    ),
    GoRoute(
      path: '/patients/:id/accepted-budgets/:budgetId',
      name: 'patient_accepted_budget',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return O037AcceptedBudgetScreen(
          patientId: state.pathParameters['id'] ?? '',
          budgetId: state.pathParameters['budgetId'] ?? '',
          initialData: extra,
        );
      },
    ),
    GoRoute(
      path: '/patients/:id/accepted-budgets',
      name: 'patient_accepted_budget_default',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return O037AcceptedBudgetScreen(
          patientId: state.pathParameters['id'] ?? '',
          budgetId:
              state.uri.queryParameters['budget_id'] ?? 'BUDGET-APPROVED-001',
          initialData: extra,
        );
      },
    ),
    // Checkpoint 08: Appointments agenda & Clinic settings (HU0030, HU0056, HU0063)
    GoRoute(
      path: '/agenda',
      redirect: (context, state) => '/appointments',
    ),
    GoRoute(
      path: '/appointments',
      name: 'appointments_agenda',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final patientId =
            extra?['patient_id'] as String? ??
            state.uri.queryParameters['patient_id'];
        final patientName =
            extra?['patient_name'] as String? ??
            state.uri.queryParameters['patient_name'];
        return O018AppointmentsAgendaScreen(
          initialPatientId: patientId,
          initialPatientName: patientName,
        );
      },
    ),
    GoRoute(
      path: '/appointments/new',
      name: 'appointments_new',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final patientId =
            extra?['patient_id'] as String? ??
            state.uri.queryParameters['patient_id'];
        final patientName =
            extra?['patient_name'] as String? ??
            state.uri.queryParameters['patient_name'];
        return O020ScheduleAppointmentScreen(
          initialPatientId: patientId,
          initialPatientName: patientName,
        );
      },
    ),
    GoRoute(
      path: '/appointments/filters',
      name: 'appointments_filters',
      builder: (context, state) =>
          O019AgendaFiltersScreen(initialFilters: AgendaFilters()),
    ),
    GoRoute(
      path: '/settings/clinic',
      name: 'clinic_settings',
      builder: (context, state) {
        final tabStr = state.uri.queryParameters['tab'];
        final initialTab = tabStr != null ? (int.tryParse(tabStr) ?? 0) : 0;
        return O103ClinicConfigScreen(initialTabIndex: initialTab);
      },
      routes: [
        GoRoute(
          path: 'map',
          name: 'clinic_settings_map',
          builder: (context, state) {
            final extra = state.extra as Map<String, dynamic>?;
            return O029ClinicMapScreen(
              isEditMode: true,
              clinicId: extra?['clinicId'] as String?,
              clinicName: extra?['clinicName'] as String?,
              initialAddress: extra?['initialAddress'] as String?,
              initialLatitude: (extra?['initialLatitude'] as num?)?.toDouble(),
              initialLongitude: (extra?['initialLongitude'] as num?)
                  ?.toDouble(),
              onConfirmLocation:
                  extra?['onConfirmLocation']
                      as Future<void> Function(double, double, String)?,
            );
          },
        ),
      ],
    ),
    GoRoute(
      path: '/settings/clinic/schedules',
      name: 'clinic_schedules_standalone',
      builder: (context, state) => const O015ClinicSchedulesScreen(),
    ),
    GoRoute(
      path: '/settings/clinic/tabs',
      name: 'clinic_settings_tabs',
      builder: (context, state) =>
          const O063ClinicSettingsScreen(initialTabIndex: 0),
    ),
    GoRoute(
      path: '/settings/clinic/legacy',
      name: 'clinic_settings_legacy',
      builder: (context, state) => const O103ClinicConfigScreen(),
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
          currentUserRole: extra?['current_user_role'] as String?,
          returnToDashboardOnBack: extra?['returnToDashboardOnBack'] == true,
        );
      },
    ),
    GoRoute(
      path: '/patient/chat',
      name: 'patient_direct_chat',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return FutureBuilder<String?>(
          future: TokenStorage().getPatientId(),
          builder: (context, snapshot) {
            final pid = snapshot.data ?? '';
            return O070PatientChatScreen(
              patientId: pid,
              currentUserRole: 'PATIENT',
              returnToDashboardOnBack: extra?['returnToDashboardOnBack'] == true,
            );
          },
        );
      },
    ),
    GoRoute(
      path: '/notifications',
      name: 'notifications_center',
      builder: (context, state) => const O008NotificationsCenterScreen(),
    ),
    // Checkpoint 10: Finances & Patient Payments (HU0058, HU0059, O-044, O-045, O-030)
    GoRoute(
      path: '/finances',
      name: 'financial_operations',
      builder: (context, state) => const O044PaymentHistoryScreen(),
    ),
    GoRoute(
      path: '/finances/analytics',
      name: 'financial_dashboard',
      builder: (context, state) => const O025FinancialDashboardScreen(),
    ),
    GoRoute(
      path: '/patients/:id/finances',
      name: 'patient_finances',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return O030PatientFinancesScreen(
          patientId: state.pathParameters['id'] ?? '',
          patientName: extra?['patient_name'] as String?,
        );
      },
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
      path: '/settings/subscription/expired',
      name: 'subscription_expired',
      builder: (context, state) => O082MembershipExpiredScreen(
        initialData: state.extra as Map<String, dynamic>?,
      ),
    ),
    GoRoute(
      path: '/subscription/expired',
      name: 'membership_expired',
      builder: (context, state) => O082MembershipExpiredScreen(
        initialData: state.extra as Map<String, dynamic>?,
      ),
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
      builder: (context, state) =>
          O042AddCardScreen(initialPlan: state.extra as Map<String, dynamic>?),
    ),
    GoRoute(
      path: '/settings/subscription/yape',
      name: 'subscription_yape',
      builder: (context, state) =>
          O041LinkYapeScreen(initialPlan: state.extra as Map<String, dynamic>?),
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
      builder: (context, state) =>
          O133ReceiptReadyScreen(data: state.extra as Map<String, dynamic>?),
    ),
    GoRoute(
      path: '/settings/subscription/receipt-sent',
      name: 'subscription_receipt_sent',
      builder: (context, state) =>
          O134ReceiptSentScreen(data: state.extra as Map<String, dynamic>?),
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
      builder: (context, state) =>
          const O088SubscriptionInvoicesHistoryScreen(),
    ),
    GoRoute(
      path: '/settings/subscription/invoices',
      name: 'subscription_invoices',
      builder: (context, state) =>
          const O088SubscriptionInvoicesHistoryScreen(),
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
    // Patient Clinic Info & Map (P-014 - Figma 1984:48238)
    GoRoute(
      path: '/patient/clinic-info',
      name: 'patient_clinic_info',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final clinicId =
            extra?['clinicId'] as String? ??
            state.uri.queryParameters['clinicId'];
        final clinic = extra?['clinic'] as ClinicDetailModel?;
        final isDentistView =
            extra?['isDentistView'] as bool? ??
            (state.uri.queryParameters['isDentistView'] == 'true');
        return P014ClinicInfoScreen(
          clinicId: clinicId,
          clinic: clinic,
          isDentistView: isDentistView,
        );
      },
    ),
    // Patient Dentist Public Profile (P-070 - Figma 1984:48308)
    GoRoute(
      path: '/patient/dentist-profile',
      name: 'patient_dentist_profile',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final dentistId =
            extra?['professionalId'] as String? ??
            extra?['dentistId'] as String? ??
            state.uri.queryParameters['dentistId'];
        final clinicId =
            extra?['clinicId'] as String? ??
            state.uri.queryParameters['clinicId'];
        final profileData = extra?['profileData'] as Map<String, dynamic>?;
        final isPreview = extra?['isDentistPreview'] as bool? ?? false;
        return P070DentistPublicProfileScreen(
          profileData: profileData,
          dentistId: dentistId,
          clinicId: clinicId,
          isDentistPreview: isPreview,
        );
      },
    ),
    // Dentist Public Profile Preview (O-127 -> P-070)
    GoRoute(
      path: '/dentist/public-profile',
      name: 'dentist_public_profile',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return P070DentistPublicProfileScreen(
          profileData: extra,
          isDentistPreview: true,
        );
      },
    ),
    // Dentist Profile Updated Confirmation (O-127)
    GoRoute(
      path: '/settings/profile/updated',
      name: 'dentist_profile_updated',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return O127ProfileUpdatedScreen(profileData: extra);
      },
    ),
  ],
);

String? _guardRadiographUploadRoute(BuildContext context, GoRouterState state) {
  try {
    final container = ProviderScope.containerOf(context, listen: false);
    if (container.read(subscriptionControllerProvider).isExpired) {
      return '/subscription/expired';
    }
  } catch (_) {
    // Tests aislados sin ProviderScope; O030 también valida membresía en UI.
  }
  return null;
}

String? _extractOptionalRouteField(GoRouterState state, List<String> keys) {
  final extra =
      state.extra is Map ? Map<String, dynamic>.from(state.extra as Map) : null;
  for (final key in keys) {
    final fromExtra = extra?[key]?.toString().trim();
    if (fromExtra != null && fromExtra.isNotEmpty) return fromExtra;
    final fromQuery = state.uri.queryParameters[key]?.trim();
    if (fromQuery != null && fromQuery.isNotEmpty) return fromQuery;
  }
  return null;
}

Widget _buildUploadRadiographRoute(
  GoRouterState state, {
  String? pathPatientId,
}) {
  final rawPatientId = pathPatientId ??
      _extractOptionalRouteField(state, const ['patient_id', 'patientId']);
  final cleanPatientId =
      (rawPatientId != null && rawPatientId.trim().isNotEmpty)
          ? rawPatientId.trim()
          : null;
  final cleanPatientName =
      _extractOptionalRouteField(state, const ['patient_name', 'patientName']);
  return O030UploadRadiographScreen(
    patientId: cleanPatientId,
    patientName: cleanPatientName,
  );
}
