# INFORME TÉCNICO DE IMPLEMENTACIÓN: ETIQUETAS DINÁMICAS EN EL DIRECTORIO DE PACIENTES O-016 — DENTISCAN

**Proyecto:** DentiScan  
**Ruta:** `C:\Project\Proyecto_de_tesis_TP1`  
**Dispositivo de Pruebas:** `emulator-5554` (Pixel 10 Pro AVD, Android 14 API 34)  
**Fecha:** 12 de Noviembre de 2026  
**Autor:** Antigravity (Google DeepMind)  
**Estado:** Completado y 100% Verificado  

---

## 1. RESUMEN EJECUTIVO

Se ha implementado con éxito la resolución y visualización en tiempo real de las **cuatro etiquetas dinámicas independientes** en el Directorio de Pacientes del Odontólogo (**O-016**, Figma nodo `1984:52209`), integradas con el Modal de Filtros (**O-017** / **O-120**) y la Búsqueda Dinámica (**O-121**).

La implementación sustituye los valores estáticos y desincronizados por un motor de agregación analítica en `clinic_service` y `gateway`, consultando datos relacionales auténticos en PostgreSQL QA (`dentiscan-postgres-test:5433`). Se respetaron de forma estricta todas las reglas de precedencia clínica, cálculo financiero por cuotas, severidad acumulada de caries, prioridad médica y aislamiento multitenant estricto por clínica.

---

## 2. ARQUITECTURA DE LAS CUATRO ETIQUETAS DINÁMICAS

Cada tarjeta de paciente en O-016 presenta cuatro indicadores independientes:

```
+-------------------------------------------------------------------------+
| [Avatar]  Nombre del Paciente             [Badge Estado Clínico]       |
|           Última visita: 12 Nov 2026                                    |
|           [Badge Prioridad] [Badge Severidad] [Badge Financiero]    >   |
+-------------------------------------------------------------------------+
```

### 2.1. Estado Clínico Principal (Badge Superior Derecho)
Rige el momento asistencial del paciente en la clínica. Se calcula mediante una **jerarquía de precedencia estricta**:

1. **`EN TRATAMIENTO`** (`#16A34A` / `#DCFCE7`):
   - Prevalece sobre cualquier otro estado.
   - Condición: Citas activas futuras de tratamiento (`SCHEDULED`, `CONFIRMED`, `IN_PROGRESS`), planes de cuotas en curso con pagos efectuados o tratamientos registrados no completados.
2. **`REQUIERE RADIOGRAFÍA`** (`#D97706` / `#FEF3C7`):
   - Prevalece sobre Completado e Inactivo.
   - Condición: Órdenes clínicas pendientes de toma radiográfica (`PENDING_ORDER`, `ORDERED`) o estudios radiográficos no procesados en la clínica.
3. **`COMPLETADO`** (`#475569` / `#F1F5F9`):
   - Prevalece sobre Inactivo durante su vigencia.
   - Condición: Paciente con tratamiento concluido (`COMPLETED`). Permanece visible durante **21 días naturales** contados en la zona horaria local (`America/Lima`) a partir de la fecha de culminación.
4. **`INACTIVO`** (`#64748B` / `#F1F5F9`):
   - Estado base por defecto para pacientes recién vinculados sin actividad asistencial, o tras vencer el período de 21 días naturales de un tratamiento completado.

### 2.2. Severidad de Caries (Badge Inferior 2)
Representa la máxima severidad de lesión cariosa validada clínicamente o detectada por IA intraoral:
- **`D4 · Crítico`** (`#991B1B` / `#FEE2E2`): Lesión ICDAS 4 / cavitación profunda.
- **`D3 · Severo`** (`#DC2626` / `#FEE2E2`): Lesión ICDAS 3 / afectación dentinaria.
- **`D2 · Moderado`** (`#D97706` / `#FEF3C7`): Lesión ICDAS 2 / esmalte profundo.
- **`D1 · Leve`** (`#16A34A` / `#DCFCE7`): Lesión ICDAS 1 / mancha blanca en esmalte superficial.
- **`Sin evaluación`** (`#64748B` / `#F1F5F9`): Sin hallazgos evaluados o paciente sin odontograma/estudios previos.

### 2.3. Prioridad Asistencial (Badge Inferior 1)
Determina la urgencia o relevancia asignada por el odontólogo o el triage clínico:
- **`Alta`** (`#EF4444` / `#FEE2E2`): Máxima prioridad clínica.
- **`Media`** (`#D97706` / `#FEF3C7`): Prioridad intermedia / control regular.
- **`Baja`** (`#16A34A` / `#DCFCE7`): Tratamiento electivo / preventivo.
- **`Sin prioridad`** (`#64748B` / `#F1F5F9`): Sin clasificación específica asignada.

