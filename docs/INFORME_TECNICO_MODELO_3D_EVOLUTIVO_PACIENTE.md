# INFORME TÉCNICO Y CLÍNICO: IMPLEMENTACIÓN DEL MODELO 3D EVOLUTIVO DEL PACIENTE (P-020, P-050, P-049, P-072) — DENTISCAN

**Fecha:** 8 de Noviembre de 2026  
**Proyecto:** DentiScan — Plataforma Odontológica Integral  
**Módulo:** Modelo 3D Evolutivo del Paciente (Dashboard Paciente · Pestaña 3D)  
**Dispositivo de Validación:** `emulator-5554` (Android API 34 / x86_64)  
**Ambiente:** QA / Staging Controlado (`dentiscan-gateway-test:8005`, `dentiscan_test_db:5433`)  

---

## 1. RESUMEN EJECUTIVO Y OBJETIVOS CLÍNICOS

Se implementó de manera completa y verificada el **Modelo 3D Evolutivo del Paciente**, accesible desde la pestaña **3D** de la barra de navegación inferior del dashboard del paciente (`P007PatientDashboardScreen`), así como su ruta directa `/patient/3d`.

Este módulo transforma los datos clínicos estáticos y los presupuestos financieros aprobados en una **representación tridimensional y evolutiva interactiva** de las 32 piezas dentales adultas permanentes, permitiendo al paciente comprender de manera visual el impacto de su plan de tratamiento a lo largo del tiempo.

### Cumplimiento Estricto de Criterios de Negocio:
1. **Cero Datos Ficticios o Mocks Injustificados:** El modelo se alimenta exclusivamente de registros clínicos reales en PostgreSQL (`clinic_schema.treatment_budgets`, `treatment_items`, `installment_plans`, `radiograph_findings`).
2. **Criterio Riguroso de Desbloqueo (Habilitación):** La vista 3D se desbloquea **única y exclusivamente** si el paciente cuenta con al menos un plan clínico aceptado con pago confirmado (`PAID` al 100%) o cuotas activas (`ACTIVE_INSTALLMENTS` con la 1ra cuota confirmada). Planes en borrador, enviados sin aceptar o aceptados sin pago permanecen bloqueados con un estado explicativo y botones de acción rápida.
3. **Soporte Multi-Plan:** Pacientes con múltiples planes aprobados pueden alternar entre ellos mediante selectores dedicados sin mezclar piezas, notas ni diagnósticos.
4. **Mandato Ético de Transparencia:** Se incorpora la advertencia clínica oficial exigida por la normativa odontológica:
   > *"La vista 3D es una representación visual basada en los registros clínicos disponibles. No es una reconstrucción anatómica automática a partir de una radiografía panorámica."*
5. **Duración Longitudinal en Meses:** La barra de progreso longitudinal mide la duración del plan en **meses** (ej. 14 meses, 24 meses), distinguiendo el tiempo total de tratamiento de la suma de minutos de cada sesión clínica.

---

## 2. ARQUITECTURA DE IMPLEMENTACIÓN (FULL-STACK)

### 2.1 Backend — API Gateway & Orquestación
- **Archivo:** `backend/gateway/app/api/v1/patient_3d_model.py`
- **Registro:** `backend/gateway/app/main.py`
- **Endpoints Expuestos:**
  - `GET /api/v1/patients/{patient_id}/evolutionary-3d-model`: Endpoint principal con validación de rol, autorización estricta multi-inquilino (retorna `HTTP 403 Forbidden` si un paciente intenta consultar el modelo de otro paciente) y consolidación de datos anatómicos FDI.
  - `GET /api/v1/patient/evolutionary-3d-model`: Atajo autenticado para el paciente en sesión.
- **Microservicios Orquestados:**
  - `identity_service` (`:8001`): Resuelve perfil clínico, clínica asignada y validación de usuario.
  - `clinic_service` (`:8003`): Recupera presupuestos (`/internal/clinics/{clinic_id}/patients/{patient_id}/budgets`) y cronogramas de cuotas (`/internal/patients/{user_id}/installment-plans`).

### 2.2 Frontend — Arquitectura Limpia en Flutter
- **Modelos:** `frontend/lib/features/patients/data/patient_3d_model.dart`
  - `ToothSeverity3D` (`none`, `d1`, `d2`, `d3`, `d4`)
  - `ToothEvolutionItem`: Estado individual de cada una de las 32 piezas FDI, nombres en español, chip `S`/`I`, notas del odontólogo, duración de sesión y procedimientos asociados.
  - `PatientUnlockedPlanModel`: Modelo del plan desbloqueado con metadatos longitudinales, monto abonado, estado de cuotas y procedimientos de catálogo general.
