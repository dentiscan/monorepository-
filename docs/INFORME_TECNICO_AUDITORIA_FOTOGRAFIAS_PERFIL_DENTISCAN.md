# INFORME TÉCNICO DE AUDITORÍA Y CORRECCIÓN DE FOTOGRAFÍAS DE PERFIL — DENTISCAN

**Fecha:** 17 de noviembre de 2026  
**Proyecto:** DentiScan — Plataforma Clínica Dental Digital  
**Autor:** Antigravity Agent  
**Entorno de Evaluación:** Emulador Android QA (`emulator-5554`), Microservicios FastAPI (Gateway 8005, Clinic Service, Identity Service), PostgreSQL QA (`dentiscan_test_db:5433`).

---

## 1. RESUMEN EJECUTIVO

Se ejecutó una auditoría integral y rectificación de la visualización, sincronización y aislamiento de fotografías de perfil en la aplicación móvil **DentiScan**, abarcando tanto el rol del odontólogo como el del paciente. 

El objetivo principal consistió en garantizar que:
1. Toda entidad (profesional u odontólogo, paciente con expediente clínico o usuario paciente) que disponga de una fotografía de perfil registrada legítimamente en la base de datos PostgreSQL la visualice de manera nítida, reactiva y circular en todas las pantallas pertinentes.
2. Toda entidad que **no** disponga de una fotografía registrada presente de forma elegante un avatar circular con sus iniciales alfanuméricas sobre el color de fondo temático correspondiente, sin caer jamás en avatares de terceros, imágenes rotas ni estados de error.
3. Se garantice un **aislamiento absoluto de sesión**, impidiendo que una cuenta autenticada herede en caché o almacenamiento local (`TokenStorage`) la fotografía de un usuario anterior tras cerrar sesión (`clearTokens`).
4. Se preserven intactas y sin regresión todas las funcionalidades preexistentes: resolución bilateral de destinatarios en chat clínico `O-070`, tema oscuro inmutable en pantalla de login `O-001`, preferencias independientes de tema (claro/oscuro) por cuenta, recursos gráficos nativos (`res/mipmap*`, ícono oficial de lanzamiento) y flujos clínicos/financieros (órdenes clínicas, pasarelas de pago, análisis IA y agenda).

---

## 2. ARQUITECTURA DE DATOS Y CORRECCIONES EN BACKEND

### 2.1. Microservicio de Identidad (`identity_service`)
- En `identity_schema.patient_profiles` y `identity_schema.dentist_profiles`, los registros de perfil mantienen el campo `profile_photo_url` apuntando al endpoint de medios estáticos (`/api/v1/media/avatars/...`).
- Se verificó la existencia real en PostgreSQL QA de fotografías para `dr.controlled.qa@dentiscan.pe` (Dr. Carlos Valdivia), `prueba.10.linked.qa@dentiscan.pe` (prueba10 prueba10) y `patient.linked.qa@dentiscan.pe` (Paciente Vinculado QA), mientras que cuentas como `prueba.11.linked.qa@dentiscan.pe` y `prueba.09.linked.qa@dentiscan.pe` carecen de foto, sirviendo como banco de prueba para el comportamiento de iniciales.

### 2.2. Microservicio de Clínica (`clinic_service`)
- **Archivo modificado:** `backend/clinic_service/app/api/internal_clinics.py`
- **Función:** `get_clinic_incoming_cases_internal`
- **Rectificación:** Se actualizó la consulta SQL para incluir `p.profile_photo_url` en la cláusula `SELECT` y en el mapeo de retorno de cada caso entrante de la clínica. Esto permite que el dashboard del odontólogo (`O-005`) reciba la foto de cada paciente directamente en la lista de casos sin requerir consultas HTTP adicionales (N+1 query problem).

