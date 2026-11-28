# INFORME TÉCNICO DE IMPLEMENTACIÓN: UBICACIÓN DE LA CLÍNICA (P-014) Y PERFIL PÚBLICO DEL ODONTÓLOGO (P-070) DESDE EL DASHBOARD DEL PACIENTE (P-007)

**Proyecto:** DentiScan — Tesis Electrónica Odontológica  
**Módulos Afectados:** Frontend Flutter (P-007, P-014, P-070, AppRouter) & Backend Gateway (Clinics, Account)  
**Fecha:** Noviembre 2026  
**Dispositivo de Validación:** `emulator-5554` (Android 14 API 34)  
**Ambiente:** QA Aislado (`dentiscan_test_db:5433`, Gateway `:8005`)  

---

## 1. RESUMEN EJECUTIVO

El presente informe documenta la implementación e integración integral del acceso a la **Ubicación de la Clínica (P-014)** y al **Perfil Público del Odontólogo (P-070)** desde el **Dashboard del Paciente (P-007)**, de acuerdo con las especificaciones de diseño de Figma (`1984-48238` y `1984-48308`).

La solución implementada satisface con precisión los requerimientos funcionales, de navegación y de seguridad del sistema DentiScan:

1. **Tarjeta «Próxima Cita» en P-007:** Se modularizó el contenedor en dos filas interactivas independientes:
   - **Fila Superior (Cita y Horario):** Al pulsar sobre la fecha, hora, motivo o el primer chevron superior derecho, se abre la Agenda del Paciente (**P-013**).
   - **Fila Inferior (Ubicación y Clínica):** Al pulsar sobre la dirección, pin de geolocalización o el **segundo chevron inferior derecho**, se abre la pantalla de Información y Mapa de la Clínica (**P-014**).
2. **Tarjeta «Tu Clínica Odontológica» en P-007:** Se habilitó navegación táctil directa con chevron interactivo hacia **P-014**.
3. **P-014 — Información de la Clínica (Figma `1984-48238`):**
   - Mapa interactivo implementado con `FlutterMap` y teselas de `OpenStreetMap`, centrado dinámicamente en las coordenadas reales registradas de la clínica (`latitude`, `longitude`).
   - Marcador distintivo con pill/tooltip con el nombre de la clínica y pin circular institucional.
   - Controles flotantes interactivos de Zoom In (+), Zoom Out (-) y Recentrado automático.
   - Tarjeta inferior con Nombre, Dirección, Ciudad y **Cálculo de Estado Dinámico de Atención en Tiempo Real** (considerando horarios semanales, fines de semana, excepciones y feriados).
   - Botón «Cómo llegar» / «Obtener indicaciones» con apertura de mapas externos vía esquemas `geo:` y URLs de navegación.
   - Botón «Tu odontólogo/a» / «Ver profesional» que conduce a **P-070**.
   - Solo lectura estricta para pacientes (sin edición de pines ni campos de coordenadas).
4. **P-070 — Tu Odontólogo/a (Figma `1984-48308`):**
   - Visualización pública del profesional colegiado con avatar/iniciales, COP, especialidad, clínica, ciudad, presentación biográfica y datos de contacto públicos respetando banderas de privacidad.
   - Botón secundario **«Ver clínica»**: conduce a P-014.
   - Botón primario azul **«Abrir chat»**: abre directamente la conversación existente en P-016 (`/chat/:patientId`).
   - Sincronización transparente con el modo de vista previa del odontólogo desde O-127 (Ajustes de Perfil).
5. **Backend Gateway:**
   - Habilitación de `GET /api/v1/clinics/{clinic_id}` para consulta de detalles completos de cualquier clínica.
   - Soporte para pacientes en `GET /api/v1/clinics/my-clinic` y enriquecimiento automático en `GET /api/v1/appointments`.
   - Implementación de `GET /api/v1/dentist/public-profile` y `GET /api/v1/professionals/{id}/public` sin exponer contraseñas ni secretos (cero texto plano).

---

## 2. ARQUITECTURA DE NAVEGACIÓN Y COMPONENTES

