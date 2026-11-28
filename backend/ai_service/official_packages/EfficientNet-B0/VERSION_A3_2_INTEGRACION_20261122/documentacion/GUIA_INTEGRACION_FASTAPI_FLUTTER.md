# DENTISCAN — GUÍA DE INTEGRACIÓN FASTAPI Y FLUTTER (V-A3.1)

> [!IMPORTANT]
> **PROPUESTA DE ARQUITECTURA DE INTEGRACIÓN FUTURA (ESTADO: PENDIENTE_INTEGRACION_CONJUNTA):**
> Este documento define el contrato de diseño y los flujos estandarizados de seguridad para la futura integración conjunta del sistema. 
> **Ningún código de backend FastAPI ni de la aplicación móvil Flutter ha sido modificado en esta etapa.** Todos los pasos aquí descritos corresponden al diseño de integración objetivo que se implementará formalmente cuando todos los modelos individuales hayan completado sus ciclos de auditoría.

---

## 1. Flujo de Trabajo y Seguridad en Backend FastAPI (Zero-Trust)

Un cliente externo (como la aplicación móvil Flutter) **nunca** puede certificar procedencia ni suministrar estados de confianza. La procedencia clínica y técnica es verificada **exclusivamente por el servidor backend** mediante un flujo de 8 pasos rigurosos:

```
[Cliente Flutter] 
       │ (1. Token JWT + study_id + roi_id)
       ▼
[FastAPI Backend]
  ├── 1. Autenticación del usuario (JWT/OAuth2)
  ├── 2. Verificación de autorización sobre el estudio radiológico y paciente
  ├── 3. Recuperación del registro de auditoría del ROI desde BD confiable (PostgreSQL / Firestore)
  ├── 4. Recuperación de los bytes del ROI autorizado o contraste de su hash SHA-256 contra BD
  ├── 5. Validación de consistencia: tooth_id y coordenadas geométricas (study_bbox, crop_bbox)
  ├── 6. Construcción interna del contexto inmutable VerifiedRoiContext en memoria del servidor
  ├── 7. Invocación de EfficientNet-B0 pasándole bytes autorizados y VerifiedRoiContext
  └── 8. Emisión del resultado (D0–D4) advirtiendo revisión odontológica presencial obligatoria
```

### Implementación de Referencia en FastAPI (Servidor)

```python
import hashlib
from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel
from typing import Optional

from adaptador.efficientnet_adapter import (
    EfficientNetB0SeverityAdapter,
    VerifiedRoiContext,
    UnverifiedRoiProvenanceError,
    ToothIdMismatchError,
    UnauthorizedRoiBoundingBoxError,
    MetadataValidationError
)

router = APIRouter(prefix="/api/v1/severity", tags=["Severity Classification"])

# Adaptador instanciado con verificación estricta de procedencia
adapter = EfficientNetB0SeverityAdapter(strict_provenance_enforced=True)

class SeverityClassificationRequest(BaseModel):
    study_id: str
    roi_id: str

@router.post("/classify-roi")
async def classify_dental_roi(
    req: SeverityClassificationRequest,
    current_user = Depends(get_authenticated_user)  # PASO 1: Autenticación
):
    # PASO 2: Verificar autorización sobre el estudio
    if not user_has_access_to_study(current_user.id, req.study_id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No autorizado para este estudio.")

    # PASO 3: Recuperar registro persistente del ROI desde almacenamiento confiable del servidor
    roi_record = await db.rois.find_one({"study_id": req.study_id, "roi_id": req.roi_id})
    if not roi_record:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="ROI no registrado en la auditoría del estudio.")

    # PASO 4: Recuperar los bytes autorizados del ROI (o validar hash persistente)
    # Los bytes provienen del almacenamiento interno del backend, NO de una subida arbitraria del cliente
    roi_bytes = await storage.get_roi_bytes(roi_record["storage_path"])
    expected_sha256 = roi_record["roi_sha256"]
    
    # Comprobar que los bytes recuperados coinciden con el registro de base de datos
    calc_sha = hashlib.sha256(roi_bytes).hexdigest()
    if calc_sha != expected_sha256:
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail="Fallo de integridad en almacenamiento de ROI.")

    # PASO 5 y 6: Construir internamente el contexto de confianza inmutable
    # El tooth_id y las cajas son las determinadas previamente por los detectores del backend
    try:
        trusted_ctx = VerifiedRoiContext(
            roi_id=roi_record["roi_id"],
            roi_sha256=expected_sha256,
            source_pipeline="YOLO11_FINDINGS_ROI",
            tooth_id=str(roi_record.get("tooth_id", "")),
            study_id=req.study_id,
            study_bbox=tuple(roi_record.get("study_bbox", [])),
            crop_bbox=tuple(roi_record.get("crop_bbox", [])),
            coordinate_space=roi_record.get("coordinate_space", "ABSOLUTE_PIXEL"),
            certified_by="DENTISCAN_SERVER_AUTH"
        )
    except Exception as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"Error al construir contexto: {str(e)}")

    # PASO 7: Ejecutar inferencia en el adaptador de severidad
    try:
        prediction = adapter.predict(
            image_bytes=roi_bytes,
            trusted_context=trusted_ctx
        )
    except (ToothIdMismatchError, UnauthorizedRoiBoundingBoxError, UnverifiedRoiProvenanceError) as ve:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"Fallo de procedencia: {str(ve)}")

    # PASO 8: Devolver resultado al cliente
    return prediction
```

