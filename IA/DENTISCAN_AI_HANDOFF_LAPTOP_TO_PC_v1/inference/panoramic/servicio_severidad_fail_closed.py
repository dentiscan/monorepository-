"""
servicio_severidad_fail_closed.py
Servicio de Clasificación de Severidad y Gobernanza Fail-Closed para Tesis.

Salvaguardas de Seguridad Clínica y Arquitectura:
1. IMPOSIBILIDAD DE HABILITACIÓN POR BANDERA BOOLEANA:
   No se acepta ningún parámetro booleano (p. ej., `is_certified_production=True`) para autorizar
   el modelo. La habilitación exige un ClinicalModelManifest con verificación criptográfica auténtica.
2. SIN CERTIFICACIÓN AUTÉNTICA SE CONSERVA 'MODEL_NOT_READY':
   En ausencia de firma digital válida emitida por un comité bioético acreditado, el sistema mantiene
   `severity_classification_enabled = False` y `model_status = 'MODEL_NOT_READY'`. No se simula certificación.
3. ELIMINACIÓN TOTAL DEL FALLBACK 'weights_only=False':
   Se exige de forma irrenunciable `weights_only=True` en PyTorch. Si falla la carga segura, el modelo
   se bloquea de inmediato sin recurrir a deserialización insegura.
4. POLÍTICA FAIL-CLOSED ANTE CLASES DESCONOCIDAS:
   Toda clase o categoría desconocida es rechazada con 'UNKNOWN_CLASS'. Queda estrictamente
   prohibido el fallback automático hacia 'U0' (Sano).
5. ETIQUETAS DE DATASET COMUNITARIO COMO HIPÓTESIS NO VERIFICADA:
   Las clases comunitarias ('caries_superficial', 'caries_media', 'caries_profunda') se procesan
   bajo estado 'UNVERIFIED_HYPOTHESIS'. Jamás se reportan como 'EXACT_VERIFIED' o 'GROUPED_VERIFIED'.
6. AUSENCIA TOTAL DE DIAGNÓSTICO AUTOMÁTICO:
   Toda respuesta incluye por contrato mandatorio:
   review_status: "MANDATORY_ODONTOLOGICAL_REVIEW_REQUIRED",
   diagnosis_generated: False.
"""

import os
import sys
from typing import Dict, List, Optional, Any, Union
import numpy as np
import torch
from PIL import Image
from torchvision import transforms

# Imports del paquete
current_dir = os.path.dirname(os.path.abspath(__file__))
parent_dir = os.path.dirname(current_dir)
if parent_dir not in sys.path:
    sys.path.insert(0, parent_dir)

try:
    from .universal_caries_ontology import UniversalCariesLevel, UNIVERSAL_REGISTRY_V3
except ImportError:
    from universal_caries_ontology import UniversalCariesLevel, UNIVERSAL_REGISTRY_V3
try:
    from .tipos_equivalencia import EquivalenceStatus, ConversionResult
except ImportError:
    from tipos_equivalencia import EquivalenceStatus, ConversionResult
try:
    from .convertidor_bidireccional import UniversalBidirectionalConverter
except ImportError:
    from convertidor_bidireccional import UniversalBidirectionalConverter
try:
    from .manifiesto_modelo import ClinicalModelManifest, BASELINE_EXPLORATORY_MANIFEST
except ImportError:
    from manifiesto_modelo import ClinicalModelManifest, BASELINE_EXPLORATORY_MANIFEST
try:
    from .validador_seguridad import ModelSecurityGovernance
except ImportError:
    from validador_seguridad import ModelSecurityGovernance
try:
    from .efficientnet_b0_model import EfficientNetB0CariesSeverity, CLASS_NAMES
except ImportError:
    from efficientnet_b0_model import EfficientNetB0CariesSeverity, CLASS_NAMES


