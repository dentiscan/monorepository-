# DentiScan — Handoff Técnico y Guía de Continuidad de Desarrollo

**Documento:** `docs/agent/HANDOFF_ANTIGRAVITY.md`  
**Propósito:** Proveer el contexto arquitectónico, técnico, de calidad y trazabilidad necesario para retomar o continuar el desarrollo de DentiScan en cualquier sesión sin pérdida de continuidad.  
**Último Commit Verificado:** `1529e78` (fix: remove credential autofill and align clinical priority labels with backend data).  
**Fecha de Actualización:** 25 de Octubre de 2026.

---

## 1. Resumen Ejecutivo y Visión del Proyecto

**DentiScan** es una solución móvil integral de salud dental orientada a la práctica clínica odontológica y el empoderamiento del paciente en Perú.  
- **Rol Odontólogo:** Gestión clínica integral (dashboard de pacientes, agenda de citas, odontograma digital, presupuesto y planes de tratamiento, radiografías panorámicas, finanzas de clínica y suscripciones SaaS).
- **Rol Paciente:** Portal médico de seguimiento, citas, historial odontológico, visualización de planes de tratamiento y pagos.
- **Diferenciador Tecnológico:** Asistencia en diagnóstico radiográfico mediante modelos de Deep Learning para clasificación de severidad de caries dental (D1-D3) y segmentación anatómica.

---

## 2. Arquitectura del Sistema

### 2.1 Backend (Microservicios FastAPI & PostgreSQL)

El backend opera contenerizado bajo Docker Compose con aislamiento por esquemas en PostgreSQL 16:

| Servicio | Puerto Host / Interno | Base de Datos / Esquema | Responsabilidad Principal |
| :--- | :--- | :--- | :--- |
| **API Gateway** | `8000:8000` | N/A (Proxy / Enrutador) | Enrutamiento unificado (`/api/v1/*`), validación JWT, agregación de endpoints (`/clinics/dashboard`, etc.) y CORS. |
| **Identity Service** | Interno (`8001`) | `identity_schema` | Usuarios (`users`), perfiles de odontólogo y paciente (`patient_profiles`), autenticación, OTPs y tokens de refresco. |
| **Professional Service** | Interno (`8002`) | `professional_schema` | Registro de odontólogos, validación COP (Colegio Odontológico del Perú), clínicas (`clinics`), consultorios y geolocalización. |
| **Clinic Service** | Interno (`8003`) | `clinic_schema` | Expedientes, radiografías (`patient_radiographs`), odontogramas, citas (`appointments`), catálogo de precios y presupuestos. |
| **Subscription Service** | Interno (`8004`) | `subscription_schema` | Planes SaaS (TRIAL 6 meses, PRO, CLINIC), transacciones simuladas/reales, facturas y comprobantes. |
| **PostgreSQL Database** | `5432:5432` | `dentiscan_db` | Base de datos relacional multi-esquema con extensiones UUID y funciones de auditoría. |

### 2.2 Frontend (Flutter Mobile & Web)

- **Framework:** Flutter 3.x / Dart 3.x (Multiplataforma: Android nativo y Web en Chrome).
- **Patrón de Arquitectura:** Feature-First (Data, Domain, Presentation).
- **Gestor de Estado:** Riverpod (`StateNotifierProvider`, `FutureProvider`, `ProviderScope`).
- **Enrutamiento:** `GoRouter` declarativo con navegación profunda y preservación de parámetros de ruta.
- **Almacenamiento Seguro:** `FlutterSecureStorage` (Android Keystore / Web local storage seguro). **No usa `SharedPreferences` plano para credenciales.**
- **Mapeo y Geolocalización:** `flutter_map` con OpenStreetMap y geocodificación nacional (Nominatim / Perú).

---

## 3. Matriz de Rutas y Pantallas Implementadas

Definidas en `frontend/lib/core/router/app_router.dart`:

