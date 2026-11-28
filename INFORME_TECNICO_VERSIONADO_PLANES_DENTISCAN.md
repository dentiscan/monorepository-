# INFORME TÉCNICO: IMPLEMENTACIÓN INTEGRAL DE VERSIONES DE PLANES CLÍNICOS, EDICIÓN INMUTABLE, PDF, CHAT Y ACEPTACIÓN DEL PACIENTE

**Proyecto:** DentiScan — Sistema de Diagnóstico y Planificación Odontológica Asistido por IA  
**Entorno:** QA / Testing (`dentiscan_test_db:5433`, Gateway `:8005`, Clinic Service `:8003`)  
**Fecha de Certificación:** 07 de Noviembre de 2026  
**Referencia Figma:** Archivo **TP1-FIGMA**, Página **EXPORTACIONES**  

---

## 1. DECLARACIÓN DE CUMPLIMIENTO DE SEGURIDAD Y BÓVEDA KEEPASSXC

En estricta observancia del protocolo de gobernanza y gestión de credenciales de DentiScan:
- **Cero Texto Plano:** Ninguna contraseña, hash maestro ni token JWT sensible ha sido expuesto en texto plano en logs, código fuente, scripts ni reportes.
- **Bóveda Soberana:** Todas las pruebas automatizadas de integración contra el Gateway y microservicios obtuvieron sus credenciales dinámicamente desde el almacén local seguro `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx`, conservando el aislamiento respecto al repositorio Git.
- **Aislamiento de Base de Datos:** Todas las migraciones DDL y pruebas transaccionales se ejecutaron exclusivamente en el entorno de pruebas `dentiscan_test_db:5433` (superusuario de prueba `dentiscan_test_admin`), sin tocar la base principal de producción.

---

## 2. ALCANCE INTEGRAL DE LA SOLUCIÓN TÉCNICA

Se ha diseñado e implementado la solución definitiva y de nivel producción para la gestión del ciclo de vida de propuestas de tratamiento y presupuestos odontológicos en DentiScan:
1. **Series de Planes Independientes por Análisis/Radiografía:** Cada nuevo análisis radiográfico de una placa genera su propia serie clínica (`plan_id` único, versión inicial 1). Un nuevo análisis de otra placa no incrementa el contador ni invalida la serie de un caso previo.
2. **Versionado Inmutable dentro de la Misma Serie:** La edición de una propuesta ya emitida o aprobada clona el estado a un nuevo borrador $V_{n+1}$ conservando las versiones predecesoras $V_1, \dots, V_n$ inmutables en base de datos para auditoría médica legal.
3. **Sustitución Atómica al Emitir:** Al emitir $V_{n+1}$ (`POST /api/v1/budgets/{id}/send`), el backend transaccionalmente marca las versiones previas de la misma serie como `is_current = False`, `status = 'SUPERSEDED'`, `superseded_at = now()`, y `superseded_by_id = V_{n+1}.id`.
4. **Validación Atómica y Rechazo HTTP 409 Conflict:** Si un paciente intenta aceptar una versión sustituida/histórica (`is_current = False`), el endpoint `PATCH /api/v1/budgets/{id}/status` rechaza atómicamente la solicitud con código **HTTP 409 Conflict** y detalle tipado `BUDGET_SUPERSEDED`, devolviendo los datos de la versión vigente.
5. **Experiencia de Usuario en Chat Odontólogo (Figma O-013 / O-150):** La tarjeta de presupuesto enviada presenta los botones funcionales:
   - **«Enviar Plan (PDF)»** (`Key('o013_send_pdf_plan_btn_${msg.id}')`): conecta con la generación del informe clínico estructurado [O072ClinicalReportScreen](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o072_clinical_report_screen.dart).
   - **«Editar plan»** (`Key('o013_edit_plan_btn_${msg.id}')`): abre el editor [O011TreatmentPlanScreen](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o011_treatment_plan_screen.dart) para publicar una nueva versión $V_{n+1}$.
6. **Experiencia de Usuario en Chat Paciente (Figma P-081):**
   - Las versiones sustituidas muestran el badge `PLAN SUSTITUIDO` y `NO VIGENTE`.
   - El botón de aceptación es reemplazado por `Versión no vigente (Ver versión N)`.
   - Al pulsarlo, o al recibir 409 Conflict del backend, se despliega el **Modal P-065** («Hay una nueva versión del presupuesto»).
