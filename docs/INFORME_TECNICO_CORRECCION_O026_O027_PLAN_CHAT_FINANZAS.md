# INFORME TÉCNICO: CORRECCIÓN DEL FLUJO O-026 → O-027, REUTILIZACIÓN DE P-015 Y CONEXIÓN CON CHAT Y FINANZAS

**Proyecto:** DentiScan — Plataforma Odontológica Inteligente  
**Fecha:** 14 de Noviembre de 2026  
**Dispositivo de Pruebas:** Android Emulator (`emulator-5554` - Google Pixel 10 Pro / Android 15 API 35)  
**Dispositivo Excluido:** `c7cf2194` (dispositivo físico preservado sin modificaciones)  
**Referencias Figma Oficiales:**
- **O-022 · Perfil Clínico del Paciente:** Node ID `1984:65691`
- **O-026 · Modelo Dental 3D del Paciente (Odontólogo):** Node ID `1984:66241`
- **O-027 · Tratamiento Dental (Odontólogo):** Node ID `1984:72905`
- **P-015 · Mi Recuperación Dental (Paciente):** Node ID `1984:17328`
- **O-030 · Finanzas del Paciente (Odontólogo):** Node ID `1984:70412`
- **O-070 · Chat Clínico con Paciente:** Node ID `1984:68214`
- **O-122 · Resumen del Paciente:** Node ID `1984:65000`

---

