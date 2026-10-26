# DENTISCAN — PLAN DE PRUEBAS MANUALES DEL ODONTÓLOGO
**Protocolo Paso a Paso para la Validación Humana del Product Owner**  
**Fecha de Actualización:** 24 de Octubre de 2026  
**Dispositivo / Entorno:** Android Emulator (`emulator-5554`) o Dispositivo Android Físico  
**Estado General:** **PENDIENTE DE VALIDACIÓN MANUAL DEL PRODUCT OWNER**  

---

## 1. CUENTAS DE PRUEBA PREPARADAS (ENTORNO SEGURO)

Para garantizar que su validación manual no bloquee accidentalmente la cuenta principal de trabajo, se han configurado dos cuentas independientes:

### A. Cuenta Primaria Segura (Flujo Principal y Pruebas Seguras / Modificaciones)
- **Odontólogo Asignado:** *Dr. Valentin Paredes* (COP: 68317, Especialidad: Odontología General, Teléfono: +51987654321)
- **Correo:** `dr.audit.po@dentiscan.pe`
- **Contraseña:** `<CLAVE_ODONTOLOGO_LOCAL_AUDITORIA>`
- **Clínica Asignada:** *Clínica Dental DentiScan Central* (Av. Dos de Mayo 880, Huánuco)
- **Suscripción Activa:** Período de Prueba Profesional (TRIAL) — 6 meses calendario vigentes (182 días restantes).
- **Datos Precargados:** Exactamente 1 paciente (*Carlos Mendoza Prado*, DNI/Perfil inicial con evaluación, radiografía de prueba, odontograma y presupuesto).
- **Instrucción de Seguridad:** **NUNCA introduzca contraseñas ni códigos OTP incorrectos con esta cuenta.** Úsela exclusivamente para las pruebas de navegación, lectura, agendamiento y cobro.

### B. Cuenta Descartable (Pruebas Negativas y de Bloqueo Temporal)
- **Correo:** `dr.lockout.test@dentiscan.pe`
- **Contraseña:** `<CLAVE_PRUEBAS_BLOQUEO>`
- **Uso Exclusivo:** Destinada a validar las barreras de seguridad: 3 intentos fallidos de contraseña y 5 intentos fallidos de OTP. Si se bloquea, no interfiere con su sesión principal.

---

## 2. RESUMEN DE COBERTURA DE CRITERIOS AUDITADOS (256 CRITERIOS OFICIALES)

Los 256 criterios de aceptación oficiales (distribuidos en 64 Historias de Usuario, a razón de 4 criterios por HU) se desglosan estrictamente por rol sin mezclar alcances:

| Rol Oficial / Ámbito | HUs | Criterios | Desglose de Estado Operativo |
| :--- | :---: | :---: | :--- |
| **1. Flujo Específico del Odontólogo** | **43** | **172** | • **133 Criterios Implementados:** Listos para validación manual en checkpoints 01-B al 11.<br>• **37 Criterios Protegidos por IA:** Modelos neuronales no entrenados; `ai_status: NO_AI_ANALYSIS` garantizado.<br>• **2 Criterios Bloqueados por Pasarela Externa:** Tokenización bancaria real PCI-DSS y facturación SUNAT en sandbox. |
| **2. Usuario Compartido / Transversal** | **3** | **12** | • **11 Criterios Operativos:** HU0005 (Recuperación contraseña), HU0007 (Cambio contraseña) y HU0064 (Preferencias de usuario).<br>• **1 Criterio con Discrepancia Documentada:** HU0005-CA4 (Requisito oficial: 10 min vs. Implementación backend: 15 min; conservada sin alterar historia oficial). |
| **3. Flujo Específico del Paciente** | **18** | **72** | • **8 Criterios Aprobados Formalmente por PO (Hito Previo):** HU0001 (Registro Paciente) y HU0003 (Login Paciente).<br>• **2 Criterios Protegidos por IA Paciente:** HU0009 (Pre-evaluación fotográfica con IA).<br>• **62 Criterios Reservados:** Backlog de módulos nativos de paciente (HU0008, HU0010 a HU0022). |
| **TOTAL GENERAL AUDITADO** | **64** | **256** | **100 % de la Matriz Oficial de Tesis (64 HUs / 256 Criterios)** |

---

## 3. GUÍA DE LA PRIMERA PRUEBA MANUAL SEGURA QUE DEBE REALIZAR (RECORRIDO RECOMENDADO)

