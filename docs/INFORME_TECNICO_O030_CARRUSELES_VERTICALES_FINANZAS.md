# INFORME TÉCNICO — OPTIMIZACIÓN DE O-030 FINANZAS DEL PACIENTE CON CUATRO CARRUSELES VERTICALES INDEPENDIENTES

**Proyecto:** DentiScan — Plataforma Odontológica Inteligente  
**Pantalla Optimizada:** `O-030 · Finanzas del Paciente`  
**Dispositivo de Verificación:** `emulator-5554` (Pixel 10 Pro / Android 15 / API 35)  
**Ruta de Código:** `frontend/lib/features/finances/presentation/o030_patient_finances_screen.dart`  
**Fecha:** 14 de Noviembre de 2026  

---

## 1. Problema de Distribución Anterior

En la versión previa de la pantalla `O-030 · Finanzas del Paciente`:
- Todas las tarjetas de **Planes de Tratamiento** se renderizaban de forma secuencial sin límite de altura dentro del `ListView` principal de la pantalla.
- Cuando un paciente contaba con un historial evolutivo con múltiples presupuestos y versiones (como el caso de prueba real en PostgreSQL QA con **23 planes**), la pantalla se extendía verticalmente más de 2500 píxeles.
- Esto provocaba que las secciones financieras críticas (**Cuotas Activas**, **Cobros Independientes** e **Historial de Transacciones**) quedaran sepultadas en la parte inferior, obligando al odontólogo a desplazarse exhaustivamente para llegar a ellas.
- No existían contadores rápidos en los encabezados que informaran al profesional de la cantidad total de registros en cada rubro financiero sin tener que contarlos visualmente.

---

## 2. Componentes Modificados

