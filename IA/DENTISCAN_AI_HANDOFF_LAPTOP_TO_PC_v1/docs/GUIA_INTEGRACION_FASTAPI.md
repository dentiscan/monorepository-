# GUÍA DE INTEGRACIÓN DE INFERENCIA EN BACKEND FASTAPI (DENTISCAN)

> **Destino:** PC Oficial (`C:\Project\Proyecto_de_tesis_TP1`)  
> **Servicio:** Backend API / Microservicio de Inferencia

---

## 1. ESTRUCTURA RECOMENDADA EN EL REPOSITORIO DE DESTINO

En la PC, se recomienda colocar el contenido de `inference/`, `models/` y `config/` dentro de un módulo dedicado o microservicio (por ejemplo `services/ai_engine/` o `app/ai_services/`):

```
Proyecto_de_tesis_TP1/
├── backend/
│   ├── app/
│   │   ├── api/
│   │   │   ├── v1/
│   │   │   │   ├── routers/
│   │   │   │   │   ├── intraoral.py      <-- Router para Flujo Paciente
│   │   │   │   │   └── panoramic.py      <-- Router para Flujo Odontólogo
│   │   ├── ai_engine/
│   │   │   ├── models/                   <-- Copiar carpeta models/
│   │   │   │   ├── panoramic/
│   │   │   │   └── intraoral/
│   │   │   ├── inference/                <-- Copiar carpeta inference/
│   │   │   │   ├── panoramic/
│   │   │   │   ├── intraoral/
│   │   │   │   └── shared/
│   │   │   ├── config/                   <-- Copiar carpeta config/
│   │   │   └── manifest.json             <-- Registro de modelos
```

---

## 2. EJEMPLO DE ROUTER FASTAPI: FLUJO ODONTÓLOGO (PANORÁMICA)

```python
from fastapi import APIRouter, UploadFile, File, Form, HTTPException, Depends
from pathlib import Path
import shutil
import tempfile

from app.ai_engine.inference.panoramic.panoramic_pipeline import PanoramicRadiographPipeline

router = APIRouter(prefix="/api/v1/panoramic", tags=["Análisis Radiográfico Panorámico"])

# Singleton del pipeline para evitar recargar pesos en cada petición
_pano_pipeline = None

def get_panoramic_pipeline() -> PanoramicRadiographPipeline:
    global _pano_pipeline
    if _pano_pipeline is None:
        _pano_pipeline = PanoramicRadiographPipeline()
    return _pano_pipeline

@router.post("/analyze")
async def analyze_panoramic_radiograph(
    file: UploadFile = File(..., description="Imagen de radiografía panorámica en JPG/PNG"),
    patient_id: str = Form(None),
    radiograph_id: str = Form(None),
    odontologist_id: str = Form(None),
    conf_caries: float = Form(0.25),
    pipeline: PanoramicRadiographPipeline = Depends(get_panoramic_pipeline)
):
    # Guardar temporalmente para OpenCV o procesar directamente en memoria
    with tempfile.NamedTemporaryFile(delete=False, suffix=".png") as tmp:
        shutil.copyfileobj(file.file, tmp)
        tmp_path = tmp.name

    try:
        results = pipeline.analyze(
            image_input=tmp_path,
            conf_caries=conf_caries,
            patient_id=patient_id,
            radiograph_id=radiograph_id,
            odontologist_id=odontologist_id
        )
        return results
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Error en inferencia panorámica: {str(e)}")
    finally:
        Path(tmp_path).unlink(missing_ok=True)
```

---

## 3. EJEMPLO DE ROUTER FASTAPI: FLUJO PACIENTE (INTRAORAL)

```python
from fastapi import APIRouter, UploadFile, File, Form, HTTPException, Depends
from pathlib import Path
import shutil
import tempfile

from app.ai_engine.inference.intraoral.intraoral_pipeline import IntraoralPhotoPipeline

router = APIRouter(prefix="/api/v1/intraoral", tags=["Análisis Fotográfico Intraoral"])

_intra_pipeline = None

def get_intraoral_pipeline() -> IntraoralPhotoPipeline:
    global _intra_pipeline
    if _intra_pipeline is None:
        _intra_pipeline = IntraoralPhotoPipeline()
    return _intra_pipeline

@router.post("/analyze")
async def analyze_intraoral_photo(
    file: UploadFile = File(..., description="Fotografía intraoral en JPG/PNG/WebP"),
    photo_view: str = Form("frontal", description="frontal, superior o inferior"),
    patient_id: str = Form(None),
    pipeline: IntraoralPhotoPipeline = Depends(get_intraoral_pipeline)
):
    with tempfile.NamedTemporaryFile(delete=False, suffix=".jpg") as tmp:
        shutil.copyfileobj(file.file, tmp)
        tmp_path = tmp.name

    try:
        results = pipeline.analyze(
            image_input=tmp_path,
            photo_view=photo_view,
            patient_id=patient_id
        )
        return results
    except Exception as e:
        raise HTTPException(status_code=400, detail=f"Error en validación o análisis intraoral: {str(e)}")
    finally:
        Path(tmp_path).unlink(missing_ok=True)
```
