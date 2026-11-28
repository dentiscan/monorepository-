# Rol de YOLO11-Findings dentro del Pipeline DentiScan (`V29_A2_20261125`)

## 1. Los 5 Componentes del Pipeline Panorámico (`Proyecto_de_tesis_TP1`)
| # | Componente | Rol en DentiScan | Relación con YOLO11-Findings |
| :---: | :--- | :--- | :--- |
| 1 | **YOLO11-Tooth** | Detección, segmentación y numeración FDI (32 piezas) | Referencia espacial FDI opcional para Findings. |
| 2 | **YOLO11-Findings** | Identificación de hallazgos complementarios (35 clases) | **Este paquete (`V29_A2_20261125`)**. |
| 3 | **YOLO11-Caries** | Detección primaria de lesiones sospechosas de caries | No es sustituido por Findings. |
| 4 | **Attention U-Net** | Segmentación pixelar de lesión en ROI | No es sustituido por Findings. |
| 5 | **EfficientNet-B0** | Clasificación de severidad D0–D4 | No es sustituido por clases de Findings. |

## 2. Reglas de Asociación Espacial con YOLO11-Tooth
- No obligar asociación FDI a hitos anatómicos (`condyle`, `hard_palate`, `inferior_alveolar_nerve_canal`, `inferior_border_of_mandible`, `maxillary_sinus`, `ramus_of_mandible`).
- Permitir vinculación espacial opcional (`IoU`/contención), ausente, única o múltiple/ambigua en `filling`, `crown`, `crown_and_bridge`, `periapical_lesion`, `missing_teeth`, etc., sin inventar códigos FDI.
- Estado actual: `PENDIENTE_INTEGRACION_CONJUNTA`. No modificar aún FastAPI ni Flutter hasta la integración conjunta de los cinco modelos.
