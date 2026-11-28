"""
convertidor_bidireccional.py
Motor de Conversión Bidireccional Formal entre Sistemas de Severidad de Caries.
Implementación de la FASE 1 y FASE 2 de la Tesis (Versión 17.3.2 - Corregida y Congelada).

Gobernanza científica y trazabilidad:
1. Todas las traducciones transitan a través de la Escala Universal U0–U7 como espacio mediador canónico.
2. Invariante de Identidad Intra-Sistema: Toda conversión de un sistema hacia sí mismo preserva identidad.
3. Nomenclatura Pitts (R0–R5): R3 incluye U4 y U5. En reversa, U5 retorna ['R3', 'R4'] preservando
   la ambigüedad y la totalidad de códigos compatibles.
4. ICCMS Radiográfico (0, RA1–RC6): Admite el código oficial '0' para sano y conserva 'RA0' como alias.
   RC5 y RC6 se catalogan como GROUPED_VERIFIED al no contener datos de cavitación clínica.
5. Separación de D1–D4: Se distingue entre umbrales radiográficos (marthaler) y de cavitación clínica
   (clinical_cavitation_d1_d4). Este último se degrada a PARTIAL_INFORMATION por ausencia de examen visual.
6. Preservación estricta de intervalos de incertidumbre diagnóstica en sistemas de granularidad disímil.
7. Fail-Closed absoluto: códigos desconocidos o vacíos jamás sufren fallback a U0 (SANO).
"""

from typing import Dict, List, Optional, Union, Any, Tuple
try:
    from .universal_caries_ontology import UniversalCariesLevel
except ImportError:
    from universal_caries_ontology import UniversalCariesLevel
try:
    from .tipos_equivalencia import EquivalenceStatus, ConversionResult
except ImportError:
    from tipos_equivalencia import EquivalenceStatus, ConversionResult
try:
    from . import reglas_mapeo as _rm
except ImportError:
    import reglas_mapeo as _rm

SYSTEM_METADATA = _rm.SYSTEM_METADATA
UNIVERSAL_SYSTEM_NAME = _rm.UNIVERSAL_SYSTEM_NAME
UNIVERSAL_SYSTEM_VERSION = _rm.UNIVERSAL_SYSTEM_VERSION
UNIVERSAL_SYSTEM_CITATION = _rm.UNIVERSAL_SYSTEM_CITATION
PITTS_TO_UNIVERSAL_RULES = _rm.PITTS_TO_UNIVERSAL_RULES
UNIVERSAL_TO_PITTS_RULES = _rm.UNIVERSAL_TO_PITTS_RULES
MARTHALER_TO_UNIVERSAL_RULES = _rm.MARTHALER_TO_UNIVERSAL_RULES
UNIVERSAL_TO_MARTHALER_RULES = _rm.UNIVERSAL_TO_MARTHALER_RULES
CLINICAL_ED_TO_UNIVERSAL_RULES = _rm.CLINICAL_ED_TO_UNIVERSAL_RULES
UNIVERSAL_TO_CLINICAL_ED_RULES = _rm.UNIVERSAL_TO_CLINICAL_ED_RULES
ICCMS_TO_UNIVERSAL_RULES = _rm.ICCMS_TO_UNIVERSAL_RULES
UNIVERSAL_TO_ICCMS_RULES = _rm.UNIVERSAL_TO_ICCMS_RULES
ROBOFLOW_TO_UNIVERSAL_RULES = _rm.ROBOFLOW_TO_UNIVERSAL_RULES
# end of rules import
# clean import

