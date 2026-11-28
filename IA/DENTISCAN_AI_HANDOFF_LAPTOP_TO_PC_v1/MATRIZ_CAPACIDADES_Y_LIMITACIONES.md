# MATRIZ DE CAPACIDADES Y LIMITACIONES DE LOS MODELOS DE INTELIGENCIA ARTIFICIAL (DENTISCAN)

> **Tesis de Ingeniería de Software:**  
> *Aplicación móvil basada en Deep Learning para la automatización de la detección y apoyo en el diagnóstico de la severidad de lesiones cariosas en radiografías panorámicas en la ciudad de Huánuco.*  
> **Paquete de Transferencia:** `DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1`  
> **Fecha:** Noviembre 2026

---

## 1. RESUMEN ARQUITECTÓNICO Y DESACOPLAMIENTO DE FLUJOS

DentiScan implementa dos pipelines de visión artificial completamente independientes según el usuario funcional y la modalidad de entrada:

```mermaid
graph TD
    subgraph PACIENTE["FLUJO PACIENTE (Fotografía Intraoral RGB)"]
        P1["Captura Celular (Frontal / Superior / Inferior)"] --> P2["ImageValidator (Anti-DoS, RGB, Calidad)"]
        P2 --> P3["YOLO11n-cls (Triaje Global)"]
        P2 --> P4["YOLO11n-seg (Dientes y Cavidades)"]
        P2 --> P5["YOLO11n Intraoral Cam (Superficie)"]
        P2 --> P6["YOLO11n Caries 2 (Spot Caries)"]
        P2 --> P7["YOLO11n Oral Disease (Patología)"]
        P3 & P4 & P5 & P6 & P7 --> P8["ClinicalSafetyFilter (Supresión Cáncer, Reconciliación)"]
        P8 --> P9["Contrato Paciente (Requires Odontological Review)"]
    end

    subgraph ODONTOLOGO["FLUJO ODONTÓLOGO (Radiografía Panorámica)"]
        O1["Carga Ortopantomografía (DICOM/JPG/PNG)"] --> O2["YOLO11n-Tooth (32 Clases FDI)"]
        O1 --> O3["YOLO11n-Caries (Detector Primario 768px)"]
        O1 --> O4["YOLO11n-Findings (Periapical, Retenidos)"]
        O2 & O3 --> O5["Tooth-Lesion Association Service"]
        O3 --> O6["Attention U-Net (Segmentación Lesión 256px)"]
        O6 --> O7["EfficientNet-B0 (Severidad Fail-Closed)"]
        O7 --> O8["Gobernanza Fail-Closed: MODEL_NOT_READY"]
        O4 & O5 & O6 & O8 --> O9["Contrato Odontólogo (Requires Professional Confirmation)"]
    end
```

---

## 2. MATRIZ COMPARATIVA DETALLADA DE LOS 10 MODELOS