Antes de ejecutar pruebas con mutación de datos o pruebas negativas, realice este recorrido seguro de 5 minutos para validar la estabilidad y estética general:

1. Abra la app en `emulator-5554` (se encuentra en la pantalla inicial O-001, ruta GoRouter `/`).
2. Ingrese con la **Cuenta Primaria Segura**:
   - Email: `dr.audit.po@dentiscan.pe`
   - Password: `<CLAVE_ODONTOLOGO_LOCAL_AUDITORIA>`
3. Presione **Log In**.
4. Verifique el ingreso al **Dashboard Clínico (`/dashboard`)**. Observe las tarjetas de métricas, el encabezado con *Dr. Valentin Paredes*, la clínica *Clínica Dental DentiScan Central* y el caso activo de Carlos Mendoza Prado.
5. Toque sobre Carlos Mendoza Prado para abrir su **Expediente Clínico (`/patients/:id`)**.
6. Explore las pestañas: **Línea de Tiempo (`/patients/:id/timeline`)**, **Radiografías (`/patients/:id/radiographs`)** y **Odontograma (`/patients/:id/odontogram`)**.
7. Navegue al módulo de **Finanzas (`/finances`)** desde el menú lateral y observe el resumen de ingresos y el recibo correlativo de prueba emitido por YAPE.
8. Regrese al menú lateral y presione **Cerrar Sesión**. Verifique el retorno limpio a O-001 (`/`).

---

## 4. PROTOCOLO DETALLADO POR CHECKPOINTS (01-B AL 11)

Las pruebas están clasificadas explícitamente en tres tipos:
- **`[PRUEBA SEGURA]`**: Lectura, navegación y consulta sin alterar datos clínicos.
- **`[PRUEBA CON MODIFICACIÓN DE DATOS]`**: Agendamiento, registro de pacientes, tratamientos o pagos.
- **`[PRUEBA DE BLOQUEO DE SEGURIDAD]`**: Verificación de barreras de seguridad con la cuenta descartable.

---

### CHECKPOINT 01-B: Registro Profesional, Colegiatura COP, Horarios y Ubicación
- **Historias y Criterios Oficiales:** HU0002 (CA1, CA2, CA3, CA4)
- **Pantallas Reales de Figma `EXPORTACIONES`:**
  - `O-015 · Registra tu Clínica 2`: `1984:54826`
  - `O-015 · Registra tu Clínica 1`: `1984:54933`
  - `O-029 · Consultorio Toñodent 1` (Mapa): `1984:55199`
  - `O-046 · Validación profesional 1` (Error COP): `1984:55225`
  - `O-047 · Datos de la clínica 1` (Error Clínica): `1984:55269`
  - `O-126 · Periodo de prueba 1`: `1984:55322`
  - `Horarios de Atención · Mobile 1`: `1984:55333`
- **Rutas de la Aplicación en `app_router.dart`:**
  - `/register`
  - `/register/map`
  - `/register/schedules`
  - `/register/cop-error`
  - `/register/clinic-error`
  - `/register/trial-success`
- **Datos de Prueba:**
  - Correo no registrado: `dr.registro.nuevo@dentiscan.pe`
  - Clave: `<CLAVE_ODONTOLOGO_LOCAL_AUDITORIA>`
  - COP válido: 5 dígitos numéricos (ej. `49812`)
  - COP inválido: letras o menos de 4 dígitos (ej. `COP-12`)
  - Documento de colegiatura: Archivo PDF válido con cabecera `%PDF-` y marcador `%%EOF`.

#### Pruebas a Realizar:
1. `[PRUEBA DE BLOQUEO DE SEGURIDAD]` **Validación de COP Inválido:**
   - En O-001, presione "Registrarse como Odontólogo".
   - Ingrese un COP alfanumérico o incompleto (`ABC`).
   - Verifique que el sistema muestra la advertencia y redirige a la pantalla de error COP (`/register/cop-error`).
2. `[PRUEBA CON MODIFICACIÓN DE DATOS]` **Registro Completo y Activación de TRIAL:**
   - Ingrese datos válidos, adjunte el PDF de colegiatura y pase a "Registra tu Clínica" (`/register`).
   - Abra el mapa (`/register/map`), seleccione una coordenada en Huánuco y confirme la ubicación.
   - Configure los horarios de atención (`/register/schedules`) y agregue un feriado/excepción.
   - Marque el consentimiento informado obligatorio.
   - Presione "Finalizar Registro" y verifique la pantalla O-126 (`/register/trial-success`) confirmando la activación del período de prueba de **6 meses calendario**.
