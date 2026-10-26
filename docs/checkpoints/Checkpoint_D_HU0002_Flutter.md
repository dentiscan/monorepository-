# DENTISCAN — INFORME TÉCNICO Y AUDITORÍA FINAL
## CIERRE DEFINITIVO DEL CHECKPOINT D: IMPLEMENTACIÓN E INTEGRACIÓN DEL FRONTEND FLUTTER DE HU0002 (REGISTRO DEL ODONTÓLOGO)

---

### 1. RESUMEN EJECUTIVO Y ESTADO GENERAL

El **Checkpoint D** queda formalmente cerrado y auditado con la implementación, verificación en emulador Android, verificación en navegador Chrome (Web), integración con microservicios FastAPI reales y persistencia en PostgreSQL para la historia de usuario **HU0002 — Registro del Odontólogo**.

Todas las pantallas y flujos fueron desarrollados tomando como fuente oficial la página **EXPORTACIONES** (nodo `1984:292`) de Figma.

- **Frontend:** Flutter 3.44.1, Dart 3.12.1, Flutter Riverpod 3.4.3 (`Notifier` / `NotifierProvider`), GoRouter 17.2.0, Dio 5.9.2, Flutter Secure Storage 10.0.0, Flutter Map 8.2.2 + `latlong2` 0.9.1 (OpenStreetMap), File Picker 13.1.0.
- **Backend Integrado:** API Gateway en FastAPI en `http://10.0.2.2:8000` (Android) y `http://localhost:8000` (Web), con orquestador de Saga distribuida sobre PostgreSQL 16 (5 esquemas independientes).
- **Control de Calidad Estático y Automatizado:**
  - `flutter analyze`: **0 problemas encontrados** (`No issues found!`).
  - `flutter test`: **8/8 pruebas unitarias y de widgets aprobadas** (100% de éxito).
  - `flutter build apk --debug`: Compilación exitosa del APK (`frontend/build/app/outputs/flutter-apk/app-debug.apk`).
  - `flutter build web --release`: Compilación web exitosa para Chrome.
- **Persistencia y Consentimiento:** Esquema actualizado incrementalmente con migración Alembic `0002_add_consent_audit.py`, registrando versión y marca de tiempo legal del consentimiento informado (Ley N° 29733).

---

### 2. CORRECCIÓN OBLIGATORIA DE LA MATRIZ DE CRITERIOS DE ACEPTACIÓN (HU0002)

Conforme a la especificación oficial del proyecto (Excel de Requisitos), se restablece la matriz de criterios con sus 4 escenarios originales. La idempotencia queda documentada en su sección correspondiente como prueba técnica complementaria de confiabilidad distribuida.

| Criterio | Nombre del Escenario | Definición Formal (Gherkin / Negocio) | Evidencia Técnica de Implementación y Prueba | Estado |
| :--- | :--- | :--- | :--- | :---: |
| **CA-1** | **Registro exitoso** | Dado que el odontólogo ingresa datos personales válidos, número de colegiatura COP, datos de clínica con ubicación en mapa, horarios de atención, credencial digital y aceptación del consentimiento informado; cuando confirma el registro; entonces el sistema crea su cuenta, activa el plan TRIAL gratuito por 6 meses y confirma el acceso. | Pantallas [O-015](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/registration/presentation/screens/o015_registration_screen.dart) y [O-126](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/registration/presentation/screens/o126_trial_period_screen.dart). Saga distribuida ejecuta creación en `identity`, `professional`, `clinic` y `subscription`. Persistencia verificada en PostgreSQL con suscripción TRIAL por 6 meses exactos (2026-10-23 a 2027-04-23). | **CUMPLIDO** |
| **CA-2** | **Validación COP** | Dado que el odontólogo ingresa un número de COP no válido o con formato incorrecto; cuando intenta avanzar en el registro; entonces el sistema bloquea el avance, muestra la pantalla de error [O-046](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/registration/presentation/screens/o046_cop_error_screen.dart) con el detalle del error y permite retornar al formulario conservando todos los datos previamente ingresados. | Implementado en `RegistrationController`. Al detectar un COP que no cumple la regla de formato (numérico de 4 a 6 dígitos), navega a [O-046](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/registration/presentation/screens/o046_cop_error_screen.dart). El botón "Corregir COP" retorna a O-015 con todos los datos personales, mapa y horarios intactos en memoria. | **CUMPLIDO** |
| **CA-3** | **Datos de clínica** | Dado que el odontólogo no completa los datos requeridos de la clínica (nombre comercial, dirección o ubicación en mapa) o registra horarios inconsistentes; cuando intenta registrarse; entonces el sistema impide el registro, orienta al usuario mediante [O-047](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/registration/presentation/screens/o047_clinic_error_screen.dart) o advertencias contextuales y permite completar la información sin pérdida del estado. | Implementado con mapa interactivo [O-029](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/registration/presentation/screens/o029_map_screen.dart) (OpenStreetMap) y pantalla de [Horarios de Atención](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/registration/presentation/screens/schedules_screen.dart) con validación apertura < cierre. En caso de omisión clínica, la pantalla [O-047](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/registration/presentation/screens/o047_clinic_error_screen.dart) permite regresar y completar los datos sin reinicio del formulario. | **CUMPLIDO** |
| **CA-4** | **Acceso posterior** | Dado que el registro finaliza correctamente; cuando el odontólogo ingresa a la aplicación (o inicia sesión posteriormente); entonces accede al dashboard profesional ([O-005](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart)) con las funciones habilitadas según su plan TRIAL activo. | Transición fluida post-registro desde [O-126](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/registration/presentation/screens/o126_trial_period_screen.dart) ("Ir a Inicio") mediante auto-login con JWT emitido, accediendo al dashboard [O-005](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart). Comprobado además el cierre de sesión y re-login posterior exitoso con credenciales desde [O-001](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/auth/presentation/screens/o001_login_screen.dart). | **CUMPLIDO** |

