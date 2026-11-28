# DENTISCAN — YOLO11-CARIES
## GUÍA TÉCNICA DE INTEGRACIÓN EN BACKEND FASTAPI
### Modelo: DentiScan — YOLO11-Caries | Rol: Modelo oficial de detección de posibles lesiones cariosas
### Versión de Entrenamiento: V26.1 | Checkpoint: best.pt, época 51
### Estado de Selección: MODELO_OFICIAL_DENTISCAN | Estado de Entrega: LISTO_PARA_INTEGRACION_DENTISCAN
### Estado de Implementación: PENDIENTE_INTEGRACION_CONJUNTA

> [!IMPORTANT]
> **ESPECIFICACIÓN TÉCNICA DEL MODELO OFICIAL DENTISCAN.**
> Este documento describe la arquitectura, endpoints y contratos para la integración del modelo oficial YOLO11-Caries en el backend FastAPI de DentiScan.
> Su estado de implementación actual es `PENDIENTE_INTEGRACION_CONJUNTA`, a la espera de la sincronización operativa de los cinco modelos de Deep Learning.

---

### 1. Requisitos e Instalación de Dependencias

El adaptador opera sobre Python 3.10+ y requiere Ultralytics 8.4.215 o compatible.

```bash
# Instalación en el entorno virtual del microservicio AI
pip install -r configuracion/requirements.txt
```

Dependencias principales:
- `ultralytics==8.4.215`
- `torch>=2.0.0`
- `Pillow>=9.5.0`
- `numpy>=1.24.0`
- `jsonschema>=4.17.0`

---

### 2. Patrón de Ciclo de Vida: Inicialización Única (Singleton)

Para evitar sobrecostes de latencia por recarga de pesos en cada solicitud HTTP (~500-1500 ms), el adaptador debe instanciarse **una sola vez** al inicio del servicio y reutilizarse de forma concurrente.

Se recomienda utilizar el gestor de ciclo de vida (`lifespan`) de FastAPI:

```python
# Ejemplo arquitectónico de integración en FastAPI (ai_service)
from contextlib import asynccontextmanager
from pathlib import Path
from fastapi import FastAPI, UploadFile, File, Form, HTTPException, status
from adaptador.caries_adapter import CariesInferenceAdapter, CariesAdapterError, ImageValidationError

# Variable global de estado en el módulo de servicio
caries_adapter: Optional[CariesInferenceAdapter] = None

@asynccontextmanager
async def lifespan(app: FastAPI):
    global caries_adapter
    # Configuración de ruta al checkpoint mediante variable de entorno o ruta relativa
    model_dir = Path(os.getenv("DENTISCAN_CARIES_MODEL_PATH", "modelo/best.pt"))
    device = os.getenv("DENTISCAN_DEVICE", "cpu")  # "cuda:0" o "cpu"
    
    # Instanciación con validación criptográfica automática (fail-closed)
    caries_adapter = CariesInferenceAdapter(
        model_path=model_dir,
        device=device,
        verify_integrity=True
    )
    yield
    # Limpieza al apagar servicio
    caries_adapter = None

app = FastAPI(title="DentiScan AI Service", lifespan=lifespan)
```

---

### 3. Implementación del Endpoint de Inferencia

El transporte HTTP estándar utiliza `multipart/form-data` para recibir la radiografía en binario junto con los parámetros opcionales de inferencia:

```python
@app.post("/api/v1/inference/caries", status_code=status.HTTP_200_OK)
async def infer_caries(
    file: UploadFile = File(..., description="Archivo de radiografía panorámica (JPG, PNG)"),
    operating_point: str = Form("canonical", description="'canonical' o 'screening'"),
    confidence_threshold: Optional[float] = Form(None, description="Umbral custom (0.0-1.0)"),
    nms_iou_threshold: Optional[float] = Form(None, description="Umbral IoU custom (0.0-1.0)"),
    request_id: Optional[str] = Form(None, description="ID seudonimizado del estudio")
):
    # 1. Validación de tamaño y tipo de archivo antes de procesar
    if file.content_type not in ["image/jpeg", "image/png", "image/bmp"]:
        raise HTTPException(
            status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
            detail="Formato no soportado. Se requieren radiografías JPEG o PNG."
        )

    # 2. Lectura en memoria protegida (sin persistir en disco)
    image_bytes = await file.read()
    max_bytes = 20 * 1024 * 1024  # Límite preventivo de 20 MiB
    if len(image_bytes) > max_bytes:
        raise HTTPException(
            status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            detail="El tamaño de la imagen supera el límite permitido de 20 MiB."
        )

    # 3. Inferencia delegada al adaptador desacoplado
    try:
        response_dict = caries_adapter.predict(
            image_input=image_bytes,
            operating_point=operating_point,
            confidence_threshold=confidence_threshold,
            nms_iou_threshold=nms_iou_threshold,
            request_id=request_id
        )
        return response_dict

    except ImageValidationError as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(e))
    except CariesAdapterError as e:
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail=str(e))
    except Exception as e:
        # Fallback genérico sin exponer rutas internas del servidor
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Error interno no controlado durante el procesamiento de la radiografía."
        )
```

---

### 4. Gobernanza de Concurrencia y Exclusividad de Recursos

1. **Exclusividad de GPU (CUDA):**
   - El sistema DentiScan implementa políticas estrictas contra colisiones de VRAM. Si el orquestador de entrenamiento o benchmarks están ejecutando, el servicio de inferencia debe operar con `device="cpu"` o abstenerse de reservar memoria CUDA masiva.
   - En CPU, una inferencia de YOLO11s a $1024\times 1024$ tarda típicamente entre 120 ms y 200 ms por imagen en procesadores modernos (Intel i9 / AMD Ryzen), lo que permite concurrencia aceptable sin saturar la VRAM de la GPU.
2. **Protección de Datos en Memoria:**
   - Queda estrictamente prohibido que el servicio escriba archivos temporales (`tempfile.NamedTemporaryFile`) con radiografías sin encriptar en rutas globales del sistema operativo.
   - El adaptador procesa directamente desde flujos `io.BytesIO` o arrays `numpy` y libera las referencias tras retornar el resultado JSON.
