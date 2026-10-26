# DENTISCAN — AUDITORÍA FINAL DEL DESARROLLO AUTÓNOMO Y PREPARACIÓN PARA PRUEBAS MANUALES
**Flujo del Odontólogo (Checkpoints 01-B al 11)**  
**Fecha de Auditoría:** 24 de Octubre de 2026  
**Entorno:** Microservicios Docker + Frontend Flutter + PostgreSQL 16 + Android Emulator (`emulator-5554`)  
**Dictamen Oficial:** **PENDIENTE DE VALIDACIÓN MANUAL DEL PRODUCT OWNER**  
*(Ninguna historia ni flujo se declara formalmente aceptado sin la validación humana definitiva del Product Owner).*

---

## 1. PRESERVACIÓN DEL ESTADO ACTUAL Y GESTIÓN DE CONFIGURACIÓN

Se ha preservado íntegramente el estado del repositorio sin ejecutar ninguna operación destructiva:

- **Rama Git:** `master`
- **Último Commit:** [`466b267`](file:///c:/Project/Proyecto_de_tesis_TP1) — *`docs(qa): subsanar inconsistencias en rutas flutter, datos de seed, commit id y discrepancia temporal de otp`*
- **Tags de Checkpoints Verificados:**
  - `checkpoint-odontologo-01-complete`
  - `checkpoint-odontologo-02-complete`
  - `checkpoint-odontologo-03-complete`
  - `checkpoint-odontologo-04-complete`
  - `checkpoint-odontologo-05-complete`
  - `checkpoint-odontologo-06-complete`
  - `checkpoint-odontologo-07-complete`
  - `checkpoint-odontologo-08-complete`
  - `checkpoint-odontologo-09-complete`
  - `checkpoint-odontologo-10-complete`
  - `checkpoint-odontologo-11-complete`
- **Migraciones Alembic en Base de Datos (PostgreSQL 16):**
  - `identity_service`: `0006_user_preferences` (head)
  - `professional_service`: `0003_specialty_and_bio` (head)
  - `clinic_service`: `0009_payments_and_finances` (head)
  - `subscription_service`: `0003_plans_payments_invoices` (head)
- **Contenedores Docker (Healthy):**
  - `dentiscan-postgres` (Base de datos con volumen persistente `dentiscan_pgdata` intacto).
  - `dentiscan-identity` (Puerto interno 8001).
  - `dentiscan-professional` (Puerto interno 8002).
  - `dentiscan-clinic` (Puerto interno 8003).
  - `dentiscan-subscription` (Puerto interno 8004).
  - `dentiscan-gateway` (Puerto público 8000).

---

## 2. AUDITORÍA RIGUROSA DE FIGMA: PÁGINA "EXPORTACIONES" (`node-id=1984-292`)

En estricto cumplimiento de la política de trazabilidad definida en [`AUDITORIA_NODE_IDS_FIGMA.md`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/planning/AUDITORIA_NODE_IDS_FIGMA.md):
- Se eliminaron todos los identificadores sintéticos (`2000:xxxx`).
- Para cada pantalla se registran **exclusivamente Node IDs obtenidos y verificados en Figma** o se declara formalmente como *`Pendiente de extracción visual en Figma`*.
- Se contrastó cada frame oficial contra el widget real de Flutter, el archivo fuente y la ruta GoRouter activa en [`app_router.dart`](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/core/router/app_router.dart).

### Tabla de Correspondencia Real de Pantallas y Componentes

| Código Oficial | Frame Oficial en Figma `EXPORTACIONES` | Node ID Auténtico | Widget Real en Código Flutter | Archivo Fuente Real | Ruta GoRouter Real | Historia | Diferencias Visuales / Funcionales Observadas |
| :---: | :--- | :---: | :--- | :--- | :--- | :---: | :--- |
| **O-001** | `O-001 · Acceso del odontólogo 1` | `1984:54726` | `O001LoginScreen` | `features/auth/presentation/screens/o001_login_screen.dart` | `/` | HU0004 | Alta fidelidad. Incluye toggle de visualización de clave y enlace a registro O-015. |
| **O-001** | `O-001 · Acceso del odontólogo` (Var 2) | `1984:82961` | `O001LoginScreen` | `features/auth/presentation/screens/o001_login_screen.dart` | `/` | HU0004 | Variante para reingreso con correo recordado vía SharedPreferences. |
| **O-002** | `O-002 · Olvidó su contraseña` | *Pendiente extracción visual* | `O002ForgotPasswordScreen` | `features/auth/presentation/screens/o002_forgot_password_screen.dart` | `/forgot-password` | HU0006 | Campo de correo con validación de formato y botón de envío de OTP. |
| **O-005** | `O-005 · Panel clínico 1` (Var 1) | `1984:49495` | `O005ClinicDashboardScreen` | `features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart` | `/dashboard` | HU0050 | Panel clínico base, métricas de pacientes y acceso rápido a citas. |
| **O-005** | `O-005 · Panel clínico` (Var 2) | `1984:82357` | `O005ClinicDashboardScreen` | `features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart` | `/dashboard` | HU0050 | Variante con listado de casos clasificados por prioridad manual. |
| **O-008** | `O-008 · Notificaciones` | `1984:82704` | `O008NotificationsCenterScreen` | `features/communications/presentation/o008_notifications_center_screen.dart` | `/notifications` | HU0061 | Bandeja de notificaciones con marcado de lectura y redirección a hilos. |
| **O-010** | `O-010 · Verificación de Código OTP` | *Pendiente extracción visual* | `O010VerifyOtpScreen` | `features/auth/presentation/screens/o010_verify_otp_screen.dart` | `/verify-otp` | HU0006 | 6 casillas numéricas de OTP con temporizador de 15 minutos (corregido). |
| **O-011** | `O-011 · Restablecer Contraseña` | *Pendiente extracción visual* | `O011ResetPasswordScreen` | `features/auth/presentation/screens/o011_reset_password_screen.dart` | `/reset-password` | HU0006 | Formulario de nueva contraseña con políticas de complejidad. |
| **O-015** | `O-015 · Registra tu Clínica 2` (Var 2) | `1984:54826` | `O015RegisterClinicScreen` | `features/registration/presentation/screens/o015_register_clinic_screen.dart` | `/register` | HU0002 | Formulario de registro con carga de PDF de colegiatura COP. |
| **O-015** | `O-015 · Registra tu Clínica 1` (Var 1) | `1984:54933` | `O015RegisterClinicScreen` | `features/registration/presentation/screens/o015_register_clinic_screen.dart` | `/register` | HU0002 | Variante con check de consentimiento informado activo y botón habilitado. |
| **N/A** | `Horarios de Atención · Mobile 1` | `1984:55333` | `O015SchedulesScreen` | `features/registration/presentation/screens/o015_schedules_screen.dart` | `/register/schedules` | HU0002 | Configuración diaria de apertura/cierre y excepciones/feriados. |
| **O-016** | `O-016 · Directorio de pacientes` | `1984:64502` | `O016PatientsDirectoryScreen` | `features/patients/presentation/screens/o016_patients_directory_screen.dart` | `/patients` | HU0026 | Directorio con tarjeta de código compartido permanente (máx 20 usos) y búsqueda. |
| **O-017** | `O-017 · Filtros de Pacientes` | `1984:64815` | Modal de filtros en directorio | `features/patients/presentation/screens/o016_patients_directory_screen.dart` | Modal en `/patients` | HU0051 | Filtros combinados por prioridad (Alta, Media, Normal) y estado de tratamiento. |
| **O-018** | `O-018 · Agenda del odontólogo` | `1984:83492` | `O018AppointmentsAgendaScreen` | `features/appointments/presentation/o018_appointments_agenda_screen.dart` | `/appointments` | HU0030, HU0056 | Calendario con selector de fechas, vista por bloques y prevención de solapamientos. |
| **O-022** | `O-022 · Perfil Clínico del Paciente` | *Pendiente extracción visual* | `O022PatientClinicalProfileScreen` | `features/patients/presentation/screens/o022_patient_clinical_profile_screen.dart` | `/patients/:id` | HU0052 | Encabezado con datos del paciente, tipo de sangre, alergias y accesos rápidos. |
| **O-025** | `O-025 · Dashboard Financiero` | *Pendiente extracción visual* | `O025FinancialDashboardScreen` | `features/finances/presentation/o025_financial_dashboard_screen.dart` | `/finances` | HU0059 | Indicadores de ingresos, desglose por método (Yape, Plin, Tarjeta) y flujo de caja. |
| **O-029** | `O-029 · Consultorio Toñodent 1` | `1984:55199` | `O029ClinicMapScreen` | `features/registration/presentation/screens/o029_clinic_map_screen.dart` | `/register/map` | HU0002 | Mapa interactivo OpenStreetMap / Leaflet con selector de coordenadas. |
| **O-030** | `O-030 · Subir Radiografía` | *Pendiente extracción visual* | `O030UploadRadiographScreen` | `features/radiographs/presentation/screens/o030_upload_radiograph_screen.dart` | `/patients/:id/radiographs/new` | HU0014 | Selector de imagen/DICOM con validación de cabeceras y anonimización de metadatos. |
| **O-031** | `O-031 · Galería Radiográfica` | *Pendiente extracción visual* | `O031RadiographsGalleryScreen` | `features/radiographs/presentation/screens/o031_radiographs_gallery_screen.dart` | `/patients/:id/radiographs` | HU0027 | Galería de placas previas con filtrado por año y visualización en miniatura. |
| **O-032** | `O-032 · Historial clínico` | `1984:75028` | `O032ClinicalTimelineScreen` | `features/patients/presentation/screens/o032_clinical_timeline_screen.dart` | `/patients/:id/timeline` | HU0053 | Línea de tiempo cronológica con eventos de citas, presupuestos, placas y pagos. |
| **O-046** | `O-046 · Odontograma Digital` | *Pendiente extracción visual* | `O046OdontogramScreen` | `features/patients/presentation/screens/o046_odontogram_screen.dart` | `/patients/:id/odontogram` | HU0046 | Odontograma interactivo con selección de múltiples piezas y asignación de condición. |
| **O-046** | `O-046 · Validación profesional 1` (Error) | `1984:55225` | `O046CopErrorScreen` | `features/registration/presentation/screens/o046_cop_error_screen.dart` | `/register/cop-error` | HU0002 | Pantalla de rechazo por número COP no encontrado o no colegiado habilitado. |
| **O-047** | `O-047 · Datos de la clínica 1` (Error) | `1984:55269` | `O047ClinicErrorScreen` | `features/registration/presentation/screens/o047_clinic_error_screen.dart` | `/register/clinic-error` | HU0002 | Pantalla de advertencia cuando los datos de la clínica están incompletos. |
| **O-050** | `O-050 · Consolidación de Presupuesto` | *Pendiente extracción visual* | `O050BudgetConsolidationScreen` | `features/patients/presentation/screens/o050_budget_consolidation_screen.dart` | `/patients/:id/budget` | HU0024 | Consolidación de tratamientos del odontograma, edición de precios y descuentos. |
| **O-051** | `O-051 · Reporte de Plan de Tratamiento` | *Pendiente extracción visual* | `O051TreatmentPlanReportScreen` | `features/patients/presentation/screens/o051_treatment_plan_report_screen.dart` | `/patients/:id/reports/treatment-plan/:budgetId` | HU0025 | Reporte formal con firma, COP y hash de verificación `DS-BUD-...`. |
| **O-051** | `O-051 · Cuenta Recuperada` | *Pendiente extracción visual* | `O051PasswordResetSuccessScreen` | `features/auth/presentation/screens/o051_password_reset_success_screen.dart` | `/reset-success` | HU0006 | Pantalla de confirmación de contraseña actualizada exitosamente. |
| **O-052** | `O-052 · Cuenta Bloqueada` | *Pendiente extracción visual* | `O052LockedScreen` | `features/auth/presentation/screens/o052_locked_screen.dart` | `/account-locked` | HU0006 | Pantalla de bloqueo temporal tras 5 intentos fallidos de OTP. |
| **O-057** | `O-057 · Evolución Dental` | *Pendiente extracción visual* | `O057DentalEvolutionScreen` | `features/patients/presentation/screens/o057_dental_evolution_screen.dart` | `/patients/:id/dental-evolution` | HU0057 | Visualización de estados dentales históricos (tratado, alerta, ausente). |
| **O-063** | `O-063 · Ajustes de Clínica` | *Pendiente extracción visual* | `O063ClinicSettingsScreen` | `features/appointments/presentation/o063_clinic_settings_screen.dart` | `/settings/clinic` | HU0063 | Edición de horarios de atención, dirección y datos de contacto de la clínica. |
| **O-070** | `O-070 · Chat con el Paciente` | *Pendiente extracción visual* | `O070PatientChatScreen` | `features/communications/presentation/o070_patient_chat_screen.dart` | `/chat/:patientId` | HU0028 | Chat seguro bidireccional con soporte para inyección de órdenes clínicas y presupuestos. |
| **O-074** | `O-074 · Historial de Pagos de Paciente` | *Pendiente extracción visual* | `O074PatientPaymentHistoryScreen` | `features/finances/presentation/o074_patient_payment_history_screen.dart` | `/patients/:id/payments` | HU0058 | Historial de transacciones de un paciente con comprobante correlativo y hash. |
| **O-079** | `O-079 · Catálogo de Precios` | *Pendiente extracción visual* | `O079PricingCatalogScreen` | `features/patients/presentation/screens/o079_pricing_catalog_screen.dart` | `/procedures/pricing` | HU0031 | Gestión de procedimientos clínicos, categorías y precios base sin retroactividad. |
| **O-084** | `O-084 · Planes mensuales` | `1984:84329` | `O084SubscriptionPlansScreen` | `features/subscriptions/presentation/o084_subscription_plans_screen.dart` | `/settings/subscription/plans` | HU0035 | Catálogo comparativo de suscripciones (Básico, Pro, Clínica) con botón de selección. |
| **O-085** | `O-085 · Checkout de Suscripción` | *Pendiente extracción visual* | `O085SubscriptionCheckoutScreen` | `features/subscriptions/presentation/o085_subscription_checkout_screen.dart` | `/settings/subscription/checkout` | HU0036 | Formulario de pago seguro con tarjeta simulada sin almacenar datos sensibles. |
| **O-086** | `O-086 · Facturas de Suscripción` | *Pendiente extracción visual* | `O086SubscriptionInvoicesScreen` | `features/subscriptions/presentation/o086_subscription_invoices_screen.dart` | `/settings/subscription/invoices` | HU0037 | Historial de facturas de suscripción con badge `EMITIDO (SIMULADO)` y descarga. |
| **O-088** | `O-088 · Perfil del Odontólogo` | *Pendiente extracción visual* | `O088DentistProfileScreen` | `features/account/presentation/o088_dentist_profile_screen.dart` | `/settings/profile` | HU0062 | Edición de especialidad odontológica, biografía y teléfono profesional. |
| **O-089** | `O-089 · Preferencias de Usuario` | *Pendiente extracción visual* | `O089PreferencesScreen` | `features/account/presentation/o089_preferences_screen.dart` | `/settings/preferences` | HU0064 | Configuración de tema visual, notificaciones y opción de restaurar valores iniciales. |
| **O-090** | `O-090 · Invitar paciente` | `1984:52978` | `O090InvitePatientScreen` | `features/patients/presentation/screens/o090_invite_patient_screen.dart` | `/patients/invite` | HU0039 | Generación de código individual (Modalidad B, uso único, vigencia 48h). |
| **O-091** | `O-091 · Código de vinculación` | `1984:53086` | `O091LinkingCodeScreen` | `features/patients/presentation/screens/o091_linking_code_screen.dart` | `/patients/qr` | HU0039 | Visualización de código alfanumérico y código QR de vinculación generado. |
| **O-092** | `O-092 · Historial de Invitaciones` | *Pendiente extracción visual* | `O092InvitationsHistoryScreen` | `features/patients/presentation/screens/o092_invitations_history_screen.dart` | `/patients/history` | HU0039 | Lista de códigos emitidos, estado (Pendiente, Canjeado, Expirado) y fecha. |
| **O-126** | `O-126 · Periodo de prueba 1` | `1984:55322` | `O126TrialPeriodScreen` | `features/registration/presentation/screens/o126_trial_period_screen.dart` | `/register/trial-success` | HU0002 | Pantalla de bienvenida con confirmación de activación de período TRIAL. |

---

## 3. AUDITORÍA DE SEGURIDAD Y ENDURECIMIENTO TÉCNICO

### A. Autorización Obligatoria en Facturas de Suscripción (Multi-Tenant)
- **Vulnerabilidad Detectada:** La descarga de comprobantes en `/invoices/{id}/download` exigía token Bearer JWT pero no contrastaba la pertenencia del comprobante contra el `user_id` del token.
- **Corrección Aplicada:** En [`backend/gateway/app/api/v1/subscriptions.py`](file:///c:/Project/Proyecto_de_tesis_TP1/backend/gateway/app/api/v1/subscriptions.py), tanto `get_subscription_invoice_detail` como `download_subscription_invoice` ahora consultan los datos del comprobante y verifican:
  ```python
  if str(inv_data.get("user_id")) != str(user_id):
      raise HTTPException(status_code=403, detail="No tiene autorización para acceder a este comprobante.")
  ```
- **Evidencia Automatizada:** Verificado en `tests/test_hu0034_to_hu0038_subscriptions.py::test_hu0037_invoices_history_and_download`, donde un odontólogo de otra clínica con JWT válido es rechazado con `403 Forbidden`.

### B. Esclarecimiento de la Duración del Período TRIAL
- **Diagnóstico:** Se constató que en el código de backend (`backend/subscription_service/app/models/subscription.py`, `app/core/config.py` y `internal_subscriptions.py`), el plan TRIAL siempre ha estado configurado para **6 meses calendario**:
  ```python
  trial_duration_value = Column(Integer, default=6, nullable=False)
  trial_duration_unit = Column(String(10), default="MONTHS", nullable=False)
  end_date = now + relativedelta(months=plan.trial_duration_value)
  ```
- **Racional:** La mención de "120 días" provino exclusivamente de un texto descriptivo erróneo en los informes de sprint anteriores. Ningún registro ni código de microservicio operaba a 120 días. Se corrigió la documentación para reflejar fielmente los 6 meses calendario aprobados.

### C. Aclaración del Tiempo de Expiración del OTP (HU0006)
- **Diagnóstico:** Se verificó en [`backend/identity_service/app/api/internal_users.py`](file:///c:/Project/Proyecto_de_tesis_TP1/backend/identity_service/app/api/internal_users.py) que la expiración del código OTP está configurada en **15 minutos** (`expires_at = now + timedelta(minutes=15)`).
- **Corrección:** Se corrigió la documentación y el plan de pruebas para indicar 15 minutos en lugar del valor impreciso de 10 minutos.

### D. Protección de Endpoints de Desarrollo y Credenciales
- **`dev_otp`:** Oculto estrictamente cuando `settings.ENVIRONMENT == "production"`.
- **`/simulate-expiry`:** Bloqueado con `403 Forbidden` en entorno de producción.
- **Credenciales Semilla:** Se verificó que ni `dr.audit.po@dentiscan.pe` ni sus contraseñas existen hardcodeadas en los paquetes de producción de `backend/` ni `frontend/lib/`.

---

## 4. RESULTADOS DE VERIFICACIÓN AUTOMATIZADA

| Herramienta | Alcance | Resultado | Código de Salida |
| :--- | :--- | :---: | :---: |
| **Pytest** | 79 pruebas de microservicios, sagas, seguridad y flujo E2E completo | **79/79 PASSED (100 %)** | `0` |
| **Flutter Test** | 107 pruebas de widgets, navegación, odontograma, mapas y flujos | **107/107 PASSED (100 %)** | `0` |
| **Flutter Analyze** | Análisis estático de código Dart en `frontend/` | **0 issues (Clean)** | `0` |
| **Flujo E2E Completo** | `tests/test_flow_e2e_complete_audit.py` (Pasos A hasta N) | **PASSED (100 %)** | `0` |

---

## 5. INSTALACIÓN Y VERIFICACIÓN EN ANDROID (EMULATOR-5554)

- **Compilación:** `flutter build apk --debug` exitosa (`build/app/outputs/flutter-apk/app-debug.apk`).
- **Instalación:** Instalado en el emulador activo `emulator-5554` (`adb install -r`) conservando datos.
- **Arranque:** Aplicación activa y renderizada en primer plano (PID: `20128`).
- **Cuentas de Prueba Disponibles:**
  1. **Cuenta Primaria Segura (Pruebas Funcionales y Lectura):**
     - Odontólogo: *Dr. Valentin Paredes* (COP: 68317, Especialidad: Odontología General)
     - Correo: `dr.audit.po@dentiscan.pe`
     - Clave: `<CLAVE_ODONTOLOGO_LOCAL_AUDITORIA>`
     - Clínica: *Clínica Dental DentiScan Central* (Av. Dos de Mayo 880, Huánuco)
     - Paciente precargado: 1 paciente (*Carlos Mendoza Prado*, DNI/Perfil inicial con cita y odontograma)
  2. **Cuenta Descartable (Pruebas Negativas y de Bloqueo):**
     - Correo: `dr.lockout.test@dentiscan.pe`
     - Clave: `<CLAVE_PRUEBAS_BLOQUEO>`
     - Destinada exclusivamente a probar bloqueos temporales por intentos fallidos de clave u OTP sin afectar la cuenta principal.
