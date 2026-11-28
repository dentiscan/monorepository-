"""
reglas_mapeo.py
Catálogo formal de reglas de mapeo bidireccional entre la Escala Universal U0–U7
y nomenclaturas odontológicas indexadas (Versión 17.3.2 - Corregida y Congelada).

Gobernanza científica y correcciones estrictas (Tarea 17.3.2):
1. Pitts R3 es la mitad externa de la dentina (1/2), no el tercio externo (1/3). Por tanto,
   abarca [U4, U5] y su estatus es estrictamente GROUPED_VERIFIED.
2. Relaciones simétricas y coherentes de Pitts:
   - R3 abarca [U4, U5]
   - R4 abarca [U5, U6]
   - U4 mapea a ['R3']
   - U5 (dentina media) se solapa entre R3 y R4, retornando formalmente ['R3', 'R4'] (preserva ambigüedad)
   - U6 mapea a ['R4']
3. Marthaler D2 describe el contacto/microdiscontinuidad en el límite amelodentinario (LAD), que en
   radiografía panorámica es una zona de interfase de desmineralización; su estatus es GROUPED_VERIFIED.
4. Compromiso pulpar radiográfico (Pitts R5, Marthaler D4, ICCMS RC6): En proyección 2D, la
   radiolucidez en contorno pulpar no demuestra histológicamente perforación ni necrosis pulpar.
   Se clasifica como GROUPED_VERIFIED con restricción clínica mandatoria.
5. ICCMS Radiográfico:
   - Admite el código oficial estándar '0' (ausencia de radiolucidez visible).
   - Conserva 'RA0' únicamente como alias interno documentado.
   - RC5 y RC6: En la taxonomía ICCMS, RC corresponde al estadio 'Extensive' que exige clínicamente
     cavitación franca. En radiografía panorámica solo se detecta radiolucidez profunda sin datos
     de cavitación superficial; por rigor metodológico RC5 es GROUPED_VERIFIED (no EXACT_VERIFIED).
6. Separación formal de nomenclaturas D1–D4:
   - 'marthaler' / 'marthaler_radiographic': Umbrales radiográficos puros (D0–D4).
   - 'clinical_cavitation_d1_d4': Criterios diagnósticos clínicos de cavitación (Pitts & Fyffe / Cochrane).
     Al carecer U0–U7 de datos de cavitación clínica superficial, toda conversión hacia/desde
     este sistema se degrada a PARTIAL_INFORMATION.
"""

from typing import Dict, List, Tuple, Any, Union
try:
    from .universal_caries_ontology import UniversalCariesLevel
except ImportError:
    from universal_caries_ontology import UniversalCariesLevel
try:
    from .tipos_equivalencia import EquivalenceStatus
except ImportError:
    from tipos_equivalencia import EquivalenceStatus


# Metadatos del Sistema Universal
UNIVERSAL_SYSTEM_NAME = "Universal Caries Scale U0-U7"
UNIVERSAL_SYSTEM_VERSION = "Tesis v3.0.2 (2026 - Inmutable, Corregida y Congelada)"
UNIVERSAL_SYSTEM_CITATION = "Ontología Canónica Universal U0-U7 para Detección y Clasificación en Radiografías Panorámicas (Tesis de Ingeniería de Software, 2026)"