- **Resultado Esperado:** Transacción distribuida Saga exitosa; guardado en PostgreSQL sin inconsistencias.
- **Resultado:** [ ] PASS   [ ] FAIL
- **Evidencia / Observaciones:** __________________________________________________

---

### CHECKPOINT 02: Autenticación, Sesión Segura y Cierre de Sesión
- **Historias y Criterios Oficiales:** HU0004 (CA1, CA2, CA3, CA4) y HU0041 (CA1, CA2, CA3, CA4)
- **Pantallas Reales de Figma `EXPORTACIONES`:**
  - `O-001 · Acceso del odontólogo 1`: `1984:54726`
  - `O-001 · Acceso del odontólogo` (Var 2): `1984:82961`
- **Rutas de la Aplicación en `app_router.dart`:**
  - `/`
  - `/dashboard`
- **Datos de Prueba:**
  - Cuenta Primaria: `dr.audit.po@dentiscan.pe` / `<CLAVE_ODONTOLOGO_LOCAL_AUDITORIA>`
  - Cuenta Descartable: `dr.lockout.test@dentiscan.pe` / clave errónea `WrongPass123`

#### Pruebas a Realizar:
1. `[PRUEBA SEGURA]` **Inicio de Sesión Exitoso:**
   - En O-001, ingrese las credenciales de la Cuenta Primaria.
   - Marque "Remember Me" y presione **Log In**.
   - Verifique el ingreso inmediato a `/dashboard` con token JWT persistido.
2. `[PRUEBA SEGURA]` **Cierre de Sesión Seguro (HU0041):**
   - En el menú superior o lateral, presione "Cerrar Sesión".
   - Confirme el modal de advertencia y verifique la redirección a O-001 (`/`).
   - Intente navegar hacia atrás en el emulador y compruebe que no se permite el reingreso sin autenticación.
3. `[PRUEBA DE BLOQUEO DE SEGURIDAD]` **Control de Intentos Fallidos (Cuenta Descartable):**
   - En O-001, ingrese el correo descartable `dr.lockout.test@dentiscan.pe` y clave errónea `BadPassword1`.
   - Ingrese contraseñas erróneas 3 veces consecutivas.
   - Observe el banner rojo: *"Credenciales inválidas o incorrectas. Intentos fallidos: 1/3"*, *"2/3"*, *"3/3"*.
   - Verifique el bloqueo temporal por fuerza bruta implementado en `internal_users.py`.
- **Resultado Esperado:** Autenticación fluida con token seguro; bloqueo temporal estricto tras 3 fallos consecutivos; borrado de token en logout.
- **Resultado:** [ ] PASS   [ ] FAIL
- **Evidencia / Observaciones:** __________________________________________________

---

### CHECKPOINT 03: Recuperación de Contraseña con OTP
- **Historias y Criterios Oficiales:** HU0006 (CA1, CA2, CA3, CA4)
- **Pantallas Reales de Figma `EXPORTACIONES`:**
  - `O-002 · Olvidó su contraseña`: *Pendiente extracción visual*
  - `O-010 · Verificación de Código OTP`: *Pendiente extracción visual*
  - `O-011 · Restablecer Contraseña`: *Pendiente extracción visual*
  - `O-051 · Cuenta Recuperada`: *Pendiente extracción visual*
  - `O-052 · Cuenta Bloqueada`: *Pendiente extracción visual*
- **Rutas de la Aplicación en `app_router.dart`:**
  - `/forgot-password`
  - `/verify-otp`
  - `/reset-password`
  - `/reset-success`
  - `/account-locked`
- **Datos de Prueba:**
  - Cuenta Descartable (para recuperación y pruebas de clave): `dr.lockout.test@dentiscan.pe`
  - Clave de Restablecimiento: `<CLAVE_PRUEBAS_BLOQUEO>`
  - Cuenta Primaria (`dr.audit.po@dentiscan.pe`): **No usar para recuperación** a fin de mantener inalteradas sus credenciales para las demás pruebas.
  - **Discrepancia Temporal Auditada:** El Criterio de Aceptación oficial HU0005-CA4 exige caducidad del OTP a los **10 minutos**. En el backend (`internal_users.py`), la expiración se encuentra implementada a **15 minutos** (`expires_in_minutes: 15`). El cambio en código a 10 min queda supeditado a la autorización formal del Product Owner.