| ID Modelo | Nombre | Pipeline / Flujo | Tarea / Arquitectura | Clases | Resolución | Capacidades Verificadas | Limitaciones Técnicas Críticas | Salvaguarda Clínica / Bioética |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **PANO-01** | `pano_yolo11n_tooth_fdi` | Panorámica (Odontólogo) | Detección (YOLO11n) | 32 dientes FDI (11 a 48) | 1024x1024 | Localización de piezas permanentes adultas. mAP50: 88.4%. | No incluye dentición temporal / decidua (niños). Dientes supernumerarios no codificados. | Requiere confirmación por el odontólogo tratante. |
| **PANO-02** | `pano_yolo11n_caries_primary` | Panorámica (Odontólogo) | Detección (YOLO11n) | 1 (`caries`) | 768x768 | Origen primario exclusivo de ROIs para Attention U-Net. mAP50: 61.2%. | No determina profundidad anatómica por sí mismo. Posibles falsos positivos en sombras anatómicas. | Toda sospecha debe ser ratificada en radiografía por el odontólogo. |
| **PANO-03** | `pano_attention_unet_multires` | Panorámica (Odontólogo) | Segmentación Semántica (Attention U-Net) | 1 (`caries_lesion_mask`) | 256x256 (crop focal) | Delineación morfológica precisa de la lesión. Dice: 0.8418, IoU: 0.7287. | Opera únicamente sobre parches recortados; no recibe panorámicas completas. | La máscara es una sugerencia gráfica, no define límite de cavidad quirúrgica. |
| **PANO-04** | `pano_yolo11n_findings_multiclass` | Panorámica (Odontólogo) | Detección (YOLO11n) | 3 (`caries`, `periapical_lesion`, `impacted_tooth`) | 768x768 | Detección de lesiones periapicales y molares retenidos. | Sus detecciones de caries no activan U-Net ni inflan la confianza primaria. | Clasificado como `PROVISIONAL_FINDING`. |
| **PANO-05** | `pano_efficientnet_b0_severity_exploratory` | Panorámica (Odontólogo) | Clasificación (EfficientNet-B0) | 4 (`noncaries`, `caries_superficial`, `caries_media`, `caries_profunda`) | 224x224 (parche dental) | Baseline exploratorio preentrenado. | **SIN GROUND TRUTH CLÍNICO VALIDADO**. Etiquetas de dataset comunitario no auditadas. | **ESTRICTAMENTE BLOQUEADO (`MODEL_NOT_READY`)** bajo gobernanza fail-closed. |
| **INTRA-01** | `intra_yolo11n_seg_caries_tooth` | Intraoral (Paciente) | Segmentación de Instancias (YOLO11n-seg) | 4 (`Caries`, `Cavity`, `Crack`, `Tooth`) | 640x640 | Delimitación anatómica de coronas dentales (mAP50-95: 73.5%) y cavidades visibles. | Segmentación de caries con bajo mAP50-95 (7.93%). No asigna numeración FDI. | Muestra advertencia visual; prohibido su uso para cálculo de volumen o fresado. |
| **INTRA-02** | `intra_yolo11n_cam_detection` | Intraoral (Paciente) | Detección (YOLO11n) | 6 (`Caries`, `Cavity`, `Filling`, `Normal`, `Plaque`, `Stain`) | 640x640 | Identificación de empastes, placa bacteriana, tinciones y cavidades superficiales. mAP50: 65.4%. | Sensible a brillos de flash, saliva y ángulo de toma fotográfica. | Función informativa preventiva para el paciente. |
| **INTRA-03** | `intra_yolo11n_caries2_dedicated` | Intraoral (Paciente) | Detección (YOLO11n) | 1 (`Caries`) | 640x640 | Detector focal especializado de alto recall para manchas y lesiones cariosas visibles. mAP50: 72.8%. | Solo detecta lesiones en caras libres oclusales/vestibulares; no ve caras interproximales. | Se deduplica contra Intraoral Cam para evitar alarmas redundantes. |
| **INTRA-04** | `intra_yolo11n_oral_disease` | Intraoral (Paciente) | Detección (YOLO11n) | 5 (`calculus`, `cancer`, `caries`, `gingivitis`, `ulcer`) | 640x640 | Identificación de sarro/cálculo, inflamación gingival y aftas/úlceras. mAP50: 51.2%. | Clase `cancer` presenta recall inaceptable (17.88%, falsos negativos 82.12%). | **SUPRESIÓN TOTAL DE ALERTAS DE CÁNCER** en la entrega a pacientes. Requiere biopsia presencial. |
| **INTRA-05** | `intra_yolo11n_cls_oral_triage` | Intraoral (Paciente) | Clasificación de Escena (YOLO11n-cls) | 6 (`Calculus`, `Hypodontia`, `Mouth ulcer`, `Normal`, `caries`, `tooth discoloration`) | 224x224 | Triaje preliminar general de la foto. Precisión Top-1: 86.5%. | Clasificación a nivel de imagen completa; no localiza espacialmente la lesión. | Un resultado global de 'Normal' **NUNCA anula** detecciones focales de los otros modelos. |

---

## 3. DIFERENCIAS CLAVE ENTRE MODALIDADES

### Fotografías Intraorales RGB (Paciente)
- **Origen:** Cámara de teléfono móvil smartphone estándar (Android).
- **Vistas:** Frontal, superior (arcada maxilar) e inferior (arcada mandibular).
- **Alcance real:** Cribado visual preventivo y educación en higiene bucal.
- **Lo que SÍ puede hacer:** Señalar sospechas de placa bacteriana, restos de sarro, cambios de coloración, cavidades abiertas y restauraciones visibles.
- **Lo que NO puede hacer:**
  - Diagnosticar caries interproximales ocultas entre dientes contiguos.
  - Evaluar la profundidad de invasión en esmalte o dentina.
  - Asignar código anatómico FDI internacional (no hay visión panorámica completa).
  - Sustituir la exploración con sonda y espejo de un odontólogo.

### Radiografías Panorámicas (Odontólogo)
- **Origen:** Equipo ortopantomógrafo digital (ortopantomografía panorámica 2D).
- **Alcance real:** Asistencia en la auditoría radiográfica sistemática de la arcada completa.
- **Lo que SÍ puede hacer:** Detectar y numerar automáticamente hasta 32 dientes permanentes bajo norma FDI, señalar sombras radiolúcidas compatibles con caries, segmentar la morfología de la lesión en parches de 256 px e identificar lesiones periapicales y molares impactados.
- **Lo que NO puede hacer:**
  - Dictaminar severidad clínica o prescripción de tratamiento sin confirmación odontológica.
  - Diagnosticar necrosis pulpar o pulpitis sin pruebas clínicas de vitalidad (frío, calor, percusión).

---

## 4. ESTADO DE GOBERNANZA CLÍNICA FAIL-CLOSED

Conforme a las auditorías independientes de las Tareas 17.3.2 y 18.2:

1. **EfficientNet-B0 (Severidad):**
   - Estado: `MODEL_NOT_READY`.
   - Causa: Falta de validación con el protocolo de Ground Truth multi-evaluador (2 evaluadores odontológicos + 1 árbitro sobre imágenes de Huánuco).
   - Bloqueo técnico: La clase `FailClosedSeverityService` rechaza toda inferencia clínica automática (`diagnosis_generated = False`, `requires_odontological_confirmation = True`).

2. **Convertidor Universal U0–U7 v3.0.2:**
   - La ontología U0–U7 v3.0.2 define niveles anatómicos matemáticos rigurosos.
   - En el backend DentiScan, se preserva como un módulo de apoyo académico e interoperabilidad, sin facultar al clasificador de severidad para emitir diagnósticos automatizados.