| Ruta Flutter | Nombre de Ruta | Pantalla / Widget | Identificador Figma | Funcionalidad |
| :--- | :--- | :--- | :--- | :--- |
| `/` | `login` | `O001LoginScreen` | `1984:54726` | Acceso con email y contraseña, Remember Me seguro. |
| `/forgot-password` | `forgot_password` | `O002ForgotPasswordScreen` | `1984:62708` | Solicitud de código OTP de recuperación. |
| `/verify-otp` | `verify_otp` | `O010VerifyOtpScreen` | `1984:83492` | Validación de OTP de 6 dígitos (expiración a 10 min). |
| `/reset-password` | `reset_password` | `O011ResetPasswordScreen` | `1984:82704` | Cambio de contraseña con validación de robustez. |
| `/reset-success` | `reset_success` | `O051PasswordResetSuccessScreen` | `1984:75237` | Confirmación y redirección a login. |
| `/account-locked` | `account_locked` | `O052LockedScreen` | `1984:83855` | Bloqueo temporal por 3 intentos fallidos (15 min). |
| `/register` | `register` | `O015RegisterClinicScreen` | `1984:54826` | Formulario de alta de clínica y validación COP. |
| `/register/map` | `register_map` | `O029ClinicMapScreen` | `1984:55199` | Selector interactivo de coordenadas y confirmación. |
| `/register/schedules` | `register_schedules` | `O015SchedulesScreen` | `1984:63077` | Horarios de atención y excepciones/feriados. |
| `/register/cop-error` | `cop_error` | `O046CopErrorScreen` | `1984:63582` | Pantalla de rechazo o inconsistencia en registro COP. |
| `/register/clinic-error` | `clinic_error` | `O047ClinicErrorScreen` | `1984:62833` | Conflicto de clínica duplicada o error de datos. |
| `/register/trial-success`| `trial_success` | `O126TrialPeriodScreen` | `1984:55322` | Activación formal de prueba profesional gratuita. |
| `/dashboard` | `dashboard` | `O005ClinicDashboardScreen` | `1984:49495` | **Dashboard Clínico:** Métricas, casos, FAB, navegación persistente. |
| `/patients` | `patients_directory` | `O016PatientsDirectoryScreen` | `1984:64502` | **Directorio Pacientes:** Búsqueda, lista, chips IA/estado, QR de clínica al final. |
| `/patients/invite` | `patients_invite` | `O090InvitePatientScreen` | `1984:84314` | Generador de invitación individual con caducidad 48h. |
| `/patients/qr` | `patients_qr` | `O091LinkingCodeScreen` | `1984:84354` | Código permanente y código QR grande para sala de espera. |
| `/patients/history` | `patients_history` | `O092InvitationsHistoryScreen` | `1984:75456` | Historial de invitaciones y control de usos. |
| `/patients/:id` | `patient_profile` | `O022PatientClinicalProfileScreen` | `1984:62815` | Perfil clínico del paciente, antecedentes y accesos rápidos. |
| `/patients/:id/timeline` | `patient_timeline` | `O032ClinicalTimelineScreen` | `1984:82961` | Línea de tiempo de atenciones y evoluciones. |
| `/patients/:id/dental-evolution` | `patient_dental_evolution` | `O057DentalEvolutionScreen` | `1984:82847` | Comparativa temporal de hallazgos odontológicos. |
| `/patients/:id/radiographs` | `patient_radiographs` | `O031RadiographsGalleryScreen` | `1984:82922` | Galería radiográfica panorámica por paciente. |
| `/patients/:id/radiographs/new` | `patient_radiographs_new` | `O030UploadRadiographScreen` | `1984:62596` | Subida, anonimización y reasignación de radiografías. |
| `/procedures/pricing` | `procedures_pricing` | `O079PricingCatalogScreen` | `1984:63759` | Catálogo de precios y procedimientos de la clínica. |
| `/patients/:id/odontogram` | `patient_odontogram` | `O046OdontogramScreen` | `1984:83947` | Odontograma digital interactivo (FDI 11-48). |
| `/patients/:id/budget` | `patient_budget` | `O050BudgetConsolidationScreen` | `1984:82770` | Consolidación de presupuesto clínico. |
| `/patients/:id/reports/treatment-plan/:budgetId` | `patient_treatment_plan_report` | `O051TreatmentPlanReportScreen` | `1984:75307` | Reporte e impresión de plan de tratamiento. |
| `/appointments` | `appointments_agenda` | `O018AppointmentsAgendaScreen` | `1984:62428` | Agenda clínica mensual/semanal/diaria de citas. |
| `/settings/clinic` | `clinic_settings` | `O063ClinicSettingsScreen` | `1984:75028` | Ajustes de clínica, sillones y configuraciones operativas. |
| `/chat/:patientId` | `patient_chat` | `O070PatientChatScreen` | `1984:75381` | Chat odontólogo-paciente con mensajería instantánea. |
| `/notifications` | `notifications_center` | `O008NotificationsCenterScreen` | `1984:75165` | Centro de notificaciones y alertas clínicas. |
| `/finances` | `financial_dashboard` | `O025FinancialDashboardScreen` | `1984:65084` | Panel financiero, cobros, ingresos y reportes. |
| `/patients/:id/payments` | `patient_payments` | `O074PatientPaymentHistoryScreen` | `1984:62650` | Historial de pagos y recibos por paciente. |
| `/settings/subscription/plans` | `subscription_plans` | `O084SubscriptionPlansScreen` | `1984:62955` | Selector de planes profesionales. |
| `/settings/subscription/checkout` | `subscription_checkout` | `O085SubscriptionCheckoutScreen` | `1984:63936` | Pasarela y confirmación de suscripción. |
| `/settings/subscription/invoices` | `subscription_invoices` | `O086SubscriptionInvoicesScreen` | `1984:65274` | Comprobantes y facturas de suscripción. |
| `/settings/profile` | `dentist_profile` | `O088DentistProfileScreen` | `1984:82568` | Perfil profesional del odontólogo y datos colegiatura. |
| `/settings/preferences` | `user_preferences` | `O089PreferencesScreen` | `1984:62306` | Preferencias de usuario, tema y notificaciones. |

