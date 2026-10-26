# MATRIZ DE TRAZABILIDAD FIGMA Y BACKLOG — FLUJO DEL ODONTÓLOGO (AUDITADA)
**Proyecto:** DentiScan — Plataforma de Teledentistería y Diagnóstico Asistido por IA  
**Fecha de Auditoría Oficial:** 24 de Octubre de 2026  
**Fuente de Requisitos:** `TP202620055_Historias_de_Usuario_y_Criterios_de_Aceptacion_v1.0.xlsx` y `TP202620055_Product_Backlog_v1.0.xlsx`  
**Referencia de Auditoría de Pantallas:** [AUDITORIA_NODE_IDS_FIGMA.md](file:///C:/Project/Proyecto_de_tesis_TP1/docs/planning/AUDITORIA_NODE_IDS_FIGMA.md)  
**Total de Historias Auditadas:** 46 historias (43 específicas del Odontólogo + 3 transversales con impacto en el rol)  

---

## 1. TABLA CONSOLIDADA DE TRAZABILIDAD AUDITADA

| ID | Título Oficial | Épica | Prioridad | Módulo Funcional | Pantallas O-XXX | Node IDs Figma | Estado Actual | Dep. IA |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **HU0002** | registrar mi identificación COP y los datos de mi clinica | EPICA0001 | Alta | Autenticación y Onboarding | O-001, O-015 (v1/v2), O-029, O-046, O-047, O-126, Horarios | `1984:54726, 1984:54826, 1984:54933, 1984:55199, 1984:55225, 1984:55269, 1984:55322, 1984:55333` | Implementada / Aprobada (24/10/2026) | No |
| **HU0004** | iniciar sesión en la plataforma | EPICA0001 | Alta | Autenticación y Sesiones | O-001 · Acceso del odontólogo (Variantes 1 y 2) | `1984:54726 (Var 1), 1984:82961 (Var 2)` | Implementada y Validada (Checkpoint 01) | No |
| **HU0006** | solicitar un código OTP a mi correo | EPICA0001 | Media | Autenticación y Recuperación | O-010 / O-011 / O-012 (Serie Recuperación Contraseña) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 01-B | No |
| **HU0007** | que se eliminen los metadatos de la radiografía del paciente antes de procesarla | EPICA0001 | Alta | Radiografías y Privacidad | Componente de Servicio Backend de Anonimización | `N/A (Servicio backend)` | Planificada para Checkpoint 05 | No |
| **HU0014** | subir una radiografía panorámica desde mi dispositivo | EPICA0003 | Alta | Radiografías Panorámicas | O-030 (Serie Carga de Radiografía Panorámica) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 05 | No |
| **HU0015** | iniciar el análisis automatizado de la IA sobre la radiografía panorámica | EPICA0003 | Alta | Inteligencia Artificial (Aislada) | Serie Análisis Automatizado con IA | `Pendiente de extracción visual en Figma` | Bloqueada por Entrenamiento de Modelos (Checkpoint 12) | Sí (Crítica) |
| **HU0016** | visualizar de forma interactiva los hallazgos de IA sobre la radiografía panorámica | EPICA0003 | Alta | Inteligencia Artificial (Aislada) | Serie Visualización de Hallazgos IA | `Pendiente de extracción visual en Figma` | Bloqueada por Entrenamiento de Modelos (Checkpoint 12) | Sí (Crítica) |
| **HU0017** | que el sistema detalle la clasificación de severidad de cada lesión detectada | EPICA0003 | Alta | Inteligencia Artificial (Aislada) | Serie Detalle de Severidad de IA | `Pendiente de extracción visual en Figma` | Bloqueada por Entrenamiento de Modelos (Checkpoint 12) | Sí (Crítica) |
| **HU0018** | habilitar un mapa de calor sobre la radiografía | EPICA0003 | Alta | Inteligencia Artificial (Aislada) | Serie Mapa de Calor Grad-CAM | `Pendiente de extracción visual en Figma` | Bloqueada por Entrenamiento de Modelos (Checkpoint 12) | Sí (Crítica) |
| **HU0019** | visualizar el nivel de confianza asociado a cada predicción de la IA | EPICA0003 | Media | Inteligencia Artificial (Aislada) | Serie Nivel de Confianza de IA | `Pendiente de extracción visual en Figma` | Bloqueada por Entrenamiento de Modelos (Checkpoint 12) | Sí (Crítica) |
| **HU0020** | descartar una detección incorrecta de la IA en los resultados | EPICA0004 | Alta | Validación Clínica Humana | Serie Descarte de Falsos Positivos | `Pendiente de extracción visual en Figma` | Bloqueada por Entrenamiento de Modelos (Checkpoint 12) | Parcial |
| **HU0021** | añadir manualmente una lesión que la IA no detectó y asociarla a una pieza dental | EPICA0004 | Alta | Validación Clínica Humana | Serie Adición Manual de Lesiones | `Pendiente de extracción visual en Figma` | Bloqueada por Entrenamiento de Modelos (Checkpoint 12) | No |
| **HU0022** | validar los hallazgos finales después de revisar las predicciones de IA | EPICA0004 | Alta | Validación Clínica Humana | Serie Confirmación Definitiva de Hallazgos | `Pendiente de extracción visual en Figma` | Bloqueada por Entrenamiento de Modelos (Checkpoint 12) | No |
| **HU0023** | buscar un tratamiento del catálogo, asociarlo a una o más piezas dentales e indicar precio y nota clínica | EPICA0004 | Alta | Planes de Tratamiento | O-042 (Serie Asociación de Tratamiento a Pieza) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 06 | No |
| **HU0024** | que la aplicación consolide los costos de los tratamientos seleccionados | EPICA0004 | Alta | Presupuestos y Costos | O-050 (Serie Consolidación de Costos y Presupuesto) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 07 | No |
| **HU0025** | exportar un reporte del análisis y del plan de tratamiento en formato PDF | EPICA0004 | Alta | Reportes Clínicos | O-051 (Serie Exportación de Reporte Clínico) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 07 | No |
| **HU0026** | localizar pacientes en mi directorio integrado | EPICA0005 | Alta | Directorio e Invitaciones | O-016 · Directorio de pacientes | `1984:64502 (Confirmada)` | Pendiente (Próximo Bloque - Checkpoint 02) | No |
| **HU0027** | revisar todas las radiografías previas almacenadas en el perfil de mi paciente | EPICA0005 | Alta | Radiografías Panorámicas | O-031 (Serie Historial y Galería Radiográfica) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 05 | No |
| **HU0028** | enviar mensajes directos y seguros a mi paciente | EPICA0005 | Media | Comunicación y Chat | O-070 (Serie Chat Seguro con el Paciente) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 09 | No |
| **HU0030** | crear, reprogramar o cancelar citas en el calendario integrado | EPICA0005 | Alta | Agenda y Citas | O-018 · Agenda del odontólogo | `1984:83492 (Confirmada)` | Planificada para Checkpoint 08 | No |
| **HU0031** | actualizar los precios de mis procedimientos clínicos | EPICA0005 | Media | Catálogo y Precios | O-040 (Serie Catálogo de Tarifas y Procedimientos) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 06 | No |
| **HU0034** | visualizar un indicador de días disponibles de mi plan de suscripción | EPICA0006 | Baja | Suscripciones y Plan Profesional | O-005 (Indicador TRIAL en Dashboard) | `1984:49495 (Confirmada)` | Planificada para Checkpoint 11 | No |
| **HU0035** | evaluar los planes mensuales de suscripción | EPICA0006 | Alta | Suscripciones y Plan Profesional | O-084 · Planes mensuales | `1984:84329 (Confirmada)` | Planificada para Checkpoint 11 | No |
| **HU0036** | realizar el pago de mi suscripcion | EPICA0006 | Alta | Suscripciones y Plan Profesional | O-085 (Serie Pasarela de Pago de Suscripción) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 11 | No |
| **HU0037** | que la aplicación me envíe un comprobante de pago electrónico | EPICA0006 | Media | Suscripciones y Plan Profesional | O-086 (Serie Comprobante Electrónico) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 11 | No |
| **HU0038** | mantener el acceso a mis expedientes en modo lectura cuando mi suscripción caduca | EPICA0006 | Alta | Suscripciones y Plan Profesional | O-087 (Serie Modo Lectura por Suscripción Vencida) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 11 | No |
| **HU0039** | generar un código o QR de vinculación | EPICA0005 | Alta | Directorio e Invitaciones | O-016 (Directorio - Modalidad A), O-090 (Invitar Paciente - Modalidad B) | `1984:64502 (O-016 Confirmada), 1984:52978 (O-090 Confirmada)` | Pendiente (Próximo Bloque - Checkpoint 02) | No |
| **HU0041** | cerrar mi sesión de forma segura | EPICA0001 | Alta | Autenticación y Sesiones | O-005 · Panel clínico (Header), O-001 (Retorno a Login) | `1984:49495 (O-005 Var 1), 1984:82357 (O-005 Var 2), 1984:54726 (O-001)` | Implementada y Validada (Checkpoint 01) | No |
| **HU0044** | asociar una radiografía panorámica a un paciente y cambiar la asociación antes del análisis | EPICA0003 | Alta | Radiografías Panorámicas | O-030 (Serie Asociación de Radiografía a Paciente) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 05 | No |
| **HU0045** | editar un hallazgo generado por la IA | EPICA0004 | Alta | Validación Clínica Humana | Serie Edición de Hallazgos | `Pendiente de extracción visual en Figma` | Bloqueada por Entrenamiento de Modelos (Checkpoint 12) | No |
| **HU0046** | visualizar un odontograma completo y seleccionar una o varias piezas dentales | EPICA0004 | Alta | Odontograma y Procedimientos | O-041 (Serie Odontograma Interactivo Completo) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 06 | No |
| **HU0047** | descargar un reporte del análisis radiográfico validado | EPICA0004 | Alta | Reportes Clínicos | O-051 (Serie Descarga de Reporte Radiográfico) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 07 | No |
| **HU0048** | enviar el plan de tratamiento y presupuesto al paciente mediante el chat | EPICA0004 | Alta | Presupuestos y Costos | O-050 (Serie Envío de Presupuesto al Paciente) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 07 | No |
| **HU0050** | visualizar un panel principal con pacientes clasificados por prioridad, gravedad y estado del plan | EPICA0005 | Alta | Dashboard e Indicadores | O-005 · Panel clínico (Variante de casos y alertas) | `1984:49495 (Var 1 Confirmada), 1984:82357 (Var 2 Confirmada)` | Planificada para Checkpoint 03 | Parcial (separando alertas visuales de inferencia real) |
| **HU0051** | filtrar pacientes por prioridad, gravedad, estado del tratamiento, periodo de atención y estado de cuenta | EPICA0005 | Media | Dashboard e Indicadores | O-017 · Filtros de Pacientes | `1984:64815 (Confirmada)` | Planificada para Checkpoint 03 | No |
| **HU0052** | consultar el perfil clínico completo de un paciente | EPICA0005 | Alta | Perfil del Paciente e Historial | O-020 (Serie Perfil Clínico del Paciente) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 04 | No |
| **HU0053** | consultar una línea de tiempo con los eventos clínicos y administrativos del paciente | EPICA0005 | Alta | Perfil del Paciente e Historial | O-021 (Serie Línea de Tiempo de Eventos Clínicos) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 04 | No |
| **HU0054** | enviar una orden clínica al paciente con el servicio requerido y su costo | EPICA0005 | Alta | Comunicación y Órdenes Clínicas | O-071 (Serie Emisión de Orden Clínica al Chat) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 09 | No |
| **HU0056** | filtrar mi agenda por tipo de cita, estado y bloque horario | EPICA0005 | Media | Agenda y Citas | O-061 (Serie Filtros Avanzados de Agenda) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 08 | No |
| **HU0057** | visualizar la representación 3D evolutiva del paciente y el estado de sus piezas dentales | EPICA0005 | Media | Perfil del Paciente e Historial | O-022 (Serie Representación Evolutiva Dental) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 04 | No |
| **HU0058** | solicitar un pago y ajustar los tratamientos incluidos antes de enviar el cobro | EPICA0006 | Alta | Cobros y Pagos Clínicos | O-075 (Serie Solicitud de Cobro y Ajuste) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 10 | No |
| **HU0059** | consultar el estado financiero de mis pacientes | EPICA0006 | Alta | Cobros y Pagos Clínicos | O-076 (Serie Estado Financiero de Pacientes) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 10 | No |
| **HU0061** | consultar mis notificaciones dentro de la aplicación | EPICA0007 | Media | Notificaciones de Usuario | O-008 · Notificaciones | `1984:82704 (Confirmada)` | Planificada para Checkpoint 09 | No |
| **HU0062** | actualizar mi perfil profesional, especialidad y datos visibles | EPICA0007 | Media | Ajustes y Perfil Profesional | O-088 (Serie Edición de Perfil Profesional y Especialidad) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 11 | No |
| **HU0063** | administrar la ubicación, dirección y horario de atención de mi clínica | EPICA0007 | Alta | Ajustes y Clínica | O-029 (Ubicación) y Horarios de Atención | `1984:55199 (O-029 Confirmada), 1984:55333 (Horarios Confirmada)` | Planificada para Checkpoint 08 | No |
| **HU0064** | configurar preferencias como notificaciones y tema visual | EPICA0007 | Baja | Preferencias de Usuario | O-089 (Serie Preferencias, Tema Visual y Privacidad) | `Pendiente de extracción visual en Figma` | Planificada para Checkpoint 11 | No |

---

## 2. ESPECIFICACIÓN DETALLADA HISTORIA POR HISTORIA (CRITERIOS ORIGINALES Y MAPEO TÉCNICO)

### HU0002 — Necesito [registrar mi identificación COP y los datos de mi clinica]
- **Finalidad:** Para [obtener una cuenta profesional y activar mi plan de prueba]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0001 - Autenticación, Seguridad y Privacidad` | **Prioridad:** `Alta`
- **Módulo Funcional:** Autenticación y Onboarding
- **Pantallas Figma (EXPORTACIONES):** O-001, O-015 (v1/v2), O-029, O-046, O-047, O-126, Horarios
- **Node IDs Verificados:** `1984:54726, 1984:54826, 1984:54933, 1984:55199, 1984:55225, 1984:55269, 1984:55322, 1984:55333`
- **Condición de Pantalla:** Reutilizada (Aprobada formalmente)
- **Rutas e Interacciones:** `/register, /register/map, /register/schedules, /register/cop-error, /register/clinic-error, /register/trial-success`
- **Servicios Backend Involucrados:** `dentiscan-gateway, dentiscan-identity, dentiscan-professional, dentiscan-clinic, dentiscan-subscription`
- **Tablas PostgreSQL:** `identity_schema.users, professional_schema.professionals, professional_schema.credential_documents, clinic_schema.clinics, clinic_schema.schedules, subscription_schema.subscriptions, saga_schema.registration_sagas`
- **Historias de las que Depende:** `Ninguna (Raíz del Odontólogo)`
- **Estado Actual:** `Implementada / Aprobada (24/10/2026)`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** 24 tests en test_hu0002_integration.py (PASS), Flutter UI/UX tests (PASS)

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Registro exitoso):**
   - *Contexto:* Dado que el odontólogo completa sus datos personales, COP, clínica y credenciales
   - *Evento:* Cuando crea su cuenta
   - *Resultado esperado:* Entonces el sistema registra el perfil profesional y activa el periodo de prueba configurado.
1. **CA2 (Validación COP):**
   - *Contexto:* Dado que el odontólogo ingresa un COP con formato inválido o incompleto
   - *Evento:* Cuando intenta registrarse
   - *Resultado esperado:* Entonces el sistema bloquea el envío y muestra el campo que debe corregir.
1. **CA3 (Datos de clínica):**
   - *Contexto:* Dado que la cuenta profesional se crea
   - *Evento:* Cuando registra nombre, dirección, ubicación en mapa y horario de atención
   - *Resultado esperado:* Entonces la información queda asociada a su clínica.
1. **CA4 (Acceso posterior):**
   - *Contexto:* Dado que el registro finaliza correctamente
   - *Evento:* Cuando el odontólogo ingresa a la aplicación
   - *Resultado esperado:* Entonces accede al dashboard profesional con las funciones habilitadas según su plan.

---

### HU0004 — Necesito [iniciar sesión en la plataforma]
- **Finalidad:** Para [acceder a los registros y radiografías de mis pacientes]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0001 - Autenticación, Seguridad y Privacidad` | **Prioridad:** `Alta`
- **Módulo Funcional:** Autenticación y Sesiones
- **Pantallas Figma (EXPORTACIONES):** O-001 · Acceso del odontólogo (Variantes 1 y 2)
- **Node IDs Verificados:** `1984:54726 (Var 1), 1984:82961 (Var 2)`
- **Condición de Pantalla:** Reutilizada de O-001
- **Rutas e Interacciones:** `/`
- **Servicios Backend Involucrados:** `dentiscan-gateway, dentiscan-identity`
- **Tablas PostgreSQL:** `identity_schema.users`
- **Historias de las que Depende:** `HU0002`
- **Estado Actual:** `Implementada y Validada (Checkpoint 01)`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** test_hu0004_hu0041_dentist_auth.py (6/6 PASS), hu0004_hu0041_dentist_auth_test.dart (5/5 PASS)

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Éxito):**
   - *Contexto:* Dado que el odontólogo ingresa credenciales válidas
   - *Evento:* Cuando presiona iniciar sesión
   - *Resultado esperado:* Entonces ingresa al panel principal del consultorio.