#### Pruebas a Realizar:
1. `[PRUEBA CON MODIFICACIÓN DE DATOS]` **Flujo Exitoso de Recuperación (Cuenta Descartable):**
   - En O-001 (`/`), presione "¿Olvidaste tu contraseña?".
   - En `/forgot-password`, ingrese `dr.lockout.test@dentiscan.pe` y solicite el código.
   - En la consola de Docker (`docker logs dentiscan-identity --tail 20`) observe el código devuelto.
   - Ingrese el código en `/verify-otp`.
   - En `/reset-password`, ingrese la clave `<CLAVE_PRUEBAS_BLOQUEO>` cumpliendo las políticas de seguridad.
   - Verifique la pantalla de éxito `/reset-success` y el reingreso exitoso.
2. `[PRUEBA DE BLOQUEO DE SEGURIDAD]` **Bloqueo tras 5 Intentos Fallidos (Cuenta Descartable):**
   - Solicite un nuevo código OTP para `dr.lockout.test@dentiscan.pe`.
   - En `/verify-otp`, ingrese 5 códigos incorrectos consecutivos (`000000`, `111111`, etc.).
   - Verifique que tras el quinto fallo, la aplicación redirige a la pantalla `/account-locked` indicando el bloqueo temporal.
   - *Nota de Recuperación:* El bloqueo de seguridad se libera automáticamente tras su ventana temporal en la base de datos.
- **Resultado Esperado:** Generación de OTP de 6 dígitos con expiración; bloqueo de recuperación tras 5 fallos consecutivos; confirmación visual de actualización de contraseña sin alterar la cuenta primaria.
- **Resultado:** [ ] PASS   [ ] FAIL
- **Evidencia / Observaciones:** __________________________________________________

---

### CHECKPOINT 04: Invitaciones de Pacientes y Directorio Clínico
- **Historias y Criterios Oficiales:** HU0039 (CA1, CA2, CA3, CA4), HU0026 (CA1, CA2, CA3, CA4), HU0040 (CA1, CA2, CA3, CA4)
- **Pantallas Reales de Figma `EXPORTACIONES`:**
  - `O-016 · Directorio de pacientes`: `1984:64502`
  - `O-017 · Filtros de Pacientes`: `1984:64815`
  - `O-090 · Invitar paciente`: `1984:52978`
  - `O-091 · Código de vinculación`: `1984:53086`
  - `O-092 · Historial de Invitaciones`: *Pendiente extracción visual*
- **Rutas de la Aplicación en `app_router.dart`:**
  - `/patients`
  - `/patients/invite`
  - `/patients/qr`
  - `/patients/history`
- **Datos de Prueba:**
  - Paciente precargado: Carlos Mendoza Prado
  - Nombre para invitación individual: "Lucía Fernández"

#### Pruebas a Realizar:
1. `[PRUEBA SEGURA]` **Búsqueda y Filtros en Directorio:**
   - Ingrese a `/patients` desde el menú inferior.
   - Observe el listado de pacientes ordenado alfabéticamente (A-Z) y, al final del listado tras los pacientes, la tarjeta del **Código y QR Compartido Permanente** (Modalidad A, máx 20 usos).
   - Utilice la barra de búsqueda para escribir "Carlos" y verifique el filtrado instantáneo.
   - Abra los filtros de pacientes y filtre por prioridad ALTA o estado EN TRATAMIENTO.
2. `[PRUEBA CON MODIFICACIÓN DE DATOS]` **Generación de Invitación Individual (Modalidad B):**
   - Presione el botón flotante "Invitar Paciente" (`/patients/invite`).
   - Ingrese el nombre "Lucía Fernández" y presione "Generar Código Individual".
   - Verifique que la pantalla `/patients/qr` (O-091) muestra el código alfanumérico y el código QR renderizado con vigencia de 48 horas.
   - Navegue a `/patients/history` y compruebe que la invitación aparece registrada como PENDIENTE.
- **Resultado Esperado:** Generación atómica de códigos trazables; soporte completo de Modalidad A (compartida) y B (individual); directorio ordenado alfabéticamente.
- **Resultado:** [ ] PASS   [ ] FAIL
- **Evidencia / Observaciones:** __________________________________________________

---

### CHECKPOINT 05: Expediente Clínico del Paciente y Línea de Tiempo
- **Historias y Criterios Oficiales:** HU0052 (CA1, CA2, CA3, CA4), HU0053 (CA1, CA2, CA3, CA4), HU0057 (CA1, CA2, CA3, CA4)
- **Pantallas Reales de Figma `EXPORTACIONES`:**
  - `O-022 · Perfil Clínico del Paciente`: *Pendiente extracción visual*
  - `O-032 · Historial clínico` (Timeline): `1984:75028`
  - `O-057 · Evolución Dental`: *Pendiente extracción visual*