### 2.4. Estado Financiero (Badge Inferior 3)
Calculado a partir de los planes de cuotas (`InstallmentPlan` e `Installment`) y transacciones en PostgreSQL:
- **`DEUDA`** (`#EF4444` / `#FEE2E2`): Existe al menos una cuota vencida (`due_date < today_lima` y status != `PAID`) o saldo exigible vencido.
- **`AL DÍA`** (`#16A34A` / `#DCFCE7`): Plan de cuotas vigente con cuotas futuras programadas (`pending_balance > 0`), pero con **cero cuotas vencidas**.
- **`PAGADO`** (`#16A34A` / `#DCFCE7`): Saldo pendiente igual a S/ 0.00 habiendo cancelado la totalidad de las obligaciones y órdenes.
- **`SIN PAGOS`** (`#64748B` / `#F1F5F9`): Paciente sin historial de obligaciones financieras en la clínica.

---

## 3. AISLAMIENTO MULTITENANT Y SEGURIDAD

- **Aislamiento por `clinic_id`:** Las consultas internas en `backend/clinic_service/app/api/internal_clinics.py` filtran cada tabla (`appointments`, `clinical_events`, `radiographs`, `clinical_orders`, `treatments`, `budgets`, `installment_plans`, `payments`) estrictamente por el `clinic_id` del odontólogo autenticado.
- **Indexación Bidireccional:** Se indexa la información tanto por `patient_profiles.id` (ID canónico del perfil) como por `patient_profiles.user_id` (ID de cuenta de usuario), eliminando desincronizaciones entre microservicios.

---

## 4. ARCHIVOS MODIFICADOS