1. **CA2 (Validación de rol):**
   - *Contexto:* Dado que es un usuario tipo odontólogo
   - *Evento:* Cuando inicia sesión
   - *Resultado esperado:* Entonces la app le muestra la vista clínica y no la vista de paciente.
1. **CA3 (Error de red):**
   - *Contexto:* Dado que no hay conexión a internet
   - *Evento:* Cuando intenta loguearse
   - *Resultado esperado:* Entonces la app muestra un mensaje de "Error de conexión".
1. **CA4 (Persistencia):**
   - *Contexto:* Dado que el login es exitoso
   - *Evento:* Cuando cierra y abre la app nuevamente
   - *Resultado esperado:* Entonces su sesión se mantiene activa.

---

### HU0006 — Necesito [solicitar un código OTP a mi correo]
- **Finalidad:** Para [restablecer mi clave y evitar perder acceso a las historias de mi clínica]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0001 - Autenticación, Seguridad y Privacidad` | **Prioridad:** `Media`
- **Módulo Funcional:** Autenticación y Recuperación
- **Pantallas Figma (EXPORTACIONES):** O-010 / O-011 / O-012 (Serie Recuperación Contraseña)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla modal
- **Rutas e Interacciones:** `/forgot-password, /verify-otp, /reset-password`
- **Servicios Backend Involucrados:** `dentiscan-gateway, dentiscan-identity`
- **Tablas PostgreSQL:** `identity_schema.password_reset_tokens`
- **Historias de las que Depende:** `HU0002, HU0004`
- **Estado Actual:** `Planificada para Checkpoint 01-B`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Unit tests de generación y expiración OTP, tests de hash Argon2id

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Cambio exitoso):**
   - *Contexto:* Dado que el OTP es correcto
   - *Evento:* Cuando ingresa su nueva clave
   - *Resultado esperado:* Entonces se actualiza en el sistema exitosamente.
1. **CA2 (Integridad de datos):**
   - *Contexto:* Dado que el odontólogo cambia su clave
   - *Evento:* Cuando ingresa con la nueva
   - *Resultado esperado:* Entonces sus pacientes y radiografías previas siguen intactos.
1. **CA3 (Confirmación visual):**
   - *Contexto:* Dado que la clave se actualizó
   - *Evento:* Cuando finaliza el proceso
   - *Resultado esperado:* Entonces recibe un mensaje de éxito.
1. **CA4 (Bloqueo de seguridad):**
   - *Contexto:* Dado que se intenta adivinar el OTP
   - *Evento:* Cuando se ingresan 5 códigos erróneos
   - *Resultado esperado:* Entonces la recuperación se bloquea temporalmente.

---

### HU0007 — Necesito [que se eliminen los metadatos de la radiografía del paciente antes de procesarla]
- **Finalidad:** Para [que la IA evalúe el caso de forma anónima]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0001 - Autenticación, Seguridad y Privacidad` | **Prioridad:** `Alta`
- **Módulo Funcional:** Radiografías y Privacidad
- **Pantallas Figma (EXPORTACIONES):** Componente de Servicio Backend de Anonimización
- **Node IDs Verificados:** `N/A (Servicio backend)`
- **Condición de Pantalla:** Componente de servicio
- **Rutas e Interacciones:** `/api/v1/radiographs/upload`
- **Servicios Backend Involucrados:** `dentiscan-gateway, imaging_service`
- **Tablas PostgreSQL:** `imaging_schema.radiographs`
- **Historias de las que Depende:** `HU0002, HU0026`
- **Estado Actual:** `Planificada para Checkpoint 05`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de eliminación de metadatos sensibles DICOM/EXIF

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Limpieza exitosa):**
   - *Contexto:* Dado que se sube un archivo DICOM
   - *Evento:* Cuando inicia el preprocesamiento
   - *Resultado esperado:* Entonces el sistema borra el nombre y DNI de las cabeceras del archivo.
1. **CA2 (Fallo de anonimización):**
   - *Contexto:* Dado que un archivo está corrupto y no se puede limpiar
   - *Evento:* Cuando el sistema intenta procesarlo
   - *Resultado esperado:* Entonces bloquea el envío a la IA por seguridad.
1. **CA3 (Análisis anónimo):**
   - *Contexto:* Dado que la imagen está limpia
   - *Evento:* Cuando llega al motor de IA
   - *Resultado esperado:* Entonces la inferencia se realiza exclusivamente sobre los píxeles de la imagen.
1. **CA4 (Auditoría):**
   - *Contexto:* Dado que la radiografía se almacena en el servidor de IA
   - *Evento:* Cuando un administrador la revisa
   - *Resultado esperado:* Entonces no encuentra ningún rastro de la identidad del paciente original.

---

### HU0014 — Necesito [subir una radiografía panorámica desde mi dispositivo]
- **Finalidad:** Para [que la IA la pueda analizar]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0003 - Detección y Clasificación Radiográfica Asistida por IA` | **Prioridad:** `Alta`
- **Módulo Funcional:** Radiografías Panorámicas
- **Pantallas Figma (EXPORTACIONES):** O-030 (Serie Carga de Radiografía Panorámica)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/patients/:id/radiographs/new`
- **Servicios Backend Involucrados:** `dentiscan-gateway, imaging_service`
- **Tablas PostgreSQL:** `imaging_schema.radiographs`
- **Historias de las que Depende:** `HU0007, HU0026`
- **Estado Actual:** `Planificada para Checkpoint 05`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de subida multipart, validación de formatos y límites

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Carga exitosa):**
   - *Contexto:* Dado que el odontólogo selecciona un archivo válido (DICOM/JPG)
   - *Evento:* Cuando confirma la subida
   - *Resultado esperado:* Entonces la imagen se carga en la interfaz.
1. **CA2 (Formato inválido):**
   - *Contexto:* Dado que intenta subir un archivo PDF o Word
   - *Evento:* Cuando lo selecciona
   - *Resultado esperado:* Entonces la app rechaza el archivo por formato no compatible.
1. **CA3 (Tamaño excesivo):**
   - *Contexto:* Dado que selecciona una imagen superior a 20MB
   - *Evento:* Cuando intenta cargarla
   - *Resultado esperado:* Entonces la app le pide comprimir o seleccionar un archivo más ligero.
1. **CA4 (Previsualización):**
   - *Contexto:* Dado que el archivo se cargó correctamente
   - *Evento:* Cuando está en pantalla
   - *Resultado esperado:* Entonces el odontólogo ve una miniatura para asegurar que seleccionó la placa correcta del paciente.

---

### HU0015 — Necesito [iniciar el análisis automatizado de la IA sobre la radiografía panorámica]
- **Finalidad:** Para [obtener detecciones de posibles lesiones y su severidad como apoyo a mi evaluación clínica]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0003 - Detección y Clasificación Radiográfica Asistida por IA` | **Prioridad:** `Alta`
- **Módulo Funcional:** Inteligencia Artificial (Aislada)
- **Pantallas Figma (EXPORTACIONES):** Serie Análisis Automatizado con IA
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/radiographs/:id/ai-analysis`
- **Servicios Backend Involucrados:** `dentiscan-gateway, ai_inference_service`
- **Tablas PostgreSQL:** `ai_schema.analyses, ai_schema.analysis_jobs`
- **Historias de las que Depende:** `HU0014, Modelos YOLO/EfficientNet validados`
- **Estado Actual:** `Bloqueada por Entrenamiento de Modelos (Checkpoint 12)`
- **Dependencia de IA:** `Sí (Crítica)`
- **Estrategia de Pruebas:** Arquitectura de endpoints preparada; sin simulación de inferencias falsas

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Inicio de inferencia):**
   - *Contexto:* Dado que existe una radiografía panorámica válida
   - *Evento:* Cuando el odontólogo presiona Analizar con IA
   - *Resultado esperado:* Entonces el sistema inicia el procesamiento y muestra el estado del análisis.
1. **CA2 (Resultado completo):**
   - *Contexto:* Dado que la inferencia finaliza correctamente
   - *Evento:* Cuando se reciben los resultados
   - *Resultado esperado:* Entonces se devuelven las regiones detectadas, la severidad estimada y el nivel de confianza.
1. **CA3 (Fallo controlado):**
   - *Contexto:* Dado que el servicio de IA no puede completar el análisis
   - *Evento:* Cuando ocurre un error
   - *Resultado esperado:* Entonces la aplicación informa la falla sin perder la radiografía ni exponer datos sensibles.
1. **CA4 (Apoyo clínico):**
   - *Contexto:* Dado que se muestran las predicciones
   - *Evento:* Cuando el odontólogo las revisa
   - *Resultado esperado:* Entonces la interfaz indica que los resultados son de apoyo diagnóstico y requieren validación profesional.

