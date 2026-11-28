# INFORME TÉCNICO: RESOLUCIÓN Y UNIFICACIÓN DE LA IDENTIDAD DEL DESTINATARIO EN EL CHAT CLÍNICO ODONTÓLOGO-PACIENTE

**Proyecto:** DentiScan — Plataforma Odontológica Inteligente  
**Fecha:** 17 de Noviembre de 2026  
**Entorno de Validación:** QA Aislado (`emulator-5554`, Docker Microservicios, PostgreSQL QA `dentiscan_test_db:5433`)  
**Autor:** Antigravity AI — Google DeepMind  

---

## 1. RESUMEN EJECUTIVO

Se identificó y corrigió un defecto de inconsistencia de identidad en el encabezado del módulo de mensajería clínica (`O-070 · Chat Clínico Seguro`). El problema se manifestaba cuando el odontólogo autenticado abría el chat de un paciente: en ciertas conversaciones el encabezado mostraba erróneamente el nombre del propio odontólogo (`Dr. Carlos Valdivia QA`) en lugar del nombre del paciente seleccionado. Asimismo, se auditó y corrigió el flujo inverso para pacientes autenticados, asegurando que visualicen siempre el nombre de su odontólogo tratante responsable y la clínica asociada.

La corrección se ejecutó respetando la regla suprema de **Cero Texto Plano**, preservando la integridad de todas las cuentas QA existentes y sin alterar las funcionalidades críticas del chat (emisión de órdenes clínicas, visualización y aprobación de presupuestos, enlaces a modelos 3D y comprobantes de pago).

---

## 2. REGLA FUNDAMENTAL DE IDENTIDAD BILATERAL

El encabezado del chat clínico seguro de DentiScan responde ahora estrictamente a la siguiente matriz de identidad bilateral:

| Actor Autenticado | Pantalla / Contexto | Título del Encabezado (Línea 1) | Subtítulo del Encabezado (Línea 2) | Avatar (Inicial) |
| :--- | :--- | :--- | :--- | :--- |
| **Odontólogo** | `O-070` (desde O-005, O-022, Directorio) | **Nombre completo del paciente real** (ej. `prueba10 prueba10`, `prueba09 prueba9`) | Nombre de la clínica vinculada • Canal Clínico Seguro | Inicial del paciente (`P`) |
| **Paciente** | `O-070` (desde P-007 Dashboard, P-020 Modelo 3D) | **Nombre completo del odontólogo tratante** (ej. `Carlos Valdivia QA`) | Nombre de la clínica vinculada • Canal Clínico Seguro | Inicial del odontólogo (`C` o `D`) |

### Principios de Operación Cumplidos:
1. **Identidad de la contraparte:** El encabezado siempre muestra el nombre de la otra persona con quien se está comunicando.
2. **Inmutabilidad operativa del destinatario:** El nombre del destinatario no se deduce del remitente del último mensaje ni cambia cuando cualquiera de las dos partes envía o recibe mensajes.
3. **Reseteo inmediato de caché de sesión:** Al navegar entre distintos pacientes (ej. `prueba10` → dashboard → `prueba09`), el estado y los datos del hilo se reinicializan de inmediato evitando sobrescrituras asíncronas o destellos de identidad previa.
4. **Respaldo neutral y seguro:** Si por alguna inconsistencia de red no se pudiera resolver el nombre del destinatario, se despliega «Conversación clínica» como fallback neutral, impidiendo terminantemente atribuir la conversación a una identidad equivocada o a fallbacks ficticios.

---

## 3. CAUSA RAÍZ TÉCNICA

La investigación reveló causas concurrentes a nivel de persistencia en base de datos, microservicio de clínica, API Gateway y presentación en Flutter:

1. **Microservicio de Clínica (`clinic_service/app/api/internal_clinics.py`):**
   - En la función `send_chat_message`, al crear un hilo que no existía previamente, la lógica ejecutaba `patient_name = payload.sender_name`. Cuando el odontólogo enviaba el primer mensaje u orden clínica al paciente, el registro `chat_threads` persistía erróneamente el nombre del doctor en la columna `patient_name`.
   - Adicionalmente, el método `get_or_create_patient_chat` únicamente consultaba si el hilo existía; si ya existía con un `patient_name` corrupto, nunca lo corregía con la información real de la consulta.
2. **Gateway (`gateway/app/api/v1/communications.py`):**
   - El endpoint `get_patient_chat` (`/api/v1/communications/chat/{patient_id}`) no enriquecía los datos del hilo con la identidad bilateral completa (`recipient_name`, `dentist_name`, `clinic_name`).
   - Para pacientes autenticados, no se resolvía dinámicamente el odontólogo asignado en `identity_service` ni en `professional_service`.
3. **Frontend Flutter (`o070_patient_chat_screen.dart`):**
   - Existía una asignación estática para pacientes que evaluaba `final displayName = isPatientUser ? 'Dr. Carlos Valdivia QA · DentiScan' : ...`, introduciendo un nombre quemado en código fuente.
   - Para odontólogos, la verificación `!threadPatName.startsWith('Dr.')` no estaba contemplada, permitiendo que hilos antiguos con `patient_name = 'Dr. Carlos Valdivia QA'` sobrescribieran el nombre correcto del paciente.
   - En transiciones rápidas entre perfiles, faltaba un identificador de carga activa (`_activeLoadId`) en `didUpdateWidget`, provocando posibles condiciones de carrera asíncronas.

---

## 4. MODIFICACIONES IMPLEMENTADAS

### 4.1. Backend: Microservicio de Clínica (`backend/clinic_service/app/api/internal_clinics.py`)
- Se corrigió `send_chat_message` para que el hilo nuevo preserve explícitamente el `patient_name` del destinatario clínico y no asigne el nombre del remitente cuando quien envía es el odontólogo.
- Se actualizó `get_or_create_patient_chat` para sincronizar y rectificar `patient_name` si el hilo existente tiene un valor inválido o no representativo.

### 4.2. Backend: Gateway (`backend/gateway/app/api/v1/communications.py`)
- Se incorporó enriquecimiento bilateral en `get_patient_chat`:
  - **Para rol `PATIENT`:** Resuelve el perfil del paciente en `identity_service`, obtiene la clínica y el odontólogo responsable mediante las citas o la clínica vinculada, consulta el nombre del profesional en `professional_service` y devuelve en el objeto raíz y en `thread`: `dentist_name`, `clinic_name`, `patient_name` y `recipient_name: dentist_name`.
  - **Para rol `DENTIST`:** Resuelve los datos del paciente en `identity_service`, inyecta el nombre completo del paciente y retorna `recipient_name: patient_name`.
- Se aplicó saneamiento automático en `list_chat_threads` para reemplazar nombres anómalos que comiencen con «Dr.» en la columna de paciente por sus nombres reales consultados en `identity_service`.

### 4.3. Base de Datos QA (`clinic_schema.chat_threads`)
- Se ejecutó un script de saneamiento SQL sobre la base de datos de pruebas `dentiscan_test_db`, corrigiendo los hilos de la clínica `18ebc141-3dbc-4e37-8a55-13b2dc2f65f8` que contenían `patient_name = 'Dr. Carlos Valdivia QA'`, asignándoles sus identidades legítimas vinculadas (`prueba11 prueba11` y `Paciente Vinculado QA`).

### 4.4. Frontend: Repositorio y Modelos (`frontend/lib/features/communications/data/communication_repository.dart`)
- Se expandió `ChatThreadModel` con los campos `clinicName`, `dentistId`, `dentistName` y `recipientName`.
- Se actualizaron las funciones de serialización `fromJson` y `toJson` y las estructuras mock para pruebas automatizadas.

