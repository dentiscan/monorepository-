# DENTISCAN — EFFICIENTNET-B0: RECTIFICACIÓN CIENTÍFICA DEFINITIVA (A3)

## 1. Denominación y Estados Oficiales
- **Denominación Oficial:** **"EfficientNet-B0 — Modelo oficial seleccionado para la clasificación de severidad de lesiones cariosas de DentiScan."**
- **Estado de Selección:** `MODELO_OFICIAL_DENTISCAN`
- **Estado Técnico:** `ENTRENAMIENTO_FINALIZADO`
- **Estado de Implementación:** `LISTO_PARA_INTEGRACION_DENTISCAN`
- **Condición Operativa:** `PENDIENTE_INTEGRACION_CONJUNTA`
- **Certificación Clínica:** `NO CERTIFICADA`

---

## 2. Comparativa Histórica Oficial de Métricas en Validación

A continuación se presenta la tabla exhaustiva y formal de métricas de validación sin reclamos de superioridad general ni afirmaciones no demostradas de reducción global de errores:

| Modelo / Checkpoint | Época Óptima | Exactitud Global (Accuracy) | Macro-F1 | Balanced Accuracy | Recall D1 (Esmalte Inicial) | Errores D3 → D0 (Falsos Negativos Críticos) | Rol en el Proyecto |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **V3 Histórico** | 12 | 86.4926% | 0.775883 | 78.68% | 46.25% | **54** | Referencia histórica inicial |
| **Experimento B** | 14 (de 19) | 86.4359% | 0.766794 | 77.42% | 42.50% | **46** | Línea base intermedia |
| **Experimento C (Oficial)** | **76 (de 200)** | **87.4007%** | **0.787404** | **77.5096%** | **40.00%** | **61** | **Modelo Oficial Seleccionado** |

---

## 3. Desglose de F1-Score por Clase en Experimento C (Oficial)
- **Clase D0 (Sano / Sin Caries):** `0.896027`
- **Clase D1 (Caries de Esmalte Inicial):** `0.492308`
- **Clase D2 (Caries de Esmalte Avanzada):** `0.952275`
- **Clase D3 (Caries Dentinaria):** `0.846411`
- **Clase D4 (Caries Dentinaria Profunda / Sospecha de Lesión Pulpar):** `0.750000`

---

## 4. Conclusiones Científicas y Limitaciones Odontológicas Formales

1. **Trade-off Clínico Documentado y Asumido:**  
   Exp C alcanza la mayor exactitud global (87.40%) y el mayor Macro-F1 (0.7874) del clasificador individual. No obstante, incrementa los errores de subestimación crítica severa (D3 clasificado erróneamente como D0) a 61 casos, en comparación con 54 casos en V3 y 46 casos en Exp B. Se prohíbe explícitamente afirmar que Exp C "reduce los errores de diagnóstico crítico".

2. **Detección Temprana Limitada en D1:**  
   El recall en la clase D1 desciende a 40.00% (frente a 46.25% en V3). El modelo clasifica de forma altamente confiable las lesiones francas (D2 y D3), pero exhibe incertidumbre intrínseca en lesiones incipientes de esmalte, lo cual es inherente a la resolución de radiografías panorámicas.

3. **Carácter Técnico de las Clases D0 a D4 (No ICDAS Clínico Autónomo):**  
   Las clases D0–D4 corresponden a etiquetas técnicas de aprendizaje profundo sobre radiografías bidimensionales. **No son categorías ICDAS formalmente homologadas en clínica**. La asignación de la categoría D4 representa una aproximación radiográfica de profundidad y **no confirma por sí sola compromiso pulpar o necrosis**, la cual requiere pruebas clínicas de vitalidad pulpar (térmicas, eléctricas y percusión) presenciales.

4. **Incertidumbre y Probabilidades Softmax no Calibradas:**  
   Las probabilidades reportadas provienen directamente de la función softmax sin calibración isotónica ni escalado de temperatura. No representan probabilidades bayesianas calibradas de enfermedad.

5. **Supervisión Odontológica Obligatoria:**  
   El modelo es una herramienta experimental de apoyo a la investigación odontológica. Bajo ninguna circunstancia reemplaza el examen clínico ni emite diagnósticos autónomos vinculantes.
