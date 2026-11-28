"""
inference/shared/geometry.py
Utilidades geométricas y de transformación de coordenadas espaciales compartidas
entre los pipelines de radiografías panorámicas y fotografías intraorales.
Garantiza coherencia para la visualización en la aplicación móvil Flutter.
"""

from typing import Tuple, List, Dict, Any, Union
import numpy as np
import cv2


def compute_iou(box_a: Union[List[float], Tuple[float, ...]],
                box_b: Union[List[float], Tuple[float, ...]]) -> float:
    """
    Calcula la intersección sobre unión (IoU) exacta entre dos cajas [x1, y1, x2, y2].
    """
    xa = max(box_a[0], box_b[0])
    ya = max(box_a[1], box_b[1])
    xb = min(box_a[2], box_b[2])
    yb = min(box_a[3], box_b[3])
    
    inter_w = max(0.0, xb - xa)
    inter_h = max(0.0, yb - ya)
    inter_area = inter_w * inter_h
    
    area_a = max(0.0, box_a[2] - box_a[0]) * max(0.0, box_a[3] - box_a[1])
    area_b = max(0.0, box_b[2] - box_b[0]) * max(0.0, box_b[3] - box_b[1])
    denom = float(area_a + area_b - inter_area)
    
    return inter_area / denom if denom > 0.0 else 0.0


def clamp_box(box: Tuple[float, float, float, float],
              img_shape: Tuple[int, int]) -> Tuple[int, int, int, int]:
    """
    Acota una caja delimitadora [xmin, ymin, xmax, ymax] a los límites de la imagen (alto, ancho).
    """
    h, w = img_shape[:2]
    xmin, ymin, xmax, ymax = box
    xmin = max(0, min(int(round(xmin)), w - 1))
    ymin = max(0, min(int(round(ymin)), h - 1))
    xmax = max(xmin + 1, min(int(round(xmax)), w))
    ymax = max(ymin + 1, min(int(round(ymax)), h))
    return (xmin, ymin, xmax, ymax)


def normalize_box(box: Tuple[float, float, float, float],
                  img_width: int,
                  img_height: int) -> Dict[str, float]:
    """
    Convierte coordenadas de píxeles a valores normalizados [0.0, 1.0] para Flutter Canvas.
    """
    x1, y1, x2, y2 = box
    return {
        "x1_norm": max(0.0, min(1.0, float(x1) / max(1, img_width))),
        "y1_norm": max(0.0, min(1.0, float(y1) / max(1, img_height))),
        "x2_norm": max(0.0, min(1.0, float(x2) / max(1, img_width))),
        "y2_norm": max(0.0, min(1.0, float(y2) / max(1, img_height))),
        "width_norm": max(0.0, min(1.0, float(x2 - x1) / max(1, img_width))),
        "height_norm": max(0.0, min(1.0, float(y2 - y1) / max(1, img_height)))
    }


def denormalize_box(norm_dict: Dict[str, float],
                     img_width: int,
                     img_height: int) -> Tuple[int, int, int, int]:
    """
    Convierte un diccionario normalizado de Flutter de vuelta a píxeles enteros.
    """
    x1 = int(round(norm_dict["x1_norm"] * img_width))
    y1 = int(round(norm_dict["y1_norm"] * img_height))
    x2 = int(round(norm_dict["x2_norm"] * img_width))
    y2 = int(round(norm_dict["y2_norm"] * img_height))
    return (x1, y1, x2, y2)


def mask_to_polygons(binary_mask: np.ndarray,
                      min_area: float = 10.0,
                      simplify_epsilon: float = 1.0) -> List[List[List[int]]]:
    """
    Extrae polígonos vectoriales desde una máscara binaria 2D para transmisión ligera a Flutter.
    Retorna una lista de polígonos: [[ [x, y], [x, y], ... ], ...].
    """
    mask_u8 = (binary_mask.astype(np.uint8) > 0).astype(np.uint8) * 255
    contours, _ = cv2.findContours(mask_u8, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    
    polygons: List[List[List[int]]] = []
    for cnt in contours:
        if cv2.contourArea(cnt) < min_area:
            continue
        if simplify_epsilon > 0.0:
            cnt = cv2.approxPolyDP(cnt, simplify_epsilon, True)
        pts = cnt.reshape(-1, 2).tolist()
        if len(pts) >= 3:
            polygons.append(pts)
    return polygons


def polygons_to_normalized(polygons: List[List[List[int]]],
                           img_width: int,
                           img_height: int) -> List[List[List[float]]]:
    """
    Normaliza los vértices de polígonos a [0.0, 1.0] para renderizado independiente de escala en Flutter.
    """
    norm_polys = []
    w = float(max(1, img_width))
    h = float(max(1, img_height))
    for poly in polygons:
        norm_poly = [[round(pt[0] / w, 4), round(pt[1] / h, 4)] for pt in poly]
        norm_polys.append(norm_poly)
    return norm_polys