7. **Modal Oficial P-065 (Figma 1984:980):**
   - Bloque comparativo de versión anterior (no aceptable) vs versión vigente (importe y esperando aprobación).
   - Botón **«Revisar versión [N]»** (`p065_review_current_version_btn`): abre la revisión P-074 de la propuesta vigente.
   - Botón **«Consultar plan»** (`p065_view_historical_plan_btn`): permite inspeccionar la propuesta histórica en modo solo lectura.

---

## 3. MAPEO DE PANTALLAS Y NODOS FIGMA OFICIALES (TP1-FIGMA / EXPORTACIONES)

El diseño y flujo respetan estrictamente los 30 nodos referenciados en Figma:

### A. Pantallas del Odontólogo (11 Nodos)
| Identificador | Nodo Figma | Pantalla / Componente | Rol en la Solución |
|---|---|---|---|
| **O-011** | `1984:65903` | Generar Plan de Tratamiento | Carga de tratamientos, edición de precios y clonación a borrador $V_{n+1}$ |
| **O-012** | `1984:65796` | Presupuesto de Tratamiento | Validación de duración, descuento y emisión formal hacia el chat |
| **O-013** | `1984:73717` | Chat Odontólogo con Tarjeta | Tarjeta de presupuesto con botones «Enviar Plan (PDF)» y «Editar plan» |
| **O-023** | `1984:73640` | Historial Clínico Paciente | Consolidación de hallazgos y evolución odontológica |
| **O-064** | `1984:66013` | Añadir Tratamiento Adicional | Inclusión de procedimientos complementarios al plan |
| **O-071** | `1984:74497` | Orden Clínica | Emisión de órdenes operativas |
| **O-072** | `1984:73612` | Reporte Clínico PDF | Previsualización formal del informe clínico odontológico con hash SHA-256 |
| **O-096** | `1984:65489` | Odontograma Paciente | Registro topográfico y trazabilidad de piezas tratadas |
| **O-132** | `1984:73730` | Reporte Preparado | Estado de informe listo para descarga o envío por mensajería |
| **O-150** | `1984:73668` | Chat Odontólogo Presupuesto Enviado | Visualización de la versión emitida con badge de estado |
| **O-079** | `1984:73833` | Catálogo de Procedimientos | Catálogo maestro de precios de referencia |

### B. Pantallas del Paciente (19 Nodos)
| Identificador | Nodo Figma | Pantalla / Componente | Rol en la Solución |
|---|---|---|---|
| **P-081** | `1984:48654` | Chat del Paciente con Presupuesto | Tarjeta de plan con badge `PLAN APROBADO` o `PLAN SUSTITUIDO` |
| **P-065** | `1984:980` | Modal Presupuesto Desactualizado | Diálogo «Hay una nueva versión del presupuesto» |
| **P-016** | `1984:1251` | Chat con la Clínica | Hilo bidireccional en tiempo real con recepción de presupuestos |
| **P-064** | `1984:1008` | Confirmación de Tratamiento | Notificación de confirmación tras aceptación del paciente |
| **P-074** | `1984:1041` | Plan de Tratamiento del Paciente | Desglose de procedimientos incluidos y total formal |
| **P-075** | `1984:699` | Revisión del Plan Vigente | Diálogo modal de consentimiento y confirmación |
| **P-076** | `1984:48837` | Plan Aceptado | Modal de confirmación exitosa con botón a pagos |
| **P-078** | `1984:1054` | Detalle del Plan de Tratamiento | Ficha médica del plan en el expediente |
| **P-082** | `1984:48451` | Vista de Presupuesto en Chat | Componente de burbuja interactiva |
| **P-083** | `1984:48900` | Detalle de Procedimiento | Ficha del tratamiento dental seleccionado |
| **P-007** | `1984:48571` | Dashboard del Paciente | Resumen de estado clínico y notificaciones |
| **P-011** | `1984:1237` | Mis Escaneos | Historial consolidado de radiografías y evaluaciones |
| **P-022** | `1984:48775` | Módulo de Citas | Agendamiento relacionado a procedimientos aceptados |
| **P-028** | `1984:48321` | Resumen Financiero | Estado de cuenta de tratamientos aprobados |
| **P-026** | `1984:952` | Módulo de Pagos | Pasarela y métodos de pago registrados |
| **P-027** | `1984:1024` | Pasarela de Pago | Confirmación de cuota o pago integral |
| **P-059** | `1984:48837` | Compartir Evaluación | Envío de escaneos a la clínica |
| **P-060** | `1984:1117` | Evaluación Enviada | Confirmación de compartición intraoral |
| **P-018** | `1984:927` | Detalle de Evaluación | Ficha clínica de IA |

