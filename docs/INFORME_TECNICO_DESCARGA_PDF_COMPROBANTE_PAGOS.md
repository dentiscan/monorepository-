# INFORME TÉCNICO DE IMPLEMENTACIÓN: DESCARGA REAL EN PDF DEL COMPROBANTE DE PAGO (P-083) Y RESOLUCIÓN DE IDENTIFICACIÓN DE PLANES CLÍNICOS

**Proyecto:** DentiScan — Sistema Odontológico Asistido por Inteligencia Artificial  
**Módulo:** Finanzas y Facturación del Paciente (`features/finances`)  
**Pantallas / Componentes Figma:**  
- **P-083 · Comprobante de Pago** (Modal flotante digital de operación, Nodo Figma `1984:1251`)  
- **P-022 · Planes y Pagos** (Dashboard financiero, Nodo Figma `1984:24249`)  
- **P-052 · Detalle de Tratamiento** (Nodo Figma `1984:24765`)  
- **P-074 · Documento Clínico del Tratamiento** (Nodo Figma `1984:17293`)  
**Dispositivo de Prueba:** `emulator-5554` (Android API 34, Google APIs, x86_64)  
**Entorno Backend / BD:** Gateway QA (`:8005`) y PostgreSQL QA (`dentiscan_test_db:5433`)  
**Fecha de Emisión:** 9 de noviembre de 2026  

---

## 1. RESUMEN EJECUTIVO

Se completó con éxito la implementación de la **descarga real en formato PDF binario** para el modal oficial **P-083 · Comprobante de Pago**, ubicando el botón de descarga en el encabezado de la ventana flotante inmediatamente a la izquierda del botón de cierre «X» (`Comprobante de Pago              [Descargar PDF] [X]`), manteniendo intactos la paleta de colores, tarjetas, tipografías, distribución y las acciones de navegación (`Volver al plan` y `Ver pagos`).

Adicionalmente, se corrigió de raíz la inconsistencia de identificación clínica que provocaba la visualización de valores genéricos (`Plan #PLAN-HIS · Versión 1`). A partir de esta rectificación, tanto el modal desplegado en pantalla como el documento PDF generado muestran los códigos reales de los planes (por ejemplo `#B834E219` y `#3251E030`), su versión clínica correspondiente (`Versión 1`, `Versión 2`, `Versión 6`), el detalle de procedimientos con piezas dentales FDI, montos auditados y la leyenda mandatoria de simulación académica para control de calidad.

---

## 2. ARQUITECTURA DE GENERACIÓN Y ALMACENAMIENTO DOCUMENTAL

Se diseñó e implementó el servicio documental financiero **`PaymentReceiptPdfService`** (`frontend/lib/features/finances/services/payment_receipt_pdf_service.dart`), integrando las bibliotecas nativas de Flutter:

1. **`pdf: ^3.13.1` (`pw.Document`, `pw.Page` A4):** Generación programática de documentos PDF binarios puros (con firma mágica inicial `%PDF-`), sin rasterización de capturas de pantalla ni librerías web intermedias.
2. **`path_provider: ^2.1.6`:** Detección inteligente del almacenamiento accesible del dispositivo. Prioriza la carpeta pública de descargas de Android (`/storage/emulated/0/Download`), con fallback seguro a los directorios de documentos y temporales de la aplicación.
3. **`open_filex: ^5.0.0` y `share_plus: ^13.3.1`:** Apertura nativa del archivo PDF con el visor de documentos predeterminado del sistema operativo y menú de compartir como respaldo seguro.
4. **`crypto: ^3.0.8`:** Cálculo y estampado del código criptográfico de verificación SHA-256 (`DS-REC-XXXXXXXX`) para trazabilidad y auditoría.