#### Prueba Técnica Complementaria: Idempotencia y Recuperación Distribuida
- **Objetivo:** Garantizar que reintentos de red o envíos duplicados no generen cuentas huérfanas ni inconsistencias en la base de datos de microservicios.
- **Implementación:** El cliente Flutter genera una cabecera `Idempotency-Key` (UUIDv4) por intento de registro. La Saga orquestada en FastAPI calcula la huella digital SHA-256 del payload sanitizado.
- **Resultado:** Si se reenvía la misma clave con el mismo payload, el backend responde de forma idempotente con la respuesta previamente generada sin re-ejecutar pasos de la Saga. Si se detecta colisión de correo o COP en un registro independiente, responde HTTP 409 Conflict.

---

### 3. COMPARACIÓN VISUAL: FIGMA EXPORTACIONES FRENTE A FLUTTER

Se confrontaron las capturas auténticas de Figma obtenidas de la página **EXPORTACIONES** (guardadas en `docs/screenshots/checkpoint_d/figma/`) contra las capturas reales obtenidas del emulador Android y navegador Web (guardadas en `docs/screenshots/checkpoint_d/`):

| Pantalla y Nodo Figma | Captura Figma EXPORTACIONES | Captura Real Flutter (Android / Web) | Fidelidad Visual y Comparación de Componentes |
| :--- | :--- | :--- | :--- |
| **O-001: Acceso Odontólogo**<br>`1984:54726` | [`figma_o001_acceso.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/figma/figma_o001_acceso.png) | [`android_screen_o001_clean.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/android_screen_o001_clean.png)<br>[`web_screen_o001.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/web_screen_o001.png) | **Alta Fidelidad.** Fondo oscuro `#0B131E`, gradiente primario `#00A3FF` → `#0D9488`, isotipo DentiScan, campos de texto estilizados con selector de visibilidad de clave, enlace "¿Olvidó su contraseña?", separador "O continuar con" y enlace inferior a O-015 "¿No tienes cuenta? Registra tu clínica aquí". |
| **O-015: Registra tu Clínica (Variante 2)**<br>`1984:54826` | [`figma_o015_registro2.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/figma/figma_o015_registro2.png) | [`android_screen_o015_clean.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/android_screen_o015_clean.png) | **Alta Fidelidad.** Fondo claro `#F8FAFC`, barra superior con botón "Volver", avatar médico circular, campos de datos personales (Nombre, Email, Contraseña, COP), selector de documento PDF/imagen para credencial profesional y botones de acción secundaria para mapa y horarios. |
| **O-015: Registra tu Clínica (Variante 1)**<br>`1984:54933` | [`figma_o015_registro1.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/figma/figma_o015_registro1.png) | [`android_screen_o015_bottom_clean.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/android_screen_o015_bottom_clean.png)<br>[`web_screen_o015.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/web_screen_o015.png) | **Alta Fidelidad.** Sección inferior del formulario con casilla interactiva de Consentimiento Informado (Ley N° 29733 de Protección de Datos Personales), enlace a Términos y Condiciones, y botón de acción principal "Crear Cuenta e Iniciar Prueba". En Flutter ambas variantes coexisten en un único formulario desplazable (*single-scroll*) para evitar inconsistencias de navegación. |
| **O-029: Ubicación en Mapa**<br>`1984:55199` | [`figma_o029_mapa.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/figma/figma_o029_mapa.png) | [`android_screen_o029.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/android_screen_o029.png) | **Alta Fidelidad.** Mapa interactivo funcional en Huánuco (`-9.9306, -76.2422`) con `FlutterMap` y capas OpenStreetMap, pin de geolocalización dinámico, tarjeta flotante inferior "Consultorio Toñodent", display de coordenadas seleccionadas y botón "Confirmar Ubicación". Incluye atribución legal cartográfica. |
| **Horarios de Atención**<br>`1984:55333` | [`figma_horarios.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/figma/figma_horarios.png) | [`android_screen_horarios.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/android_screen_horarios.png)<br>[`android_screen_horarios_bottom.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/android_screen_horarios_bottom.png) | **Alta Fidelidad.** Lista interactiva de lunes a viernes con switches, selectores de hora de apertura y cierre (09:00 - 18:00), tarjeta de fin de semana (sábado y domingo), botón "Añadir Excepción / Fecha Especial" con modal de calendario y botón "Guardar Horarios". |
| **Modal de Fecha Especial**<br>*(Subcomponente de Horarios)* | Integrado en nodo `1984:55333` | Verificado en código y widget test (`schedules_screen.dart: _showSpecialDateDialog`) | **Alta Fidelidad.** Modal emergente con selector de fecha (`showDatePicker`), campo de motivo ("Feriado local", "Capacitación") y horario especial. |
| **O-046: Error de COP**<br>`1984:55225` | [`figma_o046_error_cop.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/figma/figma_o046_error_cop.png) | [`android_screen_o046_result.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/android_screen_o046_result.png) | **Alta Fidelidad.** Ícono circular coral/rojo con escudo de alerta, título "Número COP No Válido", mensaje explicativo sobre verificación profesional, tarjeta con el número erróneo ingresado, botón principal "Corregir COP" y enlace a soporte técnico. |
| **O-047: Error de Clínica**<br>`1984:55269` | [`figma_o047_error_clinica.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/figma/figma_o047_error_clinica.png) | Verificado en widget test (`test 4: O-047 Datos de la clínica renders warning and actions`) | **Alta Fidelidad.** Ícono ámbar de alerta clínica, título "Datos de Clínica Incompletos", texto orientador para definir nombre, dirección y mapa, y botón "Completar Datos" que retorna a O-015 sin perder el estado del formulario. |
| **O-126: Periodo de Prueba**<br>`1984:55322` | [`figma_o126_periodo_prueba.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/figma/figma_o126_periodo_prueba.png) | [`android_screen_after_submit.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/android_screen_after_submit.png) | **Alta Fidelidad.** Ícono teal de verificación exitosa, tarjeta destacada "Plan Gratuito de Prueba — 6 Meses" con fecha calculada por backend (`2027-04-23`), lista de beneficios del plan TRIAL y botón "Ir a Inicio" que ejecuta login transparente. |
| **O-005: Panel Clínico (Dashboard)**<br>`1984:49495` | [`figma_o005_panel_clinico.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/figma/figma_o005_panel_clinico.png) | [`android_screen_dashboard_empty_state.png`](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/android_screen_dashboard_empty_state.png) | **Alineado a Alcance HU0002.** Saludo dinámico al odontólogo registrado ("Dr. Anthony Loarte", "Consultorio Toñodent"), badge de plan TRIAL activo, métricas auténticas en `0` (sin casos inventados), contenedor de **Estado Vacío** ("Sin casos clínicos registrados") y controles de futuras historias claramente deshabilitados/informativos. |

---

### 4. AUDITORÍA Y PERSISTENCIA DEL CONSENTIMIENTO INFORMADO (LEY N° 29733)

Para garantizar la acreditación legal de la aceptación del tratamiento de datos personales:

1. **Obligatoriedad en Frontend:**
   - La casilla `Acepto las Políticas de Privacidad y el Tratamiento de Datos Personales (Ley N° 29733)` en [O-015](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/registration/presentation/screens/o015_registration_screen.dart) es obligatoria.
   - Si no está marcada, el envío se bloquea en cliente mostrando una alerta SnackBar: *"Debe aceptar las políticas de privacidad y tratamiento de datos personales conforme a la Ley N° 29733 para registrarse"*.
2. **Identificación de Versión:**
   - Se definió la versión contractual activa `consent_version = "1.0"`.
3. **Transmisión y Contrato de Backend (`POST /api/v1/registration/dentist`):**
   - El formulario multipart envía los campos `consent_accepted: bool` y `consent_version: str = "1.0"`.
   - El API Gateway valida que `consent_accepted` sea estrictamente `True`; de lo contrario, responde HTTP 400 Bad Request.
   - El orquestador de Saga registra en el `sanitized_request_payload` la aceptación, la versión, la marca de tiempo UTC y el marco legal:
     ```json
     {
       "consent_accepted": true,
       "consent_version": "1.0",
       "consent_accepted_at": "2026-10-23T10:20:00Z",
       "consent_framework": "Ley N° 29733"
     }
     ```
4. **Migración Incremental Alembic en PostgreSQL:**
   - Se creó la migración incremental [`backend/professional_service/alembic/versions/0002_add_consent_audit.py`](file:///c:/Project/Proyecto_de_tesis_TP1/backend/professional_service/alembic/versions/0002_add_consent_audit.py) con `down_revision = "0001_initial_prof"`, sin modificar la migración inicial.
   - Se agregaron las columnas `consent_version VARCHAR(20)` y `consent_accepted_at TIMESTAMP WITH TIME ZONE` a la tabla `professional_schema.professionals`.
   - Se ejecutó `alembic upgrade head` en el contenedor `dentiscan-professional` (código de salida 0).
   - Verificación de esquema en PostgreSQL:
     ```sql
     -- professional_schema.professionals
     consent_version     | character varying(20)    | default '1.0'
     consent_accepted_at | timestamp with time zone | 
     ```

---

### 5. AUDITORÍA DE SEGURIDAD DE TOKENS Y CREDENCIALES

Se auditó integralmente el módulo [TokenStorage](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/core/storage/token_storage.dart) y los repositorios de autenticación:

1. **Almacenamiento Seguro Exclusivo:**
   - Los tokens JWT (`access_token`, `refresh_token`) se almacenan única y exclusivamente a través de `FlutterSecureStorage`.
   - En Android, opera mediante el hardware **Android Keystore**, utilizando cifrado autenticado AES-GCM y envoltura RSA-OAEP.
2. **Prohibición de SharedPreferences para Secretos:**
   - Se verificó la totalidad de `frontend/lib/`: **0 referencias a `SharedPreferences` para tokens, contraseñas o datos sensibles**.
3. **Contraseñas Nunca Almacenadas Localmente:**
   - Las contraseñas del odontólogo únicamente viajan en memoria durante el envío de inicio de sesión o registro; jamás se persisten en almacenamiento local.
4. **Cierre de Sesión Seguro (`Logout`):**
   - El método `TokenStorage.clearTokens()` ejecuta la eliminación explícita de `jwt_token`, `refresh_token` y `user_email` del almacenamiento seguro de la plataforma.
5. **Cero Exposición en Registros:**
   - No se imprimen contraseñas ni tokens en `print()` o logs de depuración (verificado mediante análisis de código: 0 sentencias de depuración con credenciales).

---

### 6. LIMPIEZA DEL DASHBOARD O-005 (PANEL CLÍNICO)

En cumplimiento estricto con el alcance acotado a HU0002:

1. **Eliminación de Datos Clínicos Ficticios:**
   - Se eliminaron las 7 tarjetas de pacientes simulados ("Anthony Loarte #4092", "Robert Fox", etc.) y las métricas inventadas (`4` revisiones, `12` tratamientos).
2. **Implementación de Estado Vacío Auténtico:**
   - Las métricas clínicas se fijaron en sus valores reales iniciales: **`0` REV. PENDIENTES** y **`0` TRA. ACTIVOS**.
   - Se implementó una tarjeta central de **Estado Vacío** con ícono clínico, título *"Sin casos clínicos registrados"* y texto descriptivo: *"Tu periodo de prueba gratuito está listo. Puedes comenzar registrando tu primer paciente o cargando una radiografía panorámica."*
   - Se incluyó el distintivo informativo del plan: **"Plan TRIAL Activo (6 meses)"**.
3. **Deshabilitación Informativa de Acciones Futuras:**
   - Los botones de la barra de navegación inferior ("Diagnósticos", "Pacientes", "Historial") y el botón de acción flotante disponen de controladores informativos tipo SnackBar (*"Módulo no implementado en HU0002 — Disponible en próximos checkpoints"*), sin invocar historias de usuario no autorizadas.

---

### 7. VERIFICACIÓN EN NAVEGADOR CHROME (FLUTTER WEB)

Se compiló y probó la versión web de la aplicación mediante servidor local HTTP y subagente de navegación Chrome:

- **Compilación Web:** `flutter build web --release` ejecutado exitosamente (36.1 segundos).
- **Inspección en Navegador Chrome:**
  - Pantalla [O-001 (Acceso)](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/web_screen_o001.png): Renderizado íntegro con tema oscuro, formularios centrados y responsivos.
  - Pantalla [O-015 (Registro)](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/checkpoint_d/web_screen_o015.png): Formulario completo visible con scroll fluido, campos de entrada, botones de selector documental, acceso a mapa y horarios, y casilla de consentimiento informado.
  - **Consola de Desarrollo:** **0 errores graves de consola**. El router GoRouter manejó adecuadamente la navegación por hash (`#/`, `#/register`).
  - **Compatibilidad Documental:** `FilePicker` web opera mediante blobs binarios en memoria compatibles con el contrato multipart del API Gateway.

---

### 8. REGRESIÓN FINAL Y COMPILACIÓN DE ARTEFACTOS

Tras incorporar las correcciones de criterios, consentimiento incremental, seguridad de almacenamiento y limpieza del dashboard:

1. **Análisis Estático:**
   ```powershell
   flutter analyze
   # Resultado: Analyzing frontend... No issues found! (ran in 1.5s)
   ```
2. **Suite de Pruebas Automatizadas:**
   ```powershell
   flutter test
   # Resultado: 8/8 tests passed! (100% éxito)
   ```
   - `HU0002 Frontend Widget & Flow Tests O-001 Acceso Odontólogo renders correctly with design tokens` (PASS)
   - `DentiScanApp smoke test - renders login screen O-001` (PASS)
   - `HU0002 Frontend Widget & Flow Tests Navigation from O-001 to O-015 Registra tu Clínica works` (PASS)
   - `HU0002 Frontend Widget & Flow Tests O-046 Validación profesional (COP Error) renders faithful layout` (PASS)
   - `HU0002 Frontend Widget & Flow Tests O-047 Datos de la clínica (Clinic Error) renders warning and actions` (PASS)
   - `HU0002 Frontend Widget & Flow Tests O-126 Periodo de prueba renders trial duration and activation` (PASS)
   - `HU0002 Frontend Widget & Flow Tests Horarios de Atención screen renders daily controls and exceptions` (PASS)
   - `HU0002 Frontend Widget & Flow Tests O-005 Panel Clínico renders metrics cards, case list, and bottom bar` (PASS)
3. **Compilación de APK Android:**
   ```powershell
   flutter build apk --debug
   # Archivo generado: frontend/build/app/outputs/flutter-apk/app-debug.apk (185,035,306 bytes)
   ```
   Instalado y probado en el emulador real `emulator-5554` mediante `adb install -r`.
4. **Estado de Contenedores Backend (Docker Compose):**
   - `dentiscan-gateway`: Up (healthy) en puerto 8000.
   - `dentiscan-identity`: Up (healthy).
   - `dentiscan-professional`: Up (healthy) con migración `0002_add_consent_audit` aplicada.
   - `dentiscan-clinic`: Up (healthy).
   - `dentiscan-subscription`: Up (healthy).
   - `dentiscan-postgres`: Up (healthy) con esquemas y datos íntegros intactos.

---

### 9. DIFERENCIAS PENDIENTES Y OBSERVACIONES DE DISEÑO

1. **Unificación de O-015 en Pantalla Desplazable Única:**
   En Figma, O-015 aparece dividida en dos variantes estáticas (`1984:54826` y `1984:54933`). En Flutter se implementó como un único formulario desplazable con scroll reactivo, evitando que el usuario deba saltar artificialmente entre pantallas separadas para aceptar el consentimiento o cargar su credencial.
2. **Resolución de Pantalla del Emulador:**
   El emulador Android utilizado opera a una resolución física de 1280 × 2856 (pantalla vertical de alta densidad). La disposición visual responsive de Flutter adapta correctamente los paddings y proporciones conforme al mockup de Figma.
3. **Consentimiento en Base de Datos:**
   El consentimiento queda respaldado legalmente tanto en la Saga (`saga_schema.registration_sagas.sanitized_request_payload`) como de manera estructurada en `professional_schema.professionals (consent_version, consent_accepted_at)`.

---

### 10. DECLARACIÓN FINAL DE CIERRE DEL CHECKPOINT D

El **Checkpoint D** se declara formalmente **FINALIZADO Y CERRADO**.

> [!IMPORTANT]
> **COMPROMISO DE NO INICIAR EL CHECKPOINT E:**
> En estricto cumplimiento de las instrucciones maestras:
> - **NO** se ha iniciado el Checkpoint E.
> - **NO** se han implementado nuevas historias de usuario.
> - **NO** se han alterado tablas, esquemas ni migraciones previas de forma destructiva.
> - Se aguarda la revisión y autorización expresa del usuario antes de proceder con cualquier fase posterior.
