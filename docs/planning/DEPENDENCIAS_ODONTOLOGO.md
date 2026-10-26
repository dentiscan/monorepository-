# ARQUITECTURA DE DEPENDENCIAS TÉCNICAS Y FUNCIONALES — FLUJO DEL ODONTÓLOGO
**Proyecto:** DentiScan — Sistema de Teledentistería y Diagnóstico Asistido por IA  
**Fecha de Publicación:** 24 de Octubre de 2026  
**Propósito:** Definir el orden estricto de precedencia técnica para el desarrollo del odontólogo: las funciones que generan y administran datos deben construirse antes de aquellas que los consumen, presentan o analizan.

---

## 1. PRINCIPIO RECTOR: PRODUCTOR ANTES DE CONSUMIDOR

Para garantizar que el sistema opere exclusivamente con datos reales, persistidos e íntegros, se establece una cadena de precedencia obligatoria:

1. **Autenticación e Identidad Clínica:** La clínica y el usuario profesional deben existir con credenciales activas antes de emitir invitaciones o configurar turnos.
2. **Vinculación y Gestión de Pacientes:** Los pacientes deben vincularse a la clínica mediante invitación antes de poder abrir sus expedientes clínicos, asociar radiografías o citarlos.
3. **Horarios de Atención:** Los horarios y turnos de la clínica deben estar configurados antes de crear o filtrar citas en la agenda.
4. **Catálogo de Procedimientos y Precios:** Los procedimientos y sus tarifas deben estar definidos antes de seleccionarlos en el odontograma o armar presupuestos.
5. **Tratamientos y Presupuestos:** Los planes de tratamiento y presupuestos deben consolidarse antes de emitir solicitudes de cobro, órdenes clínicas o reportes financieros.
6. **Radiografías y Anonimización:** La radiografía debe subirse, anonimizarse y asociarse a un paciente antes de abrir el visor o consultar el historial.
7. **Aislamiento Estricto de Inteligencia Artificial:** Los análisis automáticos requieren modelos YOLO y EfficientNet formalmente entrenados y validados. No se permite simular inferencias ni resultados clínicos ficticios; la arquitectura permanece desacoplada.

---

## 2. GRAFO DE DEPENDENCIAS TÉCNICAS (MERMAID)

