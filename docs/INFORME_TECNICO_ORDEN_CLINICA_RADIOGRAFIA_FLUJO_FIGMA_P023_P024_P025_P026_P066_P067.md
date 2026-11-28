# INFORME TÉCNICO: IMPLEMENTACIÓN INTEGRAL DE ORDEN CLÍNICA INICIAL, AGENDA Y PAGO DEL PACIENTE SEGÚN FIGMA

**Proyecto:** DentiScan — Tesis TP1  
**Fecha:** 11 de Noviembre de 2026  
**Entorno de Validación:** `emulator-5554` (Android 14 API 34), PostgreSQL QA (:5433), Microservicios Docker (:8005 Gateway, :8003 Clinic Service)  
**Pantallas Cubiertas:** Figma O-022, O-024, O-025, O-034, P-007, P-013, P-023, P-024, P-025, P-026, P-066, P-067, O-018  

---

## 1. RESUMEN EJECUTIVO

Se ha completado satisfactoriamente la implementación integral, funcional y visual del flujo bidireccional de **Orden Clínica Inicial, Agenda y Pago** entre los roles de **Odontólogo** y **Paciente**, respetando con estricta fidelidad las referencias de diseño del archivo **TP1-FIGMA**, página **EXPORTACIONES**.

El flujo implementado cubre el ciclo completo desde la emisión de la orden clínica por parte del odontólogo hasta su recepción, selección de horario de 60 minutos, gestión de conflictos de concurrencia (HTTP 409), pago atómico simulado (Yape / Tarjeta), generación sincronizada de la cita en ambas agendas (paciente y odontólogo) y actualización de estados y comprobantes en el chat seguro.

---

## 2. MATRIZ DE TRAZABILIDAD Y PANTALLAS DE FIGMA

| Código Figma | Nombre en Diseño | Rol | Nodo Figma | Componentes Implementados | Evidencia en Emulador |
|---|---|---|---|---|---|
| **O-022** | Perfil Clínico del Paciente | Odontólogo | `1984-48421` | [o022_patient_clinical_profile_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o022_patient_clinical_profile_screen.dart) | `01_o022_perfil_clinico_top3_historial.png`<br>`01b_o022_perfil_con_orden_emitida_top3.png`<br>`01c_o022_perfil_con_orden_pagada_top3.png` |
| **O-024 / O-034** | Emisión de Orden Clínica Inicial | Odontólogo | `1984-51007` | [o071_create_clinical_order_modal.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/communications/presentation/o071_create_clinical_order_modal.dart) | `02_o024_modal_emision_orden_clinica.png`<br>`03_o024_precio_editado_65_soles.png` |
| **O-025** | Chat del Odontólogo (Tarjeta Orden) | Odontólogo | `1984-50850` | [o070_patient_chat_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/communications/presentation/o070_patient_chat_screen.dart) | `04_o025_chat_odontologo_tarjeta_orden_editar.png`<br>`04b_o025_chat_odontologo_orden_actualizada_65.png`<br>`05_o025_dialogo_editar_orden_clinica.png`<br>`15_o025_chat_odontologo_orden_pagada_bloqueada.png` |
| **P-007** | Inicio del Paciente (Acción Requerida) | Paciente | `1984-47678` | [p007_patient_dashboard_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart) | `06_p007_inicio_paciente_accion_requerida_orden.png`<br>`13_p007_inicio_paciente_post_pago_proxima_cita.png` |
| **P-023** | Chat del Paciente (Tarjeta Orden) | Paciente | `1984-47719` | [o070_patient_chat_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/communications/presentation/o070_patient_chat_screen.dart) | `07_p023_chat_paciente_tarjeta_agendar_y_pagar.png`<br>`07b_p023_chat_paciente_orden_pagada.png` |
| **P-024** | Agendar y Pagar (Horarios y Métodos) | Paciente | `1984-47741` | [p024_schedule_and_pay_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/appointments/presentation/p024_schedule_and_pay_screen.dart) | `08_p024_agendar_y_pagar_resumen_60min_metodos.png`<br>`10_p024_horario_y_metodo_seleccionados.png` |
| **P-066** | Horario Ocupado / Conflicto 409 | Paciente | `1984-47829` | [p066_slot_occupied_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/appointments/presentation/p066_slot_occupied_screen.dart) | `09_p066_horario_ocupado_conflicto_concurrencia.png` |
| **P-067** | Cita Confirmada | Paciente | `1984-47810` | [p067_appointment_confirmed_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/appointments/presentation/p067_appointment_confirmed_screen.dart) | `11_p067_cita_confirmada_exito.png` |
| **P-013** | Agenda del Paciente | Paciente | `1984-47867` | [p013_patient_agenda_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/appointments/presentation/p013_patient_agenda_screen.dart) | `12_p013_agenda_paciente_cita_panoramica_60min.png` |
| **O-018** | Agenda Odontológica | Odontólogo | `1984-50630` | [o018_appointments_agenda_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/appointments/presentation/o018_appointments_agenda_screen.dart) | `14_o018_agenda_odontologo_cita_sincronizada_60min.png` |