class UniversalBidirectionalConverter:
    """
    Convertidor Bidireccional Formal para Sistemas de Terminología Radiográfica y Clínica.
    """
    
    SYSTEM_ALIASES: Dict[str, str] = {
        # Universal U0-U7
        "universal": "universal",
        "u0-u7": "universal",
        "u1-u7": "universal",
        "tesis": "universal",
        # Pitts R0-R5
        "pitts": "pitts",
        "r0-r5": "pitts",
        "pitts_1988": "pitts",
        "pitts_2004": "pitts",
        # Marthaler-Pitts Depth Thresholds (Radiográfico D0-D4)
        "marthaler": "marthaler",
        "marthaler_radiographic": "marthaler",
        "marthaler_pitts": "marthaler",
        "d0-d4": "marthaler",
        "d0_d4": "marthaler",
        "d1-d4": "marthaler",
        "pitts_fyffe_radiographic": "marthaler",
        # Clinical E/D Operatorio (Sturdevant)
        "clinical": "clinical_ed",
        "clinical_ed": "clinical_ed",
        "grados_ed": "clinical_ed",
        "sturdevant": "clinical_ed",
        "e1-d3": "clinical_ed",
        # ICCMS Radiográfico (0, RA1-RC6)
        "iccms": "iccms_radiographic",
        "iccms_radiographic": "iccms_radiographic",
        "0-rc6": "iccms_radiographic",
        "ra0-rc6": "iccms_radiographic",
        "iccms_2014": "iccms_radiographic",
        # Clinical Cavitation Thresholds D1-D4 (Pitts & Fyffe / Cochrane)
        "clinical_cavitation_d1_d4": "clinical_cavitation_d1_d4",
        "d1_d4_clinical": "clinical_cavitation_d1_d4",
        "pitts_fyffe_clinical": "clinical_cavitation_d1_d4",
        "cochrane_d1_d4": "clinical_cavitation_d1_d4",
        "cavitation_d1_d4": "clinical_cavitation_d1_d4",
        # Roboflow Community
        "roboflow": "roboflow_dataset",
        "roboflow_dataset": "roboflow_dataset",
        "dataset_4class": "roboflow_dataset",
        "dataset": "roboflow_dataset",
        # Visual Cavitation (ICDAS / OMS)
        "icdas": "visual_cavitation",
        "icdas_visual": "visual_cavitation",
        "oms_visual": "visual_cavitation",
        "who_visual": "visual_cavitation",
        "visual_cavitation": "visual_cavitation"
    }

    @classmethod
    def resolve_system_key(cls, system_name: str) -> Optional[str]:
        """Normaliza el identificador del sistema."""
        if not system_name or not isinstance(system_name, str):
            return None
        clean = system_name.strip().lower()
        return cls.SYSTEM_ALIASES.get(clean, None)

    @classmethod
    def get_system_metadata(cls, system_key: str) -> Dict[str, str]:
        """Obtiene la ficha técnica y citas bibliográficas del sistema."""
        return SYSTEM_METADATA.get(system_key, {
            "canonical_name": system_key,
            "version": "UNKNOWN",
            "citation": "No documentado",
            "is_radiographic": False
        })

    # =========================================================================
    # 1. CONVERSIÓN: SISTEMA EXTERNO -> UNIVERSAL U0–U7
    # =========================================================================
    @classmethod
    def convert_external_to_universal(cls, source_system: str, source_code: Any) -> ConversionResult:
        """
        Traduce un código de una nomenclatura odontológica hacia el intervalo mediador U0–U7.
        Aplica fail-closed estricto: ante código desconocido o incompatible, NUNCA devuelve U0.
        """
        sys_key = cls.resolve_system_key(source_system)
        
        # Validación de sistema origen
        if sys_key is None:
            return ConversionResult(
                source_system=str(source_system),
                source_version="UNKNOWN",
                source_code=str(source_code),
                intermediate_universal_interval=[],
                target_system=UNIVERSAL_SYSTEM_NAME,
                target_version=UNIVERSAL_SYSTEM_VERSION,
                target_codes=[],
                status=EquivalenceStatus.UNKNOWN_CLASS,
                bibliographic_evidence="Sistema origen no reconocido en el catálogo oficial de terminologías.",
                clinical_notes_and_restrictions=f"FALLO DE INTEROPERABILIDAD: El sistema '{source_system}' es desconocido.",
                is_exact_correspondence=False,
                is_interval_mapping=False
            )

        meta = cls.get_system_metadata(sys_key)
        
        # Manejo de sistemas visuales de cavitación (ICDAS / OMS)
        if sys_key == "visual_cavitation":
            return ConversionResult(
                source_system=meta["canonical_name"],
                source_version=meta["version"],
                source_code=str(source_code),
                intermediate_universal_interval=[],
                target_system=UNIVERSAL_SYSTEM_NAME,
                target_version=UNIVERSAL_SYSTEM_VERSION,
                target_codes=[],
                status=EquivalenceStatus.PARTIAL_INFORMATION,
                bibliographic_evidence=meta["citation"],
                clinical_notes_and_restrictions=(
                    "INFORMACIÓN INSUFICIENTE: La inspección visual de superficie (ICDAS / OMS) examina cavitación "
                    "e integridad de la superficie coronaria. No es biofísicamente posible deducir la penetración "
                    "radiográfica interna (U1-U7) sin una ortopantomografía o radiografía bite-wing confirmatoria."
                ),
                is_exact_correspondence=False,
                is_interval_mapping=False
            )

        # Manejo de umbrales clínicos de cavitación D1-D4 (Pitts & Fyffe / Cochrane)
        if sys_key == "clinical_cavitation_d1_d4":
            return ConversionResult(
                source_system=meta["canonical_name"],
                source_version=meta["version"],
                source_code=str(source_code),
                intermediate_universal_interval=[],
                target_system=UNIVERSAL_SYSTEM_NAME,
                target_version=UNIVERSAL_SYSTEM_VERSION,
                target_codes=[],
                status=EquivalenceStatus.PARTIAL_INFORMATION,
                bibliographic_evidence=meta["citation"],
                clinical_notes_and_restrictions=(
                    "INFORMACIÓN INSUFICIENTE: Los umbrales clínicos D1–D4 (Pitts & Fyffe 1988 / Cochrane) "
                    "requieren comprobación clínica directa de cavitación macroscópica de superficie. "
                    "La escala radiográfica panorámica (U0–U7) mide profundidad interna de radiolucidez pero no "
                    "evalúa la integridad cavitaria superficial."
                ),
                is_exact_correspondence=False,
                is_interval_mapping=False
            )

        code_clean = str(source_code).strip()
        
        # Seleccionar tabla de reglas
        rule = None
        if sys_key == "pitts":
            rule = PITTS_TO_UNIVERSAL_RULES.get(code_clean.upper())
        elif sys_key == "marthaler":
            rule = MARTHALER_TO_UNIVERSAL_RULES.get(code_clean.upper())
        elif sys_key == "clinical_ed":
            rule = CLINICAL_ED_TO_UNIVERSAL_RULES.get(code_clean.upper())
        elif sys_key == "iccms_radiographic":
            # Soporta '0' (oficial estándar) y 'RA0' (alias interno)
            rule = ICCMS_TO_UNIVERSAL_RULES.get(code_clean.upper())
        elif sys_key == "roboflow_dataset":
            rule = ROBOFLOW_TO_UNIVERSAL_RULES.get(code_clean.lower())
        elif sys_key == "universal":
            # Autocorrección Universal -> Universal
            u_clean = code_clean.upper()
            if u_clean in [lvl.value for lvl in UniversalCariesLevel]:
                return ConversionResult(
                    source_system=UNIVERSAL_SYSTEM_NAME,
                    source_version=UNIVERSAL_SYSTEM_VERSION,
                    source_code=u_clean,
                    intermediate_universal_interval=[u_clean],
                    target_system=UNIVERSAL_SYSTEM_NAME,
                    target_version=UNIVERSAL_SYSTEM_VERSION,
                    target_codes=[u_clean],
                    status=EquivalenceStatus.EXACT_VERIFIED,
                    bibliographic_evidence=UNIVERSAL_SYSTEM_CITATION,
                    clinical_notes_and_restrictions="Identidad exacta en la escala universal.",
                    is_exact_correspondence=True,
                    is_interval_mapping=False
                )

        # Si el código no existe en la nomenclatura: FAIL-CLOSED (NUNCA asignar U0)
        if rule is None:
            return ConversionResult(
                source_system=meta["canonical_name"],
                source_version=meta["version"],
                source_code=code_clean,
                intermediate_universal_interval=[],
                target_system=UNIVERSAL_SYSTEM_NAME,
                target_version=UNIVERSAL_SYSTEM_VERSION,
                target_codes=[],
                status=EquivalenceStatus.UNKNOWN_CLASS,
                bibliographic_evidence=meta["citation"],
                clinical_notes_and_restrictions=(
                    f"FALLO FAIL-CLOSED: El código '{code_clean}' no pertenece a la nomenclatura {meta['canonical_name']}. "
                    "Se rechaza la conversión; queda prohibido asignar U0 (SANO) por defecto."
                ),
                is_exact_correspondence=False,
                is_interval_mapping=False
            )

        u_interval, status, desc, note = rule
        is_exact = (len(u_interval) == 1 and status == EquivalenceStatus.EXACT_VERIFIED)
        is_interval = (len(u_interval) > 1)

        return ConversionResult(
            source_system=meta["canonical_name"],
            source_version=meta["version"],
            source_code=code_clean,
            intermediate_universal_interval=u_interval,
            target_system=UNIVERSAL_SYSTEM_NAME,
            target_version=UNIVERSAL_SYSTEM_VERSION,
            target_codes=u_interval,
            status=status,
            bibliographic_evidence=meta["citation"],
            clinical_notes_and_restrictions=f"{desc} | {note}",
            is_exact_correspondence=is_exact,
            is_interval_mapping=is_interval
        )

    # =========================================================================
    # 2. CONVERSIÓN: UNIVERSAL U0–U7 -> SISTEMA EXTERNO
    # =========================================================================
    @classmethod
    def convert_universal_to_external(cls,
                                      universal_input: Union[str, List[str], UniversalCariesLevel],
                                      target_system: str) -> ConversionResult:
        """
        Traduce un nivel o intervalo de niveles U0–U7 hacia una nomenclatura destino.
        Preserva conjuntos de códigos cuando el intervalo abarca múltiples categorías o ambigüedad.
        """
        sys_key = cls.resolve_system_key(target_system)
        
        # Normalizar entrada universal a lista de códigos U
        if isinstance(universal_input, UniversalCariesLevel):
            u_levels = [universal_input.value]
        elif isinstance(universal_input, str):
            u_levels = [universal_input.strip().upper()]
        elif isinstance(universal_input, (list, tuple, set)):
            u_levels = sorted(list(set(str(u).strip().upper() for u in universal_input)))
        else:
            u_levels = []

        # Validar que todos los niveles existan en U0-U7
        valid_u = set(lvl.value for lvl in UniversalCariesLevel)
        invalid_u = [u for u in u_levels if u not in valid_u]
        if not u_levels or invalid_u:
            return ConversionResult(
                source_system=UNIVERSAL_SYSTEM_NAME,
                source_version=UNIVERSAL_SYSTEM_VERSION,
                source_code=str(universal_input),
                intermediate_universal_interval=[],
                target_system=target_system,
                target_version="UNKNOWN",
                target_codes=[],
                status=EquivalenceStatus.UNKNOWN_CLASS,
                bibliographic_evidence=UNIVERSAL_SYSTEM_CITATION,
                clinical_notes_and_restrictions=f"Niveles universales inválidos: {invalid_u}. Deben pertenecer a U0-U7.",
                is_exact_correspondence=False,
                is_interval_mapping=False
            )

        # Validación de sistema destino
        if sys_key is None:
            return ConversionResult(
                source_system=UNIVERSAL_SYSTEM_NAME,
                source_version=UNIVERSAL_SYSTEM_VERSION,
                source_code=str(universal_input),
                intermediate_universal_interval=u_levels,
                target_system=target_system,
                target_version="UNKNOWN",
                target_codes=[],
                status=EquivalenceStatus.UNKNOWN_CLASS,
                bibliographic_evidence="Sistema destino no documentado en catálogo oficial.",
                clinical_notes_and_restrictions=f"Sistema destino '{target_system}' no reconocido.",
                is_exact_correspondence=False,
                is_interval_mapping=False
            )

        meta = cls.get_system_metadata(sys_key)

        # Incompatibilidad con sistemas visuales
        if sys_key == "visual_cavitation":
            return ConversionResult(
                source_system=UNIVERSAL_SYSTEM_NAME,
                source_version=UNIVERSAL_SYSTEM_VERSION,
                source_code=str(universal_input),
                intermediate_universal_interval=u_levels,
                target_system=meta["canonical_name"],
                target_version=meta["version"],
                target_codes=[],
                status=EquivalenceStatus.INCOMPATIBLE_SYSTEMS,
                bibliographic_evidence=meta["citation"],
                clinical_notes_and_restrictions=(
                    "SISTEMAS INCOMPATIBLES: No es posible deducir estado de cavitación o integridad superficial "
                    "(ICDAS visual) a partir exclusivamente de la penetración radiográfica tisular (U1-U7)."
                ),
                is_exact_correspondence=False,
                is_interval_mapping=False
            )

        # Manejo de umbrales clínicos de cavitación D1-D4
        if sys_key == "clinical_cavitation_d1_d4":
            return ConversionResult(
                source_system=UNIVERSAL_SYSTEM_NAME,
                source_version=UNIVERSAL_SYSTEM_VERSION,
                source_code=str(universal_input),
                intermediate_universal_interval=u_levels,
                target_system=meta["canonical_name"],
                target_version=meta["version"],
                target_codes=[],
                status=EquivalenceStatus.PARTIAL_INFORMATION,
                bibliographic_evidence=meta["citation"],
                clinical_notes_and_restrictions=(
                    "INFORMACIÓN INSUFICIENTE: La escala de cavitación clínica D1–D4 (Pitts & Fyffe / Cochrane) "
                    "requiere determinar visual o táctilmente si existe rotura o cavidad franca en la superficie adamantina. "
                    "Una radiografía panorámica (U0–U7) no evalúa la integridad superficial y no puede "
                    "asignar un umbral de cavitación sin un examen clínico intraoral directo."
                ),
                is_exact_correspondence=False,
                is_interval_mapping=False
            )

        if sys_key == "universal":
            return ConversionResult(
                source_system=UNIVERSAL_SYSTEM_NAME,
                source_version=UNIVERSAL_SYSTEM_VERSION,
                source_code=", ".join(u_levels),
                intermediate_universal_interval=u_levels,
                target_system=UNIVERSAL_SYSTEM_NAME,
                target_version=UNIVERSAL_SYSTEM_VERSION,
                target_codes=u_levels,
                status=EquivalenceStatus.EXACT_VERIFIED,
                bibliographic_evidence=UNIVERSAL_SYSTEM_CITATION,
                clinical_notes_and_restrictions="Identidad en escala universal.",
                is_exact_correspondence=(len(u_levels) == 1),
                is_interval_mapping=(len(u_levels) > 1)
            )

        # Mapear cada nivel U a su código en el sistema destino
        target_rule_map = None
        if sys_key == "pitts":
            target_rule_map = UNIVERSAL_TO_PITTS_RULES
        elif sys_key == "marthaler":
            target_rule_map = UNIVERSAL_TO_MARTHALER_RULES
        elif sys_key == "clinical_ed":
            target_rule_map = UNIVERSAL_TO_CLINICAL_ED_RULES
        elif sys_key == "iccms_radiographic":
            target_rule_map = UNIVERSAL_TO_ICCMS_RULES
        elif sys_key == "roboflow_dataset":
            # Para roboflow, buscar qué clase contiene a cada U
            target_codes_set = set()
            for u in u_levels:
                for rf_code, (r_interval, _, _, _) in ROBOFLOW_TO_UNIVERSAL_RULES.items():
                    if u in r_interval:
                        target_codes_set.add(rf_code)
            
            sorted_targets = sorted(list(target_codes_set))
            return ConversionResult(
                source_system=UNIVERSAL_SYSTEM_NAME,
                source_version=UNIVERSAL_SYSTEM_VERSION,
                source_code=", ".join(u_levels),
                intermediate_universal_interval=u_levels,
                target_system=meta["canonical_name"],
                target_version=meta["version"],
                target_codes=sorted_targets,
                status=EquivalenceStatus.UNVERIFIED_HYPOTHESIS,
                bibliographic_evidence=meta["citation"],
                clinical_notes_and_restrictions=(
                    "HIPÓTESIS NO VERIFICADA: Correspondencia con clases comunitarias de Roboflow "
                    "sin protocolo de validación histológica o radiológica certificada."
                ),
                is_exact_correspondence=False,
                is_interval_mapping=True
            )

        target_codes_set = set()
        statuses: List[EquivalenceStatus] = []
        descriptions = []

        for u in u_levels:
            if u in target_rule_map:
                t_codes, stat, desc = target_rule_map[u]
                if isinstance(t_codes, (list, tuple, set)):
                    for tc in t_codes:
                        target_codes_set.add(tc)
                else:
                    target_codes_set.add(t_codes)
                statuses.append(stat)
                descriptions.append(f"{u}->{t_codes} ({desc})")

        sorted_targets = sorted(list(target_codes_set))
        
        # Determinar estado combinado de validación
        if any(s == EquivalenceStatus.UNVERIFIED_HYPOTHESIS for s in statuses):
            final_status = EquivalenceStatus.UNVERIFIED_HYPOTHESIS
        elif len(u_levels) == 1 and len(sorted_targets) == 1 and statuses[0] == EquivalenceStatus.EXACT_VERIFIED:
            final_status = EquivalenceStatus.EXACT_VERIFIED
        else:
            final_status = EquivalenceStatus.GROUPED_VERIFIED

        is_exact = (len(u_levels) == 1 and len(sorted_targets) == 1 and final_status == EquivalenceStatus.EXACT_VERIFIED)
        is_interval = (len(u_levels) > 1 or len(sorted_targets) > 1)

        return ConversionResult(
            source_system=UNIVERSAL_SYSTEM_NAME,
            source_version=UNIVERSAL_SYSTEM_VERSION,
            source_code=", ".join(u_levels),
            intermediate_universal_interval=u_levels,
            target_system=meta["canonical_name"],
            target_version=meta["version"],
            target_codes=sorted_targets,
            status=final_status,
            bibliographic_evidence=meta["citation"],
            clinical_notes_and_restrictions=" | ".join(descriptions),
            is_exact_correspondence=is_exact,
            is_interval_mapping=is_interval
        )

    # =========================================================================
    # 3. CONVERSIÓN DIRECTA ENTRE SISTEMAS EXTERNOS (PIVOT UNIVERSAL U0–U7)
    # =========================================================================
    @classmethod
    def convert_between_systems(cls,
                                source_system: str,
                                source_code: str,
                                target_system: str) -> ConversionResult:
        """
        Traduce directamente entre dos nomenclaturas cualesquiera mediante el mediador Universal U0–U7.
        Preserva intervalos anatómicos y propaga la evidencia bibliográfica y estados de validación.
        Garantiza la invariante de identidad intra-sistema (A -> A retorna el mismo código exactamente).
        """
        src_key = cls.resolve_system_key(source_system)
        tgt_key = cls.resolve_system_key(target_system)

        # Invariante 1: Identidad intra-sistema (A -> A)
        if src_key is not None and src_key == tgt_key:
            res_to_u = cls.convert_external_to_universal(source_system, source_code)
            if res_to_u.status in [EquivalenceStatus.UNKNOWN_CLASS,
                                   EquivalenceStatus.INCOMPATIBLE_SYSTEMS,
                                   EquivalenceStatus.PARTIAL_INFORMATION]:
                return res_to_u
            return ConversionResult(
                source_system=res_to_u.source_system,
                source_version=res_to_u.source_version,
                source_code=res_to_u.source_code,
                intermediate_universal_interval=res_to_u.intermediate_universal_interval,
                target_system=res_to_u.source_system,
                target_version=res_to_u.source_version,
                target_codes=[res_to_u.source_code],
                status=EquivalenceStatus.EXACT_VERIFIED,
                bibliographic_evidence=res_to_u.bibliographic_evidence,
                clinical_notes_and_restrictions=f"Preservación estricta de identidad intra-sistema ({res_to_u.source_code} -> {res_to_u.source_code}).",
                is_exact_correspondence=True,
                is_interval_mapping=False
            )

        # Paso A: Origen -> Universal
        res_to_u = cls.convert_external_to_universal(source_system, source_code)
        
        # Si el origen fue rechazado o es incompatible, abortar de inmediato
        if res_to_u.status in [EquivalenceStatus.UNKNOWN_CLASS,
                               EquivalenceStatus.INCOMPATIBLE_SYSTEMS,
                               EquivalenceStatus.PARTIAL_INFORMATION]:
            return ConversionResult(
                source_system=res_to_u.source_system,
                source_version=res_to_u.source_version,
                source_code=res_to_u.source_code,
                intermediate_universal_interval=[],
                target_system=target_system,
                target_version="UNKNOWN",
                target_codes=[],
                status=res_to_u.status,
                bibliographic_evidence=res_to_u.bibliographic_evidence,
                clinical_notes_and_restrictions=res_to_u.clinical_notes_and_restrictions,
                is_exact_correspondence=False,
                is_interval_mapping=False
            )

        # Paso B: Universal -> Destino
        res_from_u = cls.convert_universal_to_external(
            res_to_u.intermediate_universal_interval,
            target_system
        )

        # Evaluar degradación combinada de estado
        if res_from_u.status in [EquivalenceStatus.UNKNOWN_CLASS,
                                 EquivalenceStatus.INCOMPATIBLE_SYSTEMS,
                                 EquivalenceStatus.PARTIAL_INFORMATION]:
            combined_status = res_from_u.status
        elif res_to_u.status == EquivalenceStatus.UNVERIFIED_HYPOTHESIS or res_from_u.status == EquivalenceStatus.UNVERIFIED_HYPOTHESIS:
            combined_status = EquivalenceStatus.UNVERIFIED_HYPOTHESIS
        elif res_to_u.status == EquivalenceStatus.EXACT_VERIFIED and res_from_u.status == EquivalenceStatus.EXACT_VERIFIED:
            combined_status = EquivalenceStatus.EXACT_VERIFIED
        else:
            combined_status = EquivalenceStatus.GROUPED_VERIFIED

        is_exact = (combined_status == EquivalenceStatus.EXACT_VERIFIED and len(res_from_u.target_codes) == 1)
        is_interval = (len(res_to_u.intermediate_universal_interval) > 1 or len(res_from_u.target_codes) > 1)

        combined_notes = (
            f"Mediación vía Universal U0-U7: [{', '.join(res_to_u.intermediate_universal_interval)}]. "
            f"Origen: {res_to_u.clinical_notes_and_restrictions} | "
            f"Destino: {res_from_u.clinical_notes_and_restrictions}"
        )

        return ConversionResult(
            source_system=res_to_u.source_system,
            source_version=res_to_u.source_version,
            source_code=str(source_code),
            intermediate_universal_interval=res_to_u.intermediate_universal_interval,
            target_system=res_from_u.target_system,
            target_version=res_from_u.target_version,
            target_codes=res_from_u.target_codes,
            status=combined_status,
            bibliographic_evidence=f"Mediador U0-U7. Fuentes: {res_to_u.bibliographic_evidence} <=> {res_from_u.bibliographic_evidence}",
            clinical_notes_and_restrictions=combined_notes,
            is_exact_correspondence=is_exact,
            is_interval_mapping=is_interval
        )
