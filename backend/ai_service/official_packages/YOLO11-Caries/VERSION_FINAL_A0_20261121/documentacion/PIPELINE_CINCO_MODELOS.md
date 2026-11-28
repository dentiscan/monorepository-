# DENTISCAN — ARQUITECTURA DE INTEGRACIÓN MULTI-MODELO
## INTEROPERABILIDAD DE YOLO11-CARIES EN EL PIPELINE DE CINCO MODELOS
### Paquete: VERSION_FINAL_A0_20261121

---

### 1. Los Cinco Modelos de Deep Learning de DentiScan

DentiScan integra una suite de cinco modelos especializados diseñados para operar de forma modular y orquestada sobre estudios radiográficos dentales:

```mermaid
flowchart TD
    Rad[Radiografía Panorámica de Entrada] --> Tooth[1. YOLO11-Tooth\nSegmentación y Numeración FDI]
    Rad --> Findings[2. YOLO11-Findings\n35 Hallazgos Radiográficos]
    Rad --> Caries[3. YOLO11-Caries\nDetección de Lesiones Sospechosas]
    
    Caries --> SpatialMatch{Asociador Espacial\nCaries-Diente}
    Tooth --> SpatialMatch
    SpatialMatch --> DentalChart[Odontograma con Caries por Diente FDI]

    Caries -.-> AttUNet[4. Attention U-Net\nSegmentación Fina a Nivel de Píxel\n(Opcional / Futuro)]
    AttUNet -.-> EffNet[5. EfficientNet-B0\nClasificación de Severidad\n(DESHABILITADO / CONDICIONAL)]
```

| Modelo | Arquitectura | Función Principal | Salida Contractual |
| :--- | :--- | :--- | :--- |
| **1. YOLO11-Tooth** | YOLO11s-seg | Detección, segmentación poligonal y numeración dental FDI (32 dientes permanentes). | Máscaras de dientes y números FDI (11 a 48). |
| **2. YOLO11-Findings** | YOLO11s-seg | Detección y segmentación de 35 hallazgos radiográficos (impactaciones, prótesis, etc.). | Cajas y máscaras etiquetadas por hallazgo. |
| **3. YOLO11-Caries** | YOLO11s | Modelo oficial de detección de posibles lesiones cariosas (Estado: MODELO_OFICIAL_DENTISCAN). | Cajas delimitadoras (`suspected_caries`). |
| **4. Attention U-Net** | Attention U-Net | Segmentación píxel a píxel de la desmineralización o cavitación. | Máscara binaria de superficie cariosa. |
| **5. EfficientNet-B0** | EfficientNet-B0 | Clasificación experimental de severidad (Estado: *Deshabilitado/Condicional*). | Grado o categoría de severidad validada. |

---

### 2. Delimitación Estricta de Competencias (Lo que YOLO11-Caries NO hace)

> [!CAUTION]
> **RESTRICCIONES METODOLÓGICAS Y CLÍNICAS FUNDAMENTALES:**
> 1. **NO es un clasificador de severidad:** El modelo fue entrenado exclusivamente para detectar presencia/localización (`detect`), no para calificar profundidad esmalte-dentina-pulpa ni estadios ICDAS.
> 2. **NO emite diagnóstico definitivo:** Localiza regiones con opacidad/densidad sugestiva; el diagnóstico corresponde al profesional de la salud.
> 3. **NO formula planes de tratamiento:** Prohibido asociar automáticamente intervenciones (ej. obturación, endodoncia, exodoncia) a partir del tamaño o confianza de la caja.

---

### 3. Mecanismo de Asociación Espacial con YOLO11-Tooth

Para que una caja de caries adquiera relevancia odontológica, debe asociarse al diente anatómico específico según la nomenclatura FDI internacional (ej. Pieza 16, 21, 36, 48).

#### 3.1. Premisas Obligatorias
- Ambos modelos deben procesar **exactamente la misma imagen fuente** (mismas dimensiones originales $W\times H$ sin distorsiones geométricas asimétricas).
- La numeración FDI no puede ser inventada por YOLO11-Caries; **debe provenir del servicio de YOLO11-Tooth**.

#### 3.2. Algoritmo de Asociación Geométrica Propuesto
1. **Punto Central de la Caja de Caries:**
   $$C_x = \frac{x_1 + x_2}{2}, \quad C_y = \frac{y_1 + y_2}{2}$$
2. **Prueba de Pertenencia Diente-Caries:**
   - Se evalúa si el centro $(C_x, C_y)$ está contenido dentro del polígono de segmentación dental de alguna pieza detectada por YOLO11-Tooth (`cv2.pointPolygonTest`).
   - Se calcula el índice de solapamiento de área (IoU / Intersection over Caries Area):
     $$\text{Overlap Ratio} = \frac{\text{Área}(\text{Caja Caries} \cap \text{Polígono Diente})}{\text{Área}(\text{Caja Caries})}$$
3. **Manejo de Casos Especiales:**
   - **Caries Interproximal (Zona de Contacto):** Si una lesión coincide en el espacio interdental entre dos dientes adyacentes (ej. piezas 15 y 16), el sistema registra:
     `associated_tooth_fdi: [15, 16]`, `fdi_assignment_status: "INTERPROXIMAL_SHARED"`.
   - **Ausencia de Diente Asignable:** Si una caja no intersecta ningún diente (ej. fragmento radicular no segmentado, tercer molar ectópico o artefacto), se reporta:
     `associated_tooth_fdi: null`, `fdi_assignment_status: "NO_TOOTH_FOUND"`.

---

### 4. Interoperabilidad Futura con Attention U-Net

En fases posteriores, las cajas delimitadoras de YOLO11-Caries pueden servir como **Regiones de Interés (ROIs)** para guiar la segmentación fina a nivel de píxel con Attention U-Net:

1. **Requisitos de Transformación de Recorte:**
   - La caja de YOLO11-Caries debe expandirse simétricamente con un margen de seguridad (*padding*) del $15\%$ al $20\%$ para capturar tejido sano circundante de referencia.
   - Debe ajustarse a una relación de aspecto cuadrada ($1:1$) con interpolación bilineal a la resolución nativa de Attention U-Net ($256\times 256$ o $512\times 512$).
2. **Dependencia y Estado:**
   - Actualmente, la auditoría de Attention U-Net mantiene el estado `TEST_INVENTARIO_NO_CERTIFICADO` e `INDEPENDENCIA_TRAIN_VAL_NO_CERTIFICADA`. Por ende, el encadenamiento automático permanece deshabilitado hasta nueva autorización.

---

### 5. Interoperabilidad con EfficientNet-B0 (Condicional)

- EfficientNet-B0 permanece como módulo experimental de investigación (`exp_b_opt`, V4.4).
- Su integración downstream requerirá que el recorte provenga de una segmentación validada y que la asignación de categorías cuente con certificación clínica de ground truth.
