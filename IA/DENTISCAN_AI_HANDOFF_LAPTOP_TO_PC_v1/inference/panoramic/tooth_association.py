"""
tooth_lesion_association_service.py
Servicio determinístico de asociación anatómica entre lesiones cariosas (YOLO11-Caries)
y piezas dentales numeradas bajo norma FDI (YOLO11-Tooth).
"""

from typing import List, Dict, Any, Tuple, Optional
import numpy as np
try:
    from .coordinate_transform import CoordinateTransformService
except ImportError:
    from coordinate_transform import CoordinateTransformService

class ToothLesionAssociationService:
    """
    Servicio determinístico de asociación espacial y clínica.
    Resuelve la asignación anatómica de cada lesión candidata a su pieza dental correspondiente,
    gestionando ambigüedades interproximales, múltiples lesiones por pieza y lesiones huérfanas.
    """

    def __init__(self,
                 min_iol_threshold: float = 0.15,
                 ambiguity_delta: float = 0.12,
                 min_tooth_conf: float = 0.25):
        """
        min_iol_threshold: Intersección mínima sobre el área de la lesión para considerar asociación.
        ambiguity_delta: Diferencia mínima de score para declarar asociación no ambigua.
        min_tooth_conf: Confianza mínima del diente para considerar la asociación válida sin advertencia.
        """
        self.min_iol_threshold = min_iol_threshold
        self.ambiguity_delta = ambiguity_delta
        self.min_tooth_conf = min_tooth_conf

    def associate_lesions_to_teeth(self,
                                   caries_detections: List[Dict[str, Any]],
                                   tooth_detections: List[Dict[str, Any]],
                                   image_shape: Tuple[int, int]) -> Dict[str, Any]:
        """
        Asocia cada detección de caries con la pieza dental FDI más verosímil.

        caries_detections: Lista de dicts:
            {'id': int/str, 'box': (x1, y1, x2, y2), 'conf': float}
        tooth_detections: Lista de dicts:
            {'id': int/str, 'fdi': str, 'box': (x1, y1, x2, y2), 'conf': float}
        image_shape: (alto, ancho) de la panorámica original.

        Retorna:
            {
                'associations': List[Dict], # Una entrada por cada caries
                'tooth_inventory': Dict[str, List[int]], # Mapeo FDI -> IDs de caries
                'summary': Dict[str, int]
            }
        """
        associations = []
        tooth_inventory = {}
        for t in tooth_detections:
            tooth_inventory[t['fdi']] = []

        confirmed_count = 0
        ambiguous_count = 0
        orphan_count = 0

        for c_idx, caries in enumerate(caries_detections):
            c_box = caries['box']
            c_conf = caries.get('conf', 1.0)
            c_id = caries.get('id', f"caries_{c_idx}")
            cx, cy = CoordinateTransformService.compute_box_center(c_box)

            candidates = []

            for t_idx, tooth in enumerate(tooth_detections):
                t_box = tooth['box']
                t_fdi = str(tooth['fdi'])
                t_conf = float(tooth.get('conf', 1.0))

                # 1. Intersección sobre el área de la lesión (IoL)
                iol = CoordinateTransformService.compute_intersection_over_lesion(c_box, t_box)

                # 2. Inclusión del centro de la lesión en la caja del diente
                tx1, ty1, tx2, ty2 = t_box
                center_inside = bool(tx1 <= cx <= tx2 and ty1 <= cy <= ty2)

                # 3. Proximidad euclidiana normalizada al centro del diente
                tcx, tcy = CoordinateTransformService.compute_box_center(t_box)
                t_diag = np.sqrt((tx2 - tx1)**2 + (ty2 - ty1)**2) + 1e-6
                dist_norm = np.sqrt((cx - tcx)**2 + (cy - tcy)**2) / t_diag

                # 4. Cálculo de Score Compuesto Determinístico
                # Ponderación: 60% IoL, 25% inclusión de centroide, 10% proximidad, 5% conf dental
                proximity_score = max(0.0, 1.0 - dist_norm)
                score = (iol * 0.60) + (0.25 if center_inside else 0.0) + (proximity_score * 0.10) + (t_conf * 0.05)

                if iol >= self.min_iol_threshold or center_inside:
                    candidates.append({
                        'tooth_index': t_idx,
                        'tooth_fdi': t_fdi,
                        'tooth_box': t_box,
                        'tooth_conf': t_conf,
                        'iol': iol,
                        'center_inside': center_inside,
                        'dist_norm': dist_norm,
                        'composite_score': score
                    })

            # Ordenar candidatos de mayor a menor score compuesto
            candidates.sort(key=lambda x: x['composite_score'], reverse=True)

            if len(candidates) == 0:
                # Caso: Lesión Huérfana (sin diente asociado)
                assoc = {
                    'caries_id': c_id,
                    'caries_box': c_box,
                    'caries_conf': c_conf,
                    'caries_center': (cx, cy),
                    'associated_fdi': None,
                    'candidate_fdis': [],
                    'association_status': 'ORPHAN_UNASSOCIATED',
                    'association_score': 0.0,
                    'iol': 0.0,
                    'secondary_fdi': None,
                    'requires_odontological_confirmation': True,
                    'severity_anatomically_eligible': False,
                    'severity_classification_enabled': False,
                    'reason': 'EVIDENCIA_ESPACIAL_INSUFICIENTE_SIN_SOLAPAMIENTO_DENTAL',
                    'audit_candidates': []
                }
                orphan_count += 1
            elif len(candidates) == 1:
                # Caso: Asociación Unívoca Directa
                best = candidates[0]
                status = 'CONFIRMED' if best['tooth_conf'] >= self.min_tooth_conf else 'LOW_CONFIDENCE_TOOTH'
                assoc = {
                    'caries_id': c_id,
                    'caries_box': c_box,
                    'caries_conf': c_conf,
                    'caries_center': (cx, cy),
                    'associated_fdi': best['tooth_fdi'],
                    'candidate_fdis': [best['tooth_fdi']],
                    'tooth_box': best['tooth_box'],
                    'tooth_conf': best['tooth_conf'],
                    'association_status': status,
                    'association_score': round(best['composite_score'], 4),
                    'iol': round(best['iol'], 4),
                    'secondary_fdi': None,
                    'requires_odontological_confirmation': (status != 'CONFIRMED'),
                    'severity_anatomically_eligible': bool(status == 'CONFIRMED'),
                    'severity_classification_enabled': False,
                    'reason': 'ASOCIACION_UNIVOCA_DOMINANTE',
                    'audit_candidates': [best]
                }
                tooth_inventory[best['tooth_fdi']].append(c_id)
                confirmed_count += 1
            else:
                # Caso: Múltiples Dientes Candidatos (Análisis de Ambigüedad Vecina / Interproximal)
                best = candidates[0]
                second = candidates[1]
                delta = best['composite_score'] - second['composite_score']

                if delta < self.ambiguity_delta and second['iol'] >= self.min_iol_threshold:
                    # Ambigüedad interproximal confirmada: NO emitir FDI como confirmado
                    status = 'AMBIGUOUS_INTERPROXIMAL'
                    reason = f"CONTACTO_INTERPROXIMAL_COMPARTIDO_ENTRE_FDI_{best['tooth_fdi']}_Y_{second['tooth_fdi']}"
                    ambiguous_count += 1
                    assoc = {
                        'caries_id': c_id,
                        'caries_box': c_box,
                        'caries_conf': c_conf,
                        'caries_center': (cx, cy),
                        'associated_fdi': None, # No forzar un FDI confirmado
                        'candidate_fdis': [best['tooth_fdi'], second['tooth_fdi']],
                        'primary_candidate_fdi': best['tooth_fdi'],
                        'secondary_candidate_fdi': second['tooth_fdi'],
                        'tooth_box': best['tooth_box'],
                        'tooth_conf': best['tooth_conf'],
                        'association_status': status,
                        'association_score': round(best['composite_score'], 4),
                        'iol': round(best['iol'], 4),
                        'secondary_score': round(second['composite_score'], 4),
                        'secondary_iol': round(second['iol'], 4),
                        'requires_odontological_confirmation': True,
                        'severity_anatomically_eligible': False,
                        'severity_classification_enabled': False,
                        'reason': reason,
                        'audit_candidates': candidates[:3]
                    }
                else:
                    status = 'CONFIRMED' if best['tooth_conf'] >= self.min_tooth_conf else 'LOW_CONFIDENCE_TOOTH'
                    reason = 'ASOCIACION_DOMINANTE_SOBRE_VECINO'
                    confirmed_count += 1
                    assoc = {
                        'caries_id': c_id,
                        'caries_box': c_box,
                        'caries_conf': c_conf,
                        'caries_center': (cx, cy),
                        'associated_fdi': best['tooth_fdi'],
                        'candidate_fdis': [best['tooth_fdi']],
                        'tooth_box': best['tooth_box'],
                        'tooth_conf': best['tooth_conf'],
                        'association_status': status,
                        'association_score': round(best['composite_score'], 4),
                        'iol': round(best['iol'], 4),
                        'secondary_fdi': second['tooth_fdi'] if len(candidates) > 1 else None,
                        'secondary_score': round(second['composite_score'], 4) if len(candidates) > 1 else None,
                        'secondary_iol': round(second['iol'], 4) if len(candidates) > 1 else None,
                        'requires_odontological_confirmation': False,
                        'severity_anatomically_eligible': bool(status == 'CONFIRMED'),
                        'severity_classification_enabled': False,
                        'reason': reason,
                        'audit_candidates': candidates[:3]
                    }
                    tooth_inventory[best['tooth_fdi']].append(c_id)

            associations.append(assoc)

        # Detectar piezas dentales con múltiples caries asociadas
        teeth_with_multiple_caries = {
            fdi: c_list for fdi, c_list in tooth_inventory.items() if len(c_list) > 1
        }

        return {
            'associations': associations,
            'tooth_inventory': tooth_inventory,
            'teeth_with_multiple_caries': teeth_with_multiple_caries,
            'summary': {
                'total_caries_detected': len(caries_detections),
                'total_teeth_detected': len(tooth_detections),
                'confirmed_associations': confirmed_count,
                'ambiguous_associations': ambiguous_count,
                'orphan_lesions': orphan_count,
                'teeth_with_multi_caries_count': len(teeth_with_multiple_caries)
            }
        }