---

## 4. MODELO DE DATOS Y MIGRACIÓN RELACIONAL (ALEMBIC 0017)

Se aplicó la migración `backend/clinic_service/alembic/versions/0017_v17_add_budget_versioning_and_plan_series.py` sobre `clinic_schema.treatment_budgets` en PostgreSQL QA (`dentiscan_test_db`):

```sql
-- Estructura de versionado y series en clinic_schema.treatment_budgets
ALTER TABLE clinic_schema.treatment_budgets
    ADD COLUMN plan_id UUID,
    ADD COLUMN parent_budget_id UUID REFERENCES clinic_schema.treatment_budgets(id) ON DELETE SET NULL,
    ADD COLUMN radiograph_id UUID,
    ADD COLUMN analysis_id VARCHAR(100),
    ADD COLUMN is_current BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN superseded_at TIMESTAMP WITH TIME ZONE,
    ADD COLUMN superseded_by_id UUID REFERENCES clinic_schema.treatment_budgets(id) ON DELETE SET NULL,
    ADD COLUMN metadata_json TEXT;

-- Índices de alta velocidad para resolución de vigencia y series
CREATE INDEX ix_clinic_treatment_budgets_plan_id ON clinic_schema.treatment_budgets(plan_id);
CREATE INDEX ix_clinic_treatment_budgets_is_current ON clinic_schema.treatment_budgets(is_current);
CREATE INDEX ix_clinic_treatment_budgets_radiograph_id ON clinic_schema.treatment_budgets(radiograph_id);

-- Backfill de coherencia: los presupuestos previos heredan plan_id = id
UPDATE clinic_schema.treatment_budgets SET plan_id = id WHERE plan_id IS NULL;
```

---

## 5. REGLAS DE NEGOCIO Y LÓGICA DE VERSIONADO CLÍNICO

```mermaid
stateDiagram-v2
    [*] --> Draft_V1: Odontólogo genera Plan A (Análisis 1)
    Draft_V1 --> Sent_V1: Emisión formal a Chat (is_current=True, version=1)
    
    state "Edición Odontológica" as Edit {
        Sent_V1 --> Draft_V2: Editar plan clona a borrador V2 (plan_id idéntico)
        note right of Draft_V2: Mientras V2 es DRAFT, V1 sigue siendo vigente
    }
    
    Draft_V2 --> Sent_V2: Odontólogo emite V2
    Sent_V2 --> V1_Superseded: Sustitución Atómica
    state V1_Superseded {
        [*] --> Inmutable: is_current=False, status='SUPERSEDED'
    }
    
    state "Acciones del Paciente" as PatientActions {
        V1_Superseded --> HTTP_409_Conflict: Paciente intenta aceptar V1
        HTTP_409_Conflict --> Modal_P065: Frontend despliega P-065
        Modal_P065 --> Revision_V2: «Revisar versión 2» (P-074)
        Revision_V2 --> Approved_V2: Confirmar Aceptación (HTTP 200)
        Modal_P065 --> ReadOnly_V1: «Consultar plan» (Solo Lectura)
    }
    
    Sent_V2 --> Approved_V2: Paciente acepta V2 directamente
    Approved_V2 --> Modal_P076: Confirmación Formal (Figma P-076)
```

1. **Series independientes por análisis:**
   - Si se analiza la radiografía de una arcada (Análisis 1), se crea una serie independiente con `plan_id = UUID_A` y `version = 1`.
   - Si el paciente tiene otra placa (ej. endodoncia, Análisis 2), se genera `plan_id = UUID_B` y `version = 1`. Ambas series coexisten como vigentes (`is_current = True`) sin interferir entre sí.
2. **Edición inmutable:**
   - Al pulsar «Editar plan» en una propuesta emitida (`status != 'DRAFT'`), el sistema no sobreescribe la fila en base de datos.
   - Crea un nuevo registro con `parent_budget_id = V1.id`, el mismo `plan_id`, y calcula automáticamente `version = max(version) + 1` (Versión 2).