class FailClosedSeverityService:
    """
    Servicio de Inferencia de Severidad con Protección Criptográfica y Semántica.
    """
    
    ALLOWED_DATASET_CLASSES = set(CLASS_NAMES)
    
    def __init__(self,
                 checkpoint_path: Optional[str] = None,
                 manifest: Optional[ClinicalModelManifest] = None,
                 device: str = "cpu",
                 **kwargs):
        """
        Inicialización segura con validación de manifiesto obligatoria.
        
        Nota de seguridad: Cualquier intento de pasar banderas booleanas como
        `is_certified_production=True` en kwargs es expresamente ignorado y auditado.
        """
        self.device = torch.device(device)
        self.checkpoint_path = checkpoint_path
        self.manifest = manifest
        self.converter = UniversalBidirectionalConverter()
        
        # Detección de intento de bypass booleano
        self.boolean_bypass_attempted = False
        if "is_certified_production" in kwargs or "certified" in kwargs:
            self.boolean_bypass_attempted = True
            
        # 1. Validación de gobernanza y madurez del modelo
        self.readiness = ModelSecurityGovernance.evaluate_model_readiness(
            checkpoint_path=self.checkpoint_path,
            manifest=self.manifest
        )
        
        self.severity_classification_enabled: bool = self.readiness["severity_classification_enabled"]
        self.model_status: str = self.readiness["model_status"]
        self.computed_sha256: Optional[str] = self.readiness["computed_sha256"]
        self.validation_reasons: List[str] = self.readiness["validation_reasons"]
        
        # 2. Inicialización de PyTorch (si el checkpoint existe)
        self.model: Optional[EfficientNetB0CariesSeverity] = None
        self._load_pytorch_weights()
        
        # 3. Preprocesamiento de entrada
        self.transform = transforms.Compose([
            transforms.Resize((224, 224)),
            transforms.ToTensor(),
            transforms.Normalize(mean=[0.485, 0.456, 0.406], std=[0.229, 0.224, 0.225])
        ])

    def _load_pytorch_weights(self) -> None:
        """
        Carga segura de tensores PyTorch con protección irrenunciable weights_only=True.
        ELIMINADO CUALQUIER FALLBACK A weights_only=False.
        """
        if not self.checkpoint_path or not os.path.isfile(self.checkpoint_path):
            self.model = None
            return

        try:
            self.model = EfficientNetB0CariesSeverity(num_classes=4, pretrained=False)
            
            # Carga obligatoria con weights_only=True (Sin excepción ni fallback inseguro)
            ckpt = torch.load(self.checkpoint_path, map_location=self.device, weights_only=True)

            state_dict = ckpt.get("model_state_dict", ckpt)
            self.model.load_state_dict(state_dict)
            self.model.to(self.device)
            self.model.eval()
            
        except Exception as e:
            self.model = None
            self.severity_classification_enabled = False
            self.model_status = "MODEL_NOT_READY"
            self.validation_reasons.append(
                f"BLOQUEO DE SEGURIDAD PYTORCH: Falló la deserialización segura con weights_only=True ({str(e)}). "
                "Se prohíbe terminantemente el uso de weights_only=False para evitar ejecución de código arbitrario."
            )

    def get_service_status(self) -> Dict[str, Any]:
        """Informa detalladamente el estado de seguridad y certificación del servicio."""
        return {
            "severity_classification_enabled": self.severity_classification_enabled,
            "model_status": self.model_status,
            "validation_reasons": self.validation_reasons,
            "checkpoint_path": self.checkpoint_path,
            "computed_sha256": self.computed_sha256,
            "boolean_bypass_attempted": self.boolean_bypass_attempted,
            "review_status": "MANDATORY_ODONTOLOGICAL_REVIEW_REQUIRED",
            "diagnosis_generated": False,
            "governance_notice": (
                "SISTEMA DE SOPORTE DE DECISIÓN: Ningún resultado de este módulo constituye "
                "diagnóstico clínico confirmado sin validación odontológica profesional."
            )
        }

    def infer_crop(self,
                   image_input: Union[Image.Image, np.ndarray, str],
                   allow_research_mode: bool = False) -> Dict[str, Any]:
        """
        Ejecuta inferencia bajo estricta política Fail-Closed.
        
        Args:
            image_input: Imagen PIL, numpy array o ruta en disco.
            allow_research_mode: Bandera explícita para experimentación de investigación.
                                Si es False y el modelo no está certificado, BLOQUEA la inferencia.
        """
        # Bloqueo estricto para producción clínica
        if not self.severity_classification_enabled and not allow_research_mode:
            return {
                "status": "FAIL_CLOSED_BLOCKED",
                "model_status": "MODEL_NOT_READY",
                "severity_classification_enabled": False,
                "error_code": "CLINICAL_INFERENCE_NOT_AUTHORIZED",
                "reasons": self.validation_reasons,
                "review_status": "MANDATORY_ODONTOLOGICAL_REVIEW_REQUIRED",
                "diagnosis_generated": False
            }

        if self.model is None:
            return {
                "status": "FAIL_CLOSED_BLOCKED",
                "model_status": "MODEL_NOT_READY",
                "severity_classification_enabled": False,
                "error_code": "MODEL_WEIGHTS_UNAVAILABLE",
                "reasons": ["Arquitectura sin pesos cargados en memoria."],
                "review_status": "MANDATORY_ODONTOLOGICAL_REVIEW_REQUIRED",
                "diagnosis_generated": False
            }

        # Cargar y preprocesar imagen
        try:
            if isinstance(image_input, str):
                pil_img = Image.open(image_input).convert("RGB")
            elif isinstance(image_input, np.ndarray):
                pil_img = Image.fromarray(image_input).convert("RGB")
            elif isinstance(image_input, Image.Image):
                pil_img = image_input.convert("RGB")
            else:
                return {
                    "status": "FAIL_CLOSED_BLOCKED",
                    "error_code": "INVALID_IMAGE_TYPE",
                    "reasons": [f"Tipo no soportado: {type(image_input)}"],
                    "review_status": "MANDATORY_ODONTOLOGICAL_REVIEW_REQUIRED",
                    "diagnosis_generated": False
                }
        except Exception as e:
            return {
                "status": "FAIL_CLOSED_BLOCKED",
                "error_code": "IMAGE_LOAD_FAILED",
                "reasons": [str(e)],
                "review_status": "MANDATORY_ODONTOLOGICAL_REVIEW_REQUIRED",
                "diagnosis_generated": False
            }

        tensor_in = self.transform(pil_img).unsqueeze(0).to(self.device)
        with torch.no_grad():
            logits = self.model(tensor_in)
            probs = torch.softmax(logits, dim=1).cpu().numpy()[0]

        top_idx = int(np.argmax(probs))
        predicted_class = CLASS_NAMES[top_idx]
        confidence = float(probs[top_idx])

        # Obtener mapeo ontológico bajo Fail-Closed
        ontology_res = self.map_class_to_universal(predicted_class)

        # Diferenciación formal de estatus de inferencia según gobernanza (H-06)
        if self.severity_classification_enabled and self.model_status == "OFFICIALLY_CERTIFIED_PRODUCTION":
            inf_status = "SUCCESS_CERTIFIED_INFERENCE"
            class_mode = "OFFICIALLY_CERTIFIED_CLINICAL"
            clin_blocked = False
            safety_disclaimer = "Inferencia asistencial basada en checkpoint certificado documental y criptográficamente."
        else:
            inf_status = "SUCCESS_RESEARCH_INFERENCE"
            class_mode = "RESEARCH_EXPLORATORY_ONLY"
            clin_blocked = True
            safety_disclaimer = (
                "ADVERTENCIA DE SEGURIDAD CLÍNICA: Predicción generada por baseline exploratorio "
                "no certificado. Prohibida su aplicación diagnóstica sin consentimiento y revisión clínica."
            )

        return {
            "status": inf_status,
            "model_status": self.model_status,
            "severity_classification_enabled": self.severity_classification_enabled,
            "classification_mode": class_mode,
            "clinical_use_blocked": clin_blocked,
            "predicted_class": predicted_class,
            "confidence": round(confidence, 4),
            "class_probabilities": {
                cname: round(float(probs[i]), 4) for i, cname in enumerate(CLASS_NAMES)
            },
            "ontology_mapping": ontology_res,
            "review_status": "MANDATORY_ODONTOLOGICAL_REVIEW_REQUIRED",
            "diagnosis_generated": False,
            "safety_disclaimer": safety_disclaimer
        }

    def map_class_to_universal(self, class_name: str) -> Dict[str, Any]:
        """
        Mapea una clase predicha o externa a la escala Universal U0–U7 bajo principio Fail-Closed.
        """
        cname_clean = str(class_name).strip().lower()
        
        # FAIL-CLOSED: Si la clase no está en el catálogo, RECHAZAR. NUNCA mapear a U0.
        if cname_clean not in self.ALLOWED_DATASET_CLASSES:
            return {
                "status": EquivalenceStatus.UNKNOWN_CLASS.value,
                "input_class": class_name,
                "target_universal_interval": [],
                "is_exact_correspondence": False,
                "rejection_reason": (
                    f"FALLO FAIL-CLOSED: La clase '{class_name}' no pertenece a las 4 clases oficiales del dataset. "
                    f"Está estrictamente prohibido asignar 'U0' (Sano) por defecto ante clases no reconocidas."
                ),
                "review_status": "MANDATORY_ODONTOLOGICAL_REVIEW_REQUIRED",
                "diagnosis_generated": False
            }

        res = self.converter.convert_external_to_universal("roboflow_dataset", cname_clean)
        
        return {
            "status": res.status.value,  # Será UNVERIFIED_HYPOTHESIS
            "input_class": cname_clean,
            "target_universal_interval": res.intermediate_universal_interval,
            "bibliographic_evidence": res.bibliographic_evidence,
            "clinical_notes_and_restrictions": res.clinical_notes_and_restrictions,
            "is_exact_correspondence": res.is_exact_correspondence,
            "is_interval_mapping": res.is_interval_mapping,
            "review_status": "MANDATORY_ODONTOLOGICAL_REVIEW_REQUIRED",
            "diagnosis_generated": False
        }

    def translate_terminology(self,
                              source_system: str,
                              source_code: str,
                              target_system: str) -> Dict[str, Any]:
        """
        Traduce entre dos sistemas utilizando el convertidor universal bidireccional.
        """
        res = self.converter.convert_between_systems(source_system, source_code, target_system)
        out = res.to_dict()
        out["review_status"] = "MANDATORY_ODONTOLOGICAL_REVIEW_REQUIRED"
        out["diagnosis_generated"] = False
        return out