- **Repositorio:** `frontend/lib/features/patients/data/patient_3d_repository.dart`
  - Consumo asíncrono con Dio, headers Bearer automáticos y compatibilidad dual con estructuras anidadas o directas de FastAPI.
- **Componentes y Widgets Especializados:**
  - `Tooth3DCardWidget` (`frontend/lib/features/patients/presentation/widgets/tooth_3d_card_widget.dart`): Pintor anatómico vectorial estilizado 3D/2.5D con perspectiva, iluminación especular, sombreado de profundidad y distinción morfológica de incisivos, caninos, premolares y molares.
  - `LongitudinalProgressBarWidget` (`frontend/lib/features/patients/presentation/widgets/longitudinal_progress_bar_widget.dart`): Progreso temporal en meses, contador de procedimientos completados y botón interactivo «Simular» para previsualizar hitos.
- **Pantallas y Modales Oficiales:**
  - `P020Evolutionary3DModelScreen` (`frontend/lib/features/patients/presentation/screens/p020_evolutionary_3d_model_screen.dart`): Pantalla interactiva central con carrusel giratorio, selector de arcadas, controles Play/Pausa, tarjeta de anotaciones clínicas y enlaces rápidos.
  - `P072About3DViewModal` (`frontend/lib/features/patients/presentation/screens/p072_about_3d_view_modal.dart`): Modal flotante de limitaciones clínicas, escala de severidad y guía de gestos.
  - `P050BuccalEvolutionModal` (`frontend/lib/features/patients/presentation/screens/p050_buccal_evolution_modal.dart`): Modal flotante sobre P-020 con resumen evolutivo y botón hacia el detalle clínico.
  - `P049ToothClinicalDetailScreen` (`frontend/lib/features/patients/presentation/screens/p049_tooth_clinical_detail_screen.dart`): Pantalla completa de análisis clínico de la pieza con enlaces hacia el plan de tratamiento (`P-015`).
- **Enrutamiento:** `frontend/lib/core/router/app_router.dart` (`/patient/3d` y `/patient/tooth-detail`).

---

## 3. ESPECIFICACIÓN CLÍNICA DE LAS 32 PIEZAS Y ROTACIÓN ANATÓMICA

### 3.1 Nomenclatura FDI y Clasificación de Arcadas
El modelo implementa el estándar dental internacional FDI para las 32 piezas permanentes del adulto:
- **Arcada Superior (16 piezas):**
  - Cuadrante 1 (Superior Derecho): 18, 17, 16, 15, 14, 13, 12, 11
  - Cuadrante 2 (Superior Izquierdo): 21, 22, 23, 24, 25, 26, 27, 28
  - Chip identificador: `↑ S` (Azul `#0284C7`), raíces orientadas hacia arriba, corona orientada hacia abajo.
- **Arcada Inferior (16 piezas):**
  - Cuadrante 4 (Inferior Derecho): 48, 47, 46, 45, 44, 43, 42, 41
  - Cuadrante 3 (Inferior Izquierdo): 31, 32, 33, 34, 35, 36, 37, 38
  - Chip identificador: `↓ I` (Púrpura `#7C3AED`), raíces orientadas hacia abajo, corona orientada hacia arriba.

### 3.2 Dinámica de Rotación del Carrusel
- **Arcada Superior:** Rota de derecha a izquierda (18 → 17 → ... → 28), transmitiendo al usuario la sensación visual de giro en **sentido horario**.
- **Arcada Inferior:** Rota de izquierda a derecha (48 → 47 → ... → 38), transmitiendo la sensación de giro en **sentido antihorario**.
- **Controles de Animación:**
  - Temporizador periódico suave (cada 3.2 segundos).
  - Botón Play / Pausa que alterna entre `⏸ Rotando` y `▶ Pausado`.
  - Botones de navegación manual paso a paso: `<` (Pieza anterior) y `>` (Pieza siguiente).
  - Pausa automática de seguridad ante gestos táctiles (swipe) o al desplegar cualquier diálogo modal (P-050 o P-072).

### 3.3 Escala Diagnóstica de Severidad y Marcos de Prioridad
- **D1 — Leve:** Verde `#16A34A` (Desmineralización incipiente en esmalte superficial).
- **D2 — Moderado:** Amarillo `#EAB308` (Afectación en esmalte sin compromiso dentinario severo).
- **D3 — Severo:** Naranja `#EA580C` (Compromiso dentinario activo con necesidad restaurativa).
- **D4 — Crítico:** Rojo `#DC2626` (Lesión profunda con proximidad o compromiso pulpar).
- **Sin Hallazgos Activos:** Tono marfil neutro (`#F8FAFC` en tema claro / `#1E293B` en tema oscuro) acompañado de la leyenda explícita: *"Sin hallazgos activos registrados en este plan"*.
- **Marcos de Prioridad:**
  - Prioridad Alta: Borde Rojo `#EF4444` (Grosor 2.5).
  - Prioridad Media: Borde Ámbar `#F59E0B` (Grosor 2.0).
  - Prioridad Baja / Sin Hallazgo: Borde Esmeralda o Neutro Slate.

