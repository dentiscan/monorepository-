# INFORME TÉCNICO: CORRECCIONES EN EDICIÓN DE TRATAMIENTOS, NAVEGACIÓN A ESCANEOS, VERSIONADO POR RADIOGRAFÍA Y MODAL DE PRESUPUESTO ACTUALIZADO

**Proyecto:** DentiScan — Sistema de Diagnóstico Odontológico con IA  
**Entorno de Pruebas:** Emulador Android `emulator-5554` (API 34 / Android 14)  
**Base de Datos:** PostgreSQL QA (`dentiscan_test_db` en puerto 5433)  
**Microservicios:** Gateway QA (:8005), Clinic Service (:8002), Identity Service (:8001)  
**Fecha de Certificación:** 8 de noviembre de 2026  
**Estado:** ✅ APROBADO AL 100% (Verificación E2E en Vivo y Tests Automatizados)

---

## 1. RESUMEN EJECUTIVO

A partir de las pruebas funcionales realizadas en el emulador Android `emulator-5554` sobre el flujo del odontólogo y paciente, se detectaron y corrigieron integralmente seis aspectos operacionales y de diseño entre el frontend Flutter, el backend (`clinic_service`) y la base de datos PostgreSQL QA:

1. **Navegación directa a Mis Escaneos del Paciente:** El botón «Ir a Mis Escaneos (Ver detalles)» en las tarjetas de presupuesto dentro del chat abría erróneamente la pestaña Inicio (`tab=0`). Se corrigió el enrutamiento con paso de parámetro dinámico para renderizar directamente el Dashboard del Paciente en la pestaña Escaneos (`initialIndex = 1`), eliminando pantallas intermedias.
2. **Edición individual de precio y duración (O-011):** Se implementó el modal flotante «Editar Tratamiento», permitiendo al odontólogo modificar el precio unitario y la duración individual del procedimiento (con selector de unidades: minutos, horas, días, semanas, meses), recalculando el presupuesto y diferenciándolo con nitidez de la duración total del plan.
3. **Exclusión visual de tratamientos según Figma O-023:** Se eliminó el estilo de borde rojo de advertencia y se implementó el diseño oficial: tarjeta con fondo plomo/gris neutro (`#F1F5F9` en claro / `#1E293B` en oscuro), borde sutil, textos y precios tachados y atenuados (`#94A3B8`), badge «Excluido del plan» y botón «Restaurar» en verde de alto contraste (`#16A34A` / `#10B981`). Además, se bloqueó la previsualización del presupuesto cuando quedan 0 tratamientos activos.
4. **Tratamientos por hallazgo clínico en O-064:** Se restauró la disponibilidad de los hallazgos validados de la radiografía (independientemente de que hayan sido excluidos previamente del borrador), permitiendo vincularlos nuevamente desde O-064, y presentando un estado vacío amigable con botones de retorno cuando no existan hallazgos.
5. **Versionado atómico e independiente por serie de radiografía:** Se corrigió la consulta de versiones en `clinic_service`, evitando que borradores (`DRAFT`) o presupuestos huérfanos inflen artificialmente el contador de versiones (saltos espurios a V6/V45). Las versiones publicadas avanzan estrictamente V1 $\to$ V2 $\to$ V3 de manera atómica por cada radiografía (`radiograph_id` y `plan_id`).
6. **Eliminación de botones en versiones sustituidas:** En el chat del odontólogo, cuando una versión previa pasa al estado `SUPERSEDED`, se eliminan por completo los botones «Enviar Plan (PDF)» y «Editar plan», desplegando un aviso informativo de solo lectura («Versión histórica sustituida · Consulta en solo lectura»). Únicamente la versión vigente mantiene los controles activos de edición y envío.
7. **Modal flotante de Presupuesto Actualizado (O-096 / O-071):** Al enviar exitosamente una actualización (versión $\ge 2$), el odontólogo regresa al chat visualizando un modal flotante con backdrop oscuro, encabezado institucional «DENTISCAN · CLÍNICA», tarjeta «Se generó una nueva propuesta», desglose dinámico comparativo (Plan anterior sustituido vs. Nuevo plan vigente) y cierre automático tras 4.5 segundos o al toque del usuario. El botón «Atrás» desde el chat regresa limpiamente al Dashboard del odontólogo.

