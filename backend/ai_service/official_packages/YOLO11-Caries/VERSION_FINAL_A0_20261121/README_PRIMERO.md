# DENTISCAN — YOLO11-CARIES
## MODELO OFICIAL DE DETECCIÓN DE POSIBLES LESIONES CARIOSAS
### Versión de Entrenamiento: V26.1 | Checkpoint Seleccionado: best.pt, época 51
### Estado de Selección: MODELO_OFICIAL_DENTISCAN | Estado de Entrega: LISTO_PARA_INTEGRACION_DENTISCAN
### Estado de Implementación Actual: PENDIENTE_INTEGRACION_CONJUNTA

> [!IMPORTANT]
> **MODELO OFICIAL SELECCIONADO PARA LA APLICACIÓN DE TESIS DENTISCAN.**
> Este paquete contiene todos los artefactos de ingeniería, pesos certificados, código de inferencia desacoplado, contratos formales de datos, documentación técnica y suites de pruebas del modelo oficial YOLO11-Caries seleccionado para la detección de posibles lesiones cariosas en el ecosistema DentiScan.
> Su implementación efectiva en la aplicación de tesis se encuentra en estado `PENDIENTE_INTEGRACION_CONJUNTA`, a la espera de la integración coordinada con los cinco modelos de Deep Learning.

---

### 1. Ficha Resumen del Checkpoint Oficial

| Parámetro | Valor Certificado | Verificación Criptográfica |
| :--- | :--- | :--- |
| **Modelo y Tarea** | YOLO11s (Detección de objetos, 1 clase) | `task: detect`, `single_cls: true` |
| **Corrida Oficial** | V26.1 (`exp_caries_yolo11s_1024_definitivo_v25_1`) | Registrada en `runs/entrenamiento_200ep` |
| **Archivo de Pesos** | `modelo/best.pt` | Copia física idéntica verificada |
| **Tamaño Exacto** | **19,263,194 bytes** | Validado byte a byte |
| **Hash SHA-256** | `193e65bc076ccfd63f0cd4c5e990e57aabf0407f442ac4db472511ebae5d88af` | Coincidencia triple 100% |
| **Mejor Época** | Época 51 | Mayor fitness de detección oficial |
| **Épocas Ejecutadas** | 81 de 200 planificadas | Early stopping con paciencia 30 |
| **Resolución Nativa** | $1024\times 1024$ píxeles | `imgsz: 1024` |
| **Métricas Validación** | **Precision:** 0.67702 \| **Recall:** 0.55225 \| **mAP50:** 0.60309 \| **mAP50-95:** 0.33561 | De `results.csv` (Val: 1,318 imágenes) |

---

### 2. Estructura de Directorios del Paquete

```text
VERSION_FINAL_A0_20261121/
├── README_PRIMERO.md                     # Guía principal de uso y recepción
├── MANIFIESTO_INSTALACION.json           # Registro formal criptográfico de todos los archivos
│
├── modelo/
│   └── best.pt                           # Checkpoint oficial certificado (19,263,194 bytes)
│
├── adaptador/
│   ├── __init__.py                       # Exportación modular de la API del adaptador
│   └── caries_adapter.py                 # Adaptador de inferencia desacoplado de FastAPI
│
├── configuracion/
│   ├── model_config.json                 # Metadatos del modelo, clases y puntos operativos
│   ├── input.schema.json                 # Esquema formal JSON de entrada
│   ├── output.schema.json                # Esquema formal JSON de salida
│   ├── requirements.txt                  # Dependencias de Python requeridas
│   ├── ejemplo_respuesta_con_detecciones.json # Ejemplo sintético con hallazgos
│   └── ejemplo_respuesta_sin_detecciones.json # Ejemplo sintético sin hallazgos
│
├── documentacion/
│   ├── INTEGRACION_FASTAPI.md            # Guía técnica de servicio para el backend
│   ├── CONSUMO_FLUTTER.md                # Guía de renderizado, coordenadas y visualización
│   ├── PIPELINE_CINCO_MODELOS.md         # Interoperabilidad con Tooth, Findings, UNet y EffNet
│   ├── LIMITACIONES_CLINICAS.md          # Declaración formal de alcance y limitaciones
│   └── PROCEDENCIA_MODELO.md             # Trazabilidad de hiperparámetros y checkpoints
│
├── evidencias/
│   ├── METRICAS_VALIDACION.md            # Desglose de métricas oficiales de la época 51
│   ├── INFORME_EVIDENCIA_CIENTIFICA.md   # Informe técnico consolidado de reproducibilidad
│   ├── results.csv                       # Registro bruto época a época (1 a 81)
│   ├── args.yaml                         # Configuración completa de entrenamiento Ultralytics
│   ├── results.png                       # Curvas de entrenamiento de pérdidas y mAP
│   ├── BoxPR_curve.png                   # Curva Precision-Recall oficial
│   ├── BoxF1_curve.png                   # Curva F1-Score por umbral
│   ├── BoxP_curve.png                    # Curva de Precisión
│   ├── BoxR_curve.png                    # Curva de Sensibilidad
│   └── confusion_matrix_normalized.png   # Matriz de confusión agregada
│
├── scripts/
│   └── verificar_integridad.py           # Script autónomo de validación criptográfica
│
└── pruebas/
    ├── test_integridad.py                # 4 pruebas de integridad y protección fail-closed
    ├── test_adapter.py                   # 8 pruebas de inferencia sintética en CPU y formatos
    └── test_contrato.py                  # 5 pruebas de validación con jsonschema Draft 2020-12
```