---

## 2. Flujo de Trabajo en Aplicación Flutter (Frontend)

El cliente Flutter **NUNCA**:
- No calcula hashes para autenticar imágenes médicas.
- No envía campos como `provenance_status: VERIFIED_INTERNAL_WORKFLOW`.
- No envía cajas de corte arbitrarias pretendiendo clasificar una región diferente bajo un ROI ya emitido.

### Servicio Flutter de Consumo (Dart)

```dart
import 'dart:convert';
import 'package:http/http.dart' as http;

class SeverityResult {
  final String predictionId;
  final String roiId;
  final String? toothId;
  final String severityCode;
  final String severityName;
  final double confidence;
  final Map<String, double> probabilities;
  final bool underestimationWarning;
  final bool provenanceVerified;

  SeverityResult.fromJson(Map<String, dynamic> json)
      : predictionId = json['prediction_id'],
        roiId = json['roi_id'],
        toothId = json['tooth_id'],
        severityCode = json['severity_code'],
        severityName = json['severity_name'],
        confidence = (json['confidence'] as num).toDouble(),
        probabilities = Map<String, double>.from(
          (json['softmax_probabilities'] as Map).map(
            (k, v) => MapEntry(k, (v as num).toDouble()),
          ),
        ),
        underestimationWarning = json['underestimation_warning'] ?? false,
        provenanceVerified = json['provenance_verified'] ?? false;
}

class SeverityApiService {
  final String baseUrl;
  final String authToken;

  SeverityApiService({required this.baseUrl, required this.authToken});

  Future<SeverityResult> requestSeverityClassification({
    required String studyId,
    required String roiId,
  }) async {
    final uri = Uri.parse('$baseUrl/api/v1/severity/classify-roi');
    
    // El cliente solo envía los identificadores autorizados; el servidor realiza la validación
    final response = await http.post(
      uri,
      headers: {
        'Authorization': 'Bearer $authToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'study_id': studyId,
        'roi_id': roiId,
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return SeverityResult.fromJson(data);
    } else {
      throw Exception('Fallo en clasificación de severidad: ${response.statusCode} - ${response.body}');
    }
  }
}
```

---

## 3. Matriz de Estados de Integración

| Componente | Estado Actual | Observación |
|:---|:---:|:---|
| **EfficientNet-B0 (Adaptador Python)** | `LISTO_PARA_INTEGRACION_DENTISCAN` | Validado individualmente con 28 pruebas unitarias en CPU. |
| **Backend FastAPI** | `PENDIENTE_INTEGRACION_CONJUNTA` | No implementado en producción. Se conectará durante la etapa conjunta. |
| **Frontend Flutter** | `PENDIENTE_INTEGRACION_CONJUNTA` | No implementado en producción. Consumirá la API REST autenticada. |
| **Orquestador GPU** | `PREPARACION_INTEGRACION_CONTROLADA` | En proceso de preinstalación aislada. |
| **Attention U-Net** | `PENDIENTE_DE_COMPLETAR` | EXP2 cerrado; pendiente EXP3 con resolución de pérdidas y formato. |
| **YOLO11 Findings / Tooth** | `PENDIENTE_INTEGRACION_CONJUNTA` | Modelos pendientes de ensamble en pipeline. |