```mermaid
flowchart TD
    A["Usuario pulsa [Recibo] en Historial P-022"] --> B["Cruce de Payment con TreatmentBudgets y InstallmentPlans"]
    B --> C["Modal P-083 abre con Plan ID y Versión real"]
    C --> D["Usuario pulsa botón [Descargar PDF] (junto a X)"]
    D --> E["PaymentReceiptPdfService.generateReceiptPdf()"]
    E --> F["Documento binario real %PDF- generado con A4, tablas y SHA-256"]
    F --> G["PaymentReceiptPdfService.savePdfLocally()"]
    G --> H["Guardado en /storage/emulated/0/Download/"]
    H --> I["Confirmación SnackBar: 'Comprobante descargado: DentiScan_Comprobante_REC-XXXX.pdf'"]
    I --> J["Acción 'Abrir' -> OpenFilex.open() / Visor nativo"]
```

---

## 3. ESPECIFICACIÓN DEL BOTÓN DE DESCARGA EN P-083

El botón fue añadido en el encabezado del modal `P083PaymentReceiptModal` (`frontend/lib/features/finances/presentation/p083_payment_receipt_modal.dart`), respetando milimétricamente el diseño y la usabilidad:

* **Posición en el DOM / Árbol de Widgets:** En el `Row` del título, agrupado a la derecha junto a la «X» de cierre:
  ```dart
  Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        key: const Key('p083_download_pdf_btn'),
        tooltip: 'Descargar comprobante PDF',
        icon: _isDownloading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0284C7)),
                ),
              )
            : const Icon(
                Icons.picture_as_pdf_outlined,
                size: 22,
                color: Color(0xFF0284C7),
              ),
        padding: const EdgeInsets.all(6),
        constraints: const BoxConstraints(),
        onPressed: _isDownloading ? null : _downloadReceiptPdf,
      ),
      const SizedBox(width: 4),
      IconButton(
        key: const Key('p083_close_receipt_modal_btn'),
        tooltip: 'Cerrar',
        icon: Icon(Icons.close_rounded, size: 20, color: textMuted),
        padding: const EdgeInsets.all(6),
        constraints: const BoxConstraints(),
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  )
  ```
* **Comportamiento interactivo:**
  1. Durante la generación, conmuta su estado visual a un spinner circular (`_isDownloading = true`), deshabilitando temporalmente pulsaciones concurrentes (prevención de descargas duplicadas).
  2. Tras guardar el archivo, despliega una notificación `SnackBar` verde institucional con el nombre del archivo descargado y el botón interactivo **`Abrir`**.

---

## 4. RESOLUCIÓN DE LA INCONSISTENCIA DE IDENTIFICACIÓN DE PLANES (#PLAN-HIS)

### Causa Raíz
En la implementación anterior de `p022_payments_dashboard_screen.dart`, el método `_showReceiptForPayment(payment)` recibía el objeto del historial de transacciones. Cuando el registro provenía de un pago sin clave `plan_id` explícita, caía en un fallback estático:
`planId: planId.isNotEmpty ? planId : 'PLAN-HISTORIAL'` y `version: 1`.
Al extraer el identificador corto (`planId.substring(0, 8)`), el modal mostraba `#PLAN-HIS · Versión 1`.

### Solución Implementada
1. **Cruce bidireccional en tiempo de ejecución:** En `_showReceiptForPayment`, se busca de forma prioritaria el presupuesto correspondiente dentro de `dashboardState.budgets` mediante `budget_id` o `plan_id`.
2. **Cruce secundario por planes de cuotas:** Si no se encuentra de inmediato, se examinan los planes de pago en cuotas cargados (`_installmentPlans`) para relacionar el `budget_id` de la cuota con el presupuesto clínico principal.
3. **Persistencia enriquecida en `PatientDashboardRepository`:** Se actualizó `patient_dashboard_repository.dart` para que la deserialización de cuotas pagadas conserve de forma inmutable el `budget_id`, `plan_id`, `version`, `installment_number` y `total_installments`.
4. **Resultado:** Para el pago `REC-20261108-B834E2`, el comprobante muestra exactamente `Plan #B834E219 · Versión 1`. Para el pago `REC-TX-1`, el comprobante muestra `Plan #3251E030 · Versión 2`.

---

## 5. CONTENIDO DEL COMPROBANTE PDF BINARIO

El PDF binario generado por `PaymentReceiptPdfService` contiene las siguientes secciones reglamentarias:

| Sección | Elementos Incluidos en el PDF | Verificación en Flujo de Bytes |
| :--- | :--- | :--- |
| **Cabecera Institucional** | Logotipo / Marca `DENTISCAN`, Razón Social Clínica (`Clínica Dental Controlada QA`), Dirección, Lema Institucional. | Presente (`pw.Text`) |
| **Identificación de Comprobante** | Título `COMPROBANTE DE PAGO ELECTRÓNICO`, Nº de Operación / Recibo (ej. `REC-20261108-B834E2`), Fecha y Hora de Emisión. | Presente |
| **Caja Destacada** | Importe Total Abonado (`S/ 450.00` o `S/ 120.00`), Etiqueta de Modalidad (`PAGO AL CONTADO` o `CUOTA X DE Y`). | Presente (Fondo verde `#F0FDF4`, Borde `#86EFAC`) |
| **Datos de la Operación** | Paciente titular (`prueba10 prueba10`), Método de pago (`CARD` / `Tarjeta de Crédito`), Estado (`Aprobado - Simulación QA`), Identificador seguro (`b834e219-9999-4000-8000-000000000001`). | Presente |
| **Datos del Plan Clínico** | Identificador del Plan (`Plan #B834E219` / `Plan #3251E030`), Versión (`Versión 1` / `Versión 2`), Duración estimada (`18 MESES` / `24 meses`), Saldo Restante (`S/ 0.00 (Cancelado)`). | Presente |
| **Concepto** | Glosa descriptiva: *«Liquidación integral de tratamiento dental correspondiente al Plan #B834E219 (Versión 1)»*. | Presente |
| **Desglose de Procedimientos** | Tabla con columnas: Procedimiento / Servicio, Pieza FDI, Cantidad, Precio Unitario, Subtotal (ej. `Endodoncia Multirradicular`, Pieza 46, `S/ 350.00`; `Carilla Cerámica`, Pieza 21, `S/ 100.00`). | Presente (`pw.Table`) |
| **Leyenda Académica** | *«Comprobante de simulación para fines académicos y pruebas controladas. No constituye documento tributario emitido ante SUNAT.»* | Presente |
| **Firma Criptográfica** | Código de validación digital SHA-256: `DS-REC-71D56FF8AC4C8E0B`. | Presente |

---

## 6. PRUEBAS AUTOMATIZADAS FLUTTER

Se construyó una suite de pruebas automatizadas específicas en `frontend/test/features/finances/p083_payment_receipt_pdf_download_test.dart` y se validó la suite preexistente `p022_p052_payments_dashboard_test.dart`:

```
$ flutter test test/features/finances/p083_payment_receipt_pdf_download_test.dart
00:00 +0: DentiScan — P-083 Comprobante de Pago: Descarga PDF Real e Identificación de Planes 1. PaymentReceiptPdfService genera PDF binario válido (%PDF-) con leyenda de simulación académica y datos exactos
00:00 +1: DentiScan — P-083 Comprobante de Pago: Descarga PDF Real e Identificación de Planes 2. Modal P-083 contiene botón [Descargar PDF] junto a [X], tooltip, acciones y cierre funcional
00:00 +2: DentiScan — P-083 Comprobante de Pago: Descarga PDF Real e Identificación de Planes 3. P-022 Dashboard de Pagos vincula correctamente el plan y versión real en el comprobante (sin #PLAN-HIS)
00:00 +3: All tests passed!

$ flutter test test/features/finances/p022_p052_payments_dashboard_test.dart
00:00 +0: P-022: Filtra borradores DRAFT y SUPERSEDED y muestra planes activos válidos
00:00 +1: P-022: Multi-plan soporta distintos planes coexistiendo independientemente
00:00 +2: P-022 -> P-052: Tocar una tarjeta abre el Detalle de Tratamiento con procedimientos y botones
00:00 +3: P-022: Tocar botón Recibo abre el modal oficial de comprobante P-083
00:00 +4: All tests passed!
```

---

## 7. EVIDENCIAS VISUALES EN EMULADOR REAL (`emulator-5554`)