```mermaid
flowchart TD
    P007["P-007: Dashboard Paciente"]
    P013["P-013: Agenda y Calendario"]
    P014["P-014: Información y Mapa de la Clínica"]
    P070["P-070: Tu Odontólogo/a (Perfil Público)"]
    P016["P-016: Chat con el Odontólogo"]
    O127["O-127: Confirmación Perfil Actualizado"]

    P007 -->|"Tap Fila Superior (Cita)"| P013
    P007 -->|"Tap Fila Inferior (2do Chevron)"| P014
    P007 -->|"Tap Tarjeta Clínica Asociada"| P014
    P014 -->|"Tap 'Tu odontólogo/a'"| P070
    P014 -->|"Tap 'Cómo llegar'"| ExtMaps["App Externa de Mapas (geo: / Google Maps)"]
    P070 -->|"Tap 'Ver clínica'"| P014
    P070 -->|"Tap 'Abrir chat'"| P016
    O127 -->|"Vista previa pública (Odontólogo)"| P070
```

---

## 3. MODIFICACIONES EN EL CÓDIGO FUENTE

### 3.1. Frontend Flutter
- `frontend/lib/features/patients/presentation/screens/p014_clinic_info_screen.dart` (Nuevo):
  Pantalla oficial P-014 con mapa OpenStreetMap interactivo, controles de zoom/recentrado, marcador con pill, tarjeta inferior con horarios dinámicos, botón de direcciones y navegación a P-070.
- `frontend/lib/features/account/presentation/p070_dentist_public_profile_screen.dart`:
  Actualizada para bifurcar automáticamente entre modo paciente (botones «Ver clínica» y «Abrir chat», badge de odontólogo verificado) y modo previsualización odontólogo (badge de vista previa, botón «Volver»).
- `frontend/lib/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart`:
  Segmentación de la tarjeta «Próxima Cita» en dos áreas de tap independientes: fila de fecha con chevron 1 (a P-013) y fila de dirección con chevron 2 (a P-014). Tarjeta de clínica asociada envuelta en tap hacia P-014 con chevron indicador.
- `frontend/lib/core/router/app_router.dart`:
  Registro de rutas `/patient/clinic-info`, `/patient/dentist-profile`, `/dentist/public-profile` y `/settings/profile/updated`.
- `frontend/lib/features/appointments/data/appointment_repository.dart`:
  Método `getClinicById(String clinicId)`.
- `frontend/lib/features/account/data/account_repository.dart`:
  Método `getPublicProfile({String? professionalId, String? clinicId})`.

### 3.2. Backend Gateway
- `backend/gateway/app/api/v1/appointments.py`:
  - `GET /api/v1/clinics/{clinic_id}`: Detalle público completo por ID de clínica.
  - `GET /api/v1/clinics/my-clinic`: Resolución de clínica asociada cuando `caller_role == "PATIENT"`.
  - `GET /api/v1/appointments`: Resolución y enriquecimiento de citas del paciente con `clinic_name`, `clinic_address`, `clinic_city` y coordenadas.
- `backend/gateway/app/api/v1/account.py`:
  - `GET /api/v1/dentist/public-profile` & `GET /api/v1/professionals/{professional_id}/public`:
    Consulta de datos públicos filtrando campos sensibles (omitiendo hashes, contraseñas o tokens), respetando banderas `phone_visible` y `email_visible`.

---

## 4. RESULTADOS DE PRUEBAS AUTOMATIZADAS

### 4.1. Pruebas Unitarias y de Widgets (Flutter)
**Archivo:** `frontend/test/features/patients/p014_p070_navigation_test.dart`
- `P-007 Próxima Cita muestra dos flechas independientes para Calendario y Ubicación`: **PASSED**
- `P-007 Tap en fila de ubicación abre P-014 Información de la Clínica`: **PASSED**
- `P-014 muestra detalles de clínica, estado en vivo, y botón Tu odontólogo`: **PASSED**
- `P-070 Modo Paciente muestra datos públicos y botones Ver clínica y Abrir chat`: **PASSED**
- `P-070 Modo Vista Previa Odontólogo muestra banner de vista previa y botón Volver`: **PASSED**
- **Resultado Global:** 5/5 pruebas aprobadas (100% de éxito).

