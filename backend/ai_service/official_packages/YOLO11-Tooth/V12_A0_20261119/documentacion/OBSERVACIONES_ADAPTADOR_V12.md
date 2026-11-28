# Observaciones abiertas del adaptador V12 — No ocultar durante integración

Estas observaciones se detectaron por lectura de código. El checkpoint y el código V12 se entregan **sin modificar** para preservar trazabilidad.

1. **Descartes de duplicados:** cuando una detección de mayor confianza reemplaza otra con igual FDI, `discarded_detections_count` no aumenta en esa rama. Por lo tanto, no asumir que el contador incluye todos los descartes.
2. **Vértices no finitos:** el código omite vértices no finitos individualmente y conserva los válidos. Para una política estricta sería más conservador rechazar el polígono completo y registrar el rechazo.
3. **Clamping de cajas:** el código recorta cajas fuera de los límites de imagen sin comprobar explícitamente que la excedencia sea verdaderamente subpíxel. Verificar que la política sea aceptable y esté testeada.
4. **Pérdida de duplicados:** al quedarse con la instancia de mayor confianza por código FDI, el sistema puede ocultar una predicción adicional distinta; documentar el filtrado en UI y auditoría.
5. **EXIF/orientación:** cotejar dimensiones de PIL y Ultralytics no demuestra que una imagen esté correctamente orientada ni que se conozca la lateralidad del paciente. No automatizar el volteo para asignar cuadrantes.
6. **Ejemplo sintético:** el `polygon_area_px2` declarado del ejemplo original V12 no coincide con el área Shoelace de sus vértices; conservarlo como archivo histórico y **no usarlo como validación geométrica**. Crear un ejemplo corregido aparte en el backend.
7. **Suite original V12:** `pruebas_originales/ejecutar_integracion_v12.py` contiene rutas absolutas al workspace original y lógica de empaquetado; no ejecutarla dentro del paquete de aplicación sin adaptarla a una copia de QA. Se incluye para trazabilidad, no como test portátil.
8. **Dependencias no fijadas:** `dependencias_v12.txt` declara mínimos, no garantiza reproducibilidad con futuras versiones. Versionar y congelar un entorno de despliegue comprobado.
9. **Confianza por instancia:** no se documentó calibración probabilística de `confidence`; describir como score del detector.
10. **Pseudonimización:** el ID aleatorio por defecto no sustituye la autorización del estudio ni la política de privacidad; si se habilita HMAC con clave externa, la gobernanza de secretos recae en el servidor.

**Regla de liberación:** realizar pruebas controladas y resolver fallos críticos de geometría, seguridad, EXIF y autorización antes de un piloto con pacientes. No afirmar aprobación clínica o que el adaptador está exento de errores por el resultado 20/20 de la suite original.