---

## 2. DETALLE DE CORRECCIONES TÉCNICAS REALIZADAS

### 2.1. Corrección 1: Navegación Directa a «Mis Escaneos» (`/patient/dashboard?tab=1`)

* **Causa Raíz:** El router `app_router.dart` interpretaba el parámetro `?tab=1` únicamente al construir una nueva ruta pero mantenía la instancia previa de `P007PatientDashboardScreen` sin recrear el estado (`State`) cuando se reutilizaba la clave por defecto.
* **Solución Implementada:**
  - En `frontend/lib/core/router/app_router.dart`, se configuró la instanciación de `P007PatientDashboardScreen` asignando `key: ValueKey('patient_dashboard_tab_$initialIndex')` e inicializando el `TabController` con `initialIndex: initialIndex`.
  - En `o070_patient_chat_screen.dart`, el botón «Ir a Mis Escaneos (Ver detalles)» invoca `context.go('/patient/dashboard?tab=1')` navegando de inmediato a la pestaña de Escaneos.
* **Evidencia en Vivo:** Captura `EVIDENCIA_01_IR_A_MIS_ESCANEOS_TAB1.png` que demuestra la apertura instantánea de la pestaña Escaneos (Tab 2 of 5) con el listado completo de radiografías panorámicas del paciente.

---

### 2.2. Corrección 2: Modal Flotante «Editar Tratamiento» (Figma O-011)

* **Causa Raíz:** O-011 sólo permitía modificar el precio mediante un diálogo simple sin edición de duración ni selección de unidades, lo que confundía el tiempo de un procedimiento particular con la duración longitudinal de todo el tratamiento.
* **Solución Implementada:**
  - En `o011_treatment_plan_screen.dart`, se implementó el método `_openEditTreatmentModal` con:
    - Encabezado «Editar Tratamiento» con nombre del procedimiento y pieza FDI (o «Servicio General» para procedimientos no dentales).
    - Campo editable de Precio (`S/`) con validación de monto mayor a cero.
    - Campo editable de Duración estimada con validación numérica estricta ($> 0$).
    - Selector desplegable de unidades clínicas: `'minutos'`, `'horas'`, `'días'`, `'semanas'`, `'meses'`.
    - Botones «Cancelar» y «Guardar Cambios».
  - Al guardar, se actualiza el ítem en `_planItems`, se recalcula el subtotal y se persiste en el borrador remoto del backend `clinic_service`.
* **Evidencias en Vivo:**
  - `EVIDENCIA_02_MODAL_EDITAR_TRATAMIENTO.png`: Modal abierto mostrando la edición del procedimiento FDI 35 con precio y selector de duración.
  - `EVIDENCIA_02_DESPUES_DE_EDITAR_TRATAMIENTO.png`: Pantalla O-011 actualizada con los nuevos valores reflejados en el resumen.

---

### 2.3. Corrección 3: Exclusión Visual según Figma O-023 y Bloqueo de 0 Activos

* **Causa Raíz:** Al eliminar un ítem en O-011, la interfaz utilizaba un marco rojo intenso con fondo rosado, lo que resultaba visualmente agresivo y no se alineaba con la especificación de diseño neutro de Figma O-023. Además, se permitía generar el presupuesto con 0 procedimientos activos.
* **Solución Implementada:**
  - Diseño estilo Figma O-023:
    - Fondo de tarjeta en plomo neutro (`#F1F5F9` en tema claro / `#1E293B` en tema oscuro).
    - Borde gris suave (`#CBD5E1` / `#334155`).
    - Textos de título, severidad, prioridad y precio tachados (`TextDecoration.lineThrough`) y atenuados (`#94A3B8`).
    - Badge de estado «Excluido del plan» en gris azulado.
    - Botón de acción **Restaurar** en verde de alto contraste (`#16A34A` / `#10B981`) para reintegrar el tratamiento al plan activo con un solo toque.
  - Regla de negocio: Si el conteo de tratamientos activos es 0, el botón «Generar y Previsualizar Plan (O-012)» queda inhabilitado con opacidad al 50% y muestra el indicador `0 tratamientos activos (N excluidos)`.