### 4.5. Frontend: Almacenamiento Seguro (`frontend/lib/core/storage/token_storage.dart`)
- Se añadieron los métodos seguros `savePatientId(String patientId)` y `getPatientId()`, asegurando su limpieza completa en `clearTokens()`.

### 4.6. Frontend: Enrutador (`frontend/lib/core/router/app_router.dart`)
- Se garantizó la propagación de `currentUserRole` en la ruta `/chat/:patientId` vía `extra`.
- Se configuró la ruta directa `/patient/chat` que resuelve el `patientId` propio almacenado en la sesión local.

### 4.7. Frontend: Pantalla de Chat (`frontend/lib/features/communications/presentation/o070_patient_chat_screen.dart`)
- Se eliminaron cadenas hardcodeadas.
- Se implementó la resolución condicional estricta de `displayName`:
  - Si `currentUserRole == 'PATIENT'`: Prioriza `thread.dentistName` o `thread.recipientName`; si está cargando muestra «Cargando...» y fallback «Conversación clínica».
  - Si `currentUserRole == 'DENTIST'`: Prioriza `thread.patientName` (descartando prefijos «Dr.» o «Paciente»), seguido de `widget.patientName`.
- Se agregó el subtítulo dinámico con nombre de la clínica: `${thread.clinicName} • Canal Clínico Seguro`.
- Se implementó control de concurrencia con `_activeLoadId` en `didUpdateWidget` para cancelar resultados de solicitudes anteriores al cambiar de paciente.

---

## 5. VALIDACIÓN AUTOMATIZADA

### 5.1. Pruebas Unitarias y de Integración Backend (Pytest)
Comando ejecutado con aislamiento de entorno:
```bash
$env:DENTISCAN_TEST_ENV="isolated_qa"; pytest tests/test_chat_recipient_identity.py tests/test_hu0028_hu0054_hu0061_chat_orders_notifications.py
```
**Resultado:**
```text
tests\test_chat_recipient_identity.py .                                  [ 25%]
tests\test_hu0028_hu0054_hu0061_chat_orders_notifications.py ...         [100%]
============================= 4 passed in 15.58s ==============================
```

### 5.2. Pruebas de Widgets Frontend (Flutter Test)
Comando ejecutado:
```bash
flutter test test/communications_chat_bidirectional_sync_test.dart
```
**Resultado:**
```text
00:00 +0: ChatMessageModel Deserialización Robusta Soporta sender_type y sender_id del microservicio de clínica
00:00 +1: ChatMessageModel Deserialización Robusta Soporta sender_role y sender_user_id tradicionales del gateway
00:00 +2: O070PatientChatScreen — Vista Paciente vs Vista Odontólogo 1. Vista Paciente (currentUserRole: PATIENT): Título de Clínica/Dr, oculta botón Orden y alinea burbujas correctamente
00:00 +3: O070PatientChatScreen — Vista Paciente vs Vista Odontólogo 2. Vista Odontólogo (currentUserRole: DENTIST): Título del paciente, botón Orden disponible
00:00 +4: All tests passed!
```

---

## 6. VALIDACIÓN EN VIVO EN EMULADOR ANDROID (`emulator-5554`)

Se compiló e instaló la versión debug de la aplicación en el emulador oficial de pruebas (`emulator-5554`):

```bash
flutter build apk --debug
adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk
```

### 6.1. Escenario 1: Odontólogo interactúa con `prueba10 prueba10`
1. El odontólogo (`dr.controlled.qa@dentiscan.pe`) inicia sesión en modo oscuro.
2. Ingresa a Pacientes → Busca y selecciona a `prueba10 prueba10` → Abre su perfil O-022 (`#21C0`).
3. Pulsa **«Chat Seguro con Paciente»**.
4. **Verificación del Encabezado:**
   - **Título:** `prueba10 prueba10` (Correcto, nombre del paciente).
   - **Subtítulo:** `Clínica Dental Controlada QA • Canal Clínico Seguro`.
   - **Inicial:** `P`.
