# Model Card y Métricas Científicas Oficiales V29 — YOLO11-Findings (`V29_A2_20261125`)

- **Denominación oficial:** YOLO11-Findings — Modelo oficial de identificación de hallazgos odontológicos complementarios de DentiScan.
- **Identificador interno:** `yolo11_findings` (`YOLO11-Findings-V1`) | **Arquitectura:** `YOLO11s-seg` (`35` clases)
- **Estado de selección:** `MODELO_OFICIAL_DENTISCAN` | **Entrenamiento:** `ENTRENAMIENTO_FINALIZADO` | **Implementación:** `PENDIENTE_INTEGRACION_CONJUNTA`
- **Checkpoint definitivo:** Candidato A — Piloto Fase 2, época 12 (`modelo/best.pt`, `20,530,084` B, SHA-256 `68ffd63c0e157ae8dceedb375a674d58f30789ee552b30fbe1ae92b77a522de5`).
- **Resultados homogéneos V29 (Validation `2,524` imgs, `18,578` cajas GT, `16,417` máscaras reales, `conf=0.001`):**
  - Box: `P=0.55208`, `R=0.54217`, `mAP50=0.50324`, `mAP50-95=0.31079`
  - Mask: `P=0.48348`, `R=0.50196`, `mAP50=0.43804`, `mAP50-95=0.23368`
  - **Fitness combinado:** **`0.54447`** (`+9.91%` vs histórico homogéneo 200e `0.49537`).
- **Calibración exploratoria V29 (`t=0.30`, `FPPI <= 2.0/img`):** `TP=12,449`, `FP=4,739`, `FPPI=1.878`, `Micro-F1=0.6961`. No es umbral clínicamente certificado.
- **Clases sin soporte positivo en Validation (`6`):** `1: ankylosed_teeth`, `2: ankyolised_teeth`, `3: ankyolised_tooth`, `6: broken_tooth`, `10: erupting_tooth`, `12: fracture`.
