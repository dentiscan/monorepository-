# DENTISCAN — INFORME TÉCNICO OFICIAL DE ENTREGA A3.2
## CIERRE DEFINITIVO DEL CONTRATO DE GEOMETRÍA Y CONFIANZA DE ROI

**Fecha:** 22 de Noviembre de 2026  
**Modelo:** EfficientNet-B0 (Severidad de Caries D0 - D4)  
**Estado de Selección:** `MODELO_OFICIAL_DENTISCAN`  
**Estado Técnico:** `LISTO_PARA_INTEGRACION_DENTISCAN`  
**Condición Operativa:** `PENDIENTE_INTEGRACION_CONJUNTA`  
**Checkpoint Oficial:** `best.pt` (Época 76, Exp C, 48,648,331 bytes, SHA-256: `6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc`).

---

### 1. ALCANCE DE LA REVISIÓN A3.2

La revisión A3.2 constituye el cierre focal y definitivo de la preparación individual de EfficientNet-B0, respondiendo al fallo de geometría reportado en la auditoría de A3.1.

Se resolvieron estrictamente los requerimientos solicitados:
1. **Inmutabilidad del ROI ante BBox del Cliente:** Ninguna caja delimitadora aportada por el cliente puede modificar el contenido ni recortar un ROI verificado (`roi_img = img_pil`).
2. **Validación Exhaustiva de Espacios de Coordenadas:** Cambiar `coordinate_space` ya no permite evadir la verificación. Si los espacios no coinciden y no se dispone de dimensiones certificadas de estudio para transformar con exactitud, la solicitud se rechaza con `UnauthorizedRoiBoundingBoxError`.
3. **Conversión Rigurosa para `crop_bbox`:** Transformación bidireccional entre `NORMALIZED_0_1` y `ABSOLUTE_PIXEL` soportada exclusivamente utilizando el ancho y alto del ROI decodificado.
4. **Frontera de Confianza Clarificada:** Se documenta que el hash SHA-256 únicamente acredita igualdad de bytes binarios; la autorización clínica depende de la consulta previa y persistente en el backend FastAPI.
5. **Metadatos y Hashes Alineados:** `MANIFIESTO_INSTALACION.json` y `config_modelo.json` reflejan la versión A3.2 y las 35 pruebas. Se rectifica formalmente en toda la documentación la transcripción del hash canónico de `best.pt`.

---

### 2. RESULTADOS DE LA SUITE DE PRUEBAS (35/35 PASS)

- **Total:** 35 pruebas ejecutadas en CPU pura (0.592s).
- **Fallos:** 0.
- **Errores:** 0.
- **Cobertura Específica A3.2:**
  - Test 29: Reproducción exacta del caso ChatGPT (study_bbox en ABSOLUTE_PIXEL vs bbox en NORMALIZED_0_1) -> RECHAZADO con `UnauthorizedRoiBoundingBoxError`.
  - Test 30: Misma tupla numérica pero con distinto espacio de coordenadas -> RECHAZADO.
  - Test 31: Bbox distinta en el mismo espacio -> RECHAZADO.
  - Test 32: Inferencia de ROI verificado sin campo bbox -> APROBADO sin recorte.
  - Test 33: Inferencia sin alteración ni segundo crop sobre el recorte autorizado -> APROBADO.
  - Test 34: Rechazo de discrepancia de `roi_id` -> RECHAZADO.
  - Test 35: Rechazo de discrepancia de `tooth_id` -> RECHAZADO.

---

### 3. CONDICIÓN DE PARADA

Se declara el cierre definitivo de la preparación de EfficientNet-B0. No se realizarán más cambios, adiciones ni reentrenamientos en este modelo hasta la fase única de integración conjunta de DentiScan.
