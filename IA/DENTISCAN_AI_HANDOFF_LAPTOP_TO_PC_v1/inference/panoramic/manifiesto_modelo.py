"""
manifiesto_modelo.py
Estructura y gestión del Manifiesto de Certificación y Gobernanza de Modelos Clínicos.

Gobernanza científica estricta:
1. Una simple bandera booleana (`is_certified_production=True`) NO puede certificar un modelo.
2. Un manifiesto que intente auto-declararse 'OFFICIALLY_CERTIFIED_CLINICAL' sin una firma digital
   auténtica emitida por una autoridad clínica verificable es rechazado por falsificación.
3. Serialización canónica íntegra (RFC 8785): La firma digital cubre la totalidad de los campos
   metodológicos y regulatorios. Cualquier alteración posterior de 'certification_status',
   'clinical_deployment_authorized', 'label_provenance' o 'inter_observer_agreement_kappa'
   invalida automáticamente la firma.
4. Si no existe una certificación clínica auténtica verificable, el modelo DEBE permanecer en
   'MODEL_NOT_READY' y 'severity_classification_enabled = False'. NO se permite simular certificaciones.
"""

from dataclasses import dataclass, field, asdict
from typing import Dict, List, Optional, Any
import json
import os


@dataclass(frozen=True)
class ClinicalModelManifest:
    manifest_id: str
    model_name: str
    model_architecture: str
    model_version: str
    checkpoint_filename: str
    checkpoint_sha256: str
    certification_status: str  # 'OFFICIALLY_CERTIFIED_CLINICAL' o 'EXPLORATORY_BASELINE_UNAPPROVED'
    label_provenance: str
    label_validation_protocol: str
    inter_observer_agreement_kappa: Optional[float]
    class_ontology_mapping: Dict[str, str]
    evaluation_evidence: Dict[str, Any]
    institutional_approval_reference: str
    clinical_deployment_authorized: bool
    notes_and_restrictions: str
    # Campos obligatorios de autenticación criptográfica
    authorizing_authority: Optional[str] = None
    authorization_token: Optional[str] = None
    signing_timestamp: Optional[str] = None

    def to_dict(self) -> Dict[str, Any]:
        return asdict(self)

    def to_json(self, indent: int = 2) -> str:
        return json.dumps(self.to_dict(), indent=indent, ensure_ascii=False)

    def to_canonical_dict(self) -> Dict[str, Any]:
        """
        Retorna la representación canónica determinista de los metadatos sustantivos
        sujetos a firma digital criptográfica (excluyendo el authorization_token en sí).
        Cubre la integridad total exigida por la auditoría independiente.
        """
        return {
            "manifest_id": str(self.manifest_id).strip(),
            "model_name": str(self.model_name).strip(),
            "model_architecture": str(self.model_architecture).strip(),
            "model_version": str(self.model_version).strip(),
            "checkpoint_filename": str(self.checkpoint_filename).strip(),
            "checkpoint_sha256": str(self.checkpoint_sha256).strip().lower(),
            "certification_status": str(self.certification_status).strip(),
            "label_provenance": str(self.label_provenance).strip(),
            "label_validation_protocol": str(self.label_validation_protocol).strip(),
            "inter_observer_agreement_kappa": self.inter_observer_agreement_kappa,
            "class_ontology_mapping": self.class_ontology_mapping,
            "evaluation_evidence": self.evaluation_evidence,
            "institutional_approval_reference": str(self.institutional_approval_reference).strip(),
            "clinical_deployment_authorized": bool(self.clinical_deployment_authorized),
            "notes_and_restrictions": str(self.notes_and_restrictions).strip(),
            "authorizing_authority": str(self.authorizing_authority).strip() if self.authorizing_authority else None,
            "signing_timestamp": str(self.signing_timestamp).strip() if self.signing_timestamp else None
        }

    def canonical_bytes(self) -> bytes:
        """
        Serialización canónica normalizada (RFC 8785 JSON Canonicalization Scheme)
        ordenada deterministamente por claves sin espacios superfluos, para computación
        inviolable de HMAC/SHA256.
        """
        return json.dumps(
            self.to_canonical_dict(),
            sort_keys=True,
            separators=(",", ":"),
            ensure_ascii=False
        ).encode("utf-8")


# Manifiesto Oficial del Checkpoint Exploratorio Existente (Tarea 17 Baseline)
# Estado: Estrictamente NO AUTORIZADO (No simula certificación inexistente)
BASELINE_EXPLORATORY_MANIFEST = ClinicalModelManifest(
    manifest_id="MANIFEST-EFFB0-T17-BASELINE-EXPLORATORY",
    model_name="EfficientNet-B0 Caries Severity Exploratory Baseline",
    model_architecture="EfficientNet-B0 (ImageNet Backbone + Intermediate Dense Head)",
    model_version="1.0.0-exploratory",
    checkpoint_filename="best_efficientnet_b0_severity.pt",
    checkpoint_sha256="a0bf62184037d46206d830ee83e52a32a4977a0d218ff1fa33943101e84d07bc",
    certification_status="EXPLORATORY_BASELINE_UNAPPROVED",
    label_provenance="Roboflow Universe Community Dental Dataset (gabriels/v1)",
    label_validation_protocol="SIN VALIDACIÓN CLÍNICA / Anotaciones web comunitarias sin verificación histológica ni radiológica",
    inter_observer_agreement_kappa=None,
    class_ontology_mapping={
        "noncaries": "U0 (HIPÓTESIS COMUNITARIA NO CERTIFICADA)",
        "caries_superficial": "U1-U3 (HIPÓTESIS COMUNITARIA NO CERTIFICADA)",
        "caries_media": "U4-U5 (HIPÓTESIS COMUNITARIA NO CERTIFICADA)",
        "caries_profunda": "U6-U7 (HIPÓTESIS COMUNITARIA NO CERTIFICADA)"
    },
    evaluation_evidence={
        "experimental_phase": "Tarea 17 Exploratory Training",
        "data_leakage_note": "Entrenado previo a la partición por grupos conexos dHash <= 3 de la Tarea 17.2",
        "test_overlap_warning": "189 de las 228 muestras del test T17.1 fueron vistas en el entrenamiento de este checkpoint"
    },
    institutional_approval_reference="NINGUNA / MODELO ACADÉMICO EXPLORATORIO NO CERTIFICADO",
    clinical_deployment_authorized=False,
    notes_and_restrictions=(
        "PROHIBICIÓN TOTAL DE INFERENCIA CLÍNICA: Checkpoint catalogado estrictamente como "
        "baseline exploratorio de código para verificación arquitectónica. "
        "No cuenta con autorización para diagnóstico asistido en producción clínica."
    ),
    authorizing_authority=None,
    authorization_token=None,
    signing_timestamp=None
)
