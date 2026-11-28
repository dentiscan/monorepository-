# INFORME TÉCNICO: VERIFICACIÓN Y CORRECCIÓN DE LA CLASIFICACIÓN CLÍNICA EN LOS FILTROS DE AGENDA (O-018 / O-061)

**Proyecto:** DentiScan — Sistema Inteligente de Gestión Odontológica y Diagnóstico Asistido  
**Pantalla:** Dashboard Odontólogo → Agenda → O-018 · Agenda Odontológica (Modal de Filtros O-061)  
**Referencia Figma:** Archivo `TP1-FIGMA`, Página `EXPORTACIONES`, Nodo `1984:52209` / `1984:64502` / Modal O-061  
**Dispositivo de Verificación:** `emulator-5554` (Pixel 10 Pro Android 14 API 34), Gateway QA (:8005), Clinic Service (:8003), PostgreSQL QA (:5433)  
**Fecha:** 13 de Noviembre de 2026  
**Autor:** Antigravity (Google DeepMind)  
**Estado:** Verificado 100%, Casos A–J Aprobados y Comprobados en Emulador Real  

---

## 1. RESUMEN EJECUTIVO Y PROBLEMA IDENTIFICADO

### 1.1 Diagnóstico de la Implementación Previa
Al auditar la clasificación clínica implementada para la sección **«Tipo de Cita»** del modal O-061, se identificaron dos limitaciones críticas:
1. **Dependencia de coincidencia de nombres:** En la versión inicial de `enrich_appointments_clinical_tags`, la categorización dependía de comparaciones de cadenas sobre el nombre del catálogo (`LIMPIEZA`, `PROFILAXIS`, `ENDODONCIA`, etc.). Si un odontólogo indicaba una limpieza asociada a una pieza periodontal comprometida o hallazgo patológico confirmado D1, el sistema la agrupaba incorrectamente en "Mantenimiento / Limpieza" únicamente por contener la palabra «Limpieza».
2. **Falsos positivos de severidad en expresiones regulares:** El extractor de severidad buscaba palabras aisladas como `INICIAL`, provocando que citas legítimas de evaluación («Evaluación general inicial») fueran erróneamente detectadas como caries D1 incipiente y elevadas indebidamente a «Procedimientos (Endodoncia, Resina)».

### 1.2 Solución Implementada
Se conservó intacto el diseño visual del modal O-061, sus cinco opciones de **Tipo de Cita** de Figma, así como las secciones **Bloque Horario** y **Estado de Cita**. Se corrigió a profundidad el motor de enriquecimiento clínico en el backend:
- Diferenciación real entre **Tratamiento por Hallazgo Clínico** (`PROCEDURES`) y **Tratamiento por Catálogo Preventivo Puro** (`MAINTENANCE_CLEANING`).
- Prevalencia absoluta del contexto clínico validado (piezas FDI, severidad D1–D4 confirmada, estados en `ToothState`, ítems activos de `TreatmentBudget`) por sobre el nombre del catálogo.
- Aislamiento estricto de citas para pacientes con múltiples planes (Caso F), exclusión de hallazgos descartados por IA (Caso G) y versiones de presupuestos sustituidas `SUPERSEDED` (Caso H).
- Fallback seguro a categoría `OTHER` (visible bajo «Todas las Citas») cuando la información es insuficiente, evitando cualquier forzado artificial.

---

## 2. RESPUESTAS TÉCNICAS A LAS 10 PREGUNTAS DEL PROTOCOLO CLÍNICO

### 1. ¿La implementación anterior clasificaba únicamente por nombre o categoría del catálogo?
**Sí.** Inicialmente, la macro-categorización inspeccionaba los nombres del catálogo de procedimientos y el motivo escrito (`reason`) buscando palabras clave como `"LIMPIEZA"` o `"PROFILAXIS"` para asignar `MAINTENANCE_CLEANING`, o `"ENDODONCIA"` / `"RESINA"` para asignar `PROCEDURES`. No cruzaba la cita con las tablas relacionales clínicas (`TreatmentBudget`, `BudgetItem`, `ToothState`) para verificar si existía una patología documentada.