- **Rutas de la Aplicación en `app_router.dart`:**
  - `/patients/:id`
  - `/patients/:id/timeline`
  - `/patients/:id/dental-evolution`
- **Datos de Prueba:** Paciente Carlos Mendoza Prado (`/patients/:id`).

#### Pruebas a Realizar:
1. `[PRUEBA SEGURA]` **Consulta del Perfil Clínico:**
   - En el directorio, toque sobre Carlos Mendoza Prado.
   - En `/patients/:id`, compruebe el encabezado: Nombre completo, identificador de paciente, tipo de sangre y alergias registradas.
   - Verifique la barra de accesos rápidos: Chat, Orden, Nueva Cita, Presupuesto, Cobro.
2. `[PRUEBA SEGURA]` **Navegación por la Línea de Tiempo:**
   - Navegue a la pestaña "Línea de Tiempo" (`/patients/:id/timeline`).
   - Verifique los eventos ordenados cronológicamente: Vinculación, Cita de evaluación, Presupuesto emitido, Pago manual registrado.
3. `[PRUEBA SEGURA]` **Evolución Dental:**
   - Navegue a `/patients/:id/dental-evolution` y observe el registro de piezas tratadas (Piezas 11 y 21).
- **Resultado Esperado:** Datos clínicos completos cargados desde PostgreSQL; cronología consistente sin mezclar pacientes de otras clínicas.
- **Resultado:** [ ] PASS   [ ] FAIL
- **Evidencia / Observaciones:** __________________________________________________

---

### CHECKPOINT 06: Gestión de Citas y Calendario Clínico
- **Historias y Criterios Oficiales:** HU0030 (CA1, CA2, CA3, CA4), HU0056 (CA1, CA2, CA3, CA4), HU0063 (CA1, CA2, CA3, CA4)
- **Pantallas Reales de Figma `EXPORTACIONES`:**
  - `O-018 · Agenda del odontólogo`: `1984:83492`
  - `O-063 · Ajustes de Clínica`: *Pendiente extracción visual*
- **Rutas de la Aplicación en `app_router.dart`:**
  - `/appointments`
  - `/settings/clinic`
- **Datos de Prueba:**
  - Fecha: Próximo lunes hábil
  - Horario: 10:00 a 10:45
  - Tipo: Evaluación y Diagnóstico

#### Pruebas a Realizar:
1. `[PRUEBA SEGURA]` **Visualización de Agenda:**
   - Abra el módulo de Citas (`/appointments`).
   - Alterne entre el calendario de fechas y la vista de bloques horarios.
   - Compruebe que la cita precargada de Carlos Mendoza Prado aparece en la agenda.
2. `[PRUEBA CON MODIFICACIÓN DE DATOS]` **Agendamiento y Prevención de Solapamiento:**
   - Presione el botón flotante "+" para crear una nueva cita.
   - Seleccione a Carlos Mendoza Prado, fecha y rango de 10:00 a 10:45. Guarde la cita.
   - Intente agendar de inmediato una segunda cita en el mismo día y rango horario para el mismo odontólogo.
   - Verifique que el backend y frontend rechazan el solapamiento con un mensaje de conflicto horario.
3. `[PRUEBA CON MODIFICACIÓN DE DATOS]` **Reprogramación y Cancelación:**
   - Toque la cita recién creada y presione "Reprogramar". Cambie la hora a las 15:00.
   - Verifique la actualización inmediata en el calendario.
   - Presione "Cancelar Cita" y verifique que el estado cambia a CANCELADA sin borrarse de la base de datos (eliminación lógica).
- **Resultado Esperado:** Bloqueo estricto de solapamiento horario; persistencia inmediata en agenda; trazabilidad de cancelaciones.
- **Resultado:** [ ] PASS   [ ] FAIL
- **Evidencia / Observaciones:** __________________________________________________

---

### CHECKPOINT 07: Centro Radiográfico y Anonimización DICOM
- **Historias y Criterios Oficiales:** HU0014 (CA1, CA2, CA3, CA4), HU0007 (CA1, CA2, CA3, CA4), HU0027 (CA1, CA2, CA3, CA4), HU0044 (CA1, CA2, CA3, CA4)
- **Pantallas Reales de Figma `EXPORTACIONES`:**
  - `O-030 · Subir Radiografía`: *Pendiente extracción visual*
  - `O-031 · Galería Radiográfica`: *Pendiente extracción visual*