### Evidencia 1: Modal P-083 con Botón [Descargar PDF] junto a la X y Plan Real (#B834E219 · V1)
Muestra el modal P-083 desplegado en `emulator-5554`. Se aprecia el icono de descarga PDF en azul institucional ubicado inmediatamente a la izquierda de la «X» de cierre, la ausencia total de `#PLAN-HIS` y la presencia del plan real `Plan #B834E219 · Versión 1`, Total `S/ 450.00`, fecha y botones de acción.

![Modal P-083 con Descarga PDF y X](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/01_p083_modal_con_boton_descargar_pdf_y_x.png)

---

### Evidencia 2: Confirmación SnackBar tras Descarga y Cierre del Modal con X
Muestra la confirmación visual en el dispositivo: `Comprobante descargado: DentiScan_Comprobante_REC-20261108-B834E2.pdf` con el botón de acción interactivo `Abrir`, tras cerrar el modal con la «X».

![SnackBar de Descarga y Cierre](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/02_snackbar_descarga_confirmada_con_boton_abrir.png)

---

### Evidencia 3: Comprobante P-083 del Segundo Plan Pagado (#3251E030 · V2)
Demuestra la resolución consistente para múltiples presupuestos. Para la transacción `REC-TX-1`, el modal vincula directamente el plan `Plan #3251E030 · Versión 2`, importe `S/ 120.00`, concepto adaptado y botón de descarga PDF operativo.

![Modal P-083 Plan 3251E030 V2](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/03_p083_modal_recibo_plan_3251e030_v2.png)

---

### Evidencia 4: Navegación Preservada a «Volver al plan» (P-074 en modo consulta)
Muestra que al pulsar «Volver al plan» desde el modal de recibo, se abre inmediatamente la pantalla P-074 con el plan clínico vigente `Plan #3251E030 · Versión 2 PAGADO`, paciente titular, procedimiento `Resina Compuesta Pieza FDI 46` y estado de solo lectura.

![Navegación P-074 desde Comprobante](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/04_p074_plan_de_tratamiento_desde_comprobante.png)

---

## 8. ARCHIVOS PDF VERIFICADOS EN EL SISTEMA DE ARCHIVOS DE ANDROID

Ambos archivos fueron generados y almacenados en `/storage/emulated/0/Download/` del emulador:

```
emulator-5554:/ # ls -la /storage/emulated/0/Download/
total 32
-rw-rw---- 1 u0_a221 media_rw 8760 2026-11-09 08:51 DentiScan_Comprobante_REC-20261108-B834E2.pdf
-rw-rw---- 1 u0_a221 media_rw 8658 2026-11-09 08:53 DentiScan_Comprobante_REC-TX-1.pdf
```

Los archivos fueron extraídos y verificados criptográficamente mediante Python:
- **Magic Bytes:** `b'%PDF-'` (firma binaria válida).
- **Streams Descomprimidos:** Contienen la estructura institucional completa, tablas de procedimientos clínicos, montos desglosados y la cláusula obligatoria de simulación sin datos fiscales SUNAT.

---

## 9. DECLARACIÓN DE GOBERNANZA Y REPORTE DE CUENTAS QA (REGLA 12)

En cumplimiento estricto del **Protocolo Permanente de Gobernanza y Gestión de Credenciales de DentiScan**:
1. **Cero Texto Plano:** Ninguna contraseña, hash ni secreto fue expuesto en logs, scripts, artefactos ni commits.
2. **KeePassXC y Bóveda Oficial:** No se modificó la bóveda cifrada `C:\Project\DentiScan_Secure\DentiScan_Credenciales.kdbx`.
3. **Cuentas QA (Regla 12):**
   * **Cuentas Creadas:** 0
   * **Cuentas Modificadas:** 0
   * **Cuentas Desactivadas:** 0
   * **Cuentas Eliminadas:** 0
   * **Estado:** Se utilizó la cuenta existente del paciente de prueba (`prueba.10.linked.qa@dentiscan.pe`) exclusivamente para verificar el inicio de sesión y la generación de comprobantes. El inventario local `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx` permanece intacto y sincronizado al 100% con la base de datos PostgreSQL QA.