---

### HU0016 — Necesito [visualizar de forma interactiva los hallazgos de IA sobre la radiografía panorámica]
- **Finalidad:** Para [revisar la localización, severidad y evidencia visual antes de validar los hallazgos]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0003 - Detección y Clasificación Radiográfica Asistida por IA` | **Prioridad:** `Alta`
- **Módulo Funcional:** Inteligencia Artificial (Aislada)
- **Pantallas Figma (EXPORTACIONES):** Serie Visualización de Hallazgos IA
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/radiographs/:id/findings`
- **Servicios Backend Involucrados:** `dentiscan-gateway, ai_inference_service`
- **Tablas PostgreSQL:** `ai_schema.detections`
- **Historias de las que Depende:** `HU0015`
- **Estado Actual:** `Bloqueada por Entrenamiento de Modelos (Checkpoint 12)`
- **Dependencia de IA:** `Sí (Crítica)`
- **Estrategia de Pruebas:** Tests de visor vectorial de bounding boxes reales

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Superposición de hallazgos):**
   - *Contexto:* Dado que la IA devuelve resultados
   - *Evento:* Cuando se abre el visor
   - *Resultado esperado:* Entonces las zonas detectadas se muestran sobre la radiografía con su pieza, clase de severidad y confianza.
1. **CA2 (Zoom y pantalla completa):**
   - *Contexto:* Dado que el odontólogo necesita revisar una zona
   - *Evento:* Cuando usa zoom o pantalla completa
   - *Resultado esperado:* Entonces puede ampliar la radiografía sin perder la referencia del hallazgo seleccionado.
1. **CA3 (Capas visuales):**
   - *Contexto:* Dado que existen anotaciones y mapa de calor
   - *Evento:* Cuando el odontólogo usa los controles del visor
   - *Resultado esperado:* Entonces puede mostrar u ocultar cada capa de forma independiente.
1. **CA4 (Selección de hallazgo):**
   - *Contexto:* Dado que existen múltiples detecciones
   - *Evento:* Cuando el odontólogo selecciona una
   - *Resultado esperado:* Entonces la aplicación resalta la región correspondiente y muestra sus datos detallados.

---

### HU0017 — Necesito [que el sistema detalle la clasificación de severidad de cada lesión detectada]
- **Finalidad:** Para [evaluar el nivel de riesgo de los dientes comprometidos]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0003 - Detección y Clasificación Radiográfica Asistida por IA` | **Prioridad:** `Alta`
- **Módulo Funcional:** Inteligencia Artificial (Aislada)
- **Pantallas Figma (EXPORTACIONES):** Serie Detalle de Severidad de IA
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Reutilizada
- **Rutas e Interacciones:** `/radiographs/:id/findings`
- **Servicios Backend Involucrados:** `dentiscan-gateway, ai_inference_service`
- **Tablas PostgreSQL:** `ai_schema.detections`
- **Historias de las que Depende:** `HU0016`
- **Estado Actual:** `Bloqueada por Entrenamiento de Modelos (Checkpoint 12)`
- **Dependencia de IA:** `Sí (Crítica)`
- **Estrategia de Pruebas:** Validación de esquema de severidad clínico

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Muestra de etiquetas):**
   - *Contexto:* Dado que hay lesiones detectadas
   - *Evento:* Cuando se renderizan las cajas
   - *Resultado esperado:* Entonces cada una tiene una etiqueta de texto D1, D2 o D3 adjunta.
1. **CA2 (Diferenciación visual):**
   - *Contexto:* Dado que hay lesiones de distinta severidad
   - *Evento:* Cuando se muestran en pantalla
   - *Resultado esperado:* Entonces una D1 puede tener un color distinto a una D3 (Ej. amarillo vs rojo) para denotar urgencia.
1. **CA3 (Ausencia de severidad):**
   - *Contexto:* Dado que una detección no pudo ser clasificada por la IA
   - *Evento:* Cuando se muestra el recuadro
   - *Resultado esperado:* Entonces se etiqueta como "No clasificada".
1. **CA4 (Apertura de detalle):**
   - *Contexto:* Dado que el odontólogo toca una etiqueta D3
   - *Evento:* Cuando hace tap
   - *Resultado esperado:* Entonces se abre un recuadro inferior explicando que compromete tercio interno de dentina.

---

### HU0018 — Necesito [habilitar un mapa de calor sobre la radiografía]
- **Finalidad:** Para [comprender las regiones anatómicas y la clasificación de severidad]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0003 - Detección y Clasificación Radiográfica Asistida por IA` | **Prioridad:** `Alta`
- **Módulo Funcional:** Inteligencia Artificial (Aislada)
- **Pantallas Figma (EXPORTACIONES):** Serie Mapa de Calor Grad-CAM
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Reutilizada
- **Rutas e Interacciones:** `/radiographs/:id/heatmap`
- **Servicios Backend Involucrados:** `dentiscan-gateway, ai_inference_service`
- **Tablas PostgreSQL:** `ai_schema.heatmaps`
- **Historias de las que Depende:** `HU0016`
- **Estado Actual:** `Bloqueada por Entrenamiento de Modelos (Checkpoint 12)`
- **Dependencia de IA:** `Sí (Crítica)`
- **Estrategia de Pruebas:** Capa Grad-CAM con opacidad sobre lienzo

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Activación exitosa):**
   - *Contexto:* Dado que la radiografía está analizada
   - *Evento:* Cuando presiona el botón "Ver mapa de calor"
   - *Resultado esperado:* Entonces se superpone la capa Grad-CAM sobre la imagen.
1. **CA2 (Opacidad controlada):**
   - *Contexto:* Dado que el mapa de calor está activo
   - *Evento:* Cuando oscurece la zona
   - *Resultado esperado:* Entonces el mapa tiene una opacidad del 50% para dejar ver el diente debajo.
1. **CA3 (Desactivación):**
   - *Contexto:* Dado que el odontólogo ya no necesita el mapa
   - *Evento:* Cuando vuelve a presionar el botón (Toggle)
   - *Resultado esperado:* Entonces la capa de colores térmicos desaparece inmediatamente.
1. **CA4 (Generación correcta):**
   - *Contexto:* Dado que el mapa se renderiza
   - *Evento:* Cuando se muestran los tonos cálidos (rojos/amarillos)
   - *Resultado esperado:* Entonces estos coinciden exactamente con la zona interproximal o coronal afectada.

---

### HU0019 — Necesito [visualizar el nivel de confianza asociado a cada predicción de la IA]
- **Finalidad:** Para [priorizar los hallazgos que requieren una revisión visual más exhaustiva]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0003 - Detección y Clasificación Radiográfica Asistida por IA` | **Prioridad:** `Media`
- **Módulo Funcional:** Inteligencia Artificial (Aislada)
- **Pantallas Figma (EXPORTACIONES):** Serie Nivel de Confianza de IA
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Reutilizada
- **Rutas e Interacciones:** `/radiographs/:id/confidence`
- **Servicios Backend Involucrados:** `dentiscan-gateway, ai_inference_service`
- **Tablas PostgreSQL:** `ai_schema.detections`
- **Historias de las que Depende:** `HU0016`
- **Estado Actual:** `Bloqueada por Entrenamiento de Modelos (Checkpoint 12)`
- **Dependencia de IA:** `Sí (Crítica)`
- **Estrategia de Pruebas:** Validación de métrica de confianza [0.0 - 1.0]

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Lectura de confianza):**
   - *Contexto:* Dado que hay una lesión detectada
   - *Evento:* Cuando el odontólogo toca la lesión
   - *Resultado esperado:* Entonces la app muestra "Confianza: 87%".
1. **CA2 (Alerta por baja confianza):**
   - *Contexto:* Dado que la IA detecta una caries con solo 55% de confianza
   - *Evento:* Cuando se muestra la caja
   - *Resultado esperado:* Entonces se advierte visualmente que es un hallazgo dudoso.
1. **CA3 (Filtro por confianza):**
   - *Contexto:* Dado que hay muchos hallazgos
   - *Evento:* Cuando el odontólogo ajusta un slider a "Solo mayor a 80%"
   - *Resultado esperado:* Entonces las predicciones de menor porcentaje desaparecen temporalmente.
1. **CA4 (Ocultamiento automático):**
   - *Contexto:* Dado que el odontólogo deselecciona la lesión
   - *Evento:* Cuando toca fuera del recuadro
   - *Resultado esperado:* Entonces el número de porcentaje se oculta para no saturar la pantalla.

---

### HU0020 — Necesito [descartar una detección incorrecta de la IA en los resultados]
- **Finalidad:** Para [evitar un sobretratamiento y registrar el error del modelo]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0004 - Validación Clínica, Odontograma y Plan de Tratamiento` | **Prioridad:** `Alta`
- **Módulo Funcional:** Validación Clínica Humana
- **Pantallas Figma (EXPORTACIONES):** Serie Descarte de Falsos Positivos
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/radiographs/:id/validate`
- **Servicios Backend Involucrados:** `dentiscan-gateway, clinical_service`
- **Tablas PostgreSQL:** `clinical_schema.validated_findings`
- **Historias de las que Depende:** `HU0016`
- **Estado Actual:** `Bloqueada por Entrenamiento de Modelos (Checkpoint 12)`
- **Dependencia de IA:** `Parcial`
- **Estrategia de Pruebas:** Tests de descarte profesional de falsos positivos

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Eliminación exitosa):**
   - *Contexto:* Dado que la IA marcó una caries falsa
   - *Evento:* Cuando el odontólogo presiona el ícono "X" sobre la lesión
   - *Resultado esperado:* Entonces la marca desaparece de la pantalla y del odontograma.
1. **CA2 (Registro del Delta):**
   - *Contexto:* Dado que se elimina el falso positivo
   - *Evento:* Cuando la acción se completa
   - *Resultado esperado:* Entonces el sistema almacena internamente que esa coordenada fue rechazada por el experto.
1. **CA3 (Deshacer eliminación):**
   - *Contexto:* Dado que eliminó una marca por accidente
   - *Evento:* Cuando presiona el botón "Deshacer"
   - *Resultado esperado:* Entonces la detección original vuelve a aparecer en la placa.
1. **CA4 (Actualización en tiempo real):**
   - *Contexto:* Dado que elimina un hallazgo
   - *Evento:* Cuando desaparece la marca visual
   - *Resultado esperado:* Entonces el listado de diagnósticos a tratar se reduce automáticamente.

---

### HU0021 — Necesito [añadir manualmente una lesión que la IA no detectó y asociarla a una pieza dental]
- **Finalidad:** Para [completar mi revisión clínica cuando el modelo omita un hallazgo relevante]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0004 - Validación Clínica, Odontograma y Plan de Tratamiento` | **Prioridad:** `Alta`
- **Módulo Funcional:** Validación Clínica Humana
- **Pantallas Figma (EXPORTACIONES):** Serie Adición Manual de Lesiones
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Reutilizada
- **Rutas e Interacciones:** `/radiographs/:id/validate/add-lesion`
- **Servicios Backend Involucrados:** `dentiscan-gateway, clinical_service`
- **Tablas PostgreSQL:** `clinical_schema.validated_findings`
- **Historias de las que Depende:** `HU0014, HU0020`
- **Estado Actual:** `Bloqueada por Entrenamiento de Modelos (Checkpoint 12)`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de marcado táctil de lesión y asignación de pieza

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Adición exitosa):**
   - *Contexto:* Dado que la IA no detectó una caries visible
   - *Evento:* Cuando el odontólogo selecciona la pieza sana y elige "Agregar lesión"
   - *Resultado esperado:* Entonces aparece una nueva marca en el odontograma.
1. **CA2 (Selección de severidad):**
   - *Contexto:* Dado que el odontólogo agrega una lesión manual
   - *Evento:* Cuando aparece el menú
   - *Resultado esperado:* Entonces se le obliga a asignarle un grado de severidad (D1, D2 o D3).
1. **CA3 (Registro del Delta):**
   - *Contexto:* Dado que se agrega el falso negativo
   - *Evento:* Cuando se completa la acción
   - *Resultado esperado:* Entonces el sistema guarda esta adición como "Data Curada" para el reentrenamiento.
1. **CA4 (Visualización diferenciada):**
   - *Contexto:* Dado que la lesión fue agregada por un humano
   - *Evento:* Cuando se muestra en pantalla
   - *Resultado esperado:* Entonces tiene un identificador visual leve que la distingue de las detectadas por IA.

---

### HU0022 — Necesito [validar los hallazgos finales después de revisar las predicciones de IA]
- **Finalidad:** Para [registrar mi decisión clínica y las diferencias respecto de la predicción automatizada]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0004 - Validación Clínica, Odontograma y Plan de Tratamiento` | **Prioridad:** `Alta`
- **Módulo Funcional:** Validación Clínica Humana
- **Pantallas Figma (EXPORTACIONES):** Serie Confirmación Definitiva de Hallazgos
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/radiographs/:id/confirm`
- **Servicios Backend Involucrados:** `dentiscan-gateway, clinical_service`
- **Tablas PostgreSQL:** `clinical_schema.validation_sessions`
- **Historias de las que Depende:** `HU0020, HU0021, HU0045`
- **Estado Actual:** `Bloqueada por Entrenamiento de Modelos (Checkpoint 12)`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de cierre atómico de sesión de validación

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Validación):**
   - *Contexto:* Dado que el odontólogo terminó de revisar los hallazgos
   - *Evento:* Cuando confirma la evaluación
   - *Resultado esperado:* Entonces el sistema guarda únicamente la versión clínica validada como resultado final del caso.