- **Rutas de la Aplicación en `app_router.dart`:**
  - `/patients/:id/radiographs`
  - `/patients/:id/radiographs/new`
- **Datos de Prueba:** Archivo JPG o PNG de radiografía panorámica en el almacenamiento del emulador.

#### Pruebas a Realizar:
1. `[PRUEBA SEGURA]` **Galería Radiográfica:**
   - En el expediente del paciente, navegue a "Radiografías" (`/patients/:id/radiographs`).
   - Compruebe la visualización de la placa panorámica precargada en miniatura.
   - Observe que el estado de IA se muestra como `NO_AI_ANALYSIS` (garantizando que no se inventaron falsos diagnósticos).
2. `[PRUEBA CON MODIFICACIÓN DE DATOS]` **Carga y Anonimización de Radiografía:**
   - Presione "Subir Radiografía" (`/patients/:id/radiographs/new`).
   - Seleccione una imagen, elija el tipo de proyección (PANORÁMICA) y presione "Guardar".
   - Verifique en los logs del backend (`docker logs dentiscan-gateway --tail 10`) que la imagen fue procesada eliminando metadatos sensibles EXIF/DICOM.
- **Resultado Esperado:** Carga con validación de cabeceras; anonimización efectiva; ausencia de inferencia sintética no autorizada.
- **Resultado:** [ ] PASS   [ ] FAIL
- **Evidencia / Observaciones:** __________________________________________________

---

### CHECKPOINT 08: Catálogo de Procedimientos y Odontograma Digital
- **Historias y Criterios Oficiales:** HU0031 (CA1, CA2, CA3, CA4), HU0046 (CA1, CA2, CA3, CA4), HU0023 (CA1, CA2, CA3, CA4)
- **Pantallas Reales de Figma `EXPORTACIONES`:**
  - `O-046 · Odontograma Digital`: *Pendiente extracción visual*
  - `O-079 · Catálogo de Precios`: *Pendiente extracción visual*
- **Rutas de la Aplicación en `app_router.dart`:**
  - `/procedures/pricing`
  - `/patients/:id/odontogram`
- **Datos de Prueba:**
  - Procedimiento: "Curación con Resina Fotocurable" (S/ 120.00)
  - Piezas seleccionadas: Pieza 18 (Oclusal) y Pieza 21 (Vestibular)

#### Pruebas a Realizar:
1. `[PRUEBA CON MODIFICACIÓN DE DATOS]` **Catálogo de Precios y No Retroactividad:**
   - Ingrese a `/procedures/pricing` desde Ajustes.
   - Compruebe el listado de procedimientos clínicos con sus precios base.
   - Modifique el precio de un procedimiento y compruebe que los tratamientos previamente guardados en presupuestos conservan su precio histórico original.
2. `[PRUEBA CON MODIFICACIÓN DE DATOS]` **Odontograma Interactivo:**
   - En el expediente del paciente, ingrese a `/patients/:id/odontogram`.
   - Seleccione múltiples piezas dentales simultáneamente tocando sobre el diagrama anatómico.
   - Asigne la condición "Caries de Esmalte" y verifique que las caras dentales cambian de color conforme a la norma odontológica.
   - Guarde los cambios y verifique que se incorporan al Plan de Tratamiento del paciente.
- **Resultado Esperado:** Selección anatómica múltiple; actualización visual instantánea; no retroactividad de precios en planes existentes.
- **Resultado:** [ ] PASS   [ ] FAIL
- **Evidencia / Observaciones:** __________________________________________________

---

### CHECKPOINT 09: Presupuestos Formales y Reportes Clínicos
- **Historias y Criterios Oficiales:** HU0024 (CA1, CA2, CA3, CA4), HU0048 (CA1, CA2, CA3, CA4), HU0025 (CA1, CA2, CA3, CA4), HU0047 (CA1, CA2, CA3, CA4)
- **Pantallas Reales de Figma `EXPORTACIONES`:**
  - `O-050 · Consolidación de Presupuesto`: *Pendiente extracción visual*
  - `O-051 · Reporte de Plan de Tratamiento`: *Pendiente extracción visual*
- **Rutas de la Aplicación en `app_router.dart`:**
  - `/patients/:id/budget`
  - `/patients/:id/reports/treatment-plan/:budgetId`
