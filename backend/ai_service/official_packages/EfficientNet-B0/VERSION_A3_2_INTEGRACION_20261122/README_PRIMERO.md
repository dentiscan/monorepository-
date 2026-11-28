# DENTISCAN — EFFICIENTNET-B0 (VERSIÓN A3.2)
## PAQUETE TÉCNICO OFICIAL DE INTEGRACIÓN, GEOMETRÍA Y SEGURIDAD ZERO-TRUST

**Fecha:** 22 de Noviembre de 2026  
**Checkpoint Canónico:** `modelo/best.pt` (Época 76, 48,648,331 bytes)  
**SHA-256 Checkpoint:** `6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc`  
**Estado del Modelo:** `LISTO_PARA_INTEGRACION_DENTISCAN`  
**Condición Operativa:** `PENDIENTE_INTEGRACION_CONJUNTA`  
**Certificación de Pruebas:** 35/35 PASS en CPU pura (0.592s)  

---

### NOVEDADES DE LA REVISIÓN A3.2:
1. **Blindaje Absoluto de Geometría y ROI:** En presencia de `trusted_context`, los bytes recibidos son el recorte autorizado; ningún bbox del llamador puede modificar ni re-recortar la imagen en inferencia.
2. **Validación Estricta entre Espacios de Coordenadas:** Se prohíbe evadir la validación geométrica cambiando `coordinate_space`. Si los espacios difieren y no existen dimensiones de estudio verificadas para transformar, la petición se rechaza con `UnauthorizedRoiBoundingBoxError`.
3. **Conversión Rigurosa para `crop_bbox`:** Transformación bidireccional entre `NORMALIZED_0_1` y `ABSOLUTE_PIXEL` soportada exclusivamente utilizando el ancho y alto del ROI decodificado.
4. **Frontera de Confianza Clarificada:** Se documenta que el hash SHA-256 acredita igualdad de bytes binarios; la autorización clínica depende de la consulta previa y persistente en el backend FastAPI.
5. **Metadatos y Hashes Alineados:** `MANIFIESTO_INSTALACION.json` y `config_modelo.json` reflejan la versión A3.2 y las 35 pruebas. Se rectifica formalmente la transcripción del hash canónico de `best.pt`.