---

## 4. Backlog de Historias de Usuario (64 HU / 256 Criterios)

El proyecto se rige estrictamente por la **Matriz Oficial de 64 Historias de Usuario y 256 Criterios de Aceptación**, documentada en detalle en:
- [`docs/qa/MATRIZ_REAL_CUMPLIMIENTO_64_HU.md`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/qa/MATRIZ_REAL_CUMPLIMIENTO_64_HU.md)
- [`docs/planning/ROADMAP_COMPLETO_ODONTOLOGO.md`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/planning/ROADMAP_COMPLETO_ODONTOLOGO.md)

### Distribución de Épicas Principales
1. **Épica 1: Autenticación, Acceso y Recuperación de Cuentas** (HU0001, HU0002, HU0004, HU0005, HU0006, HU0041).
2. **Épica 2: Registro de Pacientes y Vinculación** (HU0026, HU0039).
3. **Épica 3: Dashboard e Indicadores Clínicos** (HU0050, HU0051).
4. **Épica 4: Expediente Clínico y Odontograma** (HU0027, HU0044, HU0045, HU0046, HU0048, HU0049).
5. **Épica 5: Radiografías y Detección con Deep Learning** (HU0007, HU0008, HU0047).
6. **Épica 6: Presupuestos y Planes de Tratamiento** (HU0029, HU0052, HU0053, HU0055).
7. **Épica 7: Agenda y Citas** (HU0030, HU0031, HU0056, HU0063).
8. **Épica 8: Comunicaciones y Notificaciones** (HU0028, HU0054, HU0061).
9. **Épica 9: Finanzas y Pagos Clínicos** (HU0058, HU0059, HU0060).
10. **Épica 10: Suscripciones y Ajustes** (HU0034-HU0038, HU0062, HU0064).

---

## 5. Decisiones Técnicas y Restricciones Funcionales Críticas

1. **Principio de Veracidad Clínica:**  
   - En base de datos (`identity_schema.patient_profiles.priority`), los valores `NORMAL`, `MEDIA` y `ALTA` representan **prioridad administrativa asignada manualmente por el odontólogo** para la gestión operativa de citas.
   - **Bajo ninguna circunstancia se debe convertir `NORMAL` en un diagnóstico clínico de `BAJO RIESGO`.**
   - Cuando un paciente no ha sido evaluado mediante radiografía o diagnóstico formal validado, el sistema muestra honestamente:
     * Badge de prioridad administrativa: `PRIORIDAD NORMAL` / `PRIORIDAD MEDIA` / `PRIORIDAD ALTA`.
     * Chip de estado de IA: `IA: Sin evaluación`.
     * Estado del tratamiento: `• En Evaluación` / `• Tratamiento Activo`.