- **Datos de Prueba:** Tratamientos de profilaxis (S/ 90.00), Descuento 10% (S/ 9.00) -> Total: S/ 81.00.

#### Pruebas a Realizar:
1. `[PRUEBA SEGURA]` **Consulta de Presupuesto Consolidado:**
   - Ingrese a `/patients/:id/budget`.
   - Observe la consolidación de tratamientos del odontograma con subtotal, descuento aplicado y total calculado.
2. `[PRUEBA SEGURA]` **Generación de Reporte Formal:**
   - Toque en "Ver Reporte Formal" (`/patients/:id/reports/treatment-plan/:budgetId`).
   - Verifique que el reporte incluye: Identificación de la clínica, datos del odontólogo con número COP, detalle de procedimientos, hash de verificación digital `DS-BUD-...` y el descargo explícito de ausencia de inferencia sintética.
   - Presione "Descargar HTML/PDF" y compruebe la descarga local del documento.
- **Resultado Esperado:** Cálculo exacto de subtotales y descuentos; trazabilidad con hash único; omisión ética de diagnósticos de IA inventados.
- **Resultado:** [ ] PASS   [ ] FAIL
- **Evidencia / Observaciones:** __________________________________________________

---

### CHECKPOINT 10: Comunicaciones, Chat Seguro y Órdenes Clínicas
- **Historias y Criterios Oficiales:** HU0028 (CA1, CA2, CA3, CA4), HU0054 (CA1, CA2, CA3, CA4), HU0061 (CA1, CA2, CA3, CA4)
- **Pantallas Reales de Figma `EXPORTACIONES`:**
  - `O-008 · Notificaciones`: `1984:82704`
  - `O-070 · Chat con el Paciente`: *Pendiente extracción visual*
- **Rutas de la Aplicación en `app_router.dart`:**
  - `/chat/:patientId`
  - `/notifications`
- **Datos de Prueba:**
  - Mensaje de prueba: "Estimado Carlos, su plan de tratamiento está listo para revisión."
  - Orden clínica: Concepto "Profilaxis Ultrasónica", Monto S/ 81.00.

#### Pruebas a Realizar:
1. `[PRUEBA SEGURA]` **Historial de Chat y Notificaciones:**
   - Desde el expediente de Carlos Mendoza Prado, toque el icono de Chat (`/chat/:patientId`).
   - Compruebe que los mensajes previos y la tarjeta de la Orden Clínica precargada están visibles en el historial.
   - Abra el Centro de Notificaciones (`/notifications`) desde la campana superior y verifique que las alertas de cita y mensajes aparecen ordenadas por fecha.
2. `[PRUEBA CON MODIFICACIÓN DE DATOS]` **Envío de Mensaje y Emisión de Orden Clínica:**
   - En el chat, escriba un mensaje de texto y presione enviar. Observe su aparición inmediata en la burbuja derecha con marca de tiempo.
   - Presione el botón de adjuntos/acciones y seleccione "Emitir Orden Clínica".
   - Ingrese concepto y monto, marcando "Enviar al chat".
   - Verifique que en el chat se renderiza una tarjeta interactiva formal con el monto y estado PENDIENTE.
- **Resultado Esperado:** Persistencia bidireccional en base de datos; inyección visual de órdenes en el hilo de chat; actualización de globos de notificación.
- **Resultado:** [ ] PASS   [ ] FAIL
- **Evidencia / Observaciones:** __________________________________________________

---

### CHECKPOINT 11: Finanzas de la Clínica, Suscripciones y Perfil Profesional
- **Historias y Criterios Oficiales:** HU0058 (CA1, CA2, CA3, CA4), HU0059 (CA1, CA2, CA3, CA4), HU0050, HU0051, HU0034, HU0035, HU0036, HU0037, HU0038, HU0062, HU0064
- **Pantallas Reales de Figma `EXPORTACIONES`:**
  - `O-025 · Dashboard Financiero`: *Pendiente extracción visual*
  - `O-074 · Historial de Pagos de Paciente`: *Pendiente extracción visual*
  - `O-084 · Planes mensuales`: `1984:84329`
  - `O-085 · Checkout de Suscripción`: *Pendiente extracción visual*
  - `O-086 · Facturas de Suscripción`: *Pendiente extracción visual*
  - `O-088 · Perfil del Odontólogo`: *Pendiente extracción visual*
  - `O-089 · Preferencias de Usuario`: *Pendiente extracción visual*