3. **Sustitución atómica:**
   - Al llamar a `POST /api/v1/budgets/{v2}/send`, la transacción de base de datos actualiza simultáneamente todas las versiones anteriores de esa serie (`plan_id == v2.plan_id AND id != v2.id`) estableciendo:
     - `is_current = False`
     - `status = 'SUPERSEDED'`
     - `superseded_at = now()`
     - `superseded_by_id = v2.id`
4. **Rechazo Atómico HTTP 409 Conflict:**
   - Si entra una solicitud `PATCH /api/v1/budgets/{v1}/status` con `status = 'APPROVED'` y el presupuesto tiene `is_current == False` o `status == 'SUPERSEDED'`, el backend aborta la transacción y responde con HTTP 409 y detalle `BUDGET_SUPERSEDED`.
5. **Auditoría y Consentimiento:** Si una versión ya fue aceptada (`status = 'APPROVED'`), su fecha `approved_at` y estado legal quedan blindados. La creación de una nueva versión no borra el consentimiento previo, sino que crea un anexo o sustitución consentida formalmente.

---

## 6. ENDPOINTS DEL GATEWAY Y MICROSERVICIO DE CLÍNICAS

| Método | Endpoint | Rol Mínimo | Descripción |
|---|---|---|---|
| `POST` | `/api/v1/patients/{patient_id}/budgets` | `DENTIST` | Crea un presupuesto borrador. Si se envía `plan_id` o `parent_budget_id`, calcula automáticamente la versión sucesora dentro de la serie. |
| `POST` | `/api/v1/budgets/{budget_id}/send` | `DENTIST` | Emite formalmente el presupuesto y marca atómicamente las versiones previas de la serie como `SUPERSEDED` e `is_current = False`. |
| `PATCH` | `/api/v1/budgets/{budget_id}/status` | `PATIENT` / `DENTIST` | Actualiza el estado. Si se intenta aprobar una versión sustituida, responde **HTTP 409 Conflict** (`BUDGET_SUPERSEDED`). |
| `GET` | `/api/v1/budgets/{budget_id}/current-version` | `PATIENT` / `DENTIST` | Resuelve y retorna directamente la versión vigente de la serie a la que pertenece el presupuesto consultado. |
| `GET` | `/api/v1/budgets/{budget_id}/report` | `PATIENT` / `DENTIST` | Obtiene el reporte clínico consolidado para previsualización y exportación en PDF. |

---

## 7. COMPONENTES FRONTEND FLUTTER IMPLEMENTADOS

