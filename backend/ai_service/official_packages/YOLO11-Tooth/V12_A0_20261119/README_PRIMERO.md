# DentiScan — Entrega de YOLO11-Tooth para la aplicación

**Estado:** candidato para integración experimental supervisada. La entrega no representa aprobación clínica ni despliegue sanitario.

Este directorio reúne el checkpoint original `best.pt`, el adaptador Python V12, el contrato JSON, documentación y evidencia agregada. **Instalar no significa que la aplicación esté integrada**: el equipo de DentiScan debe conectar el servicio de IA al backend y al frontend Flutter.

## Ruta local prevista

`C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\YOLO11-Tooth\V12_A0_20261119`

## Archivos imprescindibles para ejecutar inferencia

- `modelo/best.pt`: **debe copiarse del entrenamiento original en el PC**. SHA-256 esperado: `26c1b4b13c48539e4ee11cea5d7e0fb9b69ec175212590ab934195ae7aaad587`.
- `adaptador/ADAPTADOR_INFERENCIA_V12.py`: clase `DentiScanToothAdapterV12`.
- `adaptador/CONTRATO_INFERENCIA_V12.json`: esquema de respuesta, JSON Schema Draft 2020-12.
- `adaptador/dependencias_v12.txt`: requisitos mínimos declarados, **no versiones congeladas**.
- `scripts/ejemplo_inferencia.py`: invocación de referencia sin conexión a Flutter.

## Lectura obligatoria

1. `documentacion/GUIA_INTEGRACION_DENTISCAN.md` — cómo utilizar el modelo desde backend, datos y coordenadas.
2. `documentacion/CONTRATO_API_PROPUESTO.md` — contrato sugerido de servicio, **no endpoint existente**.
3. `documentacion/MODEL_CARD_Y_LIMITACIONES.md` — alcance clínico y condiciones de seguridad.
4. `documentacion/METRICAS_Y_PROCEDENCIA.md` — separación rigurosa entre Validation y Test histórico.
5. `documentacion/PRUEBAS_DE_ACEPTACION.md` — verificación previa a integrar.
6. `documentacion/OBSERVACIONES_ADAPTADOR_V12.md` — aspectos por corregir o documentar antes de un piloto real.

## Estado del proyecto

- Modelo: YOLO11s-Seg de **32 clases dentales permanentes FDI**.
- Entrenamiento: 76 épocas de 200 máximas; detención temprana de paciencia 40; `best.pt` de época 36.
- Inferencia del adaptador V12: `imgsz=640`, `conf_threshold=0.25` por defecto.
- `Dice` y exactitud FDI **de Validation** no son probabilidades de cada predicción.
- El detector segmenta y numera dientes: **no diagnostica caries, severidad, necesidad de tratamiento ni patologías por sí solo**.
- La identificación y los contornos generados deben presentarse como sugerencias revisables por el odontólogo.

## Exclusiones deliberadas

No contiene radiografías, datasets, imágenes identificables de pacientes, secretos, checkpoint `last.pt`, scripts de entrenamiento, ni un servidor de producción. La aplicación Flutter no debe integrar directamente el archivo `.pt`; el modelo se carga en el servicio de IA (Python) y Flutter consume resultados por un backend protegido.

## Checklist antes de integrar

- Confirmar `COMPROBAR_ENTREGA_PC.ps1` con todos los hashes correctos.
- Confirmar que el backend del servicio IA puede importar `DentiScanToothAdapterV12` y cargar `best.pt`.
- Probar una imagen **autorizada** de Validation o una imagen sintética apropiada; no utilizar Test para decidir hiperparámetros.
- Verificar referencia de coordenadas y orientación y dibujar las máscaras correctamente.
- Cerrar las observaciones V12 y establecer controles de acceso, privacidad y revisión odontológica.