### 2.3. API Gateway (`gateway`)
- **Archivo modificado:** `backend/gateway/app/api/v1/auth.py`
  - En el endpoint `POST /api/v1/auth/login`, cuando el usuario autenticado tiene rol profesional (`DENTIST`), se enriquece la respuesta incorporando el objeto `professional` con su `profile_photo_url` y los datos de su clínica asociada.
- **Archivo modificado:** `backend/gateway/app/api/v1/account.py`
  - Se agregaron los endpoints de gestión de perfil para pacientes: `GET /api/v1/patient/profile`, `PUT /api/v1/patient/profile`, `POST /api/v1/patient/profile/photo` y `POST /api/v1/patient/change-password`.
- **Archivo modificado:** `backend/gateway/app/api/v1/patients.py`
  - En `GET /api/v1/patients/{patient_id}/profile`, se aseguró la serialización de `"profile_photo_url": patient.get("profile_photo_url")`.
- **Archivo modificado:** `backend/gateway/app/api/v1/communications.py`
  - En `GET /api/v1/patients/{patient_id}/chat` y `GET /api/v1/chat/threads`, se inyectan las URLs fotográficas de forma contextual:
    - Rama `DENTIST`: `recipient_name` es el paciente y `recipient_photo_url` es la foto del paciente.
    - Rama `PATIENT`: `recipient_name` es el odontólogo y `recipient_photo_url` es la foto del profesional.

---

## 3. COMPONENTE UNIVERSAL Y CORRECCIONES EN FRONTEND

### 3.1. Widget Universal `DentiScanAvatar`
- **Ubicación:** `frontend/lib/core/widgets/dentiscan_avatar.dart`
- **Diseño y especificaciones:**
  - Implementa un avatar circular autónomo que evalúa `photoUrl`, `name` e `initials`.
  - Método estático `computeInitials(name, {explicitInitials})`: calcula de forma determinista 1 o 2 iniciales en mayúsculas a partir de los nombres completos.
  - Validación estricta de URL: si `photoUrl` es nulo, vacío, espacios o `'null'`, renderiza inmediatamente las iniciales sin disparar solicitudes de red fallidas.
  - Carga segura de imagen: utiliza `Image.network` con resolución absoluta vía `ApiConfig.fullMediaUrl(cleanPhoto)`, soporte para `loadingBuilder` (indicador de progreso circular mínimo) y `errorBuilder` (fallback reactivo a las iniciales calculadas si la imagen no responde).
  - Compatible con modo claro y modo oscuro, respetando la paleta institucional (`AppColors.figmaDarkCardElevated`, `Color(0xFFE0F2FE)`, etc.).

### 3.2. Aislamiento de Sesión en `TokenStorage`
- **Ubicación:** `frontend/lib/core/storage/token_storage.dart`
- **Rectificación:** En el método `clearTokens()`, se agregó la eliminación segura de la clave en caché de la fotografía de perfil:
  ```dart
  await _safeDelete(_keyProfilePhoto);
  ```
  Esto garantiza que al cerrar sesión, no quede residuo alguno de la fotografía del usuario saliente, evitando que la pantalla de login o el siguiente usuario visualicen datos ajenos.

### 3.3. Deserialización Estricta en `ChatThreadModel`
- **Ubicación:** `frontend/lib/features/communications/data/communication_repository.dart`
- **Rectificación:** Se eliminó el fallback cruzado que asignaba la foto del odontólogo al paciente cuando éste no tenía foto registrada. Ahora `recipientPhotoUrl` toma estrictamente `json['recipient_photo_url']?.toString()`, permitiendo que el interlocutor sin fotografía muestre sus iniciales correctas sin heredar la imagen de su contraparte.

---

## 4. MATRIZ DE AUDITORÍA Y RESULTADOS POR PANTALLA