### A. Repositorio y Modelos (`budget_repository.dart`)
- **[TreatmentBudgetModel](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/data/budget_repository.dart#L56-L150):** Incorpora campos `planId`, `parentBudgetId`, `radiographId`, `analysisId`, `isCurrent`, `supersededAt`, `supersededById` y `metadataJson`.
- **`createBudget`:** Admite enlace explícito a serie mediante `planId` y `parentBudgetId`. En modo mock simula la correlación de versión por serie.
- **`sendBudget`:** Sustituye versiones precedentes de la misma serie.
- **`updateBudgetStatus`:** Captura e implementa la validación 409 Conflict.
- **`getCurrentBudgetVersion`:** Consulta al endpoint `/api/v1/budgets/{id}/current-version`.

### B. Chat del Odontólogo y Paciente (`o070_patient_chat_screen.dart`)
- **Vista Odontólogo (O-013 / O-150):**
  - Botón **«Enviar Plan (PDF)»** (`Key('o013_send_pdf_plan_btn_${msg.id}')`): navega a [O072ClinicalReportScreen](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o072_clinical_report_screen.dart) inyectando los datos del presupuesto, radiografía y metadatos clínicos.
  - Botón **«Editar plan»** (`Key('o013_edit_plan_btn_${msg.id}')`): navega a [O011TreatmentPlanScreen](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o011_treatment_plan_screen.dart) cargando la propuesta para emitir $V_{n+1}$.
- **Vista Paciente (P-081):**
  - Detección reactiva de versión sustituida en tiempo real (por metadata del mensaje, historial del chat o respuesta 409).
  - Tarjetas sustituidas se muestran atenuadas con badge `PLAN SUSTITUIDO` y etiqueta `NO VIGENTE`.
  - Botón principal de versión no vigente: `Versión no vigente (Ver versión N)`.
  - Al pulsarlo, abre el diálogo modal P-065.

### C. Modal Oficial P-065 (`p065_outdated_plan_modal.dart`)
- Cumple 100% con el diseño oficial Figma (nodo `1984:980`):
  - Encabezado con icono de actualización circular ámbar.
  - Título: *«Hay una nueva versión del presupuesto»*.
  - Subtítulo: *«La propuesta anterior queda sin vigencia y debe revisarse de nuevo.»*.
  - Tarjeta de versiones: Versión anterior tachada (*No aceptable · Sustituida*) vs Versión vigente (*Esperando tu aprobación*, importe real S/).
  - Botón principal `p065_review_current_version_btn`: *«Revisar versión [N]»* $\rightarrow$ abre diálogo de consentimiento formal P-074.
  - Botón secundario `p065_view_historical_plan_btn`: *«Consultar plan (Versión [N])»* $\rightarrow$ abre diálogo en modo solo lectura informativo sin opciones de pago ni aceptación.

---

## 8. MATRIZ DE PRUEBAS AUTOMATIZADAS Y VERIFICACIÓN EN VIVO

```
========================================================================================
SUITE DE PRUEBAS                           RESULTADO   TIEMPO    COBERTURA CLAVE
========================================================================================
scratch/test_budget_versioning_and_series.py  PASS     1.8s      Series A y B independientes (v1 y v1)
                                                                 Creación V2 (misma serie, borrador)
                                                                 Emisión V2 -> V1 SUPERSEDED
                                                                 Rechazo HTTP 409 Conflict en V1
                                                                 Resolución GET /current-version -> V2
                                                                 Aceptación V2 -> HTTP 200 APPROVED
----------------------------------------------------------------------------------------
test/p065_budget_versioning_and_chat_flow_test.dart PASS 4/4  1.9s  O-013 Botones PDF y Editar
                                                                 P-081 Badge PLAN SUSTITUIDO
                                                                 Modal P-065 render y navegación
                                                                 Consulta histórica en solo lectura
                                                                 Rechazo 409 abre P-065 dinámicamente
----------------------------------------------------------------------------------------
test/p081_patient_budget_card_flow_test.dart      PASS 3/3    1.8s  Flujo P-081 -> P-074 -> P-076
----------------------------------------------------------------------------------------
test/chat_budget_card_flow_test.dart              PASS 5/5    1.9s  Inmutabilidad histórica y formatos
========================================================================================
TOTAL: 100% DE PRUEBAS PASARON SATISFACTORIAMENTE (0 FALLOS, 0 REGRESIONES)
========================================================================================
```

---

## 9. REGISTRO DE EVIDENCIAS VISUALES GENERADAS

Las capturas de pantalla de alta fidelidad fueron renderizadas con fuentes nativas y guardadas en `docs/screenshots/`:

1. **`212_o013_dentist_chat_buttons.png`:** Tarjeta en la cuenta del odontólogo mostrando «Enviar Plan (PDF)» y «Editar plan».
2. **`213_p081_patient_chat_superseded_card.png`:** Tarjeta en la cuenta del paciente mostrando la versión 1 sustituida con badge ámbar `PLAN SUSTITUIDO`, etiqueta `NO VIGENTE` y botón `Versión no vigente (Ver versión 2)`, junto a la versión 2 vigente.
3. **`214_p065_outdated_plan_modal.png`:** Modal oficial Figma P-065 con comparación de Versión 1 no aceptable vs Versión 2 vigente y botones de acción.
4. **`215_p065_historical_plan_readonly_modal.png`:** Modal de consulta histórica en modo solo lectura.

---

## 10. CONCLUSIONES Y ESTADO DEL SISTEMA

1. **Inmutabilidad y Trazabilidad:** El flujo de presupuestos de DentiScan cuenta ahora con un motor de versionado de grado médico, donde cada modificación genera un registro histórico inmutable, impidiendo alteraciones sobre consentimientos ya otorgados.
2. **Robustez Transaccional:** La combinación de sustitución atómica en base de datos y la barrera de seguridad HTTP 409 Conflict garantiza que ningún paciente pueda aceptar o pagar accidentalmente una propuesta desactualizada.
3. **Fidelidad Figma:** Los flujos y pantallas de O-011, O-012, O-013, O-072, O-150, P-016, P-065, P-074, P-076 y P-081 operan en perfecta armonía con los requerimientos de diseño de DentiScan.
4. **Listo para Producción:** El código se encuentra totalmente probado, libre de errores de análisis (`flutter analyze` limpio) y verificado con pruebas en vivo de base de datos y widget testing.

