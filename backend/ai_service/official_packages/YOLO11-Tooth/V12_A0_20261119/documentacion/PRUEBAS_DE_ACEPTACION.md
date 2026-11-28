# Checklist de aceptación técnica — Integración YOLO11-Tooth

## A. Integridad y carga

- [ ] `scripts/COMPROBAR_ENTREGA_PC.ps1` informa sin errores y `modelo/best.pt` tiene hash esperado.
- [ ] Entorno de IA Python instalado con versiones fijadas y `ultralytics`, `torch`, `jsonschema`, Pillow, numpy.
- [ ] `DentiScanToothAdapterV12` carga checkpoint; exactamente 32 clases y mapeo índice/FDI idéntico.
- [ ] Esquema JSON V12 presente y válido; fallo de esquema o hash detiene inferencia.
- [ ] No se utilizan rutas externas ni checkpoints de otras IAs.

## B. Inferencia en entorno de pruebas autorizado

- [ ] Una radiografía panorámica autorizada produce JSON conforme al esquema.
- [ ] Resultado sin detecciones se maneja sin afirmar que el paciente carece de dientes.
- [ ] La UI muestra las coordenadas originales con la misma transformación visual que la imagen.
- [ ] Los 32 códigos FDI se interpretan desde **el lado del paciente**.
- [ ] Contornos y cajas desalineados se marcan como error; imagen no se voltea automáticamente.
- [ ] Errores/duplicados/descartes se comunican como advertencias, no como hallazgo confirmado.
- [ ] Odontólogo puede aceptar, corregir o rechazar la anotación, con auditoría segura.

## C. Operación segura

- [ ] Acceso autenticado/autorizado en backend; Flutter no recibe credenciales, rutas del PC ni el modelo .pt.
- [ ] Validación tipo/tamaño de imagen y protección de datos médicos, logs sin PHI.
- [ ] Cifrado, retención, borrado y consentimiento según política aplicable.
- [ ] La RTX 4070 no comparte entrenamientos simultáneos no coordinados por la cola de IA.
- [ ] El backend solo devuelve el esquema permitido; no mAP ni precisión global por paciente.
- [ ] Todas las observaciones V12 se han evaluado y cerrado o documentado con medidas de mitigación.

## D. Ciencia

- [ ] Metadatos de modelo + SHA conservados en el servicio para trazabilidad de resultados.
- [ ] Validation, Test histórico y pruebas de integración separados.
- [ ] No se usa Test para elegir configuración o umbrales.
- [ ] Se planifica evaluación clínica externa independiente con revisión profesional.
