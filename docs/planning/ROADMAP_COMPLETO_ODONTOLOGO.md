roadmap_content = """# ROADMAP COMPLETO DE DESARROLLO — FLUJO DEL ODONTÓLOGO (AUDITADO)
**Proyecto:** DentiScan — Plataforma de Teledentistería y Diagnóstico Asistido por IA  
**Aprobación de Prioridad:** Product Owner (24 de Octubre de 2026)  
**Auditoría y Corrección de Trazabilidad:** 24 de Octubre de 2026  
**Documento de Referencia de Pantallas:** [AUDITORIA_NODE_IDS_FIGMA.md](file:///C:/Project/Proyecto_de_tesis_TP1/docs/planning/AUDITORIA_NODE_IDS_FIGMA.md)  
**Objetivo Estratégico:** Construir de manera incremental, modular y verificable todo el flujo profesional del Odontólogo diseñado en la página `EXPORTACIONES` de Figma (`node-id=1984-292`), manteniendo intactas las historias aprobadas (HU0001, HU0002, HU0003) y postergando el flujo exclusivo del paciente.

---

## 1. PRINCIPIOS DE IMPLEMENTACIÓN Y CALIDAD

1. **Precedencia de Productores sobre Consumidores:** Ninguna pantalla consumirá datos simulados o harcodeados; cada entidad (clínica, paciente, cita, procedimiento, radiografía) debe persistirse previamente en PostgreSQL.
2. **Aislamiento Estricto de IA:** Los módulos dependientes de YOLO y EfficientNet no simularán inferencias falsas ni detecciones artificiales. Quedan estrictamente reservados para la fase de integración con modelos reales entrenados.
3. **No Regresión:** Cada nuevo checkpoint incluye la ejecución de la suite completa de pruebas para garantizar que HU0001, HU0002 y HU0003 continúen al 100% operativas.
4. **Verificación en Checkpoints:** El avance de bloque requiere verificación automatizada y autorización expresa del usuario antes de pasar al siguiente.
5. **Veracidad de Trazabilidad:** Solo se consignan Node IDs auténticos auditados directamente. Para pantallas de fases posteriores se declara su estado como pendiente de extracción visual, evitando suposiciones numéricas.

---

## 2. SECUENCIA MAESTRA DE CHECKPOINTS DEL ODONTÓLOGO

### CHECKPOINT 01: Autenticación, Sesiones y Cierre Seguro (COMPLETADO Y VALIDADO)
- **Historias de Usuario:**
  - `HU0002` (Registro del Odontólogo, COP, Clínica, Horarios, TRIAL) — **APROBADA FORMALMENTE (24/10/2026)**.
  - `HU0004` (Inicio de Sesión del Odontólogo: éxito, rol, error de red, persistencia) — **IMPLEMENTADA Y VALIDADA (38/38 Backend, 55/55 Flutter)**.
  - `HU0041` (Cierre Seguro de Sesión: logout, protección, Remember Me, expiración) — **IMPLEMENTADA Y VALIDADA (38/38 Backend, 55/55 Flutter)**.
- **Pantallas Figma (EXPORTACIONES Confirmadas):**
  - `O-001 · Acceso del odontólogo`: Variantes `1984:54726` y `1984:82961`.
  - `O-005 · Panel clínico`: Variantes `1984:49495` y `1984:82357`.
  - `O-015 · Registra tu Clínica`: Variantes `1984:54826` y `1984:54933`.
  - `O-029 · Consultorio Toñodent 1`: `1984:55199`.
  - `O-046 · Validación profesional 1`: `1984:55225`.
  - `O-047 · Datos de la clínica 1`: `1984:55269`.
  - `O-126 · Periodo de prueba 1`: `1984:55322`.
  - `Horarios de Atención · Mobile 1`: `1984:55333`.
- **Estado Técnico:** Implementado en Flutter, backend operativo, tokens en `TokenStorage`, pruebas 100% PASS, APK compilado e instalado en Android.

---

### CHECKPOINT 01-B: Recuperación de Acceso Profesional (OTP)
- **Definición de Alcance Temporal:** Sub-bloque de seguridad para completar la suite de acceso antes de abordar la clínica operativa.
- **Historia de Usuario:**
  - `HU0006` (Recuperación de Acceso mediante Código OTP al Correo).
    - CA1: Solicitud de código OTP introduciendo email registrado.
    - CA2: Validación de OTP numérico de 6 dígitos con expiración de 10 minutos.
    - CA3: Rechazo ante código incorrecto o vencido y control de intentos.
    - CA4: Definición de nueva contraseña con hash Argon2id y redirección a O-001.
- **Pantallas Figma (EXPORTACIONES):**
  - `O-010 / O-011 / O-012` (Serie Recuperación de Contraseña) — *Pendiente de extracción visual de Node IDs*.
- **Persistencia PostgreSQL:** `identity_schema.password_reset_tokens`.

---

### CHECKPOINT 02: Directorio de Pacientes y Gestión de Invitaciones (SIGUIENTE BLOQUE — FASE D)
- **Historias de Usuario:**
  - `HU0039` (Generación de Código y QR de Vinculación con Modalidades A y B).
  - `HU0026` (Directorio Integrado y Búsqueda de Pacientes Vinculados).
  - *(Dependencia futura del Paciente: HU0040 Canje de Invitación por Paciente)*.
- **Reglas de Negocio Clave:**
  - *Modalidad A (Pantalla O-016):* Código compartido permanente para la clínica, hasta 20 usos exitosos (`0/20` a `20/20`), sin caducidad por tiempo. El límite aplica al código compartido, no al total de pacientes de la clínica.
  - *Modalidad B (Pantalla O-090):* Código o QR individual para un solo paciente, un solo uso, caducidad estricta de 48 horas. Posibilidad de generar sucesivas invitaciones individuales.
- **Pantallas Figma (EXPORTACIONES Confirmadas):**
  - `O-016 · Directorio de pacientes`: `1984:64502` (Confirmada).
  - `O-090 · Invitar paciente`: `1984:52978` (Confirmada).
- **Persistencia PostgreSQL:** `clinic_schema.clinic_invitations`, `clinic_schema.clinic_patients`.

---

### CHECKPOINT 03: Dashboard Profesional, Clasificación y Filtros de Pacientes
- **Historias de Usuario:**
  - `HU0050` (Panel Principal con Pacientes Clasificados por Gravedad y Alertas).
    - CA1: Clasificación de pacientes por gravedad y prioridad de atención.
    - CA2: Indicadores visuales de estado y resumen de casos activos en O-005.
    - CA3: Alertas visuales destacadas para pacientes que requieren acción.
    - CA4: Navegación directa desde la tarjeta del paciente a su expediente.
  - `HU0051` (Filtros de Pacientes en Directorio y Dashboard).
    - CA1: Filtrado por nivel de gravedad o urgencia clínica.
    - CA2: Filtrado por estado de atención (pendiente, en tratamiento, alta).
    - CA3: Conteo dinámico de resultados filtrados.
    - CA4: Limpieza y restauración instantánea de la vista completa.
- **Pantallas Figma (EXPORTACIONES Confirmadas):**
  - `O-005 · Panel clínico`: Variantes `1984:49495` y `1984:82357` (Confirmadas).
  - `O-017 · Filtros de Pacientes`: `1984:64815` (Confirmada).
- **Persistencia PostgreSQL:** `clinic_schema.clinic_patients`, `clinical_schema.evaluations`.

---

### CHECKPOINT 04: Expediente, Perfil Clínico y Línea de Tiempo del Paciente
- **Historias de Usuario:**
  - `HU0052` (Perfil Clínico Completo del Paciente y Antecedentes).
  - `HU0053` (Línea de Tiempo de Eventos Clínicos: citas, escaneos, evoluciones).
  - `HU0057` (Visualización Evolutiva Dental y Estado de Piezas).
- **Pantallas Figma (EXPORTACIONES):**
  - Serie Perfil Clínico, Línea de Tiempo y Evolución Dental — *Pendiente de extracción visual de Node IDs*.
- **Persistencia PostgreSQL:** `clinical_schema.patient_medical_records`, `clinical_schema.clinical_events`, `clinical_schema.tooth_states`.

---

### CHECKPOINT 05: Radiografías Panorámicas y Privacidad de Metadatos
- **Historias de Usuario:**
  - `HU0007` (Anonimización Estructural de Metadatos DICOM/EXIF).
  - `HU0014` (Carga de Radiografía Panorámica desde Dispositivo).
  - `HU0044` (Asociación Directa de Radiografía a Paciente y Clínica).
  - `HU0027` (Historial y Consulta de Radiografías Previas).
- **Pantallas Figma (EXPORTACIONES):**
  - Serie Carga de Radiografía y Galería Radiográfica — *Pendiente de extracción visual de Node IDs*.
- **Persistencia PostgreSQL:** `imaging_schema.radiographs` (SHA-256, paths anonimizados, metadatos eliminados).

---

### CHECKPOINT 06: Catálogo Clínico, Odontograma y Procedimientos
- **Historias de Usuario:**
  - `HU0031` (Actualización de Precios y Catálogo de Procedimientos de Clínica).
  - `HU0046` (Odontograma Interactivo Completo con Selección de Caras y Piezas).
  - `HU0023` (Asociación de Procedimiento del Catálogo a Pieza Dental).
- **Pantallas Figma (EXPORTACIONES):**
  - Serie Catálogo de Tarifas, Odontograma Interactivo y Procedimientos — *Pendiente de extracción visual de Node IDs*.
- **Persistencia PostgreSQL:** `clinic_schema.clinic_procedures`, `clinical_schema.odontograms`, `clinical_schema.treatment_plan_items`.

---

### CHECKPOINT 07: Presupuestos, Planes de Tratamiento y Reportes Formales
- **Historias de Usuario:**
  - `HU0024` (Consolidación de Costos y Generación de Presupuesto).
  - `HU0048` (Envío de Plan de Tratamiento y Presupuesto al Paciente).
  - `HU0025` (Exportación de Reporte Formal de Plan de Tratamiento y Análisis).
  - `HU0047` (Descarga de Reporte Radiográfico Validado).
- **Pantallas Figma (EXPORTACIONES):**
  - Serie Presupuestos y Reportes Clínicos en PDF — *Pendiente de extracción visual de Node IDs*.
- **Persistencia PostgreSQL:** `clinical_schema.treatment_budgets`, `report_schema.generated_reports`.

---

### CHECKPOINT 08: Agenda, Gestión de Citas y Configuración de Clínica
- **Historias de Usuario:**
  - `HU0030` (Creación, Reprogramación y Cancelación de Citas en Calendario).
  - `HU0056` (Filtros Avanzados de Agenda: tipo de cita, estado y bloque horario).
  - `HU0063` (Administración de Ubicación, Dirección y Horario de Atención de Clínica).
- **Pantallas Figma (EXPORTACIONES Confirmadas):**
  - `O-018 · Agenda del odontólogo`: `1984:83492` (Confirmada).
  - Serie Formulario de Cita y Filtros de Agenda — *Pendiente de extracción visual de Node IDs*.
- **Persistencia PostgreSQL:** `scheduling_schema.appointments`, `clinic_schema.schedules`.

---

### CHECKPOINT 09: Comunicación Directa, Órdenes Clínicas y Notificaciones
- **Historias de Usuario:**
  - `HU0028` (Chat Directo y Seguro con el Paciente).
  - `HU0054` (Emisión y Envío de Orden Clínica al Chat).
  - `HU0061` (Centro de Notificaciones del Usuario).
- **Pantallas Figma (EXPORTACIONES Confirmadas):**
  - `O-008 · Notificaciones`: `1984:82704` (Confirmada).
  - Serie Chat Clínico y Órdenes — *Pendiente de extracción visual de Node IDs*.
- **Persistencia PostgreSQL:** `communication_schema.chat_threads`, `communication_schema.messages`, `clinical_schema.clinical_orders`, `notification_schema.notifications`.

---

### CHECKPOINT 10: Cobros y Estado Financiero Integral
- **Historias de Usuario:**
  - `HU0058` (Solicitud de Pago y Ajuste de Tratamientos a Cobrar).
  - `HU0059` (Estado Financiero de Pacientes: deudas, cuotas, cobros).
- **Pantallas Figma (EXPORTACIONES):**
  - Serie Solicitud de Cobro y Libro Financiero — *Pendiente de extracción visual de Node IDs*.
- **Persistencia PostgreSQL:** `billing_schema.payment_requests`, `billing_schema.patient_ledgers`.

---

### CHECKPOINT 11: Suscripciones, Facturación y Ajustes Profesionales
- **Historias de Usuario:**
  - `HU0034` (Indicador de Días Disponibles de Plan TRIAL de 6 meses).
  - `HU0035` (Evaluación de Planes Mensuales de Suscripción).
  - `HU0036` (Pasarela de Pago de Suscripción).
  - `HU0037` (Emisión de Comprobante de Pago Electrónico de Suscripción).
  - `HU0038` (Modo Lectura de Expedientes ante Suscripción Vencida).
  - `HU0062` (Actualización de Perfil Profesional y Especialidad).
  - `HU0064` (Configuración de Preferencias, Tema y Privacidad).
- **Pantallas Figma (EXPORTACIONES Confirmadas):**
  - `O-084 · Planes mensuales`: `1984:84329` (Confirmada).
  - Serie Comprobantes, Checkout y Ajustes — *Pendiente de extracción visual de Node IDs*.
- **Persistencia PostgreSQL:** `subscription_schema.subscriptions`, `subscription_schema.plans`, `professional_schema.professionals`.

---

### CHECKPOINT 12: Módulo Clínico Asistido por IA (APLAZADO HASTA VALIDACIÓN DE MODELOS)
- **Historias de Usuario:**
  - `HU0015` (Análisis Automatizado de Radiografía con Modelos Entrenados).
  - `HU0016` (Visualización Interactiva de Hallazgos Reales de IA).
  - `HU0017` (Clasificación de Severidad de Lesiones).
  - `HU0018` (Generación de Mapa de Calor Grad-CAM).
  - `HU0019` (Nivel de Confianza de Detecciones).
  - `HU0020` (Descarte Profesional de Falsos Positivos).
  - `HU0021` (Adición Manual de Lesión no Detectada).
  - `HU0045` (Edición Profesional de Detecciones).
  - `HU0022` (Validación Clínica y Cierre Definitivo).
- **Condición Obligatoria:** Requiere modelos YOLO y EfficientNet formalmente evaluados y validados. **Queda expresamente prohibido simular detecciones o diagnósticos falsos.**
"""

with open('docs/planning/ROADMAP_COMPLETO_ODONTOLOGO.md', 'w', encoding='utf-8') as f:
    f.write(roadmap_content)

print("Updated docs/planning/ROADMAP_COMPLETO_ODONTOLOGO.md successfully.")