---

### 3. Verificación Rápida del Paquete

Para verificar la integridad criptográfica de todos los artefactos de la entrega:

```powershell
# Ejecutar desde la raíz del paquete o mediante el entorno virtual:
python scripts/verificar_integridad.py
```

Para ejecutar la suite completa de 17 pruebas unitarias y funcionales:

```powershell
python -m unittest discover -s pruebas -p "test_*.py" -v
```

---

### 4. Uso Rápido del Adaptador en Python

```python
from adaptador.caries_adapter import CariesInferenceAdapter

# Inicialización (resuelve automáticamente modelo/best.pt con verificación SHA-256)
adapter = CariesInferenceAdapter(device="cpu")

# Inferencia directa sobre imagen en memoria (numpy, PIL o bytes)
resultado = adapter.predict(
    image_input="ruta/a/radiografia.jpg",  # O bytes en memoria
    operating_point="canonical"           # Conf: 0.30, NMS IoU: 0.45
)

print(f"Total regiones detectadas: {resultado['summary']['total_detections']}")
for det in resultado["detections"]:
    print(f"  ID: {det['detection_id']} | Confianza: {det['confidence']} | Cajas px: {det['bbox_xyxy_pixels']}")
```

---

### 5. Puntos de Operación Oficiales

- **Canónico Provisional (`operating_point="canonical"`):**
  - Confianza: $\ge 0.30$
  - NMS IoU: $\le 0.45$
  - Propósito: Flujo de trabajo clínico estándar balanceado.
- **Screening Provisional (`operating_point="screening"`):**
  - Confianza: $\ge 0.25$
  - NMS IoU: $\le 0.50$
  - Propósito: Tamizaje de alta sensibilidad para alerta preliminar.

---

### 6. Limitaciones Científicas y Evidencia Técnica Oficial

> [!CAUTION]
> **DECLARACIÓN DE LIMITACIONES Y ALCANCE CIENTÍFICO-CLÍNICO:**
> 1. **TEST_NO_DISPONIBLE:**
>    - La partición de evaluación Test independiente no está disponible en este entorno local. La ausencia de Test independiente no altera el hecho de que este es el modelo oficial seleccionado para nuestra aplicación de tesis.
> 2. **Validación Independiente Pendiente:**
>    - El modelo queda formalmente sujeto a validación multicéntrica independiente antes de cualquier consideración de despliegue clínico real.
> 3. **Supervisión Obligatoria del Odontólogo:**
>    - Toda salida algorítmica generada por este modelo debe ser obligatoria e indefectiblemente supervisada, correlacionada e interpretada por un odontólogo profesional colegiado.
> 4. **No Autorizado para Diagnóstico Clínico Autónomo:**
>    - El software opera como herramienta de apoyo al cribado asistido; no está autorizado bajo ninguna circunstancia para emitir diagnósticos clínicos autónomos ni sustituir el criterio profesional.
> 5. **Trazabilidad de Sujetos:**
>    - Se ratifica el estado `PACIENTE_ID_NO_TRAZABLE_ORIGEN` derivado de fuentes de datos públicas sin identificadores DICOM.
> 6. **Interpretación de Lista Vacía:**
>    - Una respuesta sin detecciones (`total_detections: 0`) **NO certifica ni garantiza la ausencia de lesiones cariosas** en el paciente.
