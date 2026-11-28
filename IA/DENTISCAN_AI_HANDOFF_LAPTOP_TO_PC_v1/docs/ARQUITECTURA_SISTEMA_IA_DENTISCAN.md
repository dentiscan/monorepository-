# ARQUITECTURA GENERAL DEL SISTEMA DE INTELIGENCIA ARTIFICIAL DENTISCAN

> **Proyecto:** DentiScan — Tesis de Ingeniería de Software (Huánuco, 2026)  
> **Componente:** Modelos de Deep Learning y Servicios de Inferencia Portables  
> **Paquete de Transferencia:** `DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1`

---

## 1. VISIÓN GENERAL Y PRINCIPIO DE SEPARACIÓN FUNCIONAL

DentiScan integra dos mundos independientes dentro de la misma aplicación odontológica móvil y backend cloud:

1. **Flujo Paciente (Fotografías Intraorales RGB):**
   - **Objetivo:** Educación, autoevaluación preventiva, detección temprana de sarro/placa y orientación para consulta oportuna.
   - **Dispositivo de captura:** Cámara del teléfono móvil (Android).
   - **Modelos:** 5 modelos Ultralytics YOLO11 optimizados para tiempo real (~70-150 ms en GPU, ~500 ms en CPU).
   - **Gobernanza:** Cribado no invasivo. Exclusión estricta de afirmaciones sobre malignidad tisular (`cancer`). Sin numeración FDI. Toda sospecha requiere revisión profesional obligatoria (`requires_odontological_review = True`).

2. **Flujo Odontólogo (Radiografías Panorámicas 2D):**
   - **Objetivo:** Asistencia a la auditoría radiográfica sistemática en gabinete dental.
   - **Entrada:** Ortopantomografía digital en alta resolución (DICOM / TIFF / PNG / JPG).
   - **Modelos:**
     - `YOLO11n-Tooth`: Detección anatómica y asignación de nomenclatura internacional FDI (32 clases: 11 a 48).
     - `YOLO11n-Caries`: Detector primario dedicado de sombras radiolúcidas compatibles con caries.
     - `Attention U-Net`: Segmentación semántica de morfología lesional sobre recortes focales de 256x256 px.
     - `YOLO11n-Findings`: Detección complementaria de lesiones periapicales y molares retenidos/impactados.
     - `EfficientNet-B0`: Baseline exploratorio para clasificación de profundidad.
   - **Gobernanza:**
     - Consenso objetivo sin inflar confianza.
     - Confirmación profesional 100% obligatoria (`requires_odontological_confirmation = True`).
     - **EfficientNet-B0 estrictamente BLOQUEADO en `MODEL_NOT_READY`** bajo gobernanza fail-closed hasta que se ejecute el protocolo de anotación odontológica en Huánuco (Tarea 18.2).

---

## 2. ESQUEMA DE INTERACCIÓN DE MICROSERVICIOS

```mermaid
sequenceDiagram
    autonumber
    actor Odontologo as Odontólogo (DentiScan App)
    actor Paciente as Paciente (DentiScan App)
    participant Gateway as API Gateway / FastAPI
    participant PanoPipe as PanoramicRadiographPipeline
    participant IntraPipe as IntraoralPhotoPipeline
    participant DB as PostgreSQL / Clinical History

    %% Flujo Paciente
    Paciente->>Gateway: POST /api/v1/intraoral/analyze (Foto RGB, view)
    Gateway->>IntraPipe: analyze(image, photo_view)
    IntraPipe->>Gateway: JSON Contrato Paciente (Findings, Quality, Triage)
    Gateway->>Paciente: Renderizado en Flutter (Bounding Boxes + Polígonos)

    %% Flujo Odontólogo
    Odontologo->>Gateway: POST /api/v1/panoramic/analyze (Radiografía)
    Gateway->>PanoPipe: analyze(image, radiograph_id)
    PanoPipe->>Gateway: JSON Contrato Odontólogo (Teeth FDI, Caries, Masks, Findings, MODEL_NOT_READY)
    Gateway->>Odontologo: Visualización en Odontograma Interactivo (Flutter)
    Odontologo->>Gateway: Confirmar / Rectificar hallazgos
    Gateway->>DB: Persistir en Historial Clínico Oficial
```

---

## 3. RENDIMIENTO Y CONSUMO DE RECURSOS

| Métrica | Flujo Paciente (Intraoral) | Flujo Odontólogo (Panorámica) |
| :--- | :--- | :--- |
| **Modelos involucrados** | 5 modelos YOLO11 | 4 modelos activos + 1 servicio fail-closed |
| **Peso total de pesos** | 25.76 MB | 100.62 MB |
| **VRAM requerida (GPU)** | ~1.5 GB | ~3.0 GB |
| **RAM requerida (CPU)** | ~2.0 GB | ~3.5 GB |
| **Latencia promedio GPU** | 80 – 150 ms | 400 – 850 ms |
| **Latencia promedio CPU** | 450 – 900 ms | 1.8 s – 3.2 s |
| **Concurrencia recomendada** | 2 a 4 peticiones | 1 a 2 peticiones (Semáforo de GPU) |