| Componente | Archivo | Modificación |
| :--- | :--- | :--- |
| **Backend Clinic** | [internal_clinics.py](file:///c:/Project/Proyecto_de_tesis_TP1/backend/clinic_service/app/api/internal_clinics.py) | Implementación de `get_clinic_patients_summary_internal` con agregación de los 4 indicadores, precedencia clínica y cálculo financiero. |
| **Backend Gateway** | [patients.py](file:///c:/Project/Proyecto_de_tesis_TP1/backend/gateway/app/api/v1/patients.py) | Enriquecimiento de `GET /api/v1/patients/directory` con labels oficiales y filtros query (`treatment_status`, `payment_status`, `priority`). |
| **Frontend O-016** | [o016_patients_directory_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o016_patients_directory_screen.dart) | Tarjeta del paciente con 4 badges estilizados según Figma, manejo de `isKeyboardOpen`, código permanente fijo y filtros O-017. |
| **Pruebas Frontend** | [patients_directory_dynamic_tags_test.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/test/patients_directory_dynamic_tags_test.dart) | Suite de pruebas unitarias y de widgets con 6/6 tests aprobados. |
| **Pruebas Backend** | [test_patients_directory_dynamic_tags_qa.py](file:///c:/Project/Proyecto_de_tesis_TP1/tests/test_patients_directory_dynamic_tags_qa.py) | Suite de pruebas de integración HTTP QA con 6/6 tests aprobados. |

---

## 5. RESTRICCIONES NEGATIVAS CUMPLIDAS

- **NO se modificaron** las tarjetas ni etiquetas en:
  - Dashboard de Inicio del Odontólogo (O-005) — conserva su diseño intacto con `PRIORIDAD NORMAL` / `En Evaluación`.
  - Agenda del Odontólogo (O-018).
  - Dashboard de Inicio del Paciente (P-007).
  - Calendario del Paciente (P-013).
  - Pagos y Presupuestos (P-014).
  - Chat Clínico (O-070 / P-070).
  - Modelo Dental 3D Evolutivo (P-020).
  - Mi Recuperación Dental (P-015).
- **NO se crearon pantallas nuevas**. Se reutilizaron O-016, O-017, O-120 y O-121.
- **NO se utilizaron temporizadores efímeros** en Flutter ni valores hardcodeados en el frontend.

---

## 6. RESULTADOS DE PRUEBAS AUTOMATIZADAS

### 6.1. Pruebas Frontend Flutter
Comando: `flutter test test/patients_directory_dynamic_tags_test.dart`
```
00:00 +0: loading C:/Project/Proyecto_de_tesis_TP1/frontend/test/patients_directory_dynamic_tags_test.dart
00:00 +0: O-016 Directorio de Pacientes — Muestra correctamente los 4 estados clínicos principales
00:01 +1: O-016 Directorio de Pacientes — Muestra los 5 niveles de severidad
00:01 +2: O-016 Directorio de Pacientes — Muestra los 4 niveles de prioridad
00:01 +3: O-016 Directorio de Pacientes — Muestra los 4 estados financieros
00:01 +4: O-016 Directorio de Pacientes — Muestra correctamente las fechas de última visita
00:01 +5: O-016 Directorio de Pacientes — Búsqueda por texto filtra reactivamente
00:02 +6: All tests passed!
```
**Resultado: 6/6 pruebas aprobadas (100%).**

### 6.2. Pruebas Backend API Gateway & PostgreSQL QA
Comando: `pytest tests/test_patients_directory_dynamic_tags_qa.py -v`
```
tests/test_patients_directory_dynamic_tags_qa.py::test_directory_contains_four_dynamic_indicators PASSED [ 16%]
tests/test_patients_directory_dynamic_tags_qa.py::test_known_qa_patient_scenarios PASSED [ 33%]
tests/test_patients_directory_dynamic_tags_qa.py::test_filters_by_treatment_status PASSED [ 50%]
tests/test_patients_directory_dynamic_tags_qa.py::test_filters_by_payment_status PASSED [ 66%]
tests/test_patients_directory_dynamic_tags_qa.py::test_filters_by_priority PASSED [ 83%]
tests/test_patients_directory_dynamic_tags_qa.py::test_search_filter PASSED [100%]
============================== 6 passed in 7.41s ==============================
```
**Resultado: 6/6 pruebas aprobadas (100%).**

---

## 7. GALERÍA DE EVIDENCIAS EN `emulator-5554`

Todas las capturas fueron tomadas directamente en el dispositivo físico `emulator-5554` ejecutando el APK debug compilado:

1. **Directorio Inicial (Vista Superior):**  
   Demuestra pacientes en `EN TRATAMIENTO` (`Paciente Vinculado QA`) e `INACTIVO` (`prueba01`, `prueba02`, `prueba03`), con sus severidades, prioridades y estados financieros.  
   [01_o016_directorio_pacientes_inicial_en_tratamiento_inactivo.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/01_o016_directorio_pacientes_inicial_en_tratamiento_inactivo.png)

2. **Directorio Desplazado (Completado, Requiere Radiografía, Deuda y Al Día):**  
   Muestra a `prueba06` (`DEUDA`, `D2 · Moderado`, `Media`), `prueba07` (`COMPLETADO`, `PAGADO`), `prueba08` (`REQUIERE RADIOGRAFÍA`, `PAGADO`) y `prueba10` (`AL DÍA`, `D3 · Severo`, `Alta`).  
   [02_o016_scroll_completado_requiere_radiografia_deuda_al_dia.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/02_o016_scroll_completado_requiere_radiografia_deuda_al_dia.png)

3. **Modal de Filtros O-017:**  
   Muestra las opciones de filtrado clínico y financiero sin invadir la navegación.  
   [03_o017_modal_filtros_pacientes.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/03_o017_modal_filtros_pacientes.png)

4. **Directorio Filtrado O-120 (En Tratamiento):**  
   Filtro dinámico activo mostrando únicamente pacientes con tratamiento en curso.  
   [04_o120_directorio_filtrado_en_tratamiento.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/04_o120_directorio_filtrado_en_tratamiento.png)

5. **Directorio Filtrado O-120 (Con Deuda):**  
   Filtro dinámico activo aislando pacientes con cuotas impagas o vencidas (`prueba06`).  
   [05_o120_directorio_filtrado_deuda.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/05_o120_directorio_filtrado_deuda.png)

6. **Directorio Filtrado O-120 (Requiere Radiografía):**  
   Filtro dinámico aislando pacientes con órdenes radiográficas pendientes (`prueba08`).  
   [06_o120_directorio_filtrado_requiere_radiografia.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/06_o120_directorio_filtrado_requiere_radiografia.png)

7. **Búsqueda Dinámica en Tiempo Real O-121:**  
   Búsqueda instantánea por nombre (`prueba10`), manteniendo badges dinámicos intactos.  
   [07_o121_busqueda_dinamica_prueba10.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/07_o121_busqueda_dinamica_prueba10.png)

8. **Persistencia y Recarga del Directorio:**  
   Comprobación de consistencia tras refrescar mediante pull-to-refresh.  
   [08_o016_directorio_recargado_persistencia.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/08_o016_directorio_recargado_persistencia.png)

---

## 8. INFORME DE GOBERNANZA DE CREDENCIALES (REGLA 12 QA)

En estricto cumplimiento del Protocolo Permanente de Gobernanza y Gestión de Credenciales:
- **Cero Texto Plano:** No se escribieron contraseñas en código fuente, logs, git ni Markdown.
- **Inventario Centralizado:** `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx` permanece intacto y sincronizado con PostgreSQL QA.
- **Balance Numérico de Cuentas QA Afectadas:**
  - Cuentas Creadas: **0**
  - Cuentas Modificadas: **0**
  - Cuentas Desactivadas: **0**
  - Cuentas Eliminadas: **0**