2. **Seguridad Estricta de Credenciales:**  
   - Prohibido cualquier autocompletado hardcodeado en controladores de texto (`_passwordController.text`).
   - El campo de contraseña siempre se inicializa estrictamente vacío (`""`).
   - Remember Me persiste exclusivamente el email en `FlutterSecureStorage`.
   - Ninguna credencial de auditoría o prueba debe ser expuesta en código fuente, builds, APKs ni repositorios Git.
3. **Fidelidad Visual contra Figma EXPORTACIONES:**  
   - **O-005:** Métricas en tarjetas pastel (`#FFFBEB` amber y `#F0FDF4` mint), FAB coral ovalado `+ Subir Radiografía Panorámica`, navegación inferior persistente de 5 módulos.
   - **O-016:** Bloque del código permanente de clínica y código QR **posicionado después del listado de pacientes**, barra de navegación inferior persistente siempre visible.

---

## 6. Comandos Verificados del Entorno

### 6.1 Backend y Base de Datos
```bash
# Ver estado de los microservicios Docker
docker ps

# Reiniciar gateway o un microservicio específico
docker restart dentiscan-gateway

# Consultar base de datos PostgreSQL
docker exec -it dentiscan-postgres psql -U dentiscan_admin -d dentiscan_db
```

### 6.2 Frontend Flutter
```bash
# Análisis estático (debe arrojar 0 issues)
cd frontend
flutter analyze

# Suite completa de pruebas unitarias y de widgets (107 pruebas)
flutter test

# Pruebas específicas de O-005 y O-016
flutter test test/hu0050_hu0051_dashboard_test.dart test/hu0039_hu0026_patients_test.dart

# Compilación de APK Android para depuración
flutter build apk --debug

# Compilación de Flutter Web
flutter build web
```

### 6.3 Dispositivos y ADB
```bash
# Verificar dispositivos disponibles
flutter devices

# Inspeccionar emulador conectado
$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe -s emulator-5554 shell "wm size; wm density"

# Instalar APK en el emulador
$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk

# Capturar pantalla del emulador
$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe -s emulator-5554 shell screencap -p /sdcard/screen.png
$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe -s emulator-5554 pull /sdcard/screen.png docs/screenshots/screen.png
```

---

## 7. Estado del Entorno de Ejecución

- **Docker Stack:** 6 contenedores healthy (`dentiscan-gateway`, `dentiscan-identity`, `dentiscan-professional`, `dentiscan-clinic`, `dentiscan-subscription`, `dentiscan-postgres`).
- **Emulador Android Activo:** `emulator-5554` (AVD `sdk_gphone16k_x86_64`, Android 17, resolución configurada `900x2008` en densidad `340` xhdpi).
- **Flutter Web:** Servidor local activo en `http://localhost:8088/` probado en Google Chrome con emulación móvil.
- **Git Head:** `1529e78` en rama `master`, working tree 100% limpio.

---

## 8. Integraciones Pendientes (Modelos de Deep Learning)

- **Clasificación de Caries D1-D3:** Modelo convolucional para detección de caries proximal y oclusal sobre radiografías panorámicas/bitewing.
- **Segmentación Dental:** Identificación automática de piezas dentales para mapeo FDI con el odontograma digital interactivo.
- **Estado Actual:** El módulo de subida, visualización y anonimización de radiografías está implementado y probado en backend/frontend. El microservicio de inferencia de IA está diseñado como servicio desacoplado que se integrará en las historias HU0007 y HU0008.

---

## 9. Siguiente Actividad Inmediata

1. Presentación del informe de pruebas automatizadas y fidelidad visual de **O-005** y **O-016** al Product Owner para aprobación formal de ambas pantallas.
2. Tras la aprobación, continuar con la refactorización visual y verificación de **O-022** (Expediente Clínico del Paciente), **O-030** (Subida de Radiografías) y **O-018** (Agenda de Citas).