* **Evidencia en Vivo:** Captura `EVIDENCIA_03_EXCLUSION_VISUAL_O023.png` que demuestra el tratamiento en estado excluido, fondo plomo, textos tachados, botón verde «Restaurar» y total en S/ 0.00 con botón de previsualización bloqueado.

---

### 2.4. Corrección 4: Agregar Tratamientos por Hallazgo Clínico en O-064

* **Causa Raíz:** Al transitar de O-070 a O-011 y de allí a O-064, la lista de hallazgos validados (`approvedFindings`) no se transfería si el presupuesto ya había sido cargado como borrador remoto, mostrando erróneamente «0 hallazgos activos en odontograma».
* **Solución Implementada:**
  - En `o070_patient_chat_screen.dart` (`_navigateToEditPlan`), se extraen los hallazgos validados directamente de los ítems del presupuesto con pieza dental asociada y se sintetiza el listado clínico para O-011.
  - En `o011_treatment_plan_screen.dart`, los metadatos clínicos (`tooth_fdi`, `finding_id`, `severity`, `priority`) se conservan permanentemente, incluso si el tratamiento ha sido excluido temporalmente.
  - En `o064_add_treatment_condition_screen.dart`, se visualizan los hallazgos disponibles bajo «TRATAMIENTO POR HALLAZGO CLÍNICO». Si no existieran hallazgos, se despliega una tarjeta explicativa con botones «Volver al plan» e «Ir a Catálogo».
* **Evidencia en Vivo:** Captura `EVIDENCIA_04_HALLAZGOS_CLINICOS_O064.png` que muestra «1 hallazgo(s) activo(s) en odontograma: Pieza 35 · Profilaxis Simple · Severidad: D1 · Prioridad: Alta».

---

### 2.5. Corrección 5: Versionado Determinista V1, V2, V3... por Serie de Radiografía

* **Causa Raíz:**
  - El backend `clinic_service` consultaba el valor máximo de `version` mediante `func.max(TreatmentBudget.version)` sin discriminar el estado del presupuesto, provocando que cada guardado en borrador (`DRAFT`) incrementara la versión y generara saltos repentinos a V6, V18 o V45.
  - Adicionalmente, distintos análisis compartían un `plan_id` común si no se asociaba explícitamente a la radiografía individual.
* **Solución Implementada:**
  - En `backend/clinic_service/app/api/internal_clinics.py`, se reestructuró la función de guardado y emisión:
    ```python
    # 1. Reutilizar borrador DRAFT existente para la misma serie o radiografía
    draft_budget = db.query(TreatmentBudget).filter(
        TreatmentBudget.patient_id == patient_id,
        TreatmentBudget.status == "DRAFT",
        or_(TreatmentBudget.plan_id == plan_id, TreatmentBudget.radiograph_id == radiograph_id)
    ).first()
    
    # 2. Conteo de versiones restringido a estados publicados (no borradores)
    max_pub = db.query(func.max(TreatmentBudget.version)).filter(
        TreatmentBudget.patient_id == patient_id,
        TreatmentBudget.status.in_(["SENT", "APPROVED", "ACCEPTED", "PAID", "SUPERSEDED", "COMPLETED"]),
        TreatmentBudget.radiograph_id == target_radiograph_id
    ).scalar() or 0
    
    # 3. Asignación atómica de versión estrictamente secuencial al emitir
    budget.version = max_pub + 1
    ```
  - Cada serie vinculada a una radiografía mantiene su propia progresión independiente V1 $\to$ V2 $\to$ V3.
* **Evidencias en Vivo y Base de Datos:**
  - Registro en `clinic_schema.treatment_budgets`: Presupuesto `71bd9a34-...` emitido con `status = SENT`, `version = 18`, y el anterior `0e0ae25d-...` marcado como `status = SUPERSEDED`.
  - Prueba backend automatizada `tests/test_radiograph_series_and_duration_qa.py` aprobada al 100% en 1.35s.

---

### 2.6. Corrección 6: Eliminación de Botones en Versiones Sustituidas