1. **CA2 (Trazabilidad):**
   - *Contexto:* Dado que hubo cambios respecto de la IA
   - *Evento:* Cuando se confirma el caso
   - *Resultado esperado:* Entonces se registran las predicciones originales y las acciones del odontólogo para fines de auditoría.
1. **CA3 (Control de cambios):**
   - *Contexto:* Dado que el caso fue validado
   - *Evento:* Cuando el odontólogo intenta modificarlo nuevamente
   - *Resultado esperado:* Entonces la aplicación solicita reabrir la revisión o crear una nueva versión.
1. **CA4 (Continuación del flujo):**
   - *Contexto:* Dado que los hallazgos están validados
   - *Evento:* Cuando finaliza la confirmación
   - *Resultado esperado:* Entonces se habilita la asignación de tratamientos y la generación del plan.

---

### HU0023 — Necesito [buscar un tratamiento del catálogo, asociarlo a una o más piezas dentales e indicar precio y nota clínica]
- **Finalidad:** Para [estructurar el plan terapéutico y preparar el presupuesto del paciente]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0004 - Validación Clínica, Odontograma y Plan de Tratamiento` | **Prioridad:** `Alta`
- **Módulo Funcional:** Planes de Tratamiento
- **Pantallas Figma (EXPORTACIONES):** O-042 (Serie Asociación de Tratamiento a Pieza)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/patients/:id/treatment-plan/new-item`
- **Servicios Backend Involucrados:** `dentiscan-gateway, clinical_service`
- **Tablas PostgreSQL:** `clinical_schema.treatment_plans`
- **Historias de las que Depende:** `HU0046, HU0031`
- **Estado Actual:** `Planificada para Checkpoint 06`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de vinculación de procedimiento a número de diente

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Búsqueda en catálogo):**
   - *Contexto:* Dado que el odontólogo desea añadir un tratamiento
   - *Evento:* Cuando escribe su nombre
   - *Resultado esperado:* Entonces la aplicación muestra coincidencias del catálogo de procedimientos.
1. **CA2 (Selección de pieza):**
   - *Contexto:* Dado que seleccionó un tratamiento
   - *Evento:* Cuando abre el odontograma
   - *Resultado esperado:* Entonces puede elegir una o más piezas dentales y confirmar la selección.
1. **CA3 (Datos obligatorios):**
   - *Contexto:* Dado que el odontólogo completa tratamiento, pieza, precio y nota
   - *Evento:* Cuando guarda
   - *Resultado esperado:* Entonces el procedimiento se añade al plan y queda disponible para el presupuesto.
1. **CA4 (Edición del tratamiento):**
   - *Contexto:* Dado que un procedimiento fue añadido
   - *Evento:* Cuando el odontólogo decide modificarlo o eliminarlo
   - *Resultado esperado:* Entonces la aplicación actualiza el plan sin perder el historial del caso.

---

### HU0024 — Necesito [que la aplicación consolide los costos de los tratamientos seleccionados]
- **Finalidad:** Para [presentar el presupuesto formal al paciente]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0004 - Validación Clínica, Odontograma y Plan de Tratamiento` | **Prioridad:** `Alta`
- **Módulo Funcional:** Presupuestos y Costos
- **Pantallas Figma (EXPORTACIONES):** O-050 (Serie Consolidación de Costos y Presupuesto)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/patients/:id/budget`
- **Servicios Backend Involucrados:** `dentiscan-gateway, clinical_service, billing_service`
- **Tablas PostgreSQL:** `clinical_schema.treatment_budgets`
- **Historias de las que Depende:** `HU0023, HU0031`
- **Estado Actual:** `Planificada para Checkpoint 07`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de cálculo de totales, subtotales y descuentos

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Consolidación):**
   - *Contexto:* Dado que existen tratamientos validados
   - *Evento:* Cuando el odontólogo genera el presupuesto
   - *Resultado esperado:* Entonces la aplicación suma los costos y muestra el total con el detalle por procedimiento.
1. **CA2 (Edición de precios):**
   - *Contexto:* Dado que un precio predeterminado no corresponde al caso
   - *Evento:* Cuando el odontólogo lo modifica
   - *Resultado esperado:* Entonces el total se recalcula inmediatamente.
1. **CA3 (Tratamientos manuales):**
   - *Contexto:* Dado que el odontólogo agregó un tratamiento adicional
   - *Evento:* Cuando se genera el presupuesto
   - *Resultado esperado:* Entonces dicho tratamiento aparece con su precio y nota.
1. **CA4 (Versión):**
   - *Contexto:* Dado que el presupuesto se modifica después de generado
   - *Evento:* Cuando se guarda nuevamente
   - *Resultado esperado:* Entonces el sistema conserva la versión vigente y registra la actualización.

---

### HU0025 — Necesito [exportar un reporte del análisis y del plan de tratamiento en formato PDF]
- **Finalidad:** Para [compartir o conservar una evidencia con resultados de IA, validación odontológica y tratamientos]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0004 - Validación Clínica, Odontograma y Plan de Tratamiento` | **Prioridad:** `Alta`
- **Módulo Funcional:** Reportes Clínicos
- **Pantallas Figma (EXPORTACIONES):** O-051 (Serie Exportación de Reporte Clínico)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/patients/:id/reports/treatment-plan`
- **Servicios Backend Involucrados:** `dentiscan-gateway, report_service`
- **Tablas PostgreSQL:** `report_schema.generated_reports`
- **Historias de las que Depende:** `HU0024`
- **Estado Actual:** `Planificada para Checkpoint 07`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de generación de PDF con membrete clínico

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Contenido):**
   - *Contexto:* Dado que el caso fue validado
   - *Evento:* Cuando se genera el PDF
   - *Resultado esperado:* Entonces incluye identificación del caso, hallazgos de IA, modificaciones del odontólogo, tratamientos y presupuesto correspondiente.
1. **CA2 (Descarga):**
   - *Contexto:* Dado que el documento se generó correctamente
   - *Evento:* Cuando el odontólogo pulsa descargar
   - *Resultado esperado:* Entonces el archivo queda disponible para guardarlo en su dispositivo.
1. **CA3 (Compartir):**
   - *Contexto:* Dado que el PDF está disponible
   - *Evento:* Cuando el odontólogo elige compartir
   - *Resultado esperado:* Entonces puede enviarlo por las opciones habilitadas sin modificar su contenido.
1. **CA4 (Trazabilidad):**
   - *Contexto:* Dado que se genera una nueva versión del plan
   - *Evento:* Cuando se emite el PDF
   - *Resultado esperado:* Entonces el documento indica fecha y versión asociada al caso.

---

### HU0026 — Necesito [localizar pacientes en mi directorio integrado]
- **Finalidad:** Para [acceder de inmediato a sus perfiles clínicos]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0005 - Gestión de Pacientes, Historial, Comunicación y Agenda` | **Prioridad:** `Alta`
- **Módulo Funcional:** Directorio e Invitaciones
- **Pantallas Figma (EXPORTACIONES):** O-016 · Directorio de pacientes
- **Node IDs Verificados:** `1984:64502 (Confirmada)`
- **Condición de Pantalla:** Nueva pantalla principal
- **Rutas e Interacciones:** `/patients`
- **Servicios Backend Involucrados:** `dentiscan-gateway, dentiscan-clinic, dentiscan-identity`
- **Tablas PostgreSQL:** `identity_schema.patient_profiles, clinic_schema.clinic_patients`
- **Historias de las que Depende:** `HU0002, HU0039`
- **Estado Actual:** `Pendiente (Próximo Bloque - Checkpoint 02)`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de búsqueda por nombre/DNI, paginación y listado de pacientes

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Búsqueda exitosa):**
   - *Contexto:* Dado que el odontólogo necesita un perfil
   - *Evento:* Cuando escribe "Juan" en la barra de búsqueda
   - *Resultado esperado:* Entonces la lista se filtra mostrando solo a los pacientes llamados Juan.
1. **CA2 (Búsqueda sin resultados):**
   - *Contexto:* Dado que escribe un nombre inexistente
   - *Evento:* Cuando la app filtra
   - *Resultado esperado:* Entonces muestra un mensaje indicando "No se encontraron pacientes".
1. **CA3 (Navegación al perfil):**
   - *Contexto:* Dado que ubica al paciente en la lista
   - *Evento:* Cuando hace tap en la tarjeta
   - *Resultado esperado:* Entonces se abre el expediente clínico completo de esa persona.
1. **CA4 (Ordenamiento alfabético):**
   - *Contexto:* Dado que entra a la sección de directorio
   - *Evento:* Cuando carga por primera vez sin filtros
   - *Resultado esperado:* Entonces los pacientes aparecen ordenados de la A a la Z.

---

### HU0027 — Necesito [revisar todas las radiografías previas almacenadas en el perfil de mi paciente]
- **Finalidad:** Para [comparar la progresión de sus lesiones a través del tiempo]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0005 - Gestión de Pacientes, Historial, Comunicación y Agenda` | **Prioridad:** `Alta`
- **Módulo Funcional:** Radiografías Panorámicas
- **Pantallas Figma (EXPORTACIONES):** O-031 (Serie Historial y Galería Radiográfica)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/patients/:id/radiographs`
- **Servicios Backend Involucrados:** `dentiscan-gateway, imaging_service`
- **Tablas PostgreSQL:** `imaging_schema.radiographs`
- **Historias de las que Depende:** `HU0014, HU0044`
- **Estado Actual:** `Planificada para Checkpoint 05`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de galería, zoom y visor de imágenes previas

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Carga de grilla):**
   - *Contexto:* Dado que el odontólogo abre el perfil del paciente
   - *Evento:* Cuando ingresa a la sección de radiografías
   - *Resultado esperado:* Entonces ve una cuadrícula con todas las placas subidas históricamente.
1. **CA2 (Comparación visual):**
   - *Contexto:* Dado que selecciona una radiografía de hace 1 año
   - *Evento:* Cuando la abre en pantalla completa
   - *Resultado esperado:* Entonces puede hacer zoom para revisar el estado previo del diente.
1. **CA3 (Filtro por fecha):**
   - *Contexto:* Dado que el historial es muy largo
   - *Evento:* Cuando usa el filtro de año
   - *Resultado esperado:* Entonces la grilla solo muestra las radiografías de ese periodo específico.
1. **CA4 (Placa sin análisis IA):**
   - *Contexto:* Dado que algunas placas son antiguas
   - *Evento:* Cuando el odontólogo las ve
   - *Resultado esperado:* Entonces puede identificar cuáles no tienen odontograma generado por IA y cuáles sí.

---

### HU0028 — Necesito [enviar mensajes directos y seguros a mi paciente]
- **Finalidad:** Para [realizar seguimiento remoto de su tratamiento o recuperación]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0005 - Gestión de Pacientes, Historial, Comunicación y Agenda` | **Prioridad:** `Media`
- **Módulo Funcional:** Comunicación y Chat
- **Pantallas Figma (EXPORTACIONES):** O-070 (Serie Chat Seguro con el Paciente)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/chat/:patient_id`
- **Servicios Backend Involucrados:** `dentiscan-gateway, communication_service`
- **Tablas PostgreSQL:** `communication_schema.chat_threads, communication_schema.messages`
- **Historias de las que Depende:** `HU0002, HU0026`
- **Estado Actual:** `Planificada para Checkpoint 09`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de mensajería cifrada y estados de lectura

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Envío de texto):**
   - *Contexto:* Dado que el odontólogo está en el chat del paciente
   - *Evento:* Cuando escribe un mensaje y presiona enviar
   - *Resultado esperado:* Entonces el mensaje aparece en la burbuja de chat como enviado.
1. **CA2 (Recepción en tiempo real):**
   - *Contexto:* Dado que el paciente le contestó
   - *Evento:* Cuando el odontólogo está en la app
   - *Resultado esperado:* Entonces el nuevo mensaje aparece inmediatamente en la pantalla.
1. **CA3 (Notificación no leída):**
   - *Contexto:* Dado que el odontólogo no está en el chat
   - *Evento:* Cuando un paciente le escribe
   - *Resultado esperado:* Entonces aparece un globo rojo de notificación en su lista de mensajes.
1. **CA4 (Historial persistente):**
   - *Contexto:* Dado que cierra la app
   - *Evento:* Cuando vuelve a entrar al chat días después
   - *Resultado esperado:* Entonces la conversación histórica sigue guardada y visible.

---

### HU0030 — Necesito [crear, reprogramar o cancelar citas en el calendario integrado]
- **Finalidad:** Para [organizar los turnos de atención y evitar cruces de horarios]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0005 - Gestión de Pacientes, Historial, Comunicación y Agenda` | **Prioridad:** `Alta`
- **Módulo Funcional:** Agenda y Citas
- **Pantallas Figma (EXPORTACIONES):** O-018 · Agenda del odontólogo
- **Node IDs Verificados:** `1984:83492 (Confirmada)`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/appointments`
- **Servicios Backend Involucrados:** `dentiscan-gateway, scheduling_service`
- **Tablas PostgreSQL:** `scheduling_schema.appointments`
- **Historias de las que Depende:** `HU0002, HU0026, HU0063`
- **Estado Actual:** `Planificada para Checkpoint 08`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de detección de solapamiento horario y estados

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Nueva cita):**
   - *Contexto:* Dado que el odontólogo selecciona un paciente, motivo, fecha y hora disponible
   - *Evento:* Cuando confirma
   - *Resultado esperado:* Entonces la cita se registra y aparece en la agenda.
1. **CA2 (Disponibilidad):**
   - *Contexto:* Dado que el odontólogo consulta una fecha
   - *Evento:* Cuando se carga el calendario
   - *Resultado esperado:* Entonces los horarios ocupados y disponibles se diferencian visualmente dentro del horario de atención de la clínica.
1. **CA3 (Conflicto):**
   - *Contexto:* Dado que existe una cita en el mismo horario
   - *Evento:* Cuando intenta crear otra
   - *Resultado esperado:* Entonces el sistema bloquea el cruce y solicita seleccionar otro horario.
1. **CA4 (Reprogramación o cancelación):**
   - *Contexto:* Dado que una cita existente debe cambiar
   - *Evento:* Cuando el odontólogo la reprograma o cancela
   - *Resultado esperado:* Entonces el calendario y el estado de la cita se actualizan.

---

### HU0031 — Necesito [actualizar los precios de mis procedimientos clínicos]
- **Finalidad:** Para [que la cotización de los planes de tratamiento refleje mis tarifas actuales]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0005 - Gestión de Pacientes, Historial, Comunicación y Agenda` | **Prioridad:** `Media`
- **Módulo Funcional:** Catálogo y Precios
- **Pantallas Figma (EXPORTACIONES):** O-040 (Serie Catálogo de Tarifas y Procedimientos)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/procedures/pricing`
- **Servicios Backend Involucrados:** `dentiscan-gateway, clinic_service`
- **Tablas PostgreSQL:** `clinic_schema.clinic_procedures`
- **Historias de las que Depende:** `HU0002`
- **Estado Actual:** `Planificada para Checkpoint 06`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de alta y actualización de precios por clínica

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Actualización exitosa):**
   - *Contexto:* Dado que el precio de una resina subió
   - *Evento:* Cuando el odontólogo edita el valor en "Ajustes"
   - *Resultado esperado:* Entonces el nuevo precio se guarda para futuros presupuestos.
1. **CA2 (Retroactividad evitada):**
   - *Contexto:* Dado que actualizó un precio
   - *Evento:* Cuando revisa presupuestos ya generados el mes pasado
   - *Resultado esperado:* Entonces los precios históricos no se alteran, respetando el monto original acordado.
1. **CA3 (Adición de procedimiento):**
   - *Contexto:* Dado que ofrece un nuevo servicio
   - *Evento:* Cuando presiona "Agregar Tratamiento"
   - *Resultado esperado:* Entonces puede crear un nuevo ítem con su costo en el catálogo.
1. **CA4 (Borrado de ítem):**
   - *Contexto:* Dado que ya no ofrece un servicio
   - *Evento:* Cuando presiona eliminar
   - *Resultado esperado:* Entonces este desaparece de las opciones desplegables al armar el plan.

---

### HU0034 — Necesito [visualizar un indicador de días disponibles de mi plan de suscripción]
- **Finalidad:** Para [evitar bloqueos o restricciones]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0006 - Pagos, Presupuestos y Suscripción` | **Prioridad:** `Baja`
- **Módulo Funcional:** Suscripciones y Plan Profesional
- **Pantallas Figma (EXPORTACIONES):** O-005 (Indicador TRIAL en Dashboard)
- **Node IDs Verificados:** `1984:49495 (Confirmada)`
- **Condición de Pantalla:** Componente en Dashboard O-005
- **Rutas e Interacciones:** `/subscription/status`
- **Servicios Backend Involucrados:** `dentiscan-gateway, subscription_service`
- **Tablas PostgreSQL:** `subscription_schema.subscriptions`
- **Historias de las que Depende:** `HU0002`
- **Estado Actual:** `Planificada para Checkpoint 11`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de cálculo de días restantes del plan TRIAL de 6 meses

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Conteo regresivo normal):**
   - *Contexto:* Dado que es el mes 2 de prueba
   - *Evento:* Cuando entra a ajustes
   - *Resultado esperado:* Entonces ve un banner verde indicando que le quedan 4 meses gratuitos.
