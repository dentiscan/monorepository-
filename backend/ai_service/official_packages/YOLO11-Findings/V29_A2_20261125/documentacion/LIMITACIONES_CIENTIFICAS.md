# Limitaciones Científicas y Alcance Clínico Obligatorios — YOLO11-Findings (`V29_A2_20261125`)

1. **Sin Test externo independiente acreditado** para `YOLO11-Findings`.
2. **Test de Attention U-Net (`342` imágenes) excluido** (`evidencias/auditoria_bloqueo_test_342_v28.json`).
3. **Independencia completa por paciente no acreditada**.
4. **Seis clases sin positivos GT en Validation** (`1, 2, 3, 6, 10, 12`) y soporte crítico bajo en `shortened_rct` (`6` GT) y `root_canal_beyond_apex` (`7` GT).
5. **Calibración V29 estrictamente exploratoria** en cajas de Validation (`clinical_probability_calibrated = false`).
6. **Scores brutos sin calibración probabilística clínica**.
7. **Falsos positivos/negativos posibles**; `OK_NO_DETECTIONS` jamás certifica normalidad clínica.
8. **Revisión odontológica obligatoria (`review_required = true`)**; las aprobaciones técnicas de CPU/CUDA no equivalen a certificación clínica ni diagnóstico autónomo (`clinical_certification = false`).