### 4.2. Pruebas de Integración Backend (Pytest)
**Archivo:** `tests/test_clinic_location_and_public_profile_integration.py`
- `test_01_dentist_my_clinic_and_clinic_by_id`: **PASSED**
- `test_02_patient_can_get_associated_clinic`: **PASSED**
- `test_03_dentist_public_profile`: **PASSED**
- `test_04_patient_can_view_dentist_public_profile`: **PASSED**
- `test_05_public_profile_by_professional_id`: **PASSED**
- **Resultado Global:** 5/5 pruebas aprobadas (100% de éxito).

### 4.3. Análisis Estático de Código
- `flutter analyze`: **0 issues encontrados** en los 4 archivos modificados/creados.

---

## 5. EVIDENCIAS DE VERIFICACIÓN EN VIVO EN EMULATOR-5554

Se capturaron 11 evidencias gráficas completas en ejecución real sobre `emulator-5554`:

| N° | Archivo de Evidencia | Descripción Técnica |
|---|---|---|
| 01 | `01_p007_tarjeta_proxima_cita_dos_flechas.png` | Dashboard P-007: Tarjeta «Próxima Cita» mostrando las dos filas y los dos chevrons independientes. |
| 02 | `02_p013_agenda_paciente_desde_flecha_superior.png` | Agenda P-013: Calendario mensual real del paciente abierto al pulsar la flecha superior. |
| 03 | `03_p014_mapa_ubicacion_clinica_marcador.png` | Pantalla P-014: Mapa interactivo de OpenStreetMap con marcador institucional y tooltip de la clínica. |
| 04 | `04_p014_detalle_inferior_horarios_y_estado.png` | Pantalla P-014: Tarjeta inferior con Nombre, Dirección, Ciudad y estado dinámico de atención. |
| 05 | `05_p014_mapa_zoom_interactivo.png` | Pantalla P-014: Interacción y recentrado del mapa mediante los botones flotantes de zoom. |
| 06 | `06_p070_perfil_publico_odontologo_modo_paciente.png` | Pantalla P-070: Perfil público del odontólogo con badge verificado, COP, especialidad y bio. |
| 07 | `07_p070_botones_ver_clinica_y_abrir_chat.png` | Pantalla P-070: Fila inferior de acciones oficiales de Figma («Ver clínica» y «Abrir chat»). |
| 08 | `08_p016_chat_con_odontologo_desde_perfil.png` | Pantalla P-016: Chat interactivo con el odontólogo general abierto directamente desde P-070. |
| 09 | `09_p007_tarjeta_clinica_asociada_acceso.png` | Dashboard P-007: Tarjeta «Tu Clínica Odontológica (Asociada)» con chevron interactivo. |
| 10 | `10_p014_acceso_desde_tarjeta_clinica_asociada.png` | Pantalla P-014: Acceso directo y renderizado de la clínica desde la tarjeta asociada. |
| 11 | `11_p070_modo_vista_previa_odontologo_boton_volver.png` | Pantalla P-070 (Modo Odontólogo): Banner de vista previa pública y botón «Volver» hacia Ajustes. |

---

## 6. GOBERNANZA DE CREDENCIALES Y REGLA 12 QA

En estricto cumplimiento del Mandato Supremo de Seguridad y la Regla 12 de Gobernanza de Cuentas QA:
- **Cero texto plano:** Ninguna contraseña, hash ni secreto fue registrado, sugerido ni expuesto en el código fuente, pruebas, logs o reportes.
- **Inventario Local Persistente (`CUENTAS_QA_DENTISCAN.xlsx`):** Permaneció estrictamente fuera de Git y sin alteraciones.
- **Resumen de Cuentas QA:**
  - Cuentas creadas: 0
  - Cuentas modificadas: 0
  - Cuentas desactivadas: 0
  - Cuentas eliminadas: 0
  - **Total de cuentas afectadas:** 0 (Integridad al 100%).