# Metadatos de Sistemas Soportados
SYSTEM_METADATA: Dict[str, Dict[str, Any]] = {
    "universal": {
        "canonical_name": UNIVERSAL_SYSTEM_NAME,
        "version": UNIVERSAL_SYSTEM_VERSION,
        "citation": UNIVERSAL_SYSTEM_CITATION,
        "is_radiographic": True
    },
    "pitts": {
        "canonical_name": "Pitts Radiographic Diagnostic Scale (R0-R5)",
        "version": "Pitts 1988 / 2004",
        "citation": "Pitts NB. Int Dent J 1988;38(3):169-177; Pitts NB. Community Dent Oral Epidemiol 2004;32:9-17",
        "is_radiographic": True
    },
    "marthaler": {
        "canonical_name": "Marthaler-Pitts Radiographic Depth Thresholds (D0-D4)",
        "version": "Marthaler 1966 / Pitts & Fyffe 1988 (Radiographic) / Mejàre 1999",
        "citation": "Marthaler TM. Helv Odontol Acta 1966;10:1-18; Pitts NB, Fyffe HE. J Dent Res 1988;67:592-596; Mejàre I. Caries Res 1999;33:93-100",
        "is_radiographic": True
    },
    "clinical_ed": {
        "canonical_name": "Clinical Restorative Depth Grades (E1-D3)",
        "version": "Standard Operative Practice (Sturdevant 7th ed.)",
        "citation": "Sturdevant's Art and Science of Operative Dentistry (7th ed., 2019); Mount GJ, Hume WR. Oper Dent 2006;31(2):145-149",
        "is_radiographic": True
    },
    "iccms_radiographic": {
        "canonical_name": "ICCMS Radiographic Scoring System (0, RA1-RC6)",
        "version": "ICCMS 2014 / Cochrane 2021",
        "citation": "Pitts NB et al. International Caries Classification and Management System (ICCMS™) 2014; Cochrane Database Syst Rev 2021;3(3):CD013054",
        "is_radiographic": True
    },
    "clinical_cavitation_d1_d4": {
        "canonical_name": "Clinical Cavitation Diagnostic Thresholds D1–D4 (Pitts & Fyffe / Cochrane)",
        "version": "Pitts & Fyffe 1988 (Clinical) / Cochrane 2021",
        "citation": "Pitts NB, Fyffe HE. J Dent Res 1988;67(3):592-596; Cochrane Oral Health Group (2021) PMC8441255",
        "is_radiographic": False
    },
    "roboflow_dataset": {
        "canonical_name": "Roboflow Caries Class Classification (Community 4-Class)",
        "version": "gabriels v1 (Uncertified Community Baseline)",
        "citation": "Roboflow Universe Dental Radiography Dataset (gabriels/caries-class-classification-v1i)",
        "is_radiographic": True
    },
    "visual_cavitation": {
        "canonical_name": "Visual Cavitation Examination (ICDAS Visual / WHO Crown Status)",
        "version": "ICDAS II (2007) / WHO 5th ed. (2013)",
        "citation": "Ismail AI et al. Community Dent Oral Epidemiol 2007;35:170-178; World Health Organization Oral Health Surveys (5th ed., 2013)",
        "is_radiographic": False
    }
}


# =====================================================================
# 1. PITTS RADIOGRAPHIC SCALE (R0-R5) - COHERENTE Y SIMÉTRICA
# =====================================================================
PITTS_TO_UNIVERSAL_RULES: Dict[str, Tuple[List[str], EquivalenceStatus, str, str]] = {
    "R0": (
        ["U0"],
        EquivalenceStatus.EXACT_VERIFIED,
        "Superficie o diente íntegro sin radiolucidez anómala.",
        "Correspondencia exacta punto a punto con tejido sano U0."
    ),
    "R1": (
        ["U1"],
        EquivalenceStatus.EXACT_VERIFIED,
        "Radiolucidez confinada a la mitad externa del esmalte coronario.",
        "Correspondencia exacta punto a punto con esmalte externo U1."
    ),
    "R2": (
        ["U2", "U3"],
        EquivalenceStatus.GROUPED_VERIFIED,
        "Radiolucidez en mitad interna del esmalte hasta la unión amelodentinaria (ADJ/LAD).",
        "Abarca el intervalo de esmalte interno (U2) y el límite amelodentinario (U3)."
    ),
    "R3": (
        ["U4", "U5"],
        EquivalenceStatus.GROUPED_VERIFIED,
        "Radiolucidez en la mitad externa de la dentina (hasta 50% de profundidad).",
        "Abarca dentina externa (U4, tercio externo) e invade el tercio medio (U5). NO es exacto punto a punto con U4."
    ),
    "R4": (
        ["U5", "U6"],
        EquivalenceStatus.GROUPED_VERIFIED,
        "Radiolucidez en la mitad interna de la dentina (del 50% al 100% sin pulpa).",
        "Abarca la porción profunda del tercio medio (U5) y el tercio interno dentinario (U6)."
    ),
    "R5": (
        ["U7"],
        EquivalenceStatus.GROUPED_VERIFIED,
        "Radiolucidez con penetración hacia la sombra de la cámara pulpar.",
        "Correspondencia radiográfica con U7 sujeta a superposición 2D. No confirma perforación histológica."
    )
}