5. Envía un mensaje clínico: *«Hola prueba10, consulta de seguimiento»*.
6. **Verificación Post-Envío:** El mensaje se renderiza en la conversación y el encabezado se mantiene inalterable en `prueba10 prueba10`.

### 6.2. Escenario 2: Odontólogo cambia a `prueba09 prueba9` (Sin Stale Cache)
1. El odontólogo regresa al Directorio de Pacientes.
2. Busca y selecciona a `prueba09 prueba9` → Abre su perfil O-022 (`#9D79`).
3. Pulsa **«Chat Seguro con Paciente»**.
4. **Verificación Inmediata:**
   - El encabezado cambia inmediatamente a **`prueba09 prueba9`**.
   - No existe persistencia residual de `prueba10` ni del nombre del doctor.

### 6.3. Escenario 3: Paciente `prueba10` abre el chat clínico
1. Se cierra sesión del odontólogo desde Ajustes.
2. Inicia sesión el paciente `prueba10` (`prueba.10.linked.qa@dentiscan.pe`).
3. En el dashboard P-007, pulsa en la tarjeta **«Chat con Odontólogo General»**.
4. **Verificación del Encabezado:**
   - **Título:** **`Carlos Valdivia QA`** (Correcto, nombre de su odontólogo tratante asignado).
   - **Subtítulo:** `Clínica Dental Controlada QA • Canal Clínico Seguro`.
   - **Inicial:** `C`.
   - **Controles clínicos:** El botón de emisión de órdenes clínicas está oculto (modo paciente estricto).
5. El paciente envía un mensaje: *«Doctor, confirmo que asisti a mi sesion»*.
6. **Verificación Post-Envío:** El mensaje se agrega en la conversación y el encabezado continúa mostrando a su doctor `Carlos Valdivia QA`.

---

## 7. EVIDENCIAS FOTOGRÁFICAS

Las capturas de pantalla obtenidas directamente del dispositivo `emulator-5554` demuestran la conformidad:

| Escenario | Archivo de Evidencia | Elemento Comprobado |
| :--- | :--- | :--- |
| **Odontólogo abre chat de prueba10** | `docs/screenshots/chat_dentist_view_prueba10.png` | Encabezado muestra `prueba10 prueba10` |
| **Odontólogo envía mensaje** | `docs/screenshots/chat_dentist_sent_prueba10.png` | Mensaje enviado sin alterar `prueba10 prueba10` |
| **Odontólogo cambia a prueba09** | `docs/screenshots/chat_dentist_view_prueba09.png` | Encabezado actualiza inmediatamente a `prueba09 prueba9` |
| **Paciente prueba10 abre chat** | `docs/screenshots/chat_patient_view_prueba10.png` | Encabezado muestra al doctor `Carlos Valdivia QA` |
| **Paciente envía mensaje** | `docs/screenshots/chat_patient_sent_message.png` | Encabezado se mantiene en `Carlos Valdivia QA` |

---

## 8. GOBERNANZA DE CREDENCIALES Y PROTOCOLO DE SEGURIDAD

- **Cero Texto Plano:** Ninguna contraseña, hash ni token fue impreso en logs, conversaciones ni archivos de documentación.
- **Inventario Centralizado:** La base de datos QA y el archivo soberano `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx` se mantienen íntegros y sincronizados.
- **Informe de Cuentas QA:**
  - Cuentas creadas: 0
  - Cuentas modificadas: 0
  - Cuentas desactivadas: 0
  - Cuentas eliminadas: 0
  - **Total de cuentas afectadas:** 0 (todas las cuentas preexistentes conservan sus credenciales y accesos intactos).

---

## 9. CONCLUSIÓN

El sistema de mensajería clínica segura de DentiScan cuenta ahora con un mecanismo robusto y bidireccional de resolución de identidades. Tanto odontólogos como pacientes visualizan inequívocamente a su contraparte legítima en todo momento, eliminando confusiones de identidad y garantizando la trazabilidad clínica y legal requerida por la plataforma.
