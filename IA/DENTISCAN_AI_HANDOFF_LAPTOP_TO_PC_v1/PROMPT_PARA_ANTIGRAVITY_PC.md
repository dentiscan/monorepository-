# PROMPT AUTOMÁTICO PARA EL CHAT DE ANTIGRAVITY EN LA PC OFICIAL DE DESARROLLO

> **Instrucciones para el tesista:**  
> Copia **TODO** el texto dentro de este archivo y pégalo directamente en la ventana de chat del agente **Antigravity en tu PC de escritorio** (donde tienes abierto el proyecto `C:\Project\Proyecto_de_tesis_TP1`).

---

```markdown
# INSTRUCCIÓN DE INTEGRACIÓN DEL SISTEMA DE IA DENTISCAN (HANDOFF LAPTOP -> PC)

Actúa como Principal AI Engineer, Software Architect y Full-Stack Mobile & Backend Specialist en Flutter y FastAPI.

Estamos desarrollando la tesis de Ingeniería de Software:
**"Aplicación móvil basada en Deep Learning para la automatización de la detección y apoyo en el diagnóstico de la severidad de lesiones cariosas en radiografías panorámicas en la ciudad de Huánuco."**
Nuestra aplicación oficial se denomina **DentiScan**.

Acabo de transferir desde la laptop de entrenamiento el paquete maestro autónomo y verificado denominado:
`DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1`

Tu objetivo en esta PC es **integrar ambos subsistemas de Inteligencia Artificial (Radiografías Panorámicas y Fotografías Intraorales) dentro de la arquitectura oficial de DentiScan**, respetando estrictamente las 64 historias de usuario, los flujos diseñados en Figma, la base de datos PostgreSQL y la gobernanza bioética aprobada en las auditorías independientes.

---

## 1. INVENTARIO REAL Y COMPONENTES TRANSFERIDOS

El paquete transferido contiene 10 modelos de Deep Learning previamente entrenados y testeados (con un total de ~126.4 MB de pesos puros):

### A. FLUJO ODONTÓLOGO — Pipeline Radiográfico Panorámico (`models/panoramic/`):
1. `best_yolo11_tooth_fdi.pt` (5.27 MB, SHA-256: `999fd60d840631e61a9847810571e49819ef15896ebc2efa8d705d2c40b10f8f`):
   - **Tarea:** Detección y localización de 32 piezas dentales permanentes adultas bajo norma FDI (11 a 48).
   - **Estado:** LISTO PARA INFERENCIA EXPERIMENTAL (mAP50: 88.4%).
2. `best_yolo11_caries_768px.pt` (5.28 MB, SHA-256: `6a2c57e2227da8e7b2ef80511b5177af2ceb974500a7c45d395a85e59f10a0a5`):
   - **Tarea:** Detector primario exclusivo de sombras radiolúcidas sospechosas de caries (768x768 px).
   - **Estado:** LISTO PARA INFERENCIA EXPERIMENTAL (mAP50: 61.2%).
3. `best_attention_unet_multires.pt` (30.04 MB, SHA-256: `2d5efa80fe3749b25745de942ba743f3d6dc947ade490daaf15e978fd466de0a`):
   - **Tarea:** Segmentación semántica de morfología de la lesión sobre recortes focales de 256x256 px.
   - **Estado:** LISTO PARA INFERENCIA EXPERIMENTAL (Dice: 0.8418, IoU: 0.7287).
4. `best_yolo11_findings.pt` (5.26 MB, SHA-256: `4fa66bd44823df34fe5df3047f51a312ce9730f49ea5e9cfc00e415d8578a6a3`):
   - **Tarea:** Detección de hallazgos complementarios (`periapical_lesion`, `impacted_tooth`, `caries`).
   - **Regla metodológica:** Sus caries se aíslan como observaciones complementarias; NO activan Attention U-Net ni inflan artificialmente la confianza primaria.
   - **Estado:** LISTO PARA INFERENCIA EXPERIMENTAL.
5. `best_efficientnet_b0_severity_exploratory.pt` (50.12 MB, SHA-256: `a0bf62184037d46206d830ee83e52a32a4977a0d218ff1fa33943101e84d07bc`):
   - **Tarea:** Clasificador de 4 clases de severidad (`noncaries`, `caries_superficial`, `caries_media`, `caries_profunda`).
   - **ESTADO CLÍNICO OBLIGATORIO:** **BLOQUEADO BAJO GOBERNANZA FAIL-CLOSED (`MODEL_NOT_READY`)**. Carece de Ground Truth clínico validado por odontólogos en Huánuco. NO habilitar para diagnóstico en pacientes.

### B. FLUJO PACIENTE — Pipeline Fotográfico Intraoral (`models/intraoral/`):
6. `best_intraoral_caries_segmentation.pt` (5.77 MB, SHA-256: `81bca6aa734f08db1bdfec3b793193519b2b92a0d6ff415b28d3e934e53a5fcc`):
   - **Tarea:** Segmentación de coronas dentales (mAP50-95: 73.5%) y cavidades abiertas (YOLO11n-seg, 640px).
   - **Nota técnica:** No asigna numeración FDI en fotos RGB.
7. `best_intraoral_cam_detection.pt` (5.24 MB, SHA-256: `78678b379f7f01859f3cb575f28ee2c97d525e78e75103b20a45e52188d43245`):
   - **Tarea:** Detección de 6 clases: `Caries`, `Cavity`, `Filling`, `Normal`, `Plaque`, `Stain`.
8. `best_intraoral_caries2_detection.pt` (5.26 MB, SHA-256: `d508674738d2ac0ac6a2520ce9c6dca61b38d7cbf055e326fa5aee4c2b63fb7f`):
   - **Tarea:** Detección de alta sensibilidad para manchas y caries en caras libres (mAP50: 72.8%).
9. `best_oral_disease_detection.pt` (5.25 MB, SHA-256: `f82c7a2fbda3935a157dfe05452514cbe33ae4558703f0ab734b5b7c955b34c8`):
   - **Tarea:** Detección de patología oral: `calculus`, `cancer`, `caries`, `gingivitis`, `ulcer`.
   - **FILTRO BIOÉTICO OBLIGATORIO:** La clase `cancer` presenta solo 17.88% de recall. **ESTÁ TOTALMENTE SUPRIMIDA** para pacientes mediante `IntraoralClinicalFilter`.
10. `best_oral_image_classification.pt` (3.05 MB, SHA-256: `4048ce33145d6a19eb589517e9725d8df4096abc2454e66c6e113fc89fd81123`):
    - **Tarea:** Clasificación global de escena / triaje en 6 clases.
    - **Regla de reconciliación:** Un resultado 'Normal' no puede anular detecciones focales de caries o placa.

---

## 2. REGLAS INNEGOCIABLES DE INTEGRACIÓN

1. **NO REENTRENAR NINGÚN MODELO:** Los 10 checkpoints están finalizados, verificados y sus pesos no deben modificarse.
2. **PRESERVAR LA ARQUITECTURA OFICIAL:** La PC ya tiene un repositorio estructurado con Docker, FastAPI y Flutter. Integra estos modelos dentro de un microservicio de inferencia o servicio modular existente (e.g. `app/services/ai_engine/`). No reemplaces la base de datos ni borres la configuración existente.
3. **RESPETAR LAS 64 HISTORIAS DE USUARIO Y LOS FLUJOS FIGMA:**
   - Para el Odontólogo: la radiografía debe permitir visualizar dientes con sus números FDI, cajas delimitadoras y máscaras morfológicas; cada hallazgo requiere confirmación profesional manual para pasar al historial clínico.
   - Para el Paciente: la captura fotográfica (frontal, superior, inferior) es únicamente preventiva; debe incluir advertencias sobre limitaciones de iluminación y saliva, y el recordatorio de acudir a consulta presencial.
4. **MANTENER EFFICIENTNET-B0 EN `MODEL_NOT_READY`:** En la interfaz de Flutter, muestra la severidad como "En Calibración / Pendiente de Validación Odontológica" con el badge fail-closed. No generes diagnósticos de profundidad automáticos.
5. **COORDENADAS NORMALIZADAS:** Consume los campos `box_normalized` y `polygons_normalized` que ya entrega el motor (valores de `0.0` a `1.0`) para que el `CustomPainter` de Flutter no se desalinee al escalar en distintos tamaños de pantalla.

---

## 3. PASOS DE EJECUCIÓN INMEDIATA

1. **Verificar el paquete transferido:**
   Ejecuta en PowerShell:
   ```powershell
   python ai_handoff\DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1\scripts\verify_pc_installation.py
   ```
   Debe reportar los 10 checkpoints OK y las dos inferencias de calentamiento completadas.

2. **Leer `manifest.json` y los contratos JSON:**
   - `manifest.json`: contiene rutas relativas, resoluciones de entrada y configuraciones de cada modelo.
   - `contracts/dentist_panoramic_schema.json`: esquema de respuesta para el odontólogo.
   - `contracts/patient_intraoral_schema.json`: esquema de respuesta para el paciente.

3. **Copiar los módulos a la estructura de backend de DentiScan:**
   - Mueve o referencia `models/`, `inference/` y `config/` dentro de tu microservicio de backend.
   - Usa los wrappers ya creados:
     - `from inference.panoramic.panoramic_pipeline import PanoramicRadiographPipeline`
     - `from inference.intraoral.intraoral_pipeline import IntraoralPhotoPipeline`

4. **Exponer los Endpoints FastAPI:**
   - `POST /api/v1/panoramic/analyze`
   - `POST /api/v1/intraoral/analyze`

5. **Conectar los Clientes Flutter:**
   - Conectar la pantalla del odontólogo al endpoint panorámico y renderizar el odontograma con las cajas FDI y máscaras U-Net.
   - Conectar la pantalla del paciente al endpoint intraoral y renderizar las observaciones preventivas.

6. **Realizar una prueba de integración extremo a extremo.**

Por favor, confirma la recepción de este prompt, audita los archivos transferidos en tu directorio local y dime por qué paso deseas comenzar la integración en la PC.
```
