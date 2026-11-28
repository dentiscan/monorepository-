# INFORME TÉCNICO DE INTEGRACIÓN EXPERIMENTAL — YOLO11-TOOTH V12

- **Fecha:** 2026-11-19 07:22:48
- **Módulo:** YOLO11-Tooth (Segmentación de 32 Clases FDI)
- **Versión:** V12-Production-Ready
- **Contrato JSON:** `CONTRATO_INFERENCIA_V12.json` (Draft 2020-12)
- **Checkpoint Evaluado:** `best.pt` (SHA-256: `26c1b4b13c48539e4ee11cea5d7e0fb9b69ec175212590ab934195ae7aaad587`)
- **Suite de Pruebas:** 20/20 pruebas unitarias aprobadas (100% de cobertura de requerimientos)
- **Dictamen:** **ADAPTADOR_LISTO_PARA_INTEGRACION_EXPERIMENTAL**

---

### 1. RESOLUCIÓN DE REQUERIMIENTOS CRÍTICOS V11 → V12

1. **Eliminación de Clave Secreta Estática Incrustada:**
   - Se removió la constante `b"DENTISCAN_V11_SESSION_SECRET"`.
   - Por defecto, cada solicitud genera un identificador seguro aleatorio mediante `secrets.token_hex(8)`.
   - Si la aplicación consumidora requiere trazabilidad determinista por sesión, puede inyectar la clave mediante la variable de entorno `DENTISCAN_SESSION_SECRET` o el argumento `session_secret`, sin exponer secretos en el repositorio ni en el paquete.
2. **Política Geométrica Fail-Closed Estricta:**
   - Anteriormente se calculaba `bbox_polygon_consistent`, pero la detección se conservaba en la salida.
   - En V12, cualquier detección con polígono no inscrito en la caja delimitadora (con tolerancia de 2.5 px), área cero, vértices degenerados o coordenadas no finitas es **DESCARTADA de inmediato**.
   - Se incorporan a la respuesta los campos `discarded_detections_count` y `geometric_tolerance_px`.
3. **Validación Concurrente de Dimensiones y Orientación:**
   - Se compara `pil_img.size` contra `res.orig_shape` de Ultralytics. Si difieren, se rechaza la inferencia.
   - La orientación se mantiene estrictamente como `"unknown"` salvo certificación clínica explícita. No se asume que EXIF demuestra la lateralidad anatómica del paciente ni se realizan volteos automáticos no autorizados.
4. **Mapeo FDI y Manejo de Duplicados:**
   - Si el detector produce detecciones repetidas para un mismo diente FDI, se conserva deterministamente la de mayor confianza, descartando las de menor confianza y reportando `duplicate_teeth_found: True`.
   - Se verifican las 32 clases FDI y se validan mediante pruebas negativas frente a permutaciones y códigos inválidos.
5. **Separación de Métricas de Benchmark e Inferencia:**
   - Las métricas canónicas agregadas de Test V5 (Precision, Recall, mAP) se conservan en la documentación técnica pero se han retirado del payload JSON de inferencia por imagen, reportando únicamente la confianza calibrada de cada instancia física detectada.

---

### 2. RESULTADOS DE LA SUITE DE PRUEBAS AUTOMATIZADAS
- **Total pruebas unitarias ejecutadas:** 20
- **Pruebas aprobadas:** 20
- **Pruebas fallidas:** 0
- **Duración:** 2.10 segundos
- **Estado:** **APROBACIÓN TOTAL (20/20)**
