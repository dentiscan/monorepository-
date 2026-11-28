# DENTISCAN — RECTIFICACIÓN CIENTÍFICA Y CLÍNICA (V-A3.1)
## ALCANCE DE CLASIFICACIÓN DE SEVERIDAD DE CARIES DENTAL (EFFICIENTNET-B0)

**Fecha:** 22 de Noviembre de 2026  
**Checkpoint Oficial:** `best.pt` (Época 76, Exp C, Macro-F1: 0.787404, Exactitud: 87.40%)  
**SHA-256 Checkpoint:** `6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc` (48,648,331 bytes)  
**Condición Clínica:** NO HOMOLOGADO PARA DIAGNÓSTICO AUTÓNOMO — ORIENTACIÓN TÉCNICA DE APOYO  

---

### 1. RECTIFICACIÓN TERMINOLÓGICA Y TAXONÓMICA

1. **Clases D0 a D4 NO son ICDAS®:**
   - Las clases D0, D1, D2, D3 y D4 utilizadas en este modelo corresponden a profundidades radiológicas de desmineralización técnica derivadas de conjuntos de datos de investigación panorámica.
   - **No constituyen una certificación clínica ICDAS® (International Caries Detection and Assessment System).** El sistema ICDAS requiere inspección visual y táctil en piezas limpias, secas y con iluminación clínica, condiciones imposibles de evaluar únicamente con una radiografía bidimensional.

2. **D4 NO confirma por sí solo necrosis pulpar:**
   - La clasificación D4 indica una lesión radiológica profunda en proximidad a la cámara pulpar.
   - **Bajo ninguna circunstancia D4 certifica necrosis pulpar o pulpitis irreversible por sí misma.** El diagnóstico del estado pulpar exige inexorablemente pruebas clínicas directas (sensibilidad térmica al frío/calor, pruebas de vitalidad pulpar eléctrica y percusión) realizadas por un odontólogo colegiado.

3. **Incalibración de Probabilidades Softmax:**
   - Los valores numéricos emitidos en `softmax_probabilities` son activaciones matemáticas directas de la red neuronal.
   - No han sido sometidos a calibración de Platt, regresión isotónica ni escalado de temperatura. No representan probabilidades bayesianas reales ni riesgos clínicos epidemiológicamente contrastados.

---

### 2. RESPONSABILIDAD PROFESIONAL Y SUPERVISIÓN ODONTOLÓGICA

- El uso de DentiScan en cualquier entorno de prueba o piloto clínico requiere **supervisión odontológica presencial obligatoria**.
- Ninguna sugerencia terapéutica (obturación, endodoncia o remineralización) puede formularse exclusivamente a partir de la salida de este adaptador.