### 2. ¿Qué relaciones clínicas se utilizan ahora?
El motor `enrich_appointments_clinical_tags` consulta y relaciona las siguientes entidades bajo aislamiento por `clinic_id`:
1. `Appointment` (`clinic_schema.appointments`): Cita médica con fecha, hora, estado, motivo, notas y tipo.
2. `ToothState` (`clinic_schema.tooth_states`): Estado dental de las piezas FDI (11–48) del paciente, con severidad D1–D4 y estado de alerta/tratamiento (`ALERT`, `IN_TREATMENT`, `HEALTHY`).
3. `TreatmentBudget` & `BudgetItem` (`clinic_schema.treatment_budgets`): Presupuestos vigentes (`is_current=True`, `status != 'SUPERSEDED'`), con trazabilidad de origen (`IA` vs `ODONTOLOGO`), severidad confirmada y prioridad clínica en `metadata_json`.
4. `PatientTreatment` (`clinic_schema.patient_treatments`): Tratamientos activos vinculados a piezas dentales específicas.
5. `ClinicalOrder` & `PatientRadiograph`: Órdenes radiográficas pagadas y estudios completados para la precedencia de Revisión X-Ray y Diagnóstico.

### 3. ¿Cómo se diferencian servicios preventivos de tratamientos asociados a hallazgos?
- **Servicio preventivo puro del catálogo:** Un procedimiento preventivo (Profilaxis, Limpieza dental, Destartaje, Mantenimiento) registrado sin piezas dentales con patología ni hallazgos clínicos validados D1–D4 se clasifica en **«Mantenimiento / Limpieza»** (`MAINTENANCE_CLEANING`).
- **Tratamiento asociado a hallazgo clínico (Caso D):** Si una cita contiene un procedimiento de limpieza pero está asociada a una pieza FDI específica (ej. pieza 36) con severidad validada D1 (gingivitis severa, cálculo periodontal, caries incipiente) o anotaciones de intervención médica confirmada, **el contexto clínico documentado anula la coincidencia de texto** y se clasifica obligatoriamente en **«Procedimientos (Endodoncia, Resina)»** (`PROCEDURES`).

### 4. ¿Cómo se manejan D1–D4 y prioridad sin inventar información?
- La severidad ICDAS/DentiScan (`D1`, `D2`, `D3`, `D4`) y las prioridades (`Alta`, `Media`, `Baja`) residen exclusivamente en los hallazgos validados del paciente (`ToothState.condition_notes`, `TreatmentBudget.metadata_json`, notas clínicas profesionales).
- No se inyectan ni inventan severidades para servicios generales que carecen de ellas.
- El parser de severidad `_parse_finding_severity` exige sintaxis clínica inequívoca (códigos `D1`–`D4`, `SEVERIDAD: D1`, `CARIES INCIPIENTE`, `CARIES PROFUNDA`, `NECROSIS PULPAR`), eliminando coincidencias accidentales con palabras de uso común como `"INICIAL"` en `"Evaluación general inicial"`.

### 5. ¿Cómo se clasifican citas mixtas?
- **Regla de Prevalencia Clínica (Caso E):** Si una cita combina procedimientos preventivos y restauradores (ej. "Limpieza dental y curación con resina pieza 24"), la presencia de al menos una intervención clínica patológica (Resina D2) clasifica la cita completa en **«Procedimientos (Endodoncia, Resina)»** (`PROCEDURES`) con etiqueta visible `PROCEDIMIENTOS`.
- Esto garantiza que ninguna cita que requiera intervención clínica restauradora quede oculta bajo el filtro preventivo de Mantenimiento.

### 6. ¿Cómo se evita mezclar diferentes planes y pacientes?
- **Indexación estricta por `patient_id` canónico y `clinic_id`:** Las consultas agregadas se agrupan por paciente individual.
- **Aislamiento por cita (Caso F):** Que un paciente tenga un tratamiento activo de conductos (Endodoncia pieza 46, D3) en su expediente NO contamina una cita separada de profilaxis general. La cita de limpieza se mantiene en `MAINTENANCE_CLEANING` y la cita de endodoncia en `PROCEDURES`.
- **Exclusión de versiones superseded (Caso H):** Los presupuestos sustituidos (`status = 'SUPERSEDED'`) o inactivos (`is_current = False`) no son considerados para clasificar citas activas.
- **Exclusión de hallazgos descartados (Caso G):** Hallazgos de IA marcados como `REJECTED` o `DISCARDED` por el odontólogo no son considerados intervenciones válidas.

