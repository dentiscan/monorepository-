# INFORME TÉCNICO: INCORPORACIÓN DE «ABRIR DOCUMENTO» EN REVISIÓN DEL PLAN VIGENTE (P-075) Y CONEXIÓN CON P-074

**Proyecto:** DentiScan — Plataforma Odontológica Inteligente  
**Módulo:** Comunicaciones Clínicas, Presupuestos y Plan de Tratamiento  
**Fecha:** 7 de Noviembre de 2026  
**Entorno de Verificación:** Local QA (FastAPI Gateway `:8005`, Clinic Service `:8002`, PostgreSQL QA `:5433`, Flutter 3.x)  
**Diseño de Referencia:** Figma TP1-FIGMA (Página EXPORTACIONES, Nodos P-075 `1984:1024`, P-074 `1984:1008`, P-064 `1984:952`, P-065 `1984:980`)  

---

## 1. RESUMEN EJECUTIVO DE LA IMPLEMENTACIÓN

Se ha implementado con éxito la extensión funcional y visual solicitada para el flujo de aceptación del plan de tratamiento en el chat del paciente (`o070_patient_chat_screen.dart`):

1. **Ventana Flotante de Revisión del Plan Vigente (Figma P-075):**  
   Se adaptó la interfaz modal para presentar una distribución vertical ergonómica con **tres botones independientes**:
   - **Confirmar Aceptación:** Botón primario verde (`#16A34A`) con icono de verificación para formalizar el consentimiento informado.
   - **Abrir documento:** Botón secundario contorneado azul (`#0284C7`) con icono de documento para auditar la propuesta médica completa.
   - **Cancelar:** Botón de texto discreto para desestimar el diálogo sin alterar el estado del plan.

2. **Pantalla Completa de Documento Clínico (Figma P-074):**  
   Se desarrolló la vista `p074_treatment_plan_document_screen.dart`, estructurada según las directrices médicas de la norma odontológica:
   - Identificación del plan, versión y paciente.
   - Desglose de procedimientos con pieza FDI, severidad clínica detectada por IA, duración estimada en minutos/horas y precio unitario.
   - Fecha de emisión clínica formateada (`DD/MM/AAAA`).
   - Monto total presupuestado y cláusula de consentimiento informado.
   - Barra de acciones inferior con dos rutas directas: **«Volver al chat»** (cierre sin aceptación) y **«Revisar y aceptar»** (reapertura inmediata de la ventana de confirmación).

3. **Ciclo de Navegación Coherente e Idempotente:**  
   Se diseñó un bucle asíncrono controlado (`while (keepInReviewLoop)`) que permite alternar entre el diálogo flotante y la pantalla de documento sin acumular rutas fantasma en el `Navigator` ni generar estados inconsistentes.

4. **Soporte de Resiliencia y Control de Concurrencia:**  
   Se mantiene la integración con el backend para capturar respuestas `HTTP 200 OK` (desplegando **P-064**) y `HTTP 409 Conflict` por versionado desactualizado (`BUDGET_SUPERSEDED`, desplegando **P-065**).

---

## 2. ARQUITECTURA DE PANTALLAS Y COMPARATIVA FIGMA

```mermaid
flowchart TD
    Chat["Chat del Paciente (P-081)<br/>Tarjeta PLAN APROBADO"] -->|"Tap: Aceptar Plan y Pagar"| ModalRev["Modal Flotante P-075<br/>Revisión del Plan Vigente"]
    
    ModalRev -->|"1. Confirmar Aceptación"| API["PUT /api/v1/budgets/:id/status (APPROVED)"]
    ModalRev -->|"2. Abrir documento"| ScreenP074["Pantalla Completa P-074<br/>Plan de Tratamiento"]
    ModalRev -->|"3. Cancelar"| Chat
    
    API -->|"200 OK"| ModalP064["Modal Flotante P-064<br/>¡Plan de tratamiento aceptado!"]
    API -->|"409 Conflict (SUPERSEDED)"| ModalP065["Modal Flotante P-065<br/>Plan actualizado"]
    
    ScreenP074 -->|"A. Volver al chat"| Chat
    ScreenP074 -->|"B. Revisar y aceptar"| ModalRev
```

| Componente | Tipo de Vista | Rol en el Flujo | Acciones Disponibles |
| :--- | :--- | :--- | :--- |
| **P-075 Modal** | Ventana flotante (`AlertDialog`) | Revisión ejecutiva previa a la firma clínica | • Confirmar Aceptación<br/>• Abrir documento<br/>• Cancelar |
| **P-074 Screen** | Pantalla completa (`Scaffold`) | Inspección exhaustiva de hallazgos y procedimientos | • Volver al chat (pop)<br/>• Revisar y aceptar (return true) |
| **P-064 Modal** | Ventana flotante (`AlertDialog`) | Notificación de éxito formal y enlace a pagos | • Continuar al pago<br/>• Consultar mi plan |
| **P-065 Modal** | Ventana flotante (`AlertDialog`) | Detección de versión desactualizada | • Ver nueva versión<br/>• Ver versión sustituida |

---

## 3. DETALLE DE IMPLEMENTACIÓN TÉCNICA

### 3.1. Pantalla de Documento Clínico (`P074TreatmentPlanScreen`)
Ubicación: `frontend/lib/features/communications/presentation/p074_treatment_plan_document_screen.dart`

- **Encabezado y Metadatos:**  
  Presenta el número legible del plan (`#TX-...`), número de versión (`Versión X`) y badge temático `Versión Vigente` en verde `#16A34A`.