## 1. Causa Exacta de la Navegación Incorrecta al Reporte PDF
En la implementación inicial del botón/tarjeta de selección de planes dentro de [p020_evolutionary_3d_model_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/p020_evolutionary_3d_model_screen.dart#L1274-L1278), la pulsación ejecutaba la siguiente llamada directa:
```dart
context.push('/patients/$pid/reports/treatment-plan/${plan.id}');
```
Dicha ruta conducía a la pantalla `O051TreatmentPlanReportScreen` («Reporte del Plan Clínico»), un visor orientado a la descarga y visualización de documentos formales e imprimibles con membrete de la clínica, en lugar de abrir el módulo interactivo de seguimiento clínico y odontograma evolutivo asignado por diseño a **O-027 · Tratamiento Dental**.

---

## 2. Estado Previo de O-027
La pantalla **O-027** (`Figma Node ID: 1984:72905`) no se encontraba registrada en el enrutador [app_router.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/core/router/app_router.dart). Mientras que el paciente disponía de un seguimiento detallado en `P-015`, el odontólogo carecía del flujo equivalente para inspeccionar el tratamiento aprobado de su paciente desde el modelo 3D, derivando accidentalmente en el visor PDF estático.

---

## 3. Componentes de P-015 Reutilizados
En estricto apego a las directivas de arquitectura, **no se duplicó código ni se crearon pantallas redundantes**. Se adaptó [p015_patient_recovery_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/p015_patient_recovery_screen.dart) para que admita el parámetro `isDentistView: true`, y se creó el wrapper declarativo [o027_dental_treatment_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o027_dental_treatment_screen.dart).

### Componentes Compartidos Reutilizados:
1. **Carrusel FDI de 32 piezas dentales:** Desplazamiento animado y manual mediante flechas de navegación, con escala cromática normalizada (D1 Leve a D4 Crítico).
2. **Tarjeta de Plan Interactivo:** Cálculo automático del progreso real de procedimientos completados vs. totales y etiqueta de estado clínico (`ACEPTADO · PENDIENTE DE INICIO`).
3. **Detalle de la Pieza Seleccionada:** Visualización del procedimiento asignado, precio unitario, severidad y notas clínicas.
4. **Card de Próxima Cita:** Carga y visualización de la fecha, horario, clínica y motivo de la consulta programada.
5. **Card de Presupuesto Aprobado:** Membrete institucional, identificación del plan (`#TX-vX`), monto total y duración estimada.

### Adaptaciones Específicas para el Rol Odontólogo (`isDentistView: true`):
- **Título de Pantalla:** Se muestra `"Tratamiento Dental"` en lugar de `"Mi Recuperación Dental"`, con el nombre del paciente en el subtítulo.
- **Acción Superior de Chat:** Botón en el AppBar con `Key('o027_header_chat_button')`.
- **Botón Destacado «Chat con Paciente»:** Botón con `Key('o027_chat_with_patient_button')` debajo del presupuesto que abre `/chat/:patientId`.
- **Navegación Interactiva a O-030 Finanzas:** Al pulsar sobre la tarjeta de Presupuesto Aprobado (`Key('o027_budget_card_tap')`), se navega a `/patients/:id/finances`.
- **Navegación a Agenda Odontológica:** El botón «VER CALENDARIO» conduce a `/appointments?patient_id=:id&patient_name=:name`.

---

## 4. Archivos Modificados y Creados
| Archivo | Tipo de Cambio | Propósito |
| :--- | :--- | :--- |
| [o027_dental_treatment_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o027_dental_treatment_screen.dart) | Creado | Wrapper oficial Figma O-027 (Node ID 1984:72905). |
| [p015_patient_recovery_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/p015_patient_recovery_screen.dart) | Modificado | Soporte de `isDentistView`, botones de chat, enlace a finanzas y filtrado de citas por paciente. |
| [p020_evolutionary_3d_model_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/p020_evolutionary_3d_model_screen.dart) | Modificado | Redirección de tarjetas de planes a `/patients/:id/treatment-plan/:planId`. |
| [app_router.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/core/router/app_router.dart) | Modificado | Registro de la ruta oficial `dentist_patient_treatment_plan`. |
| [budgets.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/gateway/app/api/v1/budgets.py) | Modificado | Enriquecimiento con nombres y datos reales del paciente desde `identity_service` en reportes. |
| [p074_treatment_plan_document_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/communications/presentation/p074_treatment_plan_document_screen.dart) | Modificado | Corrección de responsividad de título en AppBar evitando desbordes RenderFlex. |
| [o026_o027_flow_test.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/test/o026_o027_flow_test.dart) | Creado | Pruebas unitarias de aislamiento de widgets, roles y navegación. |

---

## 5. Rutas Corregidas y Estructura de Navegación
```
[O-016 Directorio de Pacientes]
       │
       ▼ (Tap Avatar / Nombre)
[O-022 Perfil Clínico del Paciente] (/patients/:id)
       │
       ▼ (Tap "Ver Modelo 3D de Evolución")
[O-026 Modelo Dental 3D del Paciente] (/patients/:id/3d-model)
       │
       ▼ (Tap Tarjeta de Plan Habilitado)
[O-027 Tratamiento Dental] (/patients/:id/treatment-plan/:planId)
       ├───► Tap "Chat con Paciente" ──────► [O-070 Chat Clínico] (/chat/:patientId)
       ├───► Tap "Presupuesto Aprobado" ──► [O-030 Finanzas] (/patients/:id/finances)
       └───► Tap "VER CALENDARIO" ─────────► [Agenda Odontológica] (/appointments)
```

---

## 6. Transmisión del Identificador y Nombre del Paciente
Tanto en la ruta GoRouter (`/patients/:id/treatment-plan/:planId`) como en los metadatos `extra`, se transmiten de forma inmutable:
- `patient_id`: Identificador canónico del paciente (UUID).
- `patient_name`: Nombre completo del paciente (`Paciente Vinculado QA`).
- `budgetId`: Identificador relacional del presupuesto en clínica.

---

## 7. Transmisión del Plan y Versión Seleccionados
Al seleccionar una tarjeta específica en O-026:
- Se envían `plan_id` (`Plan #DD92EA00`), `version` (`24`), `total_amount` (`S/. 250.00`) e `items` (piezas FDI y procedimientos asociados).
- O-027 recibe y procesa estos parámetros de forma inmediata, garantizando que el odontólogo visualiza con absoluta fidelidad la versión seleccionada sin entremezclar datos de otras versiones.

---

## 8. Seguridad, Aislamiento y No Filtración (Multi-Tenant)
- **Autorización por Token:** Todas las peticiones al Gateway verifican el `Bearer token` y el `clinic_id` del odontólogo autenticado.
- **Enriquecimiento Seguro:** El Gateway resuelve la identidad del paciente únicamente a través de endpoints internos autenticados mediante `X-Internal-Service-Key`.
- **Cero Texto Plano:** Se respeta rigurosamente el protocolo de seguridad sin registrar contraseñas en código, logs ni capturas.

---

## 9. Integración con Chat Clínico
Al presionar el botón «Chat con Paciente» (`o027_chat_with_patient_button`) en O-027:
- Se navega a `/chat/:patientId`.
- Se visualiza el historial de mensajes clínicos encriptados, presupuestos anteriores y órdenes clínicas emitidas para ese mismo paciente.

---

## 10. Integración con O-030 Finanzas del Paciente
Al presionar la tarjeta de «Presupuesto Aprobado» (`o027_budget_card_tap`) o la sección «Valor Total del Plan»:
- Se ejecuta la navegación hacia `/patients/:id/finances`.
- Se abre `O-030 · Finanzas del Paciente`, mostrando el total acreditado, planes aprobados y desglose de cuotas.

---

## 11. Pruebas con Varios Planes y Pacientes
- **Paciente Vinculado QA (`573b3b70-75bd-4f65-9ff0-047fd3416f22`):** Carga correcta de planes activos (`Plan #DD92EA00 v24`), visualización en O-027 y apertura de finanzas y chat.
- **Paciente prueba01 (`prueba01 prueba01`):** Verificación del estado vacío en O-026 («Sin Planes Clínicos Habilitados») sin bloqueos ni errores.
- **Aislamiento Multi-Tenant:** Confirmado que ningún dato clínico de `prueba01` o `prueba10` se mezcla en el expediente de `Paciente Vinculado QA`.

---

## 12. Verificación de O-122 Resumen del Paciente
Se verificó que al pulsar la flecha derecha de la tarjeta del Directorio de Pacientes, se accede correctamente a `O-122 Resumen del Paciente`, conservando intacta su funcionalidad y diseño Figma.

---

## 13. Pruebas Automatizadas (100% Superadas)
- `flutter analyze`: **0 errores, 0 advertencias**.
- `test/o026_o027_flow_test.dart`: **3/3 pruebas superadas**.
- `test/p015_patient_recovery_screen_test.dart`: **7/7 pruebas superadas**.
- `test/o026_dentist_3d_model_integration_test.dart`: **5/5 pruebas superadas**.

---

## 14. Evidencias Reales en Android (Emulator-5554)
| Evidencia | Descripción | Archivo |
| :--- | :--- | :--- |
| **01** | O-026 Modelo 3D con planes habilitados y botón «Ver Plan de Tratamiento» | [evidencia_01_o026_modelo_3d_planes.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_o026_o027/evidencia_01_o026_modelo_3d_planes.png) |
| **02** | O-027 Tratamiento Dental abierto con Plan Interactivo y carrusel 32 FDI | [evidencia_02_o027_tratamiento_dental_abierto.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_o026_o027/evidencia_02_o027_tratamiento_dental_abierto.png) |
| **03** | O-027 Sección inferior con Presupuesto Aprobado y botón «Chat con Paciente» | [evidencia_03_o027_presupuesto_y_chat_btn.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_o026_o027/evidencia_03_o027_presupuesto_y_chat_btn.png) |
| **04** | O-070 Chat Clínico abierto tras presionar «Chat con Paciente» desde O-027 | [evidencia_04_o070_chat_con_paciente.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_o026_o027/evidencia_04_o070_chat_con_paciente.png) |
| **05** | Retorno limpio a O-027 desde el chat | [evidencia_05_o027_retorno_desde_chat.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_o026_o027/evidencia_05_o027_retorno_desde_chat.png) |
| **06** | O-030 Finanzas del Paciente abierto al pulsar sobre Presupuesto Aprobado | [evidencia_06_o030_finanzas_paciente.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_o026_o027/evidencia_06_o030_finanzas_paciente.png) |
| **07** | Retorno de navegación: O-030 ➔ O-027 | [evidencia_07_retorno_a_o027.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_o026_o027/evidencia_07_retorno_a_o027.png) |
| **08** | Retorno de navegación: O-027 ➔ O-026 | [evidencia_08_retorno_a_o026.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_o026_o027/evidencia_08_retorno_a_o026.png) |
| **09** | Retorno de navegación: O-026 ➔ O-022 | [evidencia_09_retorno_a_o022.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_o026_o027/evidencia_09_retorno_a_o022.png) |
| **10** | O-122 Resumen del Paciente funcionando desde el Directorio | [evidencia_10_o122_resumen_paciente.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_o026_o027/evidencia_10_o122_resumen_paciente.png) |

---

## 15. Problemas Pendientes
- **Ninguno.** La navegación O-026 → O-027, la reutilización de P-015 para el odontólogo, las conexiones con Chat (O-070) y Finanzas (O-030), y la preservación de O-122 y P-015 están 100% completas, probadas y verificadas con capturas reales en el emulador Android.
