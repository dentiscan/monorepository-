# GUÍA TÉCNICA DE INTEGRACIÓN EN LA PC OFICIAL (DENTISCAN)

> **Repositorio Oficial:** `C:\Project\Proyecto_de_tesis_TP1`  
> **Arquitectura:** Flutter (Móvil) + FastAPI (Backend Microservicios) + PostgreSQL + Docker Compose  
> **Autor:** Tesista de Ingeniería de Software (Huánuco, 2026)

---

## 1. COMPONENTES TRANSFERIDOS Y PROPÓSITO

El paquete `DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1` contiene:

```
DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1/
├── manifest.json                             <-- Registro canónico de los 10 modelos
├── INVENTARIO_COMPLETO_MODELOS.csv           <-- Tabla de inventario
├── MATRIZ_CAPACIDADES_Y_LIMITACIONES.md      <-- Matriz funcional y límites
├── CHECKSUMS_SHA256.txt                      <-- Hashes SHA-256 de todos los archivos
├── README_TRANSFERENCIA.md                   <-- Pasos de migración
├── README_INTEGRACION_PC.md                  <-- Esta guía
├── PROMPT_PARA_ANTIGRAVITY_PC.md             <-- Prompt profesional para el chat en PC
├── models/
│   ├── panoramic/                            <-- 5 pesos para radiografías panorámicas (100.6 MB)
│   └── intraoral/                            <-- 5 pesos para fotografías intraorales (25.8 MB)
├── inference/
│   ├── panoramic/                            <-- Pipeline panorámico desacoplado
│   ├── intraoral/                            <-- Pipeline intraoral desacoplado
│   └── shared/                               <-- Geometría, IoU, normalización, excepciones
├── config/
│   ├── panoramic/                            <-- Configuraciones panorámicas
│   └── intraoral/                            <-- Configuraciones intraorales
├── contracts/                                <-- Contratos y esquemas JSON validados
│   ├── patient_intraoral_schema.json
│   ├── patient_intraoral_example.json
│   ├── dentist_panoramic_schema.json
│   └── dentist_panoramic_example.json
├── runtime/                                  <-- Dependencias y guía de entorno
│   ├── requirements.txt
│   └── environment_guide.md
├── scripts/
│   └── verify_pc_installation.py             <-- Script de autoverificación
├── tests/
│   └── test_handoff_integrity.py             <-- Pruebas automatizadas (10/10 PASS)
└── docs/                                     <-- Arquitectura, gobernanza y guías
```

---

## 2. PROCEDIMIENTO DE INTEGRACIÓN RECOMENDADO

### Paso 1: Ubicación en el Backend
Copie las carpetas `models/`, `inference/` y `config/` dentro del directorio de microservicios de su backend (por ejemplo en `backend/app/ai_engine/`).

### Paso 2: Exponer Endpoints FastAPI
Reutilice los esquemas Pydantic y los contratos definidos en `contracts/`:
- **Endpoint Odontólogo:** `POST /api/v1/panoramic/analyze` (instancia `PanoramicRadiographPipeline`).
- **Endpoint Paciente:** `POST /api/v1/intraoral/analyze` (instancia `IntraoralPhotoPipeline`).

### Paso 3: Conexión con Flutter
En Flutter:
- Utilice `box_normalized` y `polygons_normalized` en su widget `CustomPaint` para superponer las cajas y las máscaras directamente sobre la imagen mostrada, independientemente de la resolución de pantalla del teléfono.
- Respete el campo `clinical_governance.severity_status == "MODEL_NOT_READY"`. Muestre un badge informativo en lugar de diagnósticos automáticos definitivos.
- Para pacientes, agregue la nota aclaratoria de que las fotos móviles son orientativas y no reemplazan la visita presencial.

---

## 3. INTEGRACIÓN CON DOCKER COMPOSE (OPCIONAL)

Si su backend en la PC corre en Docker Compose, monte la carpeta de modelos como volumen de solo lectura:

```yaml
services:
  ai-inference-service:
    build: ./backend
    volumes:
      - ./ai_handoff/models:/app/models:ro
    environment:
      - NVIDIA_VISIBLE_DEVICES=all # si tiene GPU NVIDIA en Docker
      - DEVICE=cuda # o cpu
```