Se modificó exclusivamente el archivo de presentación de finanzas del paciente:
- **`frontend/lib/features/finances/presentation/o030_patient_finances_screen.dart`**
  - Incorporación de `_mainScrollController` en `_O030PatientFinancesScreenState` para coordinar el desplazamiento de la pantalla madre.
  - Creación del widget modular y reutilizable `O030VerticalCarousel`.
  - Refactorización de los constructores de sección:
    - `_buildTreatmentPlansSection`: Implementa el Carrusel A con límite de 4 tarjetas visibles, altura acotada a 304 px, scrollbar vertical fino y delegación de overscroll.
    - `_buildInstallmentsSection`: Implementa el Carrusel B con contadores acumulativos de cuotas y altura calibrada a 380 px.
    - `_buildIndependentOrdersSection`: Implementa el Carrusel C con altura máxima de 350 px.
    - `_buildTransactionsSection`: Implementa el Carrusel D con altura de 256 px.
  - Refactorización de encabezados de sección (`_buildSectionHeader`): Incorpora título en mayúsculas, contador numérico dinámico `(N)` destacado en verde esmeralda (#10B981) y etiqueta visual interactiva `↕ Deslizar` cuando la sección supera las 4 tarjetas.
  - Implementación de estados vacíos discretos (`_buildSectionEmptyState`) para cada carrusel cuando cuenta con 0 elementos.

---

## 3. Arquitectura de los Cuatro Carruseles

Cada uno de los cuatro carruseles opera mediante el componente `O030VerticalCarousel`, el cual implementa una arquitectura basada en límites y delegación de eventos:

```
+-----------------------------------------------------------+
| SECCIÓN HEADER: TÍTULO (N)                  [↕ Deslizar]  |
+-----------------------------------------------------------+
|  O030VerticalCarousel                                    |
|  - Si N == 0: EmptyState discreto                         |
|  - Si 1 <= N <= 4: Column(children) con altura natural    |
|  - Si N > 4:                                              |
|    +-- Container(height: maxHeight)                       |
|        +-- RawScrollbar (thumbVisibility: true, w: 3px)   |
|            +-- NotificationListener<ScrollNotification>   |
|                +-- ListView(controller: _internalCtrl)    |
|                    - Item 1                               |
|                    - Item 2                               |
|                    - Item 3                               |
|                    - Item 4 (completamente visible)       |
|                    - [Desplazamiento táctil 5..N]         |
+-----------------------------------------------------------+
```

### Configuración Específica por Carrusel:

| Carrusel | Sección | Límite Visible | Altura Máxima | Indicador Scroll | Acción / Elementos |
|---|---|---|---|---|---|
| **A** | Planes de Tratamiento | 4 tarjetas | `304.0 px` | `RawScrollbar` verde (#10B981) | Código de plan, versión, estado, monto, navegación clínica |
| **B** | Cuotas Activas | 4 tarjetas | `380.0 px` | `RawScrollbar` verde (#10B981) | Cronograma, estados (PAGADA, VENCIDA, PENDIENTE), botón Recordar pago |
| **C** | Cobros Independientes | 4 tarjetas | `350.0 px` | `RawScrollbar` verde (#10B981) | Concepto clínico, ID orden (ORD-XXX), monto, fecha, tipo |
| **D** | Historial Transacciones | 4 tarjetas | `256.0 px` | `RawScrollbar` verde (#10B981) | Recibo (REC-XXX), método de pago, fecha, hora, monto acreditado |

---

## 4. Gestión de Desplazamiento Anidado (Nested Scrolling)

Para evitar el atrapamiento del scroll (gestural trap) y permitir que el usuario interactúe con naturalidad:
1. **Física de Desplazamiento:** Se utiliza `ClampingScrollPhysics()` en los `ListView` internos para que no generen rebotes flotantes que compitan con el scroll exterior.
2. **Coordinación de Overscroll:** El `O030VerticalCarousel` implementa un `NotificationListener<ScrollNotification>`. Cuando el usuario desplaza un carrusel interno y este alcanza su borde superior (`notification.metrics.extentBefore == 0`) o inferior (`notification.metrics.extentAfter == 0`):
   - Si se detecta un `OverscrollNotification`, la notificación propaga el excedente de desplazamiento hacia el `_mainScrollController` del nivel superior.
   - De este modo, al llegar al final de la lista interna de planes, deslizar el dedo continúa desplazando suavemente la pantalla principal hacia abajo, sin bloqueos ni saltos.
3. **Desplazamiento Fuera de los Carruseles:** Al deslizar sobre los márgenes laterales, las tarjetas de métricas o los encabezados, la pantalla principal responde de manera fluida e inmediata.

---

## 5. Altura Dinámica y Responsividad

El diseño asegura que la interfaz no reserve espacio en blanco innecesario:
- **0 elementos:** Renderiza un contenedor acolchado de 24 px de alto con icono descriptivo sutil y texto claro (ej. *"Sin cobros independientes registrados"*).
- **1, 2 o 3 elementos:** Utiliza un `Column` sin scrollbar. La altura es exactamente la suma del alto real de las tarjetas presentes más su espaciado (10 px entre tarjetas).
- **Exactamente 4 elementos:** Se renderizan los 4 elementos en altura completa sin barra de desplazamiento.
- **5 o más elementos:** Se activa el contenedor acotado a la altura exacta de 4 tarjetas (`maxHeight`), activando la barra `RawScrollbar` con un ancho de 3 px, bordes redondeados y opacidad sutil (0.7), acompañado del tag interactivo `↕ Deslizar`.

---

## 6. Contadores de Registros Dinámicos

Junto a cada título de sección se presenta un contador dinámico calculado a partir del modelo financiero:
- **PLANES DE TRATAMIENTO `(N)`:** Refleja la cantidad total de presupuestos vinculados al paciente (ej. `(23)` para Paciente Vinculado QA).
- **CUOTAS ACTIVAS `(M)`:** Refleja el total acumulado de cuotas en los cronogramas activos (`_calculateCuotasCount(plans)`).
- **COBROS INDEPENDIENTES `(K)`:** Cantidad de órdenes clínicas y cobros sueltos (`independentOrders.length`).
- **HISTORIAL DE TRANSACCIONES `(T)`:** Total de transacciones monetarias registradas en la pasarela o caja (`transactionHistory.length`).

---

## 7. Preservación de Información Financiera y Datos Clínicos

La optimización respetó rigurosamente la lógica contable y el diseño base de DentiScan:
- **Métricas Superiores:**
  - `TOTAL PAGADO`: Muestra el histórico acreditado con precisión decimal (ej. `S/ 225.00`).
  - `DEUDA PENDIENTE`: Refleja el saldo pendiente por cobrar (ej. `S/ 0.00` o `S/ 400.00`).
- **Estados Clínicos:** Se mantuvieron intactos los badges de estado (`APPROVED`, `DRAFT`, `SUPERSEDED`, `SENT`, `Vigente`).
- **Estados de Cuotas:** Indicadores claros de `PAGADA`, `VENCIDA` y `PENDIENTE`.
- **Botón Recordar Pago:** Mantiene su funcionalidad nativa y feedback interactivo.
- **Botón Conversación:** Conserva la navegación hacia `O-031 / O-070` con el paciente seleccionado.
- **Cero Modificaciones a Base de Datos:** No se realizaron migraciones, modificaciones contables ni alteración de esquemas.

---

## 8. Pruebas Automatizadas

Se implementó la suite completa de pruebas unitarias y de widgets en:
`frontend/test/o030_vertical_carousels_finances_test.dart`

```bash
flutter test test/o030_vertical_carousels_finances_test.dart
```

### Resultados de la Suite (6/6 Tests Pasaron):
1. **Prueba A & F — Planes de Tratamiento:** Verifica que con 6 planes se muestren inicialmente 4 tarjetas, se active el tag `Deslizar` y el contador `(6)`, permitiendo scroll interno sin truncamientos.
2. **Prueba B — Cuotas Activas:** Valida el comportamiento adaptativo con 0, 1, 4 y más de 4 cuotas en el cronograma.
3. **Prueba C — Cobros Independientes:** Valida que con 8 órdenes independientes el contenedor acota a 4 tarjetas con scroll interno y contador `(8)`.
4. **Prueba D — Historial de Transacciones:** Valida que con 20 transacciones el contenedor acota a 4 tarjetas con scroll interno y contador `(20)`.
5. **Prueba G — Altura Dinámica:** Demuestra que con 2 registros la altura total del carrusel es estrictamente menor al `maxHeight` de 4 tarjetas, sin reservar espacio vacío.
6. **Prueba H — Integridad Financiera:** Confirma que `TOTAL PAGADO` (S/ 1,500.00) y `DEUDA PENDIENTE` (S/ 500.00) permanecen visibles y exactos.

---

## 9. Pruebas en Android en Vivo

Las pruebas se ejecutaron en el emulador oficial `emulator-5554` (Pixel 10 Pro / API 35) contra el Gateway QA (`http://10.0.2.2:8005`):
- **Inicio de Sesión:** Autenticación con odontólogo QA (`dr.controlled.qa@dentiscan.pe`).
- **Navegación:**
  - Acceso desde `O-005 Dashboard Odontólogo` -> `Tab Pagos (O-044)`.
  - Selección de operación vinculada al paciente `#573B3B70` (`Paciente Vinculado QA`).
  - Carga exitosa de `O-030 · Finanzas del Paciente` con 23 planes reales, cuotas y recibos.
- **Pruebas Táctiles:**
  - Desplazamiento vertical interno dentro del Carrusel A: Se deslizó de la versión 20 a la versión 17 manteniendo las demás secciones fijas.
  - Desplazamiento de la pantalla completa: Se deslizó hasta la parte inferior mostrando las cuatro secciones en una sola pantalla navegable.

---

## 10. Evidencias Visuales

Las capturas de pantalla de alta resolución se encuentran archivadas en `docs/screenshots_o030_carousels/`:

1. **`01_o030_vista_inicial.png`:** Vista superior con métricas Total Pagado (S/ 225.00), Deuda Pendiente (S/ 0.00) y cabecera de Planes de Tratamiento con contador dinámico `(23)` y tag `Deslizar`.
2. **`02_o030_planes_carrusel.png`:** Carrusel A mostrando las 4 tarjetas completas dentro del marco visible sin invadir el resto de la pantalla.
3. **`03_o030_planes_scroll_interno.png`:** Desplazamiento interno ejecutado en Carrusel A revelando planes inferiores sin alargar la pantalla.
4. **`04_o030_cuotas_activas.png`:** Carrusel B mostrando Cuotas Activas con contador `(1)` y detalle de pago acreditado.
5. **`05_o030_cobros_independientes.png`:** Carrusel C con Cobros Independientes `(2)` (Órdenes clínicas ORD-2026-0005 y ORD-2026-0002).
6. **`06_o030_historial_transacciones.png`:** Carrusel D con Historial de Transacciones `(3)` mostrando recibos REC-XXX con importes y métodos de pago.
7. **`07_o030_desplazamiento_principal.png`:** Demostración del desplazamiento bidireccional fluido sin conflicto gestual.

---

## 11. Regresiones Verificadas

Se ejecutó la suite completa de pruebas de regresión financiera y de navegación de citas/pacientes:
- `test/o044_o045_o030_payments_dashboard_test.dart` (5/5 PASARON)
- `test/o027_calendar_navigation_and_clinic_map_role_test.dart` (5/5 PASARON)
- `test/p015_patient_recovery_screen_test.dart` (7/7 PASARON)

**Total de Pruebas Superadas:** 23/23 tests exitosos. No se detectó ninguna rotura ni regresión en componentes preexistentes.

---

## 12. Problemas Pendientes

- **Ninguno.** La distribución de cuatro carruseles verticales independientes en `O-030 · Finanzas del Paciente` ha quedado completada, verificada y documentada al 100%.