- **Lista de Tratamientos Odontológicos:**  
  Mapea cada procedimiento extrayendo:
  - Nombre del tratamiento (`procedure_name`).
  - Nomenclatura dental FDI (`tooth_fdi` o `tooth_number`, ej. `Pieza FDI 35`).
  - Severidad detectada (`severity`, ej. `Leve`, `Moderada`, `Severa`).
  - Duración clínica estimada (`duration_formatted` o `treatment_duration_formatted`, ej. `30 minutos`).
  - Precio unitario en moneda nacional (`S/ XX.XX`).
- **Fecha de Emisión:**  
  Extraída de `created_at` o `sent_at` formateada en tiempo real mediante `Intl` o parseo estándar.
- **Barra Inferior Ergonómica:**  
  Utiliza botones accesibles mediante claves `Key('p074_back_to_chat_btn')` y `Key('p074_review_and_accept_btn')`.

### 3.2. Integración en el Chat (`O070PatientChatScreen`)
Ubicación: `frontend/lib/features/communications/presentation/o070_patient_chat_screen.dart`

El método `_onAcceptAndPayPressed` implementa el bucle de navegación:
```dart
bool keepInReviewLoop = true;
while (keepInReviewLoop) {
  if (!mounted) return;
  final action = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(children: const [
        Icon(Icons.check_circle_outline, color: Color(0xFF16A34A)),
        SizedBox(width: 8),
        Text('Revisión del Plan Vigente'),
      ]),
      content: SingleChildScrollView(
        child: Column(
          children: [
            // Resumen de tratamientos y total
            // Cláusula de consentimiento informado
            ElevatedButton(
              key: const Key('p081_confirm_acceptance_btn'),
              onPressed: () => Navigator.pop(ctx, 'CONFIRM'),
              child: const Text('Confirmar Aceptación'),
            ),
            OutlinedButton(
              key: const Key('p075_open_document_btn'),
              onPressed: () => Navigator.pop(ctx, 'OPEN_DOC'),
              child: const Text('Abrir documento'),
            ),
            TextButton(
              key: const Key('p081_cancel_review_btn'),
              onPressed: () => Navigator.pop(ctx, 'CANCEL'),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    ),
  );

  if (action == 'OPEN_DOC') {
    final wantsToReviewAgain = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => P074TreatmentPlanScreen(
          planId: meta['plan_id']?.toString() ?? budgetId,
          version: int.tryParse(version) ?? 1,
          patientName: widget.patientName,
          items: items,
          totalAmount: totalAmount,
          createdAt: meta['sent_at']?.toString() ?? meta['created_at']?.toString(),
        ),
      ),
    );
    if (wantsToReviewAgain != true) {
      keepInReviewLoop = false;
    }
  } else if (action == 'CONFIRM') {
    keepInReviewLoop = false;
    // Llamar a actualización de estado en backend (APPROVED)
    // Desplegar P-064 o P-065 según respuesta HTTP
  } else {
    keepInReviewLoop = false;
  }
}
```

---

## 4. REGISTRO DE EVIDENCIAS FOTOGRÁFICAS

Las siguientes capturas han sido registradas en alta fidelidad y vinculadas en el directorio de documentación:

| Captura | Archivo de Imagen | Descripción Clínica |
| :---: | :--- | :--- |
| **P-075 Modal** | `docs/screenshots/217_p074_pre_acceptance_review_modal.png` | Ventana flotante de revisión previa con los 3 botones verticales: «Confirmar Aceptación», «Abrir documento» y «Cancelar». |
| **P-074 Screen** | `docs/screenshots/218_p074_treatment_plan_document_screen.png` | Pantalla completa de documento clínico con piezas FDI, desglose monetario, fecha de emisión y botones de retorno/aceptación. |
| **P-064 Modal** | `docs/screenshots/216_p064_treatment_accepted_modal.png` | Ventana oficial de confirmación aprobada tras registrar 200 OK en el backend. |

---

## 5. RESULTADOS DE LA SUITE DE PRUEBAS AUTOMATIZADAS

Se ejecutó la suite de pruebas específica `frontend/test/p074_open_document_and_review_flow_test.dart` y las pruebas de regresión asociadas:

```
> cd frontend; flutter test test/p074_open_document_and_review_flow_test.dart
00:01 +4: All tests passed!

> cd frontend; flutter test test/p064_p065_modal_responsive_test.dart test/p065_budget_versioning_and_chat_flow_test.dart test/p081_patient_budget_card_flow_test.dart
00:01 +16: All tests passed!

> cd frontend; flutter analyze lib/features/communications/
Analyzing communications...
No issues found! (ran in 1.7s)
```

### Casos Cubiertos:
1. **Prueba 1 & 2:** El modal de revisión P-075 renderiza los tres botones («Confirmar Aceptación», «Abrir documento», «Cancelar») y al pulsar «Abrir documento» se transiciona a P-074.
2. **Prueba 3:** La pantalla P-074 exhibe los datos clínicos reales (FDI, nombre de tratamiento, montos, fecha de emisión y total).
3. **Prueba 4:** Pulsar «Volver al chat» desde P-074 retorna al chat sin mutar el plan ni registrar confirmación en el backend.
4. **Prueba 5 & 6:** Pulsar «Revisar y aceptar» desde P-074 reabre el diálogo de revisión con los datos íntegros; confirmar aceptación envía `APPROVED` y despliega P-064.
5. **Prueba 7:** Si se detecta concurrencia con versión obsoleta, el backend retorna `HTTP 409 Conflict` y se despliega automáticamente el modal P-065.

---

## 6. CONCLUSIÓN

La solución implementada satisface con rigor quirúrgico los requisitos funcionales y estéticos definidos en los diseños Figma **EXPORTACIONES** (P-075, P-074, P-064, P-065). Proporciona a los pacientes la transparencia clínica necesaria para revisar su presupuesto odontológico con base en hallazgos radiográficos e inteligencia artificial antes de emitir su consentimiento legal y financiero.