```mermaid
flowchart TD
    %% Base y Autenticación
    HU0002["HU0002: Registro Profesional y Clínica (APROBADA - O-001/O-015/O-029/O-126)"] --> HU0004["HU0004: Login Odontólogo (CHECKPOINT 1 - O-001)"]
    HU0004 --> HU0041["HU0041: Cierre Seguro de Sesión (CHECKPOINT 1 - O-005)"]
    HU0004 --> HU0006["HU0006: Recuperación OTP (CHECKPOINT 01-B - O-010/O-011/O-012)"]
    
    %% Configuración de Clínica y Horarios
    HU0002 --> HU0063["HU0063: Horarios y Ubicación de Clínica (O-029 / Horarios)"]
    
    %% Directorio e Invitaciones
    HU0002 --> HU0039["HU0039: Generación Código / QR (O-016 Modalidad A / O-090 Modalidad B)"]
    HU0039 -.->|"Canje por Paciente"| HU0040["HU0040: Canje de Invitación (FUTURO)"]
    HU0039 --> HU0026["HU0026: Directorio y Búsqueda de Pacientes (O-016)"]
    
    %% Dashboard Clínico y Filtros (Nuevo Checkpoint 03)
    HU0026 --> HU0050["HU0050: Panel Clínico Clasificado y Alertas (O-005 Var 2)"]
    HU0050 --> HU0051["HU0051: Filtros de Pacientes (O-017)"]
    
    %% Expediente del Paciente
    HU0026 --> HU0052["HU0052: Perfil Clínico del Paciente (O-020)"]
    HU0052 --> HU0053["HU0053: Línea de Tiempo de Eventos (O-021)"]
    HU0052 --> HU0057["HU0057: Evolución 3D / Estado Dental (O-022)"]
    
    %% Agenda y Citas
    HU0063 --> HU0030["HU0030: Agenda del Odontólogo y Citas (O-018)"]
    HU0026 --> HU0030
    HU0030 --> HU0056["HU0056: Filtros Avanzados de Agenda (O-061)"]
    
    %% Radiografías Panorámicas
    HU0026 --> HU0007["HU0007: Anonimización de Metadatos (Backend)"]
    HU0007 --> HU0014["HU0014: Carga de Radiografía Panorámica (O-030)"]
    HU0014 --> HU0044["HU0044: Asociación a Paciente (O-030)"]
    HU0044 --> HU0027["HU0027: Galería e Historial Radiográfico (O-031)"]
    
    %% Catálogo y Procedimientos
    HU0002 --> HU0031["HU0031: Catálogo y Tarifas de Procedimientos (O-040)"]
    HU0026 --> HU0046["HU0046: Odontograma Interactivo Completo (O-041)"]
    HU0031 --> HU0046
    HU0046 --> HU0023["HU0023: Asociación de Tratamiento a Pieza (O-042)"]
    
    %% Presupuestos y Cobros
    HU0023 --> HU0024["HU0024: Consolidación de Costos y Presupuesto (O-050)"]
    HU0024 --> HU0048["HU0048: Envío de Presupuesto al Paciente (O-050)"]
    HU0024 --> HU0025["HU0025: Reporte Clínico y Plan PDF (O-051)"]
    HU0024 --> HU0058["HU0058: Solicitud de Cobro y Ajuste (O-075)"]
    HU0058 --> HU0059["HU0059: Estado Financiero del Paciente (O-076)"]
    
    %% Comunicación y Notificaciones
    HU0026 --> HU0028["HU0028: Chat Seguro con Paciente (O-070)"]
    HU0028 --> HU0054["HU0054: Envío de Orden Clínica al Chat (O-071)"]
    HU0004 --> HU0061["HU0061: Centro de Notificaciones (O-008)"]
    
    %% Suscripción y Ajustes
    HU0002 --> HU0034["HU0034: Indicador Días TRIAL en Dashboard (O-005)"]
    HU0034 --> HU0035["HU0035: Catálogo de Planes Mensuales (O-084)"]
    HU0035 --> HU0036["HU0036: Pasarela de Pago de Suscripción (O-085)"]
    HU0036 --> HU0037["HU0037: Comprobante Electrónico (O-086)"]
    HU0034 --> HU0038["HU0038: Modo Lectura por Suscripción Vencida (O-087)"]
    HU0004 --> HU0062["HU0062: Edición Perfil Profesional y Especialidad (O-088)"]
    HU0004 --> HU0064["HU0064: Preferencias de Usuario y Privacidad (O-089)"]
    
    %% Bloque Futuro IA (Aislado)
    HU0044 -.->|"Requiere Modelos Entrenados"| HU0015["HU0015: Inferencia IA (APLAZADA)"]
    HU0015 --> HU0016["HU0016: Hallazgos IA"]
    HU0016 --> HU0017["HU0017: Severidad"]
    HU0016 --> HU0018["HU0018: Mapa de Calor"]
    HU0016 --> HU0019["HU0019: Nivel de Confianza"]
    HU0016 --> HU0020["HU0020: Descarte Falsos Positivos"]
    HU0020 --> HU0021["HU0021: Adición Manual de Lesión"]
    HU0020 --> HU0045["HU0045: Edición de Detección"]
    HU0020 --> HU0022["HU0022: Validación Clínica Final"]
    HU0022 --> HU0047["HU0047: Reporte Radiográfico Definitivo"]
```

---

## 3. ESPECIFICACIÓN DE RELACIONES Y TABLAS POSTGRESQL