| Código | Pantalla / Componente | Rol Evaluado | Identidad Evaluada | Foto en BD | Resultado Visual Observado | Evidencia Capturada |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **O-005** | Dashboard (Header Superior) | Odontólogo | Dr. Carlos Valdivia | Sí (Radiografía) | Foto circular con punto verde de estado activo | `01_o005_dashboard_dentist_photo.png` |
| **O-005** | Casos Entrantes (Tarjeta 1) | Odontólogo | prueba10 prueba10 | Sí (Magenta) | Foto de perfil circular nítida junto a prioridad baja | `01_o005_dashboard_dentist_photo.png` |
| **O-005** | Casos Entrantes (Tarjeta 2) | Odontólogo | prueba11 prueba11 | No | Círculo celeste con iniciales `PP` | `01_o005_dashboard_dentist_photo.png` |
| **O-005** | Casos Entrantes (Tarjeta 3) | Odontólogo | prueba01 prueba01 | No | Círculo celeste con iniciales `PP` | `01_o005_dashboard_dentist_photo.png` |
| **O-016** | Directorio de Pacientes | Odontólogo | Paciente Vinculado QA | Sí (Cruz Azul) | Foto de perfil circular en tarjeta clínica | `02_o016_directory_patient_photos.png` |
| **O-016** | Directorio de Pacientes | Odontólogo | prueba01, prueba02, prueba03 | No | Círculos con iniciales `PP` individuales | `02_o016_directory_patient_photos.png` |
| **O-022** | Perfil Clínico Paciente | Odontólogo | prueba10 prueba10 | Sí (Magenta) | Foto destacada en banner superior con borde blanco | `03_o022_prueba10_clinical_photo.png` |
| **O-070** | Chat Clínico (Vista Odontólogo) | Odontólogo | prueba10 prueba10 | Sí (Magenta) | AppBar muestra nombre del paciente y su foto de perfil | `04_o070_dentist_chat_with_prueba10.png` |
| **O-022** | Perfil Clínico Paciente | Odontólogo | prueba11 prueba11 | No | Banner superior con círculo blanco e iniciales `PP` | `05_o022_prueba09_initials_only.png` |
| **O-070** | Chat Clínico (Vista Odontólogo) | Odontólogo | prueba11 prueba11 | No | AppBar muestra nombre del paciente e inicial `P` | `06_o070_dentist_chat_with_prueba09_initials.png` |
| **P-007** | Dashboard Principal Paciente | Paciente | prueba10 prueba10 | Sí (Magenta) | Header muestra saludo con foto circular del paciente | `07_p007_patient_header_photo.png` |
| **O-070** | Chat Clínico (Vista Paciente) | Paciente | Dr. Carlos Valdivia | Sí (Radiografía) | AppBar muestra nombre del Dr. Carlos Valdivia y su foto | `08_o070_patient_chat_with_dentist.png` |
| **P-031** | Editar Perfil del Paciente | Paciente | prueba10 prueba10 | Sí (Magenta) | Foto de perfil con botón de cámara para actualización | `09_p031_patient_profile_photo.png` |
| **O-001** | Inicio de Sesión (Post-Logout) | Todos | N/A (Sesión cerrada) | N/A | Pantalla en tema oscuro oficial, sin fotos ni caché | `10_o001_login_clean_isolation.png` |

---

## 5. EVIDENCIA FOTOGRÁFICA Y VERIFICACIÓN EN VIVO

Todas las capturas fueron ejecutadas en vivo sobre el emulador Android oficial (`emulator-5554`) con compilación Debug actualizada de `com.dentiscan.frontend`:

1. **[01_o005_dashboard_dentist_photo.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/01_o005_dashboard_dentist_photo.png)**  
   *Muestra el dashboard O-005 con la fotografía real del Dr. Carlos Valdivia en la cabecera superior y la tarjeta de prueba10 con su avatar magenta junto a las tarjetas con iniciales `PP` de prueba11 y prueba01.*

2. **[02_o016_directory_patient_photos.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/02_o016_directory_patient_photos.png)**  
   *Muestra el directorio de pacientes O-016 con la fotografía de Paciente Vinculado QA y las iniciales `PP` de prueba01, prueba02 y prueba03.*