### 7. ¿Qué archivos se modificaron?
1. [internal_clinics.py](file:///c:/Project/Proyecto_de_tesis_TP1/backend/clinic_service/app/api/internal_clinics.py): Corrección del enriquecimiento en `enrich_appointments_clinical_tags`, integración de `TreatmentBudget`, `BudgetItem` y `ToothState`, refactorización de regex clínica para severidades D1–D4 y prioridades.
2. [verify_cases_a_to_j.py](file:///c:/Project/Proyecto_de_tesis_TP1/backend/clinic_service/app/verify_cases_a_to_j.py): Suite de validación canónica de los 10 casos en el motor interno del microservicio.
3. [test_o018_agenda_dynamic_clinical_tags_qa.py](file:///c:/Project/Proyecto_de_tesis_TP1/tests/test_o018_agenda_dynamic_clinical_tags_qa.py): Pruebas automatizadas de integración HTTP contra Gateway QA (:8005) y ejecución del motor interno de Casos A–J.
4. [o061_agenda_filters_modal.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/appointments/presentation/widgets/o061_agenda_filters_modal.dart) y [appointment_repository.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/appointments/data/appointment_repository.dart): Compatibilidad de modelos y modal de 5 opciones de Figma.

### 8. ¿Qué pruebas pasaron realmente?
- **Motor Clínico Interno (`verify_cases_a_to_j.py`):** **10/10 casos PASSED** (Casos A hasta J al 100%).
- **Pytest Integración Backend (`test_o018_agenda_dynamic_clinical_tags_qa.py`):** **9/9 pruebas PASSED** en 2.58s.
- **Flutter Widget & Unit Tests:** **11/11 pruebas PASSED** en 00:01s (`o018_agenda_dynamic_clinical_tags_test.dart` y `hu0030_hu0056_hu0063_appointments_clinic_test.dart`).

### 9. ¿Qué resultados se comprobaron en `emulator-5554`?
En el emulador real `emulator-5554` con la cuenta del odontólogo Carlos Valdivia QA:
1. Modal O-061 renderiza fielmente las 5 opciones de Figma: Todas las Citas, Primera Consulta, Revisión X-Ray / Diagnóstico, Procedimientos (Endodoncia, Resina), Mantenimiento / Limpieza.
2. Selección interactiva de **Primera Consulta**: Filtra y muestra con exactitud a `prueba01 prueba01` (09:00, EVALUACION).
3. Selección interactiva de **Revisión X-Ray / Diagnóstico**: Filtra y muestra a `prueba08 prueba8` (10:00, REVISIÓN X-RAY) y `prueba10 prueba10` (15:00, DIAGNÓSTICO).
4. Selección interactiva de **Procedimientos (Endodoncia, Resina)**: Filtra y muestra a `prueba02 prueba2` (11:30, ENDODONCIA) y `prueba03 prueba3` (14:00, PROCEDIMIENTOS).
5. Selección interactiva de **Mantenimiento / Limpieza**: Filtra y muestra a `prueba04 prueba4` (16:00, LIMPIEZA · CANCELADA con su motivo preservado).
6. Pulsación de **Limpiar Todo**: Restaura de forma instantánea el universo íntegro de las 6 citas sin pérdida de datos.

### 10. ¿Qué limitaciones quedan si algún dato todavía no está vinculado a la cita?
- Si una cita carece de asociación a piezas dentales FDI, órdenes radiográficas o procedimientos registrados (ej. un registro libre como "Control general de ortodoncia"), el sistema la cataloga de forma segura bajo la categoría `OTHER`.
- Dicha cita **permanece siempre visible bajo «Todas las Citas»**, garantizando que el odontólogo nunca pierda visibilidad de su agenda por falta de metadatos clínicos.

---

## 3. MATRIZ DE VERIFICACIÓN DE CASOS OBLIGATORIOS (CASOS A AL J)

```
┌─────────┬──────────────────────────────────────────┬──────────────────────┬─────────────┬────────┐
│ Caso    │ Descripción Clínica                      │ Categoría Esperada   │ Resultado   │ Estado │
├─────────┼──────────────────────────────────────────┼──────────────────────┼─────────────┼────────┤
│ Caso A  │ Catálogo preventivo puro (Limpieza sin D)│ MAINTENANCE_CLEANING │ LIMPIEZA    │ PASS   │
│ Caso B  │ Procedimiento clínico D1 (Resina D1)     │ PROCEDURES           │ RESINA SIMP │ PASS   │
│ Caso C  │ Procedimiento clínico D3 (Endodoncia D3) │ PROCEDURES           │ ENDODONCIA  │ PASS   │
│ Caso D  │ Preventivo asociado clínicamente (D1 Fd) │ PROCEDURES           │ LIMPIEZA    │ PASS   │
│ Caso E  │ Cita mixta (Limpieza + Resina D2)        │ PROCEDURES           │ PROCEDIMIEN │ PASS   │
│ Caso F1 │ Múltiples planes: Cita preventiva        │ MAINTENANCE_CLEANING │ LIMPIEZA    │ PASS   │
│ Caso F2 │ Múltiples planes: Cita endodoncia clínica│ PROCEDURES           │ ENDODONCIA  │ PASS   │
│ Caso G  │ Hallazgo de IA descartado / rechazado    │ MAINTENANCE_CLEANING │ LIMPIEZA    │ PASS   │
│ Caso H  │ Versionado: v1 SUPERSEDED vs v2 Activa   │ MAINTENANCE_CLEANING │ LIMPIEZA    │ PASS   │
│ Caso I  │ Filtros combinados (Tipo + Estado + Hor) │ Combinación estricta │ Sin pérdida │ PASS   │
│ Caso J  │ Limpiar Todo                             │ Restauración 6/6     │ Total       │ PASS   │
└─────────┴──────────────────────────────────────────┴──────────────────────┴─────────────┴────────┘
```

---

## 4. EVIDENCIAS VISUALES GENERADAS EN `emulator-5554`

1. [01_o061_modal_filtros_tipo_de_cita_5_opciones.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/01_o061_modal_filtros_tipo_de_cita_5_opciones.png): Modal O-061 con las 5 opciones de Figma bajo la sección **Tipo de Cita**.
2. [02_o018_filtrado_primera_consulta.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/02_o018_filtrado_primera_consulta.png): Filtrado por «Primera Consulta» exhibiendo a `prueba01`.
3. [03_o018_filtrado_revision_xray_diagnostico.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/03_o018_filtrado_revision_xray_diagnostico.png): Filtrado por «Revisión X-Ray / Diagnóstico» exhibiendo a `prueba08` y `prueba10`.
4. [04_o018_filtrado_procedimientos.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/04_o018_filtrado_procedimientos.png): Filtrado por «Procedimientos (Endodoncia, Resina)» exhibiendo a `prueba02` y `prueba03`.
5. [05_o018_filtrado_mantenimiento_limpieza.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/05_o018_filtrado_mantenimiento_limpieza.png): Filtrado por «Mantenimiento / Limpieza» exhibiendo a `prueba04` con estado CANCELADA.
6. [06_o018_filtros_combinados_limpiar_todo.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/06_o018_filtros_combinados_limpiar_todo.png): Restablecimiento completo tras pulsar «Limpiar Todo».

---

## 5. CUMPLIMIENTO DEL PROTOCOLO DE GOBERNANZA Y CREDENCIALES

- **Cero contraseñas en texto plano:** Verificado en código fuente, scripts, logs de terminal y documentación Markdown.
- **Balance de Cuentas QA:**
  - Cuentas creadas: **0**
  - Cuentas modificadas: **0**
  - Cuentas desactivadas: **0**
  - Cuentas eliminadas: **0**
  - Bóveda `CUENTAS_QA_DENTISCAN.xlsx` preservada intacta con 2,611 filas.