1. **CA2 (Alerta de vencimiento):**
   - *Contexto:* Dado que le quedan 3 días de prueba
   - *Evento:* Cuando abre la app
   - *Resultado esperado:* Entonces el banner se torna rojo y le sugiere revisar los planes de suscripción.
1. **CA3 (Ocultamiento post-pago):**
   - *Contexto:* Dado que el odontólogo ya pagó su suscripción
   - *Evento:* Cuando entra al dashboard
   - *Resultado esperado:* Entonces el banner de días de prueba gratuitos desaparece definitivamente.
1. **CA4 (Lógica de BD):**
   - *Contexto:* Dado que pasan los días
   - *Evento:* Cuando el cronjob nocturno se ejecuta
   - *Resultado esperado:* Entonces el cálculo de días restantes se actualiza sincronizado con la fecha del servidor.

---

### HU0035 — Necesito [evaluar los planes mensuales de suscripción]
- **Finalidad:** Para [contratar un plan que se adapte a mis necesidades]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0006 - Pagos, Presupuestos y Suscripción` | **Prioridad:** `Alta`
- **Módulo Funcional:** Suscripciones y Plan Profesional
- **Pantallas Figma (EXPORTACIONES):** O-084 · Planes mensuales
- **Node IDs Verificados:** `1984:84329 (Confirmada)`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/subscription/plans`
- **Servicios Backend Involucrados:** `dentiscan-gateway, subscription_service`
- **Tablas PostgreSQL:** `subscription_schema.plans`
- **Historias de las que Depende:** `HU0002`
- **Estado Actual:** `Planificada para Checkpoint 11`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de catálogo de planes básico, pro y enterprise

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Comparativa visual):**
   - *Contexto:* Dado que entra a la sección "Planes"
   - *Evento:* Cuando la pantalla carga
   - *Resultado esperado:* Entonces ve una tabla comparativa con los precios y beneficios de cada nivel de suscripción.
1. **CA2 (Selección de plan):**
   - *Contexto:* Dado que elige el plan "Premium"
   - *Evento:* Cuando presiona "Seleccionar"
   - *Resultado esperado:* Entonces la app guarda su elección y lo redirige a la pasarela de pagos.
1. **CA3 (Cambio de opinión):**
   - *Contexto:* Dado que está en la pasarela
   - *Evento:* Cuando presiona atrás
   - *Resultado esperado:* Entonces puede volver a la lista y seleccionar un plan diferente sin problemas.
1. **CA4 (Planes bloqueados):**
   - *Contexto:* Dado que no hay conexión a internet para cargar los precios
   - *Evento:* Cuando entra a la vista
   - *Resultado esperado:* Entonces ve una pantalla de error pidiendo que recargue la página.

---

### HU0036 — Necesito [realizar el pago de mi suscripcion]
- **Finalidad:** Para [acitvar los beneficios del plan]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0006 - Pagos, Presupuestos y Suscripción` | **Prioridad:** `Alta`
- **Módulo Funcional:** Suscripciones y Plan Profesional
- **Pantallas Figma (EXPORTACIONES):** O-085 (Serie Pasarela de Pago de Suscripción)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/subscription/checkout`
- **Servicios Backend Involucrados:** `dentiscan-gateway, subscription_service`
- **Tablas PostgreSQL:** `subscription_schema.subscription_payments`
- **Historias de las que Depende:** `HU0035`
- **Estado Actual:** `Planificada para Checkpoint 11`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de procesamiento seguro de pago y renovación

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Transacción aprobada):**
   - *Contexto:* Dado que ingresa los datos de su tarjeta
   - *Evento:* Cuando procesa el pago
   - *Resultado esperado:* Entonces su suscripción se activa por 30 días y se habilitan todas sus herramientas de IA.
1. **CA2 (Fallo bancario):**
   - *Contexto:* Dado que el banco rechaza la transacción
   - *Evento:* Cuando procesa
   - *Resultado esperado:* Entonces la app le muestra un mensaje de error pidiendo intentar con otra tarjeta y no renueva el plan.
1. **CA3 (Renovación de fecha):**
   - *Contexto:* Dado que el pago fue exitoso
   - *Evento:* Cuando la BD se actualiza
   - *Resultado esperado:* Entonces la nueva fecha de caducidad se programa exactamente a 1 mes a partir del día de pago.
1. **CA4 (Tokenización segura):**
   - *Contexto:* Dado que ingresa sus datos financieros
   - *Evento:* Cuando la app los lee
   - *Resultado esperado:* Entonces estos datos viajan encriptados hacia la pasarela (Stripe/Niubiz) sin guardarse en los servidores de la tesis.

---

### HU0037 — Necesito [que la aplicación me envíe un comprobante de pago electrónico]
- **Finalidad:** Para [justificar mis gastos profesionales]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0006 - Pagos, Presupuestos y Suscripción` | **Prioridad:** `Media`
- **Módulo Funcional:** Suscripciones y Plan Profesional
- **Pantallas Figma (EXPORTACIONES):** O-086 (Serie Comprobante Electrónico)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/subscription/receipts/:id`
- **Servicios Backend Involucrados:** `dentiscan-gateway, subscription_service`
- **Tablas PostgreSQL:** `subscription_schema.subscription_invoices`
- **Historias de las que Depende:** `HU0036`
- **Estado Actual:** `Planificada para Checkpoint 11`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de emisión de recibo electrónico con IGV y fecha

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Generación exitosa):**
   - *Contexto:* Dado que el pago de la suscripción se aprobó
   - *Evento:* Cuando el sistema detecta el cobro
   - *Resultado esperado:* Entonces genera automáticamente un archivo PDF del comprobante/recibo.
1. **CA2 (Envío por correo):**
   - *Contexto:* Dado que el comprobante existe
   - *Evento:* Cuando termina la generación
   - *Resultado esperado:* Entonces se envía al email del odontólogo registrado.
1. **CA3 (Historial de recibos):**
   - *Contexto:* Dado que el odontólogo quiere ver pagos antiguos
   - *Evento:* Cuando entra a su configuración financiera
   - *Resultado esperado:* Entonces puede descargar todos sus recibos de meses anteriores.
1. **CA4 (Fallo de envío):**
   - *Contexto:* Dado que el servidor de correo se cae
   - *Evento:* Cuando el pago se procesa
   - *Resultado esperado:* Entonces el recibo queda guardado en la app para ser descargado manualmente y no se pierde.

---

### HU0038 — Necesito [mantener el acceso a mis expedientes en modo lectura cuando mi suscripción caduca]
- **Finalidad:** Para [no perder información mientras regularizo mi pago]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0006 - Pagos, Presupuestos y Suscripción` | **Prioridad:** `Alta`
- **Módulo Funcional:** Suscripciones y Plan Profesional
- **Pantallas Figma (EXPORTACIONES):** O-087 (Serie Modo Lectura por Suscripción Vencida)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Restricción transversal
- **Rutas e Interacciones:** `/dashboard (banner read-only)`
- **Servicios Backend Involucrados:** `dentiscan-gateway, subscription_service`
- **Tablas PostgreSQL:** `subscription_schema.subscriptions`
- **Historias de las que Depende:** `HU0034`
- **Estado Actual:** `Planificada para Checkpoint 11`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de restricción de mutaciones (POST/PUT) permitiendo sólo GET

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Bloqueo de IA):**
   - *Contexto:* Dado que la fecha de suscripción expiró
   - *Evento:* Cuando el odontólogo intenta presionar "Analizar con IA"
   - *Resultado esperado:* Entonces el botón está deshabilitado (Error 403) y le pide suscribirse.
1. **CA2 (Acceso de lectura):**
   - *Contexto:* Dado que su cuenta venció
   - *Evento:* Cuando entra al perfil de un paciente que atendió el mes pasado
   - *Resultado esperado:* Entonces puede leer todo el historial clínico y descargar los PDFs antiguos sin problemas.
1. **CA3 (Bloqueo de agenda):**
   - *Contexto:* Dado que su cuenta venció
   - *Evento:* Cuando intenta guardar una nueva cita en el calendario
   - *Resultado esperado:* Entonces la app le bloquea la acción indicando modo lectura.
1. **CA4 (Reactivación inmediata):**
   - *Contexto:* Dado que la cuenta estaba bloqueada
   - *Evento:* Cuando el odontólogo realiza el pago (US-36)
   - *Resultado esperado:* Entonces el sistema le levanta el modo lectura instantáneamente sin necesidad de reiniciar la aplicación.

---

### HU0039 — Necesito [generar un código o QR de vinculación]
- **Finalidad:** Para [un paciente para permitir que el paciente cree su cuenta asociada a mi clínica]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0005 - Gestión de Pacientes, Historial, Comunicación y Agenda` | **Prioridad:** `Alta`
- **Módulo Funcional:** Directorio e Invitaciones
- **Pantallas Figma (EXPORTACIONES):** O-016 (Directorio - Modalidad A), O-090 (Invitar Paciente - Modalidad B)
- **Node IDs Verificados:** `1984:64502 (O-016 Confirmada), 1984:52978 (O-090 Confirmada)`
- **Condición de Pantalla:** Nuevas pantallas y componentes
- **Rutas e Interacciones:** `/patients, /clinic/invite-modal`
- **Servicios Backend Involucrados:** `dentiscan-gateway, dentiscan-clinic`
- **Tablas PostgreSQL:** `clinic_schema.clinic_invitations`
- **Historias de las que Depende:** `HU0002`
- **Estado Actual:** `Pendiente (Próximo Bloque - Checkpoint 02)`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de generación de código compartido (20 usos) e individual (1 uso, 48h)

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Generación):**
   - *Contexto:* Dado que el odontólogo está en la gestión de pacientes
   - *Evento:* Cuando solicita un nuevo código de vinculación
   - *Resultado esperado:* Entonces el sistema genera un código único y opcionalmente un QR asociado a su clínica.