---

## 4. RESULTADOS DE PRUEBAS AUTOMATIZADAS

### 4.1 Backend Suite (`tests/test_patient_3d_model_security_and_evolution_qa.py`)
Ejecutado contra Gateway QA (`:8005`) y PostgreSQL QA (`:5433`):
- `test_01_plan_accepted_without_payment_leaves_3d_locked`: **PASSED** (Plan aceptado con saldo pendiente mantiene el modelo 3D bloqueado).
- `test_02_plan_accepted_with_full_payment_unlocks_3d`: **PASSED** (Plan pagado al 100% desbloquea el modelo con 32 piezas FDI completas).
- `test_03_active_installments_with_first_paid_unlocks_with_cuotas_activas`: **PASSED** (Plan financiado con 1ra cuota pagada desbloquea con estado `Cuotas activas`).
- `test_04_multiple_paid_plans_coexist_in_selector`: **PASSED** (Coexistencia de múltiples planes aprobados con aislamiento estricto de piezas).
- `test_05_cross_patient_security_rejection`: **PASSED** (Validación de ataque multi-inquilino rechazada con `HTTP 403 Forbidden`).
- **Resultado Global Backend:** **5/5 tests exitosos (100% aprobado) en 32.87s.**

### 4.2 Frontend Flutter Suite (`frontend/test/p020_evolutionary_3d_model_test.dart`)
Ejecutado con el motor de pruebas de widgets de Flutter:
- `1. Vista bloqueada cuando no hay planes aprobados con pago`: **PASSED**
- `2. Vista desbloqueada carga carrusel, arcadas y duración longitudinal en meses`: **PASSED**
- `3. Cambio de Arcada Superior a Arcada Inferior actualiza las 16 piezas`: **PASSED**
- `4. Cambio entre planes clínicos sin mezclar hallazgos ni piezas`: **PASSED**
- `5. Controles de reproducción: alternar Play / Pausa y navegación manual`: **PASSED**
- `6. Apertura del Modal P-072: Sobre la vista 3D con disclaimer clínico ético`: **PASSED**
- `7. Apertura del Modal P-050 Evolución Bucal y navegación a P-049 Detalle`: **PASSED**
- `8. Barra longitudinal simula avance de meses con botón interactivo`: **PASSED**
- `9. Tarjeta 3D refleja anatomía, chips y marco de severidad D3 / prioridad ALTA`: **PASSED**
- **Resultado Global Frontend:** **9/9 tests exitosos (100% aprobado) en 1.1s.**

### 4.3 Análisis Estático de Código (`flutter analyze`)
- Analizados 10 archivos principales del módulo.
- **Resultado:** `No issues found!` (0 errores, 0 advertencias).

---

## 5. MATRIZ DE EVIDENCIAS EN EJECUCIÓN REAL (EMULADOR ANDROID)

Todas las capturas fueron obtenidas directamente de `emulator-5554` durante la ejecución real de la aplicación compilada con la cuenta QA `prueba.10.linked.qa@dentiscan.pe`:

| ID Evidencia | Archivo PNG | Pantalla / Componente | Descripción de la Verificación Clínica |
|---|---|---|---|
| **EVID-3D-01** | `01_P020_Estado_Bloqueado_Sin_Plan_Pagado.png` | P-020 (Bloqueado) | Estado bloqueado con icono de candado, explicación clínica oficial y botones «Ir al Chat» e «Ir a Planes y Pagos». |
| **EVID-3D-02** | `02_P020_Modelo_3D_Desbloqueado_Arcada_Superior.png` | P-020 (Arcada Superior) | Modelo 3D desbloqueado para Plan v6 (14 meses). Pieza 16 Primer molar superior derecho, chip `↑ S`, estado Sano, controles Play/Pausa rotando. |
| **EVID-3D-03** | `03_P020_Modelo_3D_Arcada_Inferior_Rotacion.png` | P-020 (Arcada Inferior) | Selector en Arcada Inferior (Púrpura). Carrusel enfocado en Pieza 33 Canino inferior izquierdo, chip `↓ I`, morfología canina cónica. |
| **EVID-3D-04** | `04_P072_Modal_Sobre_Vista_3D_Disclaimer_Etico.png` | P-072 (Modal) | Modal informativo con disclaimer ético obligatorio, escalas D1-D4, prioridades y guía de rotación. Botón «Entendido». |
| **EVID-3D-05** | `05_P050_Modal_Flotante_Evolucion_Bucal_Pieza.png` | P-050 (Modal Flotante) | Modal flotante sobre P-020 al tocar la tarjeta dinámica. Resumen de evolución bucal de la Pieza 42 y botón «Consultar detalle». |
| **EVID-3D-06** | `06_P049_Pantalla_Detalle_Clinico_Pieza.png` | P-049 (Detalle Pieza) | Pantalla completa con escultura 3D ampliada de la Pieza 42, diagnóstico clínico, notas del odontólogo y botón «Ver Plan de Tratamiento». |
| **EVID-3D-07** | `07_P020_Selector_MultiPlan_Plan_v2_Activo.png` | P-020 (Multi-Plan) | Conmutación exitosa al Plan v2 (24 meses). Actualización inmediata de las 32 piezas sin mezcla de hallazgos del Plan v6. |
| **EVID-3D-08** | `08_P020_Control_Reproduccion_Pausado.png` | P-020 (Controles) | Estado pausado del carrusel (`▶ Pausado`), deteniendo la rotación automática al pulsar el control central. |
| **EVID-3D-09** | `09_P020_Navegacion_Manual_Flechas.png` | P-020 (Navegación Manual) | Avance manual a la Pieza 42 mediante la flecha derecha (`>`), actualizando la tarjeta de anotaciones en tiempo real. |
| **EVID-3D-10** | `10_P020_Progreso_Longitudinal_Y_Enlaces_Rapidos.png` | P-020 (Sección Inferior) | Vista desplazada con botón «Ver Plan de Tratamiento Completo» y enlaces directos: Citas (P-013), Mi Clínica (P-014), Pagos (P-022) y Escaneos (P-011). |
| **EVID-3D-11** | `11_P015_Navegacion_Exitosa_Plan_Tratamiento.png` | P-015 (Navegación) | Apertura de la pantalla oficial `P-015 Mi Recuperación Dental` al pulsar el botón principal desde P-020 o P-049. |
| **EVID-3D-12** | `12_Rotacion_Frame_1.png` | Secuencia de Movimiento | Frame 1 de rotación continua del carrusel en `emulator-5554`. |
| **EVID-3D-13** | `13_Rotacion_Frame_2.png` | Secuencia de Movimiento | Frame 2 de rotación continua evidenciando desplazamiento dinámico de piezas. |
| **EVID-3D-14** | `14_Rotacion_Frame_3.png` | Secuencia de Movimiento | Frame 3 de rotación continua demostrando animación fluida en el emulador. |

*Ubicación física de las evidencias:* `docs/screenshots_3d_model/`

---

## 6. INFORME DE GOBERNANZA DE CREDENCIALES QA (REGLA 12)

En estricto cumplimiento del **Protocolo Permanente de Gobernanza y Gestión de Credenciales — DentiScan** y la **Regla 12 de Cierre de Tarea**:

1. **Cuentas Involucradas:**
   - Cuenta Paciente QA: `prueba.10.linked.qa@dentiscan.pe` (ID usuario: `6801209a-d5d8-47c9-b445-c6f981a30b1f`, ID paciente: `21c0b9e9-77e5-429f-8e17-c5a469137721`).
   - Cuenta Odontólogo QA: `dr.controlled.qa@dentiscan.pe` (Clínica: `18ebc141-3dbc-4e37-8a55-13b2dc2f65f8`).
2. **Cero Texto Plano:** Ninguna contraseña, hash ni token fue impreso en consola, logs de Git, archivos markdown ni código fuente.
3. **Persistencia y Bóveda:** No se crearon cuentas temporales descartables que ensucien la base de datos de auditoría. Se reutilizaron las cuentas QA registradas en el inventario protegido `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx`.
4. **Resumen Cuantitativo de Cuentas:**
   - Cuentas creadas: 0
   - Cuentas modificadas: 0
   - Cuentas desactivadas: 0
   - Cuentas eliminadas: 0
   - Estado del inventario Excel: Íntegro y sincronizado con PostgreSQL QA.

---

## 7. CONCLUSIÓN Y DICTAMEN TÉCNICO

La funcionalidad **MODELO 3D EVOLUTIVO DEL PACIENTE** se encuentra completamente implementada, integrada y validada en frontend, backend y emulador Android. Cumple al 100% con los diseños de Figma (`1984:3883`, `1984:17293`, `1984:17265`, `1984:17321`), las restricciones éticas de no fabricar datos anatómicos falsos, la escala clínica D1-D4, el soporte multi-plan y la duración longitudinal en meses.