UNIVERSAL_TO_PITTS_RULES: Dict[str, Tuple[List[str], EquivalenceStatus, str]] = {
    "U0": (["R0"], EquivalenceStatus.EXACT_VERIFIED, "Tejido íntegro sin radiolucidez"),
    "U1": (["R1"], EquivalenceStatus.EXACT_VERIFIED, "Mitad externa del esmalte"),
    "U2": (["R2"], EquivalenceStatus.GROUPED_VERIFIED, "Esmalte interno comprendido dentro de R2"),
    "U3": (["R2"], EquivalenceStatus.GROUPED_VERIFIED, "Contacto con LAD comprendido dentro de R2"),
    "U4": (["R3"], EquivalenceStatus.GROUPED_VERIFIED, "Dentina externa (1/3) comprendida totalmente dentro de la mitad externa R3"),
    "U5": (["R3", "R4"], EquivalenceStatus.GROUPED_VERIFIED, "Dentina media (1/3) solapada entre mitad externa R3 y mitad interna R4 (preserva ambigüedad y códigos compatibles)"),
    "U6": (["R4"], EquivalenceStatus.GROUPED_VERIFIED, "Dentina interna (1/3) comprendida totalmente dentro de la mitad interna R4"),
    "U7": (["R5"], EquivalenceStatus.GROUPED_VERIFIED, "Extensión radiográfica a la sombra pulpar R5 en 2D")
}


# =====================================================================
# 2. MARTHALER-PITTS DEPTH THRESHOLDS (D0-D4) - RADIOGRÁFICO
# =====================================================================
MARTHALER_TO_UNIVERSAL_RULES: Dict[str, Tuple[List[str], EquivalenceStatus, str, str]] = {
    "D0": (
        ["U0"],
        EquivalenceStatus.EXACT_VERIFIED,
        "Superficie sana sin radiolucidez.",
        "Correspondencia exacta punto a punto con U0."
    ),
    "D1": (
        ["U1", "U2"],
        EquivalenceStatus.GROUPED_VERIFIED,
        "Lesión en esmalte (superficial o profundo) sin sobrepasar LAD.",
        "Abarca esmalte externo (U1) y esmalte interno (U2)."
    ),
    "D2": (
        ["U3"],
        EquivalenceStatus.GROUPED_VERIFIED,
        "Discontinuidad o contacto radiográfico en el límite amelodentinario (LAD).",
        "Interfase de transición tisular U3; en proyección radiográfica no constituye un plano discreto absoluto."
    ),
    "D3": (
        ["U4", "U5", "U6"],
        EquivalenceStatus.GROUPED_VERIFIED,
        "Lesión franca en dentina (en cualquier tercio dentinario).",
        "Abarca dentina externa (U4), dentina media (U5) y dentina interna (U6)."
    ),
    "D4": (
        ["U7"],
        EquivalenceStatus.GROUPED_VERIFIED,
        "Lesión que invade o compromete la sombra de la cámara pulpar.",
        "Proximidad radiográfica U7 sujeta a superposición 2D sin vitalometría clínica directa."
    )
}

UNIVERSAL_TO_MARTHALER_RULES: Dict[str, Tuple[List[str], EquivalenceStatus, str]] = {
    "U0": (["D0"], EquivalenceStatus.EXACT_VERIFIED, "Sano"),
    "U1": (["D1"], EquivalenceStatus.GROUPED_VERIFIED, "Esmalte externo dentro de umbral D1"),
    "U2": (["D1"], EquivalenceStatus.GROUPED_VERIFIED, "Esmalte interno dentro de umbral D1"),
    "U3": (["D2"], EquivalenceStatus.GROUPED_VERIFIED, "LAD umbral D2"),
    "U4": (["D3"], EquivalenceStatus.GROUPED_VERIFIED, "Dentina externa dentro de umbral D3"),
    "U5": (["D3"], EquivalenceStatus.GROUPED_VERIFIED, "Dentina media dentro de umbral D3"),
    "U6": (["D3"], EquivalenceStatus.GROUPED_VERIFIED, "Dentina interna dentro de umbral D3"),
    "U7": (["D4"], EquivalenceStatus.GROUPED_VERIFIED, "Extensión pulpar umbral D4")
}