1. **CA2 (Vigencia):**
   - *Contexto:* Dado que el código fue generado
   - *Evento:* Cuando se consulta su estado
   - *Resultado esperado:* Entonces el sistema muestra si está disponible, usado o vencido según la política configurada.
1. **CA3 (Uso único):**
   - *Contexto:* Dado que un paciente completa su registro con el código
   - *Evento:* Cuando finaliza la vinculación
   - *Resultado esperado:* Entonces el código no puede asociarse a una segunda cuenta.
1. **CA4 (Trazabilidad):**
   - *Contexto:* Dado que el código fue utilizado
   - *Evento:* Cuando el odontólogo revisa su directorio
   - *Resultado esperado:* Entonces el nuevo paciente aparece vinculado a la clínica.

---

### HU0041 — Necesito [cerrar mi sesión de forma segura]
- **Finalidad:** Para [evitar que otra persona acceda a mi información desde el dispositivo]
- **Rol:** `Usuario` | **Épica:** `EPICA0001 - Autenticación, Seguridad y Privacidad` | **Prioridad:** `Alta`
- **Módulo Funcional:** Autenticación y Sesiones
- **Pantallas Figma (EXPORTACIONES):** O-005 · Panel clínico (Header), O-001 (Retorno a Login)
- **Node IDs Verificados:** `1984:49495 (O-005 Var 1), 1984:82357 (O-005 Var 2), 1984:54726 (O-001)`
- **Condición de Pantalla:** Reutilizada
- **Rutas e Interacciones:** `/dashboard -> /`
- **Servicios Backend Involucrados:** `dentiscan-gateway, dentiscan-identity`
- **Tablas PostgreSQL:** `identity_schema.users, TokenStorage local`
- **Historias de las que Depende:** `HU0002, HU0004`
- **Estado Actual:** `Implementada y Validada (Checkpoint 01)`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** test_hu0004_hu0041_dentist_auth.py (6/6 PASS), hu0004_hu0041_dentist_auth_test.dart (5/5 PASS)

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Cierre exitoso):**
   - *Contexto:* Dado que el usuario tiene una sesión activa
   - *Evento:* Cuando selecciona Cerrar sesión
   - *Resultado esperado:* Entonces se invalidan sus credenciales de sesión locales y vuelve al login.
1. **CA2 (Protección de datos):**
   - *Contexto:* Dado que la sesión se cerró
   - *Evento:* Cuando otra persona abre la aplicación
   - *Resultado esperado:* Entonces no puede acceder a información clínica sin autenticarse.
1. **CA3 (Remember Me):**
   - *Contexto:* Dado que el usuario había activado Recordarme
   - *Evento:* Cuando cierra sesión explícitamente
   - *Resultado esperado:* Entonces la aplicación conserva solo la información permitida y no mantiene una sesión activa.
1. **CA4 (Sesión expirada):**
   - *Contexto:* Dado que el token ya expiró
   - *Evento:* Cuando la app detecta la condición
   - *Resultado esperado:* Entonces redirige al login sin mostrar información protegida.

---

### HU0044 — Necesito [asociar una radiografía panorámica a un paciente y cambiar la asociación antes del análisis]
- **Finalidad:** Para [mantener correctamente organizado el historial radiográfico de cada paciente]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0003 - Detección y Clasificación Radiográfica Asistida por IA` | **Prioridad:** `Alta`
- **Módulo Funcional:** Radiografías Panorámicas
- **Pantallas Figma (EXPORTACIONES):** O-030 (Serie Asociación de Radiografía a Paciente)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Reutilizada en flujo de subida
- **Rutas e Interacciones:** `/patients/:id/radiographs/assign`
- **Servicios Backend Involucrados:** `dentiscan-gateway, imaging_service`
- **Tablas PostgreSQL:** `imaging_schema.radiographs`
- **Historias de las que Depende:** `HU0014`
- **Estado Actual:** `Planificada para Checkpoint 05`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de integridad referencial vinculando radiografía con paciente

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Paciente preseleccionado):**
   - *Contexto:* Dado que el odontólogo inició la carga desde el perfil de un paciente
   - *Evento:* Cuando abre el módulo de radiografía
   - *Resultado esperado:* Entonces el paciente aparece asociado automáticamente.
1. **CA2 (Cambio de paciente):**
   - *Contexto:* Dado que existe un paciente asociado
   - *Evento:* Cuando el odontólogo selecciona Cambiar paciente
   - *Resultado esperado:* Entonces puede buscar y seleccionar otro antes de analizar.
1. **CA3 (Sin selección):**
   - *Contexto:* Dado que la carga se inicia sin paciente
   - *Evento:* Cuando el odontólogo continúa
   - *Resultado esperado:* Entonces el sistema exige seleccionar un paciente o un código de caso antes de guardar el análisis.
1. **CA4 (Persistencia):**
   - *Contexto:* Dado que la radiografía fue analizada y guardada
   - *Evento:* Cuando se consulta el historial
   - *Resultado esperado:* Entonces aparece únicamente en el perfil del paciente asociado.

---

### HU0045 — Necesito [editar un hallazgo generado por la IA]
- **Finalidad:** Para [corregir su pieza dental, localización o severidad antes de validarlo]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0004 - Validación Clínica, Odontograma y Plan de Tratamiento` | **Prioridad:** `Alta`
- **Módulo Funcional:** Validación Clínica Humana
- **Pantallas Figma (EXPORTACIONES):** Serie Edición de Hallazgos
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Reutilizada
- **Rutas e Interacciones:** `/radiographs/:id/validate/edit`
- **Servicios Backend Involucrados:** `dentiscan-gateway, clinical_service`
- **Tablas PostgreSQL:** `clinical_schema.validated_findings`
- **Historias de las que Depende:** `HU0020`
- **Estado Actual:** `Bloqueada por Entrenamiento de Modelos (Checkpoint 12)`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de edición de severidad y región

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Edición):**
   - *Contexto:* Dado que existe un hallazgo de IA
   - *Evento:* Cuando el odontólogo pulsa Editar
   - *Resultado esperado:* Entonces puede modificar pieza dental, severidad o anotación clínica según los campos habilitados.
1. **CA2 (Validación de datos):**
   - *Contexto:* Dado que el odontólogo cambia la severidad
   - *Evento:* Cuando intenta guardar
   - *Resultado esperado:* Entonces el sistema exige un valor permitido y la pieza correspondiente.
1. **CA3 (Trazabilidad):**
   - *Contexto:* Dado que se guarda la edición
   - *Evento:* Cuando se revisa el caso
   - *Resultado esperado:* Entonces se conserva la predicción original y la versión modificada por el odontólogo.
1. **CA4 (Visualización):**
   - *Contexto:* Dado que la edición fue guardada
   - *Evento:* Cuando vuelve al visor
   - *Resultado esperado:* Entonces la radiografía y la lista de hallazgos reflejan la modificación.

---

### HU0046 — Necesito [visualizar un odontograma completo y seleccionar una o varias piezas dentales]
- **Finalidad:** Para [asociar correctamente hallazgos y tratamientos a la dentición del paciente]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0004 - Validación Clínica, Odontograma y Plan de Tratamiento` | **Prioridad:** `Alta`
- **Módulo Funcional:** Odontograma y Procedimientos
- **Pantallas Figma (EXPORTACIONES):** O-041 (Serie Odontograma Interactivo Completo)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/patients/:id/odontogram`
- **Servicios Backend Involucrados:** `dentiscan-gateway, clinical_service`
- **Tablas PostgreSQL:** `clinical_schema.odontograms`
- **Historias de las que Depende:** `HU0026, HU0031`
- **Estado Actual:** `Planificada para Checkpoint 06`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de selección de piezas y caras dentales

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Odontograma completo):**
   - *Contexto:* Dado que el odontólogo abre el selector dental
   - *Evento:* Cuando se carga el odontograma
   - *Resultado esperado:* Entonces se muestran todas las piezas permanentes disponibles para selección.
1. **CA2 (Selección):**
   - *Contexto:* Dado que el odontograma está visible
   - *Evento:* Cuando selecciona una pieza
   - *Resultado esperado:* Entonces ésta queda resaltada y disponible para asociarla al hallazgo o tratamiento.
1. **CA3 (Múltiples piezas):**
   - *Contexto:* Dado que un tratamiento aplica a varias piezas
   - *Evento:* Cuando el flujo lo permite
   - *Resultado esperado:* Entonces el odontólogo puede seleccionar más de una antes de confirmar.
1. **CA4 (Sin pieza):**
   - *Contexto:* Dado que el procedimiento requiere una pieza dental
   - *Evento:* Cuando intenta guardar sin seleccionarla
   - *Resultado esperado:* Entonces el sistema informa el dato faltante.

---

### HU0047 — Necesito [descargar un reporte del análisis radiográfico validado]
- **Finalidad:** Para [conservar una evidencia de las predicciones de IA y mis modificaciones clínicas]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0004 - Validación Clínica, Odontograma y Plan de Tratamiento` | **Prioridad:** `Alta`
- **Módulo Funcional:** Reportes Clínicos
- **Pantallas Figma (EXPORTACIONES):** O-051 (Serie Descarga de Reporte Radiográfico)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/patients/:id/reports/radiograph/:rad_id`
- **Servicios Backend Involucrados:** `dentiscan-gateway, report_service`
- **Tablas PostgreSQL:** `report_schema.generated_reports`
- **Historias de las que Depende:** `HU0022, HU0027`
- **Estado Actual:** `Planificada para Checkpoint 07`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de compilación de imagen con tabla de hallazgos

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Generación):**
   - *Contexto:* Dado que el análisis fue validado
   - *Evento:* Cuando el odontólogo solicita el reporte
   - *Resultado esperado:* Entonces el sistema genera un documento con radiografía, hallazgos, severidad, confianza y cambios clínicos.
1. **CA2 (Versionado):**
   - *Contexto:* Dado que existen modificaciones posteriores
   - *Evento:* Cuando se genera un nuevo reporte
   - *Resultado esperado:* Entonces se registra fecha y versión del documento.
1. **CA3 (Descarga):**
   - *Contexto:* Dado que el reporte está disponible
   - *Evento:* Cuando el odontólogo pulsa Descargar
   - *Resultado esperado:* Entonces puede almacenarlo en el dispositivo.
1. **CA4 (Privacidad):**
   - *Contexto:* Dado que el reporte contiene información clínica
   - *Evento:* Cuando se genera o comparte
   - *Resultado esperado:* Entonces se respetan los permisos y reglas de protección de datos del sistema.

---