---

## 3. ARQUITECTURA TÉCNICA Y TRANSACCIONAL

### 3.1 Diagrama de Secuencia: Transacción Atómica de Pago y Agendamiento

```mermaid
sequenceDiagram
    autonumber
    actor P as Paciente (App)
    participant GW as Gateway (:8005)
    participant CS as Clinic Service (:8003)
    participant DB as PostgreSQL QA (:5433)
    actor D as Odontólogo (App)

    P->>GW: POST /api/v1/orders/{order_id}/pay-and-schedule
    GW->>CS: POST /internal/clinics/{clinic_id}/orders/{order_id}/pay-and-schedule
    Note over CS,DB: Inicia Transacción Atómica con Bloqueo
    CS->>DB: SELECT FOR UPDATE en clinical_orders
    alt Horario ya ocupado (409 Conflict)
        CS->>DB: Comprueba solapamiento en clinic_schema.appointments
        CS-->>GW: HTTP 409 Conflict ("Horario ya ocupado")
        GW-->>P: HTTP 409 -> Navega a P-066 (Horario Ocupado)
    else Horario Libre (200 OK)
        CS->>DB: INSERT en clinic_schema.payment_transactions (S/ 65.00)
        CS->>DB: INSERT en clinic_schema.appointments (60 min, CONFIRMADA)
        CS->>DB: UPDATE clinic_schema.clinical_orders SET status='PAGADA'
        CS->>DB: UPDATE chat_messages (status=PAID) & INSERT APPOINTMENT_CONFIRMED
        CS->>DB: INSERT en clinic_schema.clinical_events
        CS->>DB: COMMIT Transacción
        CS-->>GW: 200 OK (Detalle de Cita y Pago)
        GW->>P: Push Notification ("Cita Confirmada")
        GW->>D: Push Notification ("Cita Agendada y Pagada")
        GW-->>P: HTTP 200 OK
        P->>P: Navega a P-067 (Cita Confirmada)
    end
```

### 3.2 Aislamiento Estricto del Catálogo de Procedimientos
- La edición del precio de la orden clínica (de S/ 60.00 a S/ 65.00) se almacena única y exclusivamente en la fila correspondiente de `clinic_schema.clinical_orders`.
- La tabla maestra `clinic_schema.clinic_procedures` (`id: a1b2c3d4-e5f6-4a5b-8c9d-0e1f2a3b4c5d`) permanece inalterada con su precio base de catálogo (S/ 60.00), garantizando que las tarifas maestras de la clínica no sufran mutaciones accidentales.

### 3.3 Regla de 60 Minutos Estrictos
- La cita creada para "Radiografía Panorámica" tiene una duración fija de 60 minutos (`11:00 - 12:00`), tanto en la pantalla de selección P-024 como en el backend (`AppointmentCreate.end_time`), la agenda del paciente P-013 y la agenda del odontólogo O-018.

---

## 4. RESULTADOS DE PRUEBAS AUTOMATIZADAS

### 4.1 Pruebas de Integración Backend (Pytest)
Archivo: `tests/test_clinical_order_pay_and_schedule.py`
Comando: `cmd /c "set DENTISCAN_TEST_ENV=isolated_qa&& python -m pytest tests\test_clinical_order_pay_and_schedule.py -v"`

```
tests/test_clinical_order_pay_and_schedule.py::TestClinicalOrderPayAndScheduleQA::test_01_create_clinical_order_and_verify_initial_state PASSED [ 25%]
tests/test_clinical_order_pay_and_schedule.py::TestClinicalOrderPayAndScheduleQA::test_02_dentist_edits_order_price_without_altering_catalog PASSED [ 50%]
tests/test_clinical_order_pay_and_schedule.py::TestClinicalOrderPayAndScheduleQA::test_03_concurrency_conflict_returns_409_for_p066 PASSED [ 75%]
tests/test_clinical_order_pay_and_schedule.py::TestClinicalOrderPayAndScheduleQA::test_04_successful_atomic_pay_and_schedule PASSED [100%]

============================= 4 passed in 10.75s ==============================
```

### 4.2 Pruebas de Widgets y Flujos Frontend (Flutter Test)
Archivo: `frontend/test/clinical_order_flow_figma_test.dart`
Comando: `cd frontend; flutter test test/clinical_order_flow_figma_test.dart`