# =====================================================================
# 3. GRADOS CLÍNICOS OPERATORIOS E/D (STURDEVANT / MOUNT)
# =====================================================================
CLINICAL_ED_TO_UNIVERSAL_RULES: Dict[str, Tuple[List[str], EquivalenceStatus, str, str]] = {
    "SANO": (
        ["U0"],
        EquivalenceStatus.EXACT_VERIFIED,
        "Diente o superficie sana sin requerimiento operatorio.",
        "Correspondencia exacta con U0."
    ),
    "E1": (
        ["U1"],
        EquivalenceStatus.EXACT_VERIFIED,
        "Caries confinada a la capa adamantina externa.",
        "Correspondencia exacta con esmalte externo U1."
    ),
    "E2": (
        ["U2", "U3"],
        EquivalenceStatus.GROUPED_VERIFIED,
        "Caries en esmalte profundo o contacto con LAD.",
        "Abarca esmalte profundo (U2) y unión amelodentinaria (U3)."
    ),
    "D1": (
        ["U4"],
        EquivalenceStatus.EXACT_VERIFIED,
        "Caries en tercio externo de la dentina coronaria.",
        "Correspondencia exacta con dentina externa U4."
    ),
    "D2": (
        ["U5"],
        EquivalenceStatus.EXACT_VERIFIED,
        "Caries en tercio medio de la dentina coronaria.",
        "Correspondencia exacta con dentina media U5."
    ),
    "D3": (
        ["U6", "U7"],
        EquivalenceStatus.GROUPED_VERIFIED,
        "Caries en tercio interno dentinario o proximidad pulpar extrema.",
        "Abarca dentina interna profunda (U6) y extensión pulpar (U7)."
    )
}

UNIVERSAL_TO_CLINICAL_ED_RULES: Dict[str, Tuple[List[str], EquivalenceStatus, str]] = {
    "U0": (["SANO"], EquivalenceStatus.EXACT_VERIFIED, "Tejido íntegro"),
    "U1": (["E1"], EquivalenceStatus.EXACT_VERIFIED, "Esmalte externo"),
    "U2": (["E2"], EquivalenceStatus.GROUPED_VERIFIED, "Esmalte interno comprendido dentro de E2"),
    "U3": (["E2"], EquivalenceStatus.GROUPED_VERIFIED, "Contacto con LAD comprendido dentro de E2"),
    "U4": (["D1"], EquivalenceStatus.EXACT_VERIFIED, "Dentina externa (tercio externo)"),
    "U5": (["D2"], EquivalenceStatus.EXACT_VERIFIED, "Dentina media (tercio medio)"),
    "U6": (["D3"], EquivalenceStatus.GROUPED_VERIFIED, "Dentina profunda comprendida dentro de D3"),
    "U7": (["D3"], EquivalenceStatus.GROUPED_VERIFIED, "Extensión pulpar comprendida dentro de D3 avanzada")
}


# =====================================================================
# 4. ICCMS RADIOGRAPHIC SCORING SYSTEM (0, RA1-RC6) - CORREGIDA
# =====================================================================
ICCMS_TO_UNIVERSAL_RULES: Dict[str, Tuple[List[str], EquivalenceStatus, str, str]] = {
    # Código oficial estándar internacional: '0'
    "0": (
        ["U0"],
        EquivalenceStatus.EXACT_VERIFIED,
        "Código oficial ICCMS 0: Sin radiolucidez visible (sano).",
        "Correspondencia exacta punto a punto con tejido sano U0 (criterio estándar ICCMS/ICDAS)."
    ),
    # Alias sintáctico interno documentado
    "RA0": (
        ["U0"],
        EquivalenceStatus.EXACT_VERIFIED,
        "Alias interno documentado RA0 (equivalente al código oficial ICCMS 0).",
        "Alias de consistencia interna para prefijos homogéneos; el código oficial estándar es '0'."
    ),
    "RA1": (
        ["U1"],
        EquivalenceStatus.EXACT_VERIFIED,
        "Estadio inicial: radiolucidez en mitad externa del esmalte.",
        "Correspondencia exacta punto a punto con U1."
    ),
    "RA2": (
        ["U2", "U3"],
        EquivalenceStatus.GROUPED_VERIFIED,
        "Estadio inicial: radiolucidez en mitad interna del esmalte +/- LAD.",
        "Abarca esmalte interno (U2) y unión esmalte-dentina (U3)."
    ),
    "RA3": (
        ["U4"],
        EquivalenceStatus.EXACT_VERIFIED,
        "Estadio inicial/moderado: radiolucidez en tercio externo dentinario.",
        "Correspondencia anatómica exacta con tercio externo U4 (ICCMS utiliza tercios dentinarios)."
    ),
    "RB4": (
        ["U5"],
        EquivalenceStatus.EXACT_VERIFIED,
        "Estadio moderado: radiolucidez en tercio medio dentinario.",
        "Correspondencia anatómica exacta con tercio medio U5 (ICCMS utiliza tercios dentinarios)."
    ),
    "RC5": (
        ["U6"],
        EquivalenceStatus.GROUPED_VERIFIED,
        "Estadio extenso: radiolucidez en tercio interno dentinario.",
        "En la clasificación integral ICCMS, RC corresponde a un estadio extenso asociado clínicamente con cavitación franca. En radiografía panorámica solo se detecta penetración al tercio interno (U6) sin evaluar cavitación de superficie. Catalogado formalmente como GROUPED_VERIFIED (no EXACT_VERIFIED)."
    ),
    "RC6": (
        ["U7"],
        EquivalenceStatus.GROUPED_VERIFIED,
        "Estadio extenso: radiolucidez en espacio pulpar radiográfico.",
        "Proximidad radiográfica U7 sujeta a superposición bidimensional 2D sin diagnóstico bacteriano pulpar directo."
    )
}