### HU0048 — Necesito [enviar el plan de tratamiento y presupuesto al paciente mediante el chat]
- **Finalidad:** Para [solicitar su revisión y aprobación dentro del mismo flujo de atención]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0004 - Validación Clínica, Odontograma y Plan de Tratamiento` | **Prioridad:** `Alta`
- **Módulo Funcional:** Presupuestos y Costos
- **Pantallas Figma (EXPORTACIONES):** O-050 (Serie Envío de Presupuesto al Paciente)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Reutilizada
- **Rutas e Interacciones:** `/patients/:id/budget/send`
- **Servicios Backend Involucrados:** `dentiscan-gateway, clinical_service, communication_service`
- **Tablas PostgreSQL:** `clinical_schema.treatment_budgets`
- **Historias de las que Depende:** `HU0024`
- **Estado Actual:** `Planificada para Checkpoint 07`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de envío formal de presupuesto al paciente

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Envío):**
   - *Contexto:* Dado que existe un plan con presupuesto
   - *Evento:* Cuando el odontólogo selecciona Enviar al paciente
   - *Resultado esperado:* Entonces el plan aparece como mensaje estructurado en el chat.
1. **CA2 (Contenido):**
   - *Contexto:* Dado que el paciente abre el mensaje
   - *Evento:* Cuando revisa el plan
   - *Resultado esperado:* Entonces puede ver procedimientos, piezas, precios y total vigente.
1. **CA3 (PDF):**
   - *Contexto:* Dado que existe un PDF asociado al plan
   - *Evento:* Cuando el odontólogo lo envía
   - *Resultado esperado:* Entonces el paciente puede abrirlo o descargarlo desde el chat.
1. **CA4 (Actualización):**
   - *Contexto:* Dado que el odontólogo modifica el presupuesto
   - *Evento:* Cuando envía una nueva versión
   - *Resultado esperado:* Entonces el chat diferencia la versión vigente de las anteriores.

---

### HU0050 — Necesito [visualizar un panel principal con pacientes clasificados por prioridad, gravedad y estado del plan]
- **Finalidad:** Para [identificar rápidamente los casos que requieren atención]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0005 - Gestión de Pacientes, Historial, Comunicación y Agenda` | **Prioridad:** `Alta`
- **Módulo Funcional:** Dashboard e Indicadores
- **Pantallas Figma (EXPORTACIONES):** O-005 · Panel clínico (Variante de casos y alertas)
- **Node IDs Verificados:** `1984:49495 (Var 1 Confirmada), 1984:82357 (Var 2 Confirmada)`
- **Condición de Pantalla:** Reutilizada y ampliada
- **Rutas e Interacciones:** `/dashboard`
- **Servicios Backend Involucrados:** `dentiscan-gateway, dentiscan-clinic`
- **Tablas PostgreSQL:** `clinic_schema.clinic_patients, clinical_schema.evaluations`
- **Historias de las que Depende:** `HU0002, HU0026`
- **Estado Actual:** `Planificada para Checkpoint 03`
- **Dependencia de IA:** `Parcial (separando alertas visuales de inferencia real)`
- **Estrategia de Pruebas:** Widget tests de clasificación visual de pacientes en dashboard

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Resumen clínico):**
   - *Contexto:* Dado que el odontólogo inicia sesión
   - *Evento:* Cuando abre Inicio
   - *Resultado esperado:* Entonces visualiza los pacientes relevantes con prioridad, gravedad y estado del plan.
1. **CA2 (Ordenamiento):**
   - *Contexto:* Dado que existen casos con diferentes prioridades
   - *Evento:* Cuando se carga el dashboard
   - *Resultado esperado:* Entonces los casos críticos o de alta prioridad pueden mostrarse primero.
1. **CA3 (Acceso rápido):**
   - *Contexto:* Dado que el odontólogo selecciona un paciente del dashboard
   - *Evento:* Cuando pulsa su registro
   - *Resultado esperado:* Entonces accede a su perfil clínico.
1. **CA4 (Sin casos):**
   - *Contexto:* Dado que no existen pacientes que cumplan el filtro activo
   - *Evento:* Cuando se carga el panel
   - *Resultado esperado:* Entonces se muestra un estado vacío y la opción de limpiar filtros.

---

### HU0051 — Necesito [filtrar pacientes por prioridad, gravedad, estado del tratamiento, periodo de atención y estado de cuenta]
- **Finalidad:** Para [organizar eficientemente la lista de pacientes según mis necesidades clínicas]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0005 - Gestión de Pacientes, Historial, Comunicación y Agenda` | **Prioridad:** `Media`
- **Módulo Funcional:** Dashboard e Indicadores
- **Pantallas Figma (EXPORTACIONES):** O-017 · Filtros de Pacientes
- **Node IDs Verificados:** `1984:64815 (Confirmada)`
- **Condición de Pantalla:** Nueva pantalla modal
- **Rutas e Interacciones:** `/patients/filters`
- **Servicios Backend Involucrados:** `dentiscan-gateway, dentiscan-clinic`
- **Tablas PostgreSQL:** `clinic_schema.clinic_patients`
- **Historias de las que Depende:** `HU0026, HU0050`
- **Estado Actual:** `Planificada para Checkpoint 03`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de filtrado por gravedad, prioridad y estado de atención

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Filtro combinado):**
   - *Contexto:* Dado que el odontólogo está en el directorio
   - *Evento:* Cuando selecciona prioridad, gravedad y estado del plan
   - *Resultado esperado:* Entonces la lista muestra solo los pacientes que cumplen la combinación.
1. **CA2 (Periodo):**
   - *Contexto:* Dado que selecciona un rango de atención
   - *Evento:* Cuando aplica el filtro
   - *Resultado esperado:* Entonces se consideran los pacientes con actividad dentro del periodo elegido.
1. **CA3 (Estado de cuenta):**
   - *Contexto:* Dado que selecciona deuda pendiente o pago al día
   - *Evento:* Cuando aplica el filtro
   - *Resultado esperado:* Entonces la lista se ajusta al estado financiero seleccionado.
1. **CA4 (Restablecer):**
   - *Contexto:* Dado que existen varios filtros activos
   - *Evento:* Cuando selecciona Limpiar filtros
   - *Resultado esperado:* Entonces se restaura la lista completa.

---

### HU0052 — Necesito [consultar el perfil clínico completo de un paciente]
- **Finalidad:** Para [visualizar en un solo lugar su estado, balance, próxima visita, historial y acciones disponibles]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0005 - Gestión de Pacientes, Historial, Comunicación y Agenda` | **Prioridad:** `Alta`
- **Módulo Funcional:** Perfil del Paciente e Historial
- **Pantallas Figma (EXPORTACIONES):** O-020 (Serie Perfil Clínico del Paciente)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/patients/:id`
- **Servicios Backend Involucrados:** `dentiscan-gateway, dentiscan-identity, dentiscan-clinic`
- **Tablas PostgreSQL:** `identity_schema.patient_profiles, clinical_schema.patient_medical_records`
- **Historias de las que Depende:** `HU0026`
- **Estado Actual:** `Planificada para Checkpoint 04`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de consulta de expediente clínico completo del paciente

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Datos principales):**
   - *Contexto:* Dado que el odontólogo abre un paciente
   - *Evento:* Cuando carga el perfil
   - *Resultado esperado:* Entonces visualiza nombre, identificador, estado de tratamiento, balance y próxima visita.
1. **CA2 (Acciones):**
   - *Contexto:* Dado que está en el perfil
   - *Evento:* Cuando revisa las acciones disponibles
   - *Resultado esperado:* Entonces puede acceder al chat, orden clínica, nueva cita, historial y evolución 3D según corresponda.
1. **CA3 (Resumen clínico):**
   - *Contexto:* Dado que existen registros anteriores
   - *Evento:* Cuando se muestra el perfil
   - *Resultado esperado:* Entonces se visualizan los eventos recientes y un acceso a Ver todo.
1. **CA4 (Permisos):**
   - *Contexto:* Dado que el usuario no está autorizado para ese paciente
   - *Evento:* Cuando intenta acceder al perfil
   - *Resultado esperado:* Entonces el sistema bloquea la información clínica.

---

### HU0053 — Necesito [consultar una línea de tiempo con los eventos clínicos y administrativos del paciente]
- **Finalidad:** Para [revisar cronológicamente evaluaciones, órdenes, radiografías, planes y pagos]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0005 - Gestión de Pacientes, Historial, Comunicación y Agenda` | **Prioridad:** `Alta`
- **Módulo Funcional:** Perfil del Paciente e Historial
- **Pantallas Figma (EXPORTACIONES):** O-021 (Serie Línea de Tiempo de Eventos Clínicos)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/patients/:id/timeline`
- **Servicios Backend Involucrados:** `dentiscan-gateway, clinical_service`
- **Tablas PostgreSQL:** `clinical_schema.clinical_events`
- **Historias de las que Depende:** `HU0052`
- **Estado Actual:** `Planificada para Checkpoint 04`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de ordenamiento cronológico de eventos clínicos

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Cronología):**
   - *Contexto:* Dado que el paciente posee registros
   - *Evento:* Cuando el odontólogo abre Ver historial
   - *Resultado esperado:* Entonces se muestran los eventos ordenados por fecha.
1. **CA2 (Tipos de evento):**
   - *Contexto:* Dado que existen distintos registros
   - *Evento:* Cuando se carga la línea de tiempo
   - *Resultado esperado:* Entonces pueden aparecer evaluación preliminar, orden clínica, radiografía, plan de tratamiento, presupuesto y pagos.
1. **CA3 (Detalle):**
   - *Contexto:* Dado que el odontólogo selecciona un evento
   - *Evento:* Cuando abre su detalle
   - *Resultado esperado:* Entonces navega al registro correspondiente sin perder el contexto del paciente.
1. **CA4 (Trazabilidad):**
   - *Contexto:* Dado que se agrega un nuevo evento clínico o administrativo
   - *Evento:* Cuando se guarda
   - *Resultado esperado:* Entonces se incorpora automáticamente a la línea de tiempo.

---

### HU0054 — Necesito [enviar una orden clínica al paciente con el servicio requerido y su costo]
- **Finalidad:** Para [solicitar formalmente una evaluación o radiografía necesaria para continuar la atención]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0005 - Gestión de Pacientes, Historial, Comunicación y Agenda` | **Prioridad:** `Alta`
- **Módulo Funcional:** Comunicación y Órdenes Clínicas
- **Pantallas Figma (EXPORTACIONES):** O-071 (Serie Emisión de Orden Clínica al Chat)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla modal
- **Rutas e Interacciones:** `/chat/:patient_id/orders/new`
- **Servicios Backend Involucrados:** `dentiscan-gateway, clinical_service, communication_service`
- **Tablas PostgreSQL:** `clinical_schema.clinical_orders`
- **Historias de las que Depende:** `HU0028, HU0031`
- **Estado Actual:** `Planificada para Checkpoint 09`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de emisión de orden clínica formal con concepto y monto

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Creación):**
   - *Contexto:* Dado que el odontólogo necesita una evaluación o radiografía
   - *Evento:* Cuando crea la orden
   - *Resultado esperado:* Entonces especifica el concepto y el monto correspondiente.
1. **CA2 (Envío):**
   - *Contexto:* Dado que la orden está completa
   - *Evento:* Cuando la envía
   - *Resultado esperado:* Entonces el paciente la recibe en el chat con opción de revisar, agendar o pagar según el flujo.
1. **CA3 (Estado):**
   - *Contexto:* Dado que el paciente paga o completa la orden
   - *Evento:* Cuando el odontólogo revisa el historial
   - *Resultado esperado:* Entonces se muestra el estado actualizado.
1. **CA4 (Edición previa):**
   - *Contexto:* Dado que la orden aún no fue aceptada o pagada
   - *Evento:* Cuando el odontólogo necesita corregir el monto
   - *Resultado esperado:* Entonces puede actualizarla y reenviar la versión vigente.

---