- **Rutas de la Aplicación en `app_router.dart`:**
  - `/finances`
  - `/patients/:id/payments`
  - `/settings/subscription/plans`
  - `/settings/subscription/checkout`
  - `/settings/subscription/invoices`
  - `/settings/profile`
  - `/settings/preferences`
- **Datos de Prueba:**
  - Pago manual: S/ 81.00 por YAPE (Operación: `YAPE-DEMO-2026`)
  - Tarjeta de prueba para checkout: `4111 1111 1111 4242`, Exp: `12/28`, CVV: `123`

#### Pruebas a Realizar:
1. `[PRUEBA SEGURA]` **Dashboard Financiero y Recibos:**
   - Ingrese a `/finances`. Observe las métricas de ingresos totales, el gráfico de flujo de caja y el desglose por método de pago (Yape, Plin, Tarjeta, Efectivo).
   - Ingrese al historial de pagos del paciente (`/patients/:id/payments`) y compruebe el recibo correlativo `REC-2026-...` con hash de verificación.
2. `[PRUEBA SEGURA]` **Suscripciones y Factura con Disclaimer Legal:**
   - Navegue a Ajustes -> Suscripción -> Planes (`/settings/subscription/plans`).
   - Compruebe la visualización de los planes comerciales (Básico, Pro, Clínica) con sus tarifas en Soles (PEN).
   - Abra "Historial de Facturas" (`/settings/subscription/invoices`).
   - Toque una factura y observe el badge visible `EMITIDO (SIMULADO)`.
   - Descargue el comprobante HTML y verifique la franja superior roja de advertencia:  
     *`COMPROBANTE DE PAGO SIMULADO (ENTORNO DE PRUEBAS / QA) — NO VÁLIDO PARA EFECTOS TRIBUTARIOS ANTE SUNAT`*.
3. `[PRUEBA CON MODIFICACIÓN DE DATOS]` **Perfil Profesional y Preferencias de Usuario:**
   - En `/settings/profile`, compruebe la biografía, especialidad y teléfono del odontólogo.
   - En `/settings/preferences`, alterne el selector de notificaciones y verifique la opción "Restaurar valores predeterminados".
- **Resultado Esperado:** Conciliación financiera exacta; facturas simuladas con advertencia legal obligatoria; aislamiento multi-tenant estricto.
- **Resultado:** [ ] PASS   [ ] FAIL
- **Evidencia / Observaciones:** __________________________________________________

---

## 5. HOJA DE CONTROL Y REGISTRO DE DECISIÓN DEL PRODUCT OWNER

| Checkpoint Auditado | Descripción del Módulo | Resultado Manual del PO | Observaciones del PO |
| :---: | :--- | :---: | :--- |
| **01-B** | Registro, Colegiatura COP, Horarios y Ubicación | [ ] PASS  [ ] FAIL | |
| **02** | Autenticación, Sesión Segura y Cierre de Sesión | [ ] PASS  [ ] FAIL | |
| **03** | Recuperación de Contraseña con Código OTP | [ ] PASS  [ ] FAIL | |
| **04** | Invitaciones a Pacientes y Directorio Clínico | [ ] PASS  [ ] FAIL | |
| **05** | Expediente Clínico del Paciente y Línea de Tiempo | [ ] PASS  [ ] FAIL | |
| **06** | Gestión de Citas y Calendario Clínico | [ ] PASS  [ ] FAIL | |
| **07** | Centro Radiográfico y Anonimización DICOM | [ ] PASS  [ ] FAIL | |
| **08** | Catálogo de Procedimientos y Odontograma Digital | [ ] PASS  [ ] FAIL | |
| **09** | Presupuestos Formales y Reportes Clínicos | [ ] PASS  [ ] FAIL | |
| **10** | Comunicaciones, Chat Seguro y Órdenes Clínicas | [ ] PASS  [ ] FAIL | |
| **11** | Finanzas de la Clínica, Suscripciones y Ajustes | [ ] PASS  [ ] FAIL | |

---

**DICTAMEN FINAL DEL PRODUCT OWNER TRAS LA VALIDACIÓN MANUAL:**  
[ ] **FLUJO DEL ODONTÓLOGO ACEPTADO FORMALMENTE PARA SIGUIENTE ETAPA**  
[ ] **OBSERVADO CON CORRECCIONES REQUERIDAS (REGISTRAR ABAJO)**  

**Firma / Iniciales del Product Owner:** _________________________________________  
**Fecha:** ________________________  