| Módulo Productor | Tablas / Entidades Generadas | Módulos Consumidores | Restricciones de Integridad |
| :--- | :--- | :--- | :--- |
| **Identidad y Clínica** | `identity_schema.users`<br>`clinic_schema.clinics`<br>`professional_schema.professionals` | Todos los módulos del odontólogo | Claves foráneas primarias `user_id`, `clinic_id`, `dentist_id`. No se permiten acciones huérfanas. |
| **Invitaciones Clínicas** | `clinic_schema.clinic_invitations` | Registro de paciente / Directorio | Código único, contador de uso (`current_uses <= max_uses`), expiración de 48h para Modalidad B. |
| **Directorio de Pacientes** | `clinic_schema.clinic_patients`<br>`identity_schema.patient_profiles` | Perfil, Agenda, Odontograma, Radiografías, Chat | Un paciente sólo es accesible por profesionales de la clínica donde está vinculado. |
| **Horarios de Clínica** | `clinic_schema.schedules` | Agenda y Calendario | Las citas no pueden programarse en días/horas cerradas según horario configurado. |
| **Catálogo de Procedimientos** | `clinic_schema.clinic_procedures` | Odontograma, Presupuestos, Cobros | Precios en Soles (PEN), descripciones oficiales estandarizadas. |
| **Presupuestos y Tratamientos** | `clinical_schema.treatment_plans`<br>`clinical_schema.treatment_budgets` | Cobros, Estado Financiero, Reportes | Los cobros derivan estrictamente de ítems presupuestados y acordados. |
| **Radiografías** | `imaging_schema.radiographs` | Historial radiográfico, Reportes, IA futura | Metadatos DICOM/EXIF eliminados previamente; archivo referenciado con SHA-256 en almacenamiento seguro. |
| **Dashboard y Filtros Clínicos** | `clinic_schema.clinic_patients`<br>`clinical_schema.treatment_plans` | Panel O-005, Filtros O-017 | Clasificación visual de pacientes por gravedad, prioridad y estado del tratamiento sin depender de IA simulada. |
| **Notificaciones y Preferencias** | `identity_schema.user_notifications`<br>`identity_schema.user_preferences` | Notificaciones O-008, Preferencias O-089 | Notificaciones transaccionales y configuración de temas persistidas por usuario. |

---

## 4. REGLAS DE NEGOCIO PARA MODALIDADES DE INVITACIÓN (FASE D)

El Product Owner ha definido formalmente dos modalidades que deberán regir la implementación de **HU0039** y **HU0026**:

### Modalidad A — Código Compartido Permanente (Pantalla O-016)
- **Alcance:** Asociado a la clínica de forma permanente.
- **Vencimiento:** Sin expiración temporal.
- **Límite de uso:** Hasta **20 vinculaciones exitosas** por código.
- **Visualización:** Contador en tiempo real (ej. `0/20`, `1/20`, ..., `20/20`).
- **Regla estricta:** Al alcanzar `20/20`, el sistema rechaza nuevas vinculaciones con ese código.
- **Claridad de alcance:** El límite aplica al código compartido, **NO al número total de pacientes de la clínica**.

### Modalidad B — Código o QR Individual (Pantalla O-090)
- **Alcance:** Invitación personalizada generada para un paciente específico.
- **Vencimiento:** Caduca automáticamente a las **48 horas** de su emisión.
- **Límite de uso:** **Un solo uso**. Tras consumirse queda invalidado.
- **Regeneración:** El odontólogo puede emitir sucesivas invitaciones individuales cuando lo requiera.

---

## 5. POLÍTICA DE SEPARACIÓN DE INTELIGENCIA ARTIFICIAL

1. **Sin Detecciones Falsas:** Bajo ninguna circunstancia se presentarán bounding boxes, lesiones o porcentajes aleatorios simulados.
2. **Arquitectura Preparada:** Las estructuras de datos (`ai_schema.detections`, `confidence_score`, `heatmaps`) se modelan de forma normalizada para recibir las inferencias reales una vez que los modelos sean validados en laboratorio.
3. **Validación Clínica Soberana:** El flujo de validación humana (HU0020, HU0021, HU0022, HU0045) mantiene prioridad absoluta sobre cualquier predicción automática.