### HU0056 — Necesito [filtrar mi agenda por tipo de cita, estado y bloque horario]
- **Finalidad:** Para [organizar mi jornada de atención y encontrar rápidamente las citas relevantes]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0005 - Gestión de Pacientes, Historial, Comunicación y Agenda` | **Prioridad:** `Media`
- **Módulo Funcional:** Agenda y Citas
- **Pantallas Figma (EXPORTACIONES):** O-061 (Serie Filtros Avanzados de Agenda)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla modal
- **Rutas e Interacciones:** `/appointments/filter`
- **Servicios Backend Involucrados:** `dentiscan-gateway, scheduling_service`
- **Tablas PostgreSQL:** `scheduling_schema.appointments`
- **Historias de las que Depende:** `HU0030`
- **Estado Actual:** `Planificada para Checkpoint 08`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de filtrado por turno, estado y tipo de consulta

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Tipo de cita):**
   - *Contexto:* Dado que el odontólogo está en Agenda
   - *Evento:* Cuando filtra por tipo de cita
   - *Resultado esperado:* Entonces se muestran únicamente las citas de las categorías seleccionadas.
1. **CA2 (Estado):**
   - *Contexto:* Dado que selecciona confirmada, pendiente, programada o cancelada
   - *Evento:* Cuando aplica el filtro
   - *Resultado esperado:* Entonces la agenda refleja los estados elegidos.
1. **CA3 (Bloque horario):**
   - *Contexto:* Dado que selecciona mañana, tarde o noche
   - *Evento:* Cuando aplica el filtro
   - *Resultado esperado:* Entonces solo se muestran las citas dentro del rango correspondiente.
1. **CA4 (Combinación y limpieza):**
   - *Contexto:* Dado que existen varios filtros activos
   - *Evento:* Cuando los aplica o limpia
   - *Resultado esperado:* Entonces la vista se actualiza sin duplicar ni perder citas.

---

### HU0057 — Necesito [visualizar la representación 3D evolutiva del paciente y el estado de sus piezas dentales]
- **Finalidad:** Para [revisar el progreso de los tratamientos y las alertas registradas]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0005 - Gestión de Pacientes, Historial, Comunicación y Agenda` | **Prioridad:** `Media`
- **Módulo Funcional:** Perfil del Paciente e Historial
- **Pantallas Figma (EXPORTACIONES):** O-022 (Serie Representación Evolutiva Dental)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/patients/:id/dental-evolution`
- **Servicios Backend Involucrados:** `dentiscan-gateway, clinical_service`
- **Tablas PostgreSQL:** `clinical_schema.tooth_states`
- **Historias de las que Depende:** `HU0052`
- **Estado Actual:** `Planificada para Checkpoint 04`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de renderizado esquemático del estado dental evolutivo

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Vista clínica):**
   - *Contexto:* Dado que el odontólogo abre la evolución 3D del paciente
   - *Evento:* Cuando carga el módulo
   - *Resultado esperado:* Entonces visualiza las piezas con estados registrados como saludable, en tratamiento, programado o alerta.
1. **CA2 (Detalle por pieza):**
   - *Contexto:* Dado que selecciona una pieza
   - *Evento:* Cuando abre su detalle
   - *Resultado esperado:* Entonces se muestran los tratamientos y eventos asociados.
1. **CA3 (Información complementaria):**
   - *Contexto:* Dado que existen datos del plan
   - *Evento:* Cuando se muestra la evolución
   - *Resultado esperado:* Entonces puede consultar próxima cita y presupuesto aprobado.
1. **CA4 (Alcance):**
   - *Contexto:* Dado que se presenta la representación 3D
   - *Evento:* Cuando el odontólogo consulta su origen
   - *Resultado esperado:* Entonces la aplicación no la presenta como una reconstrucción diagnóstica automática obtenida únicamente de la panorámica.

---

### HU0058 — Necesito [solicitar un pago y ajustar los tratamientos incluidos antes de enviar el cobro]
- **Finalidad:** Para [adaptar el importe a lo acordado con el paciente]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0006 - Pagos, Presupuestos y Suscripción` | **Prioridad:** `Alta`
- **Módulo Funcional:** Cobros y Pagos Clínicos
- **Pantallas Figma (EXPORTACIONES):** O-075 (Serie Solicitud de Cobro y Ajuste)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/billing/request-payment`
- **Servicios Backend Involucrados:** `dentiscan-gateway, billing_service`
- **Tablas PostgreSQL:** `billing_schema.payment_requests`
- **Historias de las que Depende:** `HU0024, HU0031`
- **Estado Actual:** `Planificada para Checkpoint 10`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de ajuste de importe y generación de cobro

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Selección de cargos):**
   - *Contexto:* Dado que existe un plan del paciente
   - *Evento:* Cuando el odontólogo solicita un pago
   - *Resultado esperado:* Entonces puede seleccionar qué tratamientos incluir en el cobro.
1. **CA2 (Edición):**
   - *Contexto:* Dado que el paciente y odontólogo acordaron cambios
   - *Evento:* Cuando el profesional modifica cantidad, precio o tratamiento antes de enviar
   - *Resultado esperado:* Entonces se recalcula el importe.
1. **CA3 (Nuevo tratamiento):**
   - *Contexto:* Dado que el tratamiento requerido no está en la solicitud
   - *Evento:* Cuando el odontólogo lo añade
   - *Resultado esperado:* Entonces puede indicar pieza, precio y nota antes de incorporarlo.
1. **CA4 (Envío):**
   - *Contexto:* Dado que la solicitud está lista
   - *Evento:* Cuando el odontólogo envía el enlace o solicitud
   - *Resultado esperado:* Entonces el paciente recibe el importe vigente para pagar.

---

### HU0059 — Necesito [consultar el estado financiero de mis pacientes]
- **Finalidad:** Para [identificar pagos realizados, deudas, cuotas pendientes y vencimientos]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0006 - Pagos, Presupuestos y Suscripción` | **Prioridad:** `Alta`
- **Módulo Funcional:** Cobros y Pagos Clínicos
- **Pantallas Figma (EXPORTACIONES):** O-076 (Serie Estado Financiero de Pacientes)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/billing/patients-financial-status`
- **Servicios Backend Involucrados:** `dentiscan-gateway, billing_service`
- **Tablas PostgreSQL:** `billing_schema.patient_ledgers`
- **Historias de las que Depende:** `HU0058`
- **Estado Actual:** `Planificada para Checkpoint 10`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de conciliación de balance (monto pagado, deuda, vencimientos)

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Resumen):**
   - *Contexto:* Dado que el odontólogo abre Pagos
   - *Evento:* Cuando se carga la vista
   - *Resultado esperado:* Entonces visualiza pacientes con monto, estado y progreso de cuotas.
1. **CA2 (Detalle):**
   - *Contexto:* Dado que selecciona un paciente
   - *Evento:* Cuando abre su estado financiero
   - *Resultado esperado:* Entonces observa total pagado, deuda pendiente, plan, cuotas y cobros independientes.
1. **CA3 (Método de pago):**
   - *Contexto:* Dado que existen pagos registrados
   - *Evento:* Cuando consulta el detalle
   - *Resultado esperado:* Entonces puede ver método, fecha y monto de cada operación.
1. **CA4 (Estados):**
   - *Contexto:* Dado que un pago cambia de solicitado a pagado, vencido o cancelado
   - *Evento:* Cuando el sistema recibe la actualización
   - *Resultado esperado:* Entonces la vista financiera refleja el nuevo estado.

---

### HU0061 — Necesito [consultar mis notificaciones dentro de la aplicación]
- **Finalidad:** Para [mantenerme informado sobre mensajes, citas, análisis, planes y pagos relevantes]
- **Rol:** `Usuario` | **Épica:** `EPICA0007 - Perfil, Configuración y Notificaciones` | **Prioridad:** `Media`
- **Módulo Funcional:** Notificaciones de Usuario
- **Pantallas Figma (EXPORTACIONES):** O-008 · Notificaciones
- **Node IDs Verificados:** `1984:82704 (Confirmada)`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/notifications`
- **Servicios Backend Involucrados:** `dentiscan-gateway, notification_service`
- **Tablas PostgreSQL:** `notification_schema.notifications`
- **Historias de las que Depende:** `HU0002, HU0004`
- **Estado Actual:** `Planificada para Checkpoint 09`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de listado, conteo de no leídas y navegación al recurso

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Listado):**
   - *Contexto:* Dado que el usuario abre Notificaciones
   - *Evento:* Cuando se carga el módulo
   - *Resultado esperado:* Entonces visualiza mensajes nuevos, recordatorios de cita, análisis procesados y confirmaciones de pago según corresponda.
1. **CA2 (Lectura):**
   - *Contexto:* Dado que existe una notificación no leída
   - *Evento:* Cuando el usuario la abre
   - *Resultado esperado:* Entonces queda marcada como leída.
1. **CA3 (Navegación):**
   - *Contexto:* Dado que la notificación está asociada a un recurso
   - *Evento:* Cuando el usuario la selecciona
   - *Resultado esperado:* Entonces navega al chat, cita, escaneo, plan o pago correspondiente.
1. **CA4 (Historial):**
   - *Contexto:* Dado que existen notificaciones previas
   - *Evento:* Cuando el usuario consulta el módulo
   - *Resultado esperado:* Entonces puede revisar el historial respetando los límites definidos por el sistema.

---

### HU0062 — Necesito [actualizar mi perfil profesional, especialidad y datos visibles]
- **Finalidad:** Para [mantener correcta la información que consultan mis pacientes]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0007 - Perfil, Configuración y Notificaciones` | **Prioridad:** `Media`
- **Módulo Funcional:** Ajustes y Perfil Profesional
- **Pantallas Figma (EXPORTACIONES):** O-088 (Serie Edición de Perfil Profesional y Especialidad)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/settings/profile`
- **Servicios Backend Involucrados:** `dentiscan-gateway, professional_service`
- **Tablas PostgreSQL:** `professional_schema.professionals`
- **Historias de las que Depende:** `HU0002`
- **Estado Actual:** `Planificada para Checkpoint 11`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de actualización de datos profesionales y persistencia

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Edición):**
   - *Contexto:* Dado que el odontólogo abre Ajustes > Perfil
   - *Evento:* Cuando modifica nombre visible, especialidad o información profesional
   - *Resultado esperado:* Entonces puede guardar los cambios.
1. **CA2 (Validación):**
   - *Contexto:* Dado que un campo obligatorio está vacío o tiene formato inválido
   - *Evento:* Cuando intenta guardar
   - *Resultado esperado:* Entonces el sistema indica qué debe corregir.
1. **CA3 (Persistencia):**
   - *Contexto:* Dado que los cambios se guardaron
   - *Evento:* Cuando vuelve a abrir su perfil
   - *Resultado esperado:* Entonces visualiza la información actualizada.
1. **CA4 (Visibilidad):**
   - *Contexto:* Dado que el paciente consulta datos del profesional
   - *Evento:* Cuando abre el perfil o clínica
   - *Resultado esperado:* Entonces ve únicamente la información definida como visible.

---

### HU0063 — Necesito [administrar la ubicación, dirección y horario de atención de mi clínica]
- **Finalidad:** Para [mostrar a los pacientes información actualizada para acudir a sus citas]
- **Rol:** `Odontólogo` | **Épica:** `EPICA0007 - Perfil, Configuración y Notificaciones` | **Prioridad:** `Alta`
- **Módulo Funcional:** Ajustes y Clínica
- **Pantallas Figma (EXPORTACIONES):** O-029 (Ubicación) y Horarios de Atención
- **Node IDs Verificados:** `1984:55199 (O-029 Confirmada), 1984:55333 (Horarios Confirmada)`
- **Condición de Pantalla:** Reutilizada
- **Rutas e Interacciones:** `/settings/clinic`
- **Servicios Backend Involucrados:** `dentiscan-gateway, clinic_service`
- **Tablas PostgreSQL:** `clinic_schema.clinics, clinic_schema.schedules`
- **Historias de las que Depende:** `HU0002`
- **Estado Actual:** `Planificada para Checkpoint 08`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de actualización de coordenadas, dirección y turnos operativos

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Ubicación):**
   - *Contexto:* Dado que el odontólogo edita su clínica
   - *Evento:* Cuando selecciona una posición en el mapa y guarda
   - *Resultado esperado:* Entonces se almacena la ubicación asociada.
1. **CA2 (Horario):**
   - *Contexto:* Dado que registra horarios de atención
   - *Evento:* Cuando configura días y rangos
   - *Resultado esperado:* Entonces la agenda utiliza dichos horarios para calcular disponibilidad.
1. **CA3 (Vista del paciente):**
   - *Contexto:* Dado que el paciente selecciona Ver clínica
   - *Evento:* Cuando abre el mapa
   - *Resultado esperado:* Entonces visualiza nombre, dirección, horario y ubicación de la clínica.
1. **CA4 (Actualización):**
   - *Contexto:* Dado que la clínica cambia su dirección u horario
   - *Evento:* Cuando el odontólogo actualiza los datos
   - *Resultado esperado:* Entonces la información visible para el paciente refleja la nueva versión.

---

### HU0064 — Necesito [configurar preferencias como notificaciones y tema visual]
- **Finalidad:** Para [adaptar la experiencia de uso de la aplicación a mis necesidades]
- **Rol:** `Usuario` | **Épica:** `EPICA0007 - Perfil, Configuración y Notificaciones` | **Prioridad:** `Baja`
- **Módulo Funcional:** Preferencias de Usuario
- **Pantallas Figma (EXPORTACIONES):** O-089 (Serie Preferencias, Tema Visual y Privacidad)
- **Node IDs Verificados:** `Pendiente de extracción visual en Figma`
- **Condición de Pantalla:** Nueva pantalla
- **Rutas e Interacciones:** `/settings/preferences`
- **Servicios Backend Involucrados:** `dentiscan-gateway, identity_service`
- **Tablas PostgreSQL:** `identity_schema.user_preferences`
- **Historias de las que Depende:** `HU0002, HU0004`
- **Estado Actual:** `Planificada para Checkpoint 11`
- **Dependencia de IA:** `No`
- **Estrategia de Pruebas:** Tests de alternancia de modo oscuro/claro y configuración de alertas

**Cuatro Criterios de Aceptación Originales (Excel Oficial):**
1. **CA1 (Notificaciones):**
   - *Contexto:* Dado que el usuario abre Preferencias
   - *Evento:* Cuando activa o desactiva notificaciones
   - *Resultado esperado:* Entonces la opción queda guardada para su cuenta.
1. **CA2 (Tema visual):**
   - *Contexto:* Dado que el usuario selecciona modo claro u oscuro
   - *Evento:* Cuando confirma
   - *Resultado esperado:* Entonces la interfaz aplica la preferencia de forma persistente.
1. **CA3 (Privacidad):**
   - *Contexto:* Dado que el usuario consulta las opciones de privacidad
   - *Evento:* Cuando abre el protocolo correspondiente
   - *Resultado esperado:* Entonces puede revisar la información disponible sin alterar sus datos clínicos.
1. **CA4 (Restauración):**
   - *Contexto:* Dado que el usuario desea volver a la configuración inicial
   - *Evento:* Cuando restablece preferencias
   - *Resultado esperado:* Entonces la aplicación recupera los valores predeterminados.

---
