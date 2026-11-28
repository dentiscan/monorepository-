"""
inference/intraoral/clinical_filter.py
Filtro de seguridad clínica y bioética para inferencia fotográfica intraoral.
Aplica supresión responsable de predicciones de cáncer, advertencias de fiabilidad en caries
y notas de reconciliación para evitar falsos negativos globales.
"""

from typing import List, Dict, Any, Tuple


CLINICAL_DISCLAIMER_TEXT = (
    "Inferencia preliminar de visión artificial sobre fotografía intraoral para cribado preventivo. "
    "Bajo ninguna circunstancia constituye diagnóstico odontológico formal. No sustituye la evaluación "
    "clínica presencial ni el examen radiográfico de profundidad. La presencia de saliva, sombras o "
    "ángulos complejos puede ocasionar falsos positivos o falsos negativos."
)


class IntraoralClinicalFilter:
    """Aplica políticas de seguridad médica y bioética sobre las predicciones de fotos intraorales."""

    @staticmethod
    def filter_findings(findings: List[Dict[str, Any]],
                        allow_research_mode: bool = False) -> Tuple[List[Dict[str, Any]], int, List[str]]:
        """
        Filtra hallazgos aplicando la política estricta de exclusión de cáncer tisular.
        Retorna:
            (filtered_findings, suppressed_cancer_count, advisories)
        """
        filtered = []
        suppressed_cancer_count = 0
        advisories = []

        for f in findings:
            class_name = f.get("label", "").lower()
            if class_name == "cancer":
                suppressed_cancer_count += 1
                if allow_research_mode:
                    f_copy = dict(f)
                    f_copy["clinical_validity"] = "INVALID_FOR_PATIENT_CARE (Recall insuficiente: 17.88%)"
                    f_copy["safety_flag"] = "RESEARCH_ONLY_STRICTLY_NON_CLINICAL"
                    filtered.append(f_copy)
                    advisories.append("Sospecha tisular experimental registrada solo para investigación.")
                else:
                    advisories.append(
                        "Alerta tisular suprimida por política de bioética. "
                        "El modelo no posee sensibilidad suficiente para evaluar malignidad. "
                        "Requiere evaluación profesional presencial."
                    )
            else:
                filtered.append(f)

        return filtered, suppressed_cancer_count, advisories

    @staticmethod
    def reconcile(classification_top1: str,
                  detected_conditions: List[str]) -> List[str]:
        """
        Reconcilia la clasificación global con detecciones locales para evitar
        que un 'Normal' general oculte lesiones localizadas.
        """
        notes = []
        is_normal = classification_top1.lower() == "normal"
        has_lesions = len(detected_conditions) > 0

        if is_normal and has_lesions:
            unique = ", ".join(sorted(set(detected_conditions)))
            notes.append(
                f"RECONCILIACIÓN PREVENTIVA: El cribado global estimó aspecto general 'Normal', "
                f"pero los detectores focales identificaron alteraciones ({unique}). "
                "La sugerencia global no descarta las lesiones focales detectadas."
            )
        elif is_normal and not has_lesions:
            notes.append(
                "Fotografía sin alteraciones visibles evidentes. Recuerde que las caries "
                "interproximales o tempranas no son visibles en fotografías superficiales."
            )
        else:
            notes.append(
                f"Cribado global concordante con posible presencia de '{classification_top1}'."
            )

        notes.append(CLINICAL_DISCLAIMER_TEXT)
        return notes
