"""
tipos_equivalencia.py
Definición de estados de validación, tipos de correspondencia y estructuras de datos
para el Convertidor Universal U1–U7.
"""

from enum import Enum
from dataclasses import dataclass, field
from typing import List, Optional, Any, Dict


class EquivalenceStatus(str, Enum):
    """
    Estados obligatorios de validación científica para reglas y conversiones de terminologías.
    Gobernanza científica:
    - EXACT_VERIFIED: Correspondencia anatómica y radiológica punto a punto respaldada por literatura indexada.
    - GROUPED_VERIFIED: Correspondencia documentada entre escalas de distinta granularidad que preserva el intervalo.
    - PARTIAL_INFORMATION: Información incompleta (p. ej., pretender deducir profundidad interna sin radiografía).
    - UNVERIFIED_HYPOTHESIS: Hipótesis operativa basada en datasets comunitarios sin validación histológica/clínica.
    - INCOMPATIBLE_SYSTEMS: Los sistemas evalúan dominios clínicos disjuntos o parámetros físicos incompatibles.
    - UNKNOWN_CLASS: Clase o código desconocido, no registrado en la taxonomía oficial.
    """
    EXACT_VERIFIED = "EXACT_VERIFIED"
    GROUPED_VERIFIED = "GROUPED_VERIFIED"
    PARTIAL_INFORMATION = "PARTIAL_INFORMATION"
    UNVERIFIED_HYPOTHESIS = "UNVERIFIED_HYPOTHESIS"
    INCOMPATIBLE_SYSTEMS = "INCOMPATIBLE_SYSTEMS"
    UNKNOWN_CLASS = "UNKNOWN_CLASS"


@dataclass(frozen=True)
class ConversionResult:
    """
    Resultado trazable y reproducible de una conversión entre sistemas odontológicos.
    """
    source_system: str
    source_version: str
    source_code: str
    intermediate_universal_interval: List[str]
    target_system: str
    target_version: str
    target_codes: List[str]
    status: EquivalenceStatus
    bibliographic_evidence: str
    clinical_notes_and_restrictions: str
    is_exact_correspondence: bool
    is_interval_mapping: bool
    
    def to_dict(self) -> Dict[str, Any]:
        return {
            "source_system": self.source_system,
            "source_version": self.source_version,
            "source_code": self.source_code,
            "intermediate_universal_interval": self.intermediate_universal_interval,
            "target_system": self.target_system,
            "target_version": self.target_version,
            "target_codes": self.target_codes,
            "status": self.status.value,
            "bibliographic_evidence": self.bibliographic_evidence,
            "clinical_notes_and_restrictions": self.clinical_notes_and_restrictions,
            "is_exact_correspondence": self.is_exact_correspondence,
            "is_interval_mapping": self.is_interval_mapping
        }