```
00:00 +0: loading C:/Project/Proyecto_de_tesis_TP1/frontend/test/clinical_order_flow_figma_test.dart
00:00 +0: Flujo Integral de Orden Clínica Inicial (Figma O-024, P-024, P-066, P-067, P-013) PARTE B — O-024 / O-034: Modal de Emisión de Orden Clínica Inicial
00:00 +1: Flujo Integral de Orden Clínica Inicial (Figma O-024, P-024, P-066, P-067, P-013) PARTE E — P-024: Pantalla Agendar y Pagar (Figma 1984-47741)
00:00 +2: Flujo Integral de Orden Clínica Inicial (Figma O-024, P-024, P-066, P-067, P-013) PARTE G — P-066: Pantalla Horario Ocupado / Conflicto (Figma 1984-47829)
00:00 +3: Flujo Integral de Orden Clínica Inicial (Figma O-024, P-024, P-066, P-067, P-013) PARTE K — P-067: Pantalla Cita Confirmada (Figma 1984-47810)
00:01 +4: Flujo Integral de Orden Clínica Inicial (Figma O-024, P-024, P-066, P-067, P-013) PARTE L — P-013: Agenda del Paciente (Figma 1984-47867)
00:01 +5: All tests passed!
```

---

## 5. GALERÍA DE EVIDENCIAS EN EMULADOR (EMULATOR-5554)

### 5.1 Flujo Odontólogo: Emisión y Edición de Orden
| O-022: Perfil Inicial (Top 3) | O-024: Modal Emisión (S/ 60.00) | O-024: Precio Editado (S/ 65.00) |
|---|---|---|
| ![O-022](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/01_o022_perfil_clinico_top3_historial.png) | ![O-024 Base](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/02_o024_modal_emision_orden_clinica.png) | ![O-024 Editado](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/03_o024_precio_editado_65_soles.png) |

| O-025: Chat Odontólogo (Botón Editar) | O-025: Diálogo de Modificación | O-025: Orden Actualizada (S/ 65.00) |
|---|---|---|
| ![O-025 Chat](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/04_o025_chat_odontologo_tarjeta_orden_editar.png) | ![O-025 Dialog](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/05_o025_dialogo_editar_orden_clinica.png) | ![O-025 Editado](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/04b_o025_chat_odontologo_orden_actualizada_65.png) |

### 5.2 Flujo Paciente: Notificación, Agendamiento y Manejo de Conflictos
| P-007: Acción Requerida | P-023: Chat Paciente (Agendar y Pagar) | P-024: Selección Horarios 60m y Métodos |
|---|---|---|
| ![P-007](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/06_p007_inicio_paciente_accion_requerida_orden.png) | ![P-023](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/07_p023_chat_paciente_tarjeta_agendar_y_pagar.png) | ![P-024](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/08_p024_agendar_y_pagar_resumen_60min_metodos.png) |

| P-066: Horario Ocupado (Conflicto 409) | P-024: Nuevo Horario y Método Elegido | P-067: Cita Confirmada (Éxito) |
|---|---|---|
| ![P-066 Conflicto](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/09_p066_horario_ocupado_conflicto_concurrencia.png) | ![P-024 Elegido](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/10_p024_horario_y_metodo_seleccionados.png) | ![P-067 Éxito](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/11_p067_cita_confirmada_exito.png) |

### 5.3 Estados Finales Sincronizados (Post-Pago)
| P-013: Agenda del Paciente (60 min) | P-007: Próxima Cita Sincronizada | P-023: Chat Paciente Pagado |
|---|---|---|
| ![P-013](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/12_p013_agenda_paciente_cita_panoramica_60min.png) | ![P-007 Post](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/13_p007_inicio_paciente_post_pago_proxima_cita.png) | ![P-023 Post](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/07b_p023_chat_paciente_orden_pagada.png) |

| O-018: Agenda Odontológica (11:00-12:00) | O-025: Chat Odontólogo Pagado (Bloqueado) | O-022: Perfil con Cita en Historial |
|---|---|---|
| ![O-018 Sync](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/14_o018_agenda_odontologo_cita_sincronizada_60min.png) | ![O-025 Post](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/15_o025_chat_odontologo_orden_pagada_bloqueada.png) | ![O-022 Post](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/01c_o022_perfil_con_orden_pagada_top3.png) |

---

## 6. INFORME DE CIERRE DE CUENTAS QA (REGLA 12)

En cumplimiento de la **Regla 12 de Gobernanza y Mantenimiento de Cuentas QA**:
- **Cuentas creadas:** 0
- **Cuentas modificadas:** 0
- **Cuentas desactivadas:** 0
- **Cuentas eliminadas:** 0
- **Archivo oficial:** `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx` se mantiene 100% íntegro, consistente y sincronizado con PostgreSQL QA (`dentiscan_test_db:5433`).
- **Protocolo de Cero Texto Plano:** Todas las pruebas y ejecuciones se realizaron extrayendo dinámicamente credenciales protegidas en subprocesos aislados sin exponer secretos en registros ni salidas estándar.

