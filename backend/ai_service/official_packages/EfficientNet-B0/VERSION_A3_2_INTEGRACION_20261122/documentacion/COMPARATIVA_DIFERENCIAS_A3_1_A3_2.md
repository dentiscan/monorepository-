# DENTISCAN — COMPARATIVA TÉCNICA DE DIFERENCIAS A3.1 vs A3.2
## CIERRE FOCAL DEL CONTRATO DE GEOMETRÍA Y BOUNDING BOX

**Fecha:** 22 de Noviembre de 2026  
**Módulo:** EfficientNet-B0 (Clasificación de Severidad de Caries D0 - D4)  
**Versión Base:** A3.1 (`VERSION_A3_1_INTEGRACION_20261122`)  
**Versión Actual:** A3.2 (`VERSION_A3_2_INTEGRACION_20261122`)  
**Checkpoint Oficial:** `best.pt` (Época 76, Exp C, 48,648,331 bytes, SHA-256: `6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc`) — **100% INTACTO**.

---

### 1. MOTIVACIÓN DE LA VERSIÓN A3.2

En la auditoría de A3.1, se identificó un defecto en el contrato de geometría:
- Cuando `trusted_context` contenía `study_bbox` en `ABSOLUTE_PIXEL` y el cliente enviaba un `bbox` en `NORMALIZED_0_1`, la validación condicional se omitía porque evaluaba únicamente `coordinate_space == trusted_context.coordinate_space`.
- Esto permitía que la solicitud fuera aceptada con `provenance_verified=True`, y además, el código realizaba un re-recorte de la imagen mediante el bbox arbitrario del cliente (`img_pil.crop(box)`).

---

### 2. CORRECCIONES ARQUITECTÓNICAS IMPLEMENTADAS EN A3.2

| Aspecto | Versión A3.1 | Versión A3.2 (Corrección Definitiva) |
|:---|:---|:---|
| **Preservación del ROI Autorizado** | Podía re-recortar la imagen con `img_pil.crop(box)` si `crop_bbox` era None. | **Prohibición estricta de re-recorte.** En presencia de `trusted_context`, los bytes recibidos son el ROI verificado. El re-recorte solo se permite en modo no verificado. |
| **Omisión por Espacio de Coordenadas** | Si `coordinate_space` difería, no se comparaba el bbox, permitiendo el pase. | **Validación obligatoria y estricta.** Si los espacios difieren y no existen dimensiones de estudio certificadas para transformar, se **rechaza fail-closed** con `UnauthorizedRoiBoundingBoxError`. |
| **Conversión de Espacios Verificada** | No implementada para `crop_bbox`. | Para `crop_bbox`, se transforma rigurosamente entre `NORMALIZED_0_1` y `ABSOLUTE_PIXEL` utilizando las dimensiones físicas del ROI decodificado (`img_w`, `img_h`). |
| **Frontera de Confianza Documentada** | Consideraba el contexto como un token de datos. | Se aclara que el hash SHA-256 prueba igualdad de bytes, mientras que la autenticidad clínica proviene de la consulta del backend; no es certificación criptográfica autónoma. |
| **Metadatos del Paquete** | `MANIFIESTO_INSTALACION.json` y `config_modelo.json` conservaban identificadores A3 y 20 pruebas. | Actualizados a **A3.2** y suite de **35 pruebas**. |
| **Hash Comunicado de `best.pt`** | Errata de transcripción en el mensaje (`6554f7129f...`). | Rectificado formalmente: el hash físico en disco siempre ha sido `6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc`. |

---

### 3. RESULTADOS DE LA SUITE DE REGRESIÓN

- **Suite A3.1:** 28 pruebas (0.553s) — PASS.
- **Suite A3.2:** **35 pruebas** (0.592s en CPU) — **100% PASS** (35/35).
  - Nuevas pruebas 29 a 35 cubren: caso reproducido ChatGPT, igual tupla en distinto espacio, distinta tupla en mismo espacio, ROI sin bbox, inferencia sin re-recorte, rechazo de roi_id y rechazo de tooth_id.
