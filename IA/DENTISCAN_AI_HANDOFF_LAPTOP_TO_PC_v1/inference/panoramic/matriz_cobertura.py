"""
matriz_cobertura.py
Generador formal de la Matriz de Cobertura e Interoperabilidad entre Sistemas Odontológicos.
Calcula el producto cartesiano de sistemas soportados y evalúa el tipo de correspondencia resultante.
Versión 17.3.2 - Corregida y Congelada.
"""

import os
import sys
from typing import Dict, List, Any
import json

current_dir = os.path.dirname(os.path.abspath(__file__))
parent_dir = os.path.dirname(current_dir)
if parent_dir not in sys.path:
    sys.path.insert(0, parent_dir)

try:
    from .convertidor_bidireccional import UniversalBidirectionalConverter
except ImportError:
    from convertidor_bidireccional import UniversalBidirectionalConverter
try:
    from .tipos_equivalencia import EquivalenceStatus
except ImportError:
    from tipos_equivalencia import EquivalenceStatus


SUPPORTED_SYSTEMS = [
    "universal",
    "pitts",
    "marthaler",
    "clinical_ed",
    "iccms_radiographic",
    "clinical_cavitation_d1_d4",
    "roboflow_dataset",
    "visual_cavitation"
]

SAMPLE_CODES_BY_SYSTEM = {
    "universal": ["U0", "U1", "U2", "U3", "U4", "U5", "U6", "U7"],
    "pitts": ["R0", "R1", "R2", "R3", "R4", "R5"],
    "marthaler": ["D0", "D1", "D2", "D3", "D4"],
    "clinical_ed": ["SANO", "E1", "E2", "D1", "D2", "D3"],
    "iccms_radiographic": ["0", "RA1", "RA2", "RA3", "RB4", "RC5", "RC6"],
    "clinical_cavitation_d1_d4": ["D1", "D2", "D3", "D4"],
    "roboflow_dataset": ["noncaries", "caries_superficial", "caries_media", "caries_profunda"],
    "visual_cavitation": ["ICDAS_1", "ICDAS_2", "ICDAS_3"]
}


def generate_coverage_matrix() -> Dict[str, Any]:
    """
    Evalúa la viabilidad y estado de conversión para cada par ordenado (Sistema A -> Sistema B).
    """
    matrix: Dict[str, Dict[str, Any]] = {}
    
    for sys_a in SUPPORTED_SYSTEMS:
        matrix[sys_a] = {}
        sample_codes = SAMPLE_CODES_BY_SYSTEM[sys_a]
        for sys_b in SUPPORTED_SYSTEMS:
            # Evaluar conversiones de muestra
            results = []
            for code in sample_codes:
                res = UniversalBidirectionalConverter.convert_between_systems(sys_a, code, sys_b)
                results.append(res)
                
            statuses = set(r.status for r in results)
            
            # Clasificación de la relación entre los sistemas
            if sys_a in ["visual_cavitation", "clinical_cavitation_d1_d4"] or sys_b in ["visual_cavitation", "clinical_cavitation_d1_d4"]:
                relationship = "INCOMPATIBLE_O_INFORMACION_INSUFICIENTE"
                is_supported = False
            elif EquivalenceStatus.UNVERIFIED_HYPOTHESIS in statuses:
                relationship = "SOPORTADO_HIPOTESIS_NO_VERIFICADA"
                is_supported = True
            elif all(s == EquivalenceStatus.EXACT_VERIFIED for s in statuses):
                relationship = "SOPORTADO_EXACTO_PUNTO_A_PUNTO"
                is_supported = True
            elif any(s in [EquivalenceStatus.EXACT_VERIFIED, EquivalenceStatus.GROUPED_VERIFIED] for s in statuses):
                relationship = "SOPORTADO_CON_PRESERVACION_DE_INTERVALOS"
                is_supported = True
            else:
                relationship = "NO_SOPORTADO"
                is_supported = False
                
            matrix[sys_a][sys_b] = {
                "is_supported": is_supported,
                "relationship_type": relationship,
                "observed_statuses": [s.value for s in statuses],
                "sample_conversion": {
                    "input_code": sample_codes[1] if len(sample_codes) > 1 else sample_codes[0],
                    "target_codes": results[1].target_codes if len(results) > 1 else results[0].target_codes,
                    "target_status": results[1].status.value if len(results) > 1 else results[0].status.value
                }
            }
            
    return matrix


def export_markdown_matrix(matrix: Dict[str, Dict[str, Any]]) -> str:
    """Genera tabla Markdown amigable para informes de interoperabilidad."""
    headers = ["Sistema Origen"] + [s.replace("_", " ").title() for s in SUPPORTED_SYSTEMS]
    rows = []
    
    label_map = {
        "SOPORTADO_EXACTO_PUNTO_A_PUNTO": "Exacto",
        "SOPORTADO_CON_PRESERVACION_DE_INTERVALOS": "Intervalo",
        "SOPORTADO_HIPOTESIS_NO_VERIFICADA": "Hipotesis*",
        "INCOMPATIBLE_O_INFORMACION_INSUFICIENTE": "Incompatible",
        "NO_SOPORTADO": "No Soportado"
    }
    
    for sys_a in SUPPORTED_SYSTEMS:
        row = [sys_a.replace("_", " ").title()]
        for sys_b in SUPPORTED_SYSTEMS:
            rel = matrix[sys_a][sys_b]["relationship_type"]
            row.append(label_map.get(rel, rel))
        rows.append(row)
        
    md = "# Matriz de Cobertura e Interoperabilidad entre Sistemas (Tarea 17.3.2)\n\n"
    md += "| " + " | ".join(headers) + " |\n"
    md += "| " + " | ".join(["---"] * len(headers)) + " |\n"
    for r in rows:
        md += "| " + " | ".join(r) + " |\n"
        
    md += "\n**Leyenda:**\n"
    md += "- **Exacto:** Correspondencia verificada punto a punto respaldada por literatura indexada.\n"
    md += "- **Intervalo:** Conversión documentada con preservación estricta de intervalos anatómicos agrupados.\n"
    md += "- **Hipotesis\\*:** Mapeo operativo con etiquetas comunitarias Roboflow (NUNCA certificado como exacto).\n"
    md += "- **Incompatible:** Exámenes visuales o de cavitación clínica (ICDAS/OMS/Cochrane D1–D4) degradados por falta de datos de superficie.\n"
    return md


if __name__ == "__main__":
    m = generate_coverage_matrix()
    print(export_markdown_matrix(m))