UNIVERSAL_TO_ICCMS_RULES: Dict[str, Tuple[List[str], EquivalenceStatus, str]] = {
    "U0": (["0"], EquivalenceStatus.EXACT_VERIFIED, "Código oficial ICCMS 0 (sin radiolucidez visible, sano; alias RA0)"),
    "U1": (["RA1"], EquivalenceStatus.EXACT_VERIFIED, "Mitad externa esmalte"),
    "U2": (["RA2"], EquivalenceStatus.GROUPED_VERIFIED, "Mitad interna esmalte en RA2"),
    "U3": (["RA2"], EquivalenceStatus.GROUPED_VERIFIED, "LAD comprendido en RA2"),
    "U4": (["RA3"], EquivalenceStatus.EXACT_VERIFIED, "Tercio externo dentina"),
    "U5": (["RB4"], EquivalenceStatus.EXACT_VERIFIED, "Tercio medio dentina"),
    "U6": (["RC5"], EquivalenceStatus.GROUPED_VERIFIED, "Tercio interno dentina en estadio extenso RC5 (sin confirmación de cavitación superficial)"),
    "U7": (["RC6"], EquivalenceStatus.GROUPED_VERIFIED, "Compromiso pulpar radiográfico en RC6 (superposición 2D)")
}


# =====================================================================
# 5. ROBOFLOW UNIVERSE 4 CLASSES (Etiquetas Comunitarias No Verificadas)
# =====================================================================
ROBOFLOW_TO_UNIVERSAL_RULES: Dict[str, Tuple[List[str], EquivalenceStatus, str, str]] = {
    "noncaries": (
        ["U0"],
        EquivalenceStatus.UNVERIFIED_HYPOTHESIS,
        "Etiqueta comunitaria de diente no cariado sin validación histológica.",
        "Hipótesis preliminar comunitaria: NUNCA se cataloga como EXACT_VERIFIED."
    ),
    "caries_superficial": (
        ["U1", "U2", "U3"],
        EquivalenceStatus.UNVERIFIED_HYPOTHESIS,
        "Etiqueta comunitaria sin calibración inter-observador verificada.",
        "Hipótesis preliminar que asocia lesión superficial con esmalte/LAD (U1-U3)."
    ),
    "caries_media": (
        ["U4", "U5"],
        EquivalenceStatus.UNVERIFIED_HYPOTHESIS,
        "Etiqueta comunitaria de dentina externa/media sin ground truth de laboratorio.",
        "Hipótesis preliminar que asocia lesión media con dentina superficial/media (U4-U5)."
    ),
    "caries_profunda": (
        ["U6", "U7"],
        EquivalenceStatus.UNVERIFIED_HYPOTHESIS,
        "Etiqueta comunitaria de dentina interna/pulpar sin validación clínica.",
        "Hipótesis preliminar que asocia lesión profunda con dentina profunda/pulpa (U6-U7)."
    )
}
