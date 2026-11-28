"""
coordinate_transform_service.py
Servicio determinístico de transformación de coordenadas y reproyección espacial de máscaras
para el pipeline de cascada radiográfica (Tarea 13).
"""

from typing import Tuple, List, Dict, Any, Optional
import numpy as np
import cv2

class CoordinateTransformService:
    """
    Servicio responsable de la consistencia geométrica bidireccional entre:
    1. Espacio global de la ortopantomografía (radiografía panorámica original).
    2. Espacio local del recorte del diente completo (ROI Dental).
    3. Espacio local del recorte focal de la lesión (ROI Focal).
    4. Espacio canónico del modelo de segmentación (256x256 píxeles).
    """

    @staticmethod
    def clamp_box(box: Tuple[float, float, float, float], img_shape: Tuple[int, int]) -> Tuple[int, int, int, int]:
        """
        Ajusta y acota una caja delimitadora [xmin, ymin, xmax, ymax] a los límites de la imagen.
        img_shape: (alto, ancho)
        """
        h, w = img_shape[:2]
        xmin, ymin, xmax, ymax = box
        xmin = max(0, min(int(round(xmin)), w - 1))
        ymin = max(0, min(int(round(ymin)), h - 1))
        xmax = max(xmin + 1, min(int(round(xmax)), w))
        ymax = max(ymin + 1, min(int(round(ymax)), h))
        return (xmin, ymin, xmax, ymax)

    @staticmethod
    def global_to_local_box(box_global: Tuple[float, float, float, float],
                             crop_origin: Tuple[int, int]) -> Tuple[float, float, float, float]:
        """
        Transforma una caja en coordenadas de imagen panorámica a coordenadas locales de un recorte.
        crop_origin: (crop_xmin, crop_ymin)
        """
        ox, oy = crop_origin
        gx1, gy1, gx2, gy2 = box_global
        return (gx1 - ox, gy1 - oy, gx2 - ox, gy2 - oy)

    @staticmethod
    def local_to_global_box(box_local: Tuple[float, float, float, float],
                             crop_origin: Tuple[int, int]) -> Tuple[float, float, float, float]:
        """
        Transforma una caja en coordenadas locales de un recorte a coordenadas globales de la panorámica.
        crop_origin: (crop_xmin, crop_ymin)
        """
        ox, oy = crop_origin
        lx1, ly1, lx2, ly2 = box_local
        return (lx1 + ox, ly1 + oy, lx2 + ox, ly2 + oy)

    @staticmethod
    def reproject_mask_to_original_roi(mask_256: np.ndarray,
                                        target_shape: Tuple[int, int],
                                        threshold: float = 0.5) -> np.ndarray:
        """
        Escala la máscara predicha de [256, 256] a las dimensiones exactas (alto, ancho)
        de la ROI focal original utilizando interpolación NEAREST para preservar bordes discretos.
        """
        target_h, target_w = target_shape[:2]
        if target_h <= 0 or target_w <= 0:
            raise ValueError(f"Dimensiones de destino inválidas: {target_shape}")

        if mask_256.shape != (256, 256):
            raise ValueError(f"La máscara de entrada debe ser 256x256, recibido: {mask_256.shape}")

        # Si mask_256 es continua (probabilidades), binarizar o interpolar probabilidades
        if mask_256.dtype in [np.float32, np.float64]:
            bin_mask = (mask_256 > threshold).astype(np.uint8)
        else:
            bin_mask = (mask_256 > 0).astype(np.uint8)

        reprojected = cv2.resize(bin_mask, (target_w, target_h), interpolation=cv2.INTER_NEAREST)
        return reprojected

    @staticmethod
    def embed_mask_into_canvas(mask_local: np.ndarray,
                               crop_box: Tuple[int, int, int, int],
                               canvas_shape: Tuple[int, int]) -> np.ndarray:
        """
        Inserta una máscara binaria local dentro de un lienzo de mayor tamaño (ej. panorámica completa).
        crop_box: (xmin, ymin, xmax, ymax) en coordenadas del lienzo.
        canvas_shape: (alto_lienzo, ancho_lienzo)
        """
        canvas_h, canvas_w = canvas_shape[:2]
        canvas = np.zeros((canvas_h, canvas_w), dtype=np.uint8)

        xmin, ymin, xmax, ymax = crop_box
        box_w = xmax - xmin
        box_h = ymax - ymin

        # Asegurar coincidencia de tamaño
        if mask_local.shape[0] != box_h or mask_local.shape[1] != box_w:
            mask_resized = cv2.resize(mask_local, (box_w, box_h), interpolation=cv2.INTER_NEAREST)
        else:
            mask_resized = mask_local

        canvas[ymin:ymax, xmin:xmax] = mask_resized
        return canvas

    @staticmethod
    def compute_box_center(box: Tuple[float, float, float, float]) -> Tuple[float, float]:
        """Calcula el centro geométrico (cx, cy) de una bounding box."""
        x1, y1, x2, y2 = box
        return ((x1 + x2) / 2.0, (y1 + y2) / 2.0)

    @staticmethod
    def compute_intersection_area(boxA: Tuple[float, float, float, float],
                                   boxB: Tuple[float, float, float, float]) -> float:
        """Calcula el área de intersección exacta entre dos cajas rectangulares."""
        xA = max(boxA[0], boxB[0])
        yA = max(boxA[1], boxB[1])
        xB = min(boxA[2], boxB[2])
        yB = min(boxA[3], boxB[3])

        inter_w = max(0.0, xB - xA)
        inter_h = max(0.0, yB - yA)
        return inter_w * inter_h

    @staticmethod
    def compute_box_area(box: Tuple[float, float, float, float]) -> float:
        """Calcula el área de una bounding box."""
        w = max(0.0, box[2] - box[0])
        h = max(0.0, box[3] - box[1])
        return w * h

    @staticmethod
    def compute_iou(boxA: Tuple[float, float, float, float],
                    boxB: Tuple[float, float, float, float]) -> float:
        """Calcula Intersection over Union (IoU) entre dos cajas."""
        inter = CoordinateTransformService.compute_intersection_area(boxA, boxB)
        areaA = CoordinateTransformService.compute_box_area(boxA)
        areaB = CoordinateTransformService.compute_box_area(boxB)
        union = areaA + areaB - inter
        if union <= 0.0:
            return 0.0
        return inter / union

    @staticmethod
    def compute_intersection_over_lesion(caries_box: Tuple[float, float, float, float],
                                          tooth_box: Tuple[float, float, float, float]) -> float:
        """
        Calcula Intersection over Lesion Area (IoL):
        Proporción del área de la caries contenida dentro de la caja dental.
        """
        inter = CoordinateTransformService.compute_intersection_area(caries_box, tooth_box)
        caries_area = CoordinateTransformService.compute_box_area(caries_box)
        if caries_area <= 0.0:
            return 0.0
        return inter / caries_area