3. **[03_o022_prueba10_clinical_photo.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/03_o022_prueba10_clinical_photo.png)**  
   *Muestra el expediente clínico O-022 de prueba10 con su fotografía destacada en el banner azul superior.*

4. **[04_o070_dentist_chat_with_prueba10.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/04_o070_dentist_chat_with_prueba10.png)**  
   *Muestra el chat clínico seguro O-070 desde la sesión del odontólogo, visualizando el nombre «prueba10 prueba10» y su foto en el AppBar.*

5. **[05_o022_prueba09_initials_only.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/05_o022_prueba09_initials_only.png)**  
   *Muestra el expediente clínico O-022 de prueba11 con avatar de iniciales `PP` sin fotografía en el banner superior.*

6. **[06_o070_dentist_chat_with_prueba09_initials.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/06_o070_dentist_chat_with_prueba09_initials.png)**  
   *Muestra el chat clínico seguro O-070 con prueba11, confirmando que el AppBar muestra la inicial `P` en un círculo celeste, eliminando cualquier fuga o fallback hacia la fotografía del odontólogo.*

7. **[07_p007_patient_header_photo.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/07_p007_patient_header_photo.png)**  
   *Muestra el dashboard del paciente P-007 autenticado como prueba10, visualizando su fotografía en el saludo del header superior.*

8. **[08_o070_patient_chat_with_dentist.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/08_o070_patient_chat_with_dentist.png)**  
   *Muestra el chat clínico O-070 desde la perspectiva del paciente, visualizando el nombre «Carlos Valdivia QA» y la fotografía del profesional en el AppBar.*

9. **[09_p031_patient_profile_photo.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/09_p031_patient_profile_photo.png)**  
   *Muestra la pantalla de edición de perfil P-031 de prueba10 con su fotografía circular y el botón de cámara interactivo.*

10. **[10_o001_login_clean_isolation.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/10_o001_login_clean_isolation.png)**  
    *Muestra la pantalla de inicio de sesión O-001 tras cerrar sesión, verificando el tema oscuro estricto y la inexistencia de datos o fotografías residuales.*

---

## 6. PRUEBAS AUTOMATIZADAS Y SUITE DE REGRESIÓN

Se ejecutaron pruebas automatizadas tanto en el backend como en el frontend para validar la lógica de resolución bilateral, deserialización y renderizado:

1. **Pruebas de Backend (`pytest tests/test_chat_recipient_identity.py`):**
   - Validación de resolución de identidad contextual para odontólogos y pacientes.
   - Estado: **1 PASSED** (100% éxito en 1.23s).

2. **Pruebas Unitarias de Frontend (`flutter test`):**
   - `test/communications_chat_bidirectional_sync_test.dart`: 4 pruebas pasadas sobre deserialización robusta de `ChatMessageModel` y vistas simétricas en `O070PatientChatScreen`.
   - `test/dentiscan_avatar_and_photo_sync_test.dart`: 5 pruebas pasadas sobre cálculo de iniciales, carga condicional de URL e integridad visual del widget `DentiScanAvatar`.
   - Estado: **9 PASSED** (100% éxito).

---

## 7. CUMPLIMIENTO DEL PROTOCOLO DE GOBERNANZA

- **Cero texto plano:** No se imprimieron contraseñas, secretos ni tokens en texto plano dentro del código, informes técnicos, scripts de prueba ni logs de consola.
- **Inventario centralizado:** Se respetó la integridad de `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx` sin duplicar archivos ni alterar contraseñas de las cuentas fijas.
- **Dispositivo ADB:** Todas las operaciones de verificación en vivo se realizaron exclusivamente sobre el emulador Android oficial `emulator-5554`.
- **Preservación funcional:** Los flujos de autenticación, diseño de íconos de la aplicación, temas visuales independientes por cuenta y componentes de análisis clínico se mantuvieron 100% operativos.