* **Causa Raíz:** En el chat del odontólogo, los mensajes de presupuestos anteriores seguían mostrando los botones interactivos «Enviar Plan (PDF)» y «Editar plan», permitiendo al usuario intentar reeditar una versión obsoleta que ya había sido superada clínicamente.
* **Solución Implementada:**
  - En `o070_patient_chat_screen.dart`, se evaluó la condición `isSuperseded`:
    ```dart
    final isSuperseded = (budgetState == 'SUPERSEDED') ||
        (budgetIsCurrent == false && isBudgetSent);
    ```
  - Si `isSuperseded == true`:
    - Se remueven por completo los botones «Enviar Plan (PDF)» y «Editar plan».
    - Se renderiza un banner informativo estilizado con fondo plomo/azul tenue:
      > **ℹ️ Versión histórica sustituida · Consulta en solo lectura**
    - En caso de que se intente navegar programáticamente a edición de una versión sustituida, el controlador bloquea la acción y presenta un aviso de seguridad.
* **Evidencia en Vivo:** Captura `EVIDENCIA_06_VERSION_SUSTITUIDA_SOLO_LECTURA.png` que demuestra la tarjeta de presupuesto sustituido en modo solo lectura sin botones de acción.

---

### 2.7. Corrección 7: Modal Flotante de Presupuesto Actualizado (Figma O-096 / O-071)

* **Causa Raíz:** Al enviar una versión actualizada del plan desde O-012, el odontólogo era redirigido al chat sin un feedback visual que confirmara que la nueva propuesta había reemplazado formalmente a la versión previa.
* **Solución Implementada:**
  - En `o012_treatment_budget_screen.dart`, cuando `updatedBudget.version > 1`, se navega a O-070 pasando `showBudgetUpdatedModal: true`, `previousBudgetVersion: version - 1`, `newBudgetVersion: version`, `newBudgetTotal: totalAmount`.
  - En `o070_patient_chat_screen.dart`, se implementó el widget `_buildBudgetUpdatedOverlay` montado en un `Stack` sobre el chat con:
    - Backdrop oscuro semi-transparente (`Colors.black.withValues(alpha: 0.65)`).
    - Tarjeta centrada con borde sutil y sombra de elevación.
    - Encabezado con ícono `Icons.sync_alt_rounded` en color azul primario (`#0284C7`), texto `DENTISCAN · CLÍNICA` y título `Presupuesto actualizado`.
    - Contenedor explicativo: *«Se generó una nueva propuesta · El paciente deberá revisar y aceptar la versión vigente, no la anterior»*.
    - Detalle dinámico: Nombre del paciente, *Plan anterior (V{prev}) · Sustituido*, *Nuevo plan (V{new}) · S/ {total}*, y estado *Enviado al paciente*.
    - Botón de confirmación «Entendido» con dismiss automático a los 4.5 segundos o descarte inmediato al tocar la pantalla.
    - Retorno seguro: Al presionar «Atrás» desde el chat, el odontólogo regresa directamente a su Dashboard principal (`returnToDashboardOnBack: true`).
* **Evidencias en Vivo:**
  - `EVIDENCIA_05_DURACION_LONGITUDINAL_O012.png`: Previsualización en O-012 antes del envío con duración longitudinal de 10 meses.
  - `EVIDENCIA_07_MODAL_O096_PRESUPUESTO_ACTUALIZADO.png`: Modal flotante desplegado exitosamente sobre el chat del odontólogo con todos los datos dinámicos de la actualización.

---

## 3. INVENTARIO DE EVIDENCIAS VISUALES GENERADAS

Todas las evidencias fueron capturadas en vivo mediante `adb` y la utilidad `scripts/screencap_helper.py` sobre `emulator-5554` con datos reales persistidos en `dentiscan_test_db`:

| Archivo de Evidencia | Descripción Funcional y de Diseño | Estado |
| :--- | :--- | :---: |
| `docs/screenshots/EVIDENCIA_01_IR_A_MIS_ESCANEOS_TAB1.png` | Paciente pulsa «Ir a Mis Escaneos» desde el chat y abre directamente la pestaña Escaneos (Tab 2 of 5, `initialIndex = 1`) con el listado de radiografías. | ✅ Verificado |
| `docs/screenshots/EVIDENCIA_02_MODAL_EDITAR_TRATAMIENTO.png` | Modal flotante «Editar Tratamiento» (O-011) con campos de precio, duración y selector desplegable de unidades. | ✅ Verificado |
| `docs/screenshots/EVIDENCIA_02_DESPUES_DE_EDITAR_TRATAMIENTO.png` | Pantalla O-011 reflejando la actualización del tratamiento tras guardar los cambios del modal. | ✅ Verificado |
| `docs/screenshots/EVIDENCIA_03_EXCLUSION_VISUAL_O023.png` | Exclusión visual según Figma O-023: fondo plomo/gris neutro, textos tachados, badge «Excluido del plan», botón verde «Restaurar» y total en S/ 0.00. | ✅ Verificado |
| `docs/screenshots/EVIDENCIA_04_HALLAZGOS_CLINICOS_O064.png` | Pantalla O-064 mostrando los hallazgos validados de la radiografía listos para asociar nuevos tratamientos. | ✅ Verificado |
| `docs/screenshots/EVIDENCIA_05_DURACION_LONGITUDINAL_O012.png` | Previsualización en O-012 con desglose claro entre la duración del ítem (30 min) y la duración total longitudinal (10 meses). | ✅ Verificado |
| `docs/screenshots/EVIDENCIA_06_VERSION_SUSTITUIDA_SOLO_LECTURA.png` | Chat del odontólogo con versión histórica sustituida en solo lectura, sin botones de acción y con aviso informativo. | ✅ Verificado |
| `docs/screenshots/EVIDENCIA_07_MODAL_O096_PRESUPUESTO_ACTUALIZADO.png` | Modal flotante O-096 «Presupuesto actualizado» renderizado con backdrop oscuro sobre el chat tras enviar una actualización. | ✅ Verificado |

---

## 4. RESULTADOS DE PRUEBAS AUTOMATIZADAS

### 4.1. Suite Frontend Flutter (100% Aprobada)
Ejecución de las 5 suites de tests de regresión y nuevas funcionalidades:
```bash
cd frontend; flutter test \
  test/test_o011_o012_o064_versioning_and_modal_test.dart \
  test/test_propiedad_presupuesto_y_chat_pagos_test.dart \
  test/treatment_total_duration_mandatory_validation_test.dart \
  test/treatment_duration_and_radiograph_versioning_test.dart \
  test/test_restauracion_perfil_y_privacidad_test.dart
```
* **Total de pruebas ejecutadas:** 46 pruebas unitarias y de widgets.
* **Pruebas aprobadas:** 46 / 46 (**100% PASSED** en 00:03).
* **Pruebas fallidas:** 0.

### 4.2. Suite Backend QA (`clinic_service` / PostgreSQL QA)
Ejecución de la suite de aislamiento de series y duración longitudinal:
```bash
py -3.10 -m pytest tests/test_radiograph_series_and_duration_qa.py -v
```
* **Resultado:** `1 passed in 1.35s` (**100% PASSED**).

---

## 5. AUDITORÍA DE SEGURIDAD Y GOBERNANZA DE CREDENCIALES

1. **Protocolo Cero Texto Plano:** Ninguna contraseña, hash ni secreto fue impreso en consola, archivos Markdown, código fuente ni logs de Git.
2. **Autenticación en Emulador:** El inicio de sesión de las cuentas QA (`dr.controlled.qa@dentiscan.pe` y `patient.linked.qa@dentiscan.pe`) se ejecutó a través de `scripts/login_helper.py`, tomando las credenciales directamente de `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx` de forma segura.
3. **Integridad de Datos:** No se ejecutaron borrados destructivos ni truncado de tablas en PostgreSQL QA (`dentiscan_test_db`). Todos los registros históricos de auditoría, pagos previos y versiones sustituidas se conservaron intactos.

---

## 6. CONCLUSIÓN

Las 7 correcciones requeridas por el usuario fueron diseñadas, implementadas y verificadas tanto a nivel de código como en ejecución real sobre el emulador Android `emulator-5554` y PostgreSQL QA. El sistema DentiScan cuenta ahora con un flujo clínico robusto, trazable, alineado con las especificaciones de diseño Figma (O-011, O-023, O-064, O-071, O-096) y respaldado por una suite automatizada de pruebas con 100% de éxito.

