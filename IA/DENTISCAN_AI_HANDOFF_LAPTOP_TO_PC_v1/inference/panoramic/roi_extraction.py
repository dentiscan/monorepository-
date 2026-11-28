"""
roi_extraction_service.py
Servicio de extracción de ROI anatómica dental y focal de caries con trazabilidad espacial (Tarea 13).
"""

from typing import Tuple, Dict, Any, Optional
import numpy as np
import cv2
try:
    from .coordinate_transform import CoordinateTransformService
except ImportError:
    from coordinate_transform import CoordinateTransformService

class RoiExtractionService:
    """
    Servicio responsable de la extracción geométrica y fotométrica de:
    1. ROI del Diente Completo (contexto anatómico macro con padding moderado).
    2. ROI Focal de Caries (parche centrado en la lesión con contexto compatible para U-Net).
    """

    def __init__(self,
                 tooth_padding_ratio: float = 0.08,
                 caries_context_expansion: float = 1.6,
                 min_focal_size: int = 64,
                 unet_input_size: int = 256):
        self.tooth_padding_ratio = tooth_padding_ratio
        self.caries_context_expansion = caries_context_expansion
        self.min_focal_size = min_focal_size
        self.unet_input_size = unet_input_size

    def extract_full_tooth_roi(self,
                               panorama_image: np.ndarray,
                               tooth_box_global: Tuple[float, float, float, float],
                               fdi_code: str,
                               confidence: float = 1.0) -> Dict[str, Any]:
        """
        Extrae el recorte del diente completo con padding moderado.
        """
        img_h, img_w = panorama_image.shape[:2]
        tx1, ty1, tx2, ty2 = tooth_box_global
        tw = tx2 - tx1
        th = ty2 - ty1

        # Padding moderado (8% horizontal y vertical)
        pad_x = tw * self.tooth_padding_ratio
        pad_y = th * self.tooth_padding_ratio

        px1 = max(0, int(round(tx1 - pad_x)))
        py1 = max(0, int(round(ty1 - pad_y)))
        px2 = min(img_w, int(round(tx2 + pad_x)))
        py2 = min(img_h, int(round(ty2 + pad_y)))

        tooth_crop = panorama_image[py1:py2, px1:px2].copy()

        # Coordenadas de la caja del diente en su propio espacio local
        tooth_box_local = (tx1 - px1, ty1 - py1, tx2 - px1, ty2 - py1)

        return {
            'fdi': str(fdi_code),
            'confidence': float(confidence),
            'crop_image': tooth_crop,
            'padded_box_global': (px1, py1, px2, py2),
            'raw_box_global': (float(tx1), float(ty1), float(tx2), float(ty2)),
            'tooth_box_local': tooth_box_local,
            'origin_global': (px1, py1),
            'dimensions': (py2 - py1, px2 - px1) # (alto, ancho)
        }

    def extract_focal_caries_roi(self,
                                 panorama_image: np.ndarray,
                                 caries_box_global: Tuple[float, float, float, float],
                                 tooth_roi: Optional[Dict[str, Any]] = None,
                                 caries_id: str = "caries_0",
                                 caries_conf: float = 1.0) -> Dict[str, Any]:
        """
        Extrae el recorte focal centrado en la lesión de caries con contexto compatible
        con el entrenamiento de Attention U-Net (ocupación ~35% y resolución 256x256).
        """
        img_h, img_w = panorama_image.shape[:2]
        cx1, cy1, cx2, cy2 = caries_box_global
        cw = cx2 - cx1
        ch = cy2 - cy1
        ccx = (cx1 + cx2) / 2.0
        ccy = (cy1 + cy2) / 2.0

        # Tamaño focal cuadrático expandido para proporcionar contexto dental perilesional
        focal_side = max(self.min_focal_size, max(cw, ch) * self.caries_context_expansion)
        half_side = focal_side / 2.0

        fx1 = max(0, int(round(ccx - half_side)))
        fy1 = max(0, int(round(ccy - half_side)))
        fx2 = min(img_w, int(round(ccx + half_side)))
        fy2 = min(img_h, int(round(ccy + half_side)))

        # Asegurar dimensiones mínimas positivas
        if fx2 <= fx1: fx2 = min(img_w, fx1 + 1)
        if fy2 <= fy1: fy2 = min(img_h, fy1 + 1)

        focal_crop_raw = panorama_image[fy1:fy2, fx1:fx2].copy()
        raw_h, raw_w = focal_crop_raw.shape[:2]

        # Redimensionar al tamaño canónico de U-Net (256x256)
        focal_crop_256 = cv2.resize(focal_crop_raw,
                                    (self.unet_input_size, self.unet_input_size),
                                    interpolation=cv2.INTER_LINEAR)

        # Coordenadas de la caries en el espacio local focal crudo
        caries_box_focal_raw = (cx1 - fx1, cy1 - fy1, cx2 - fx1, cy2 - fy1)

        # Factor de escala aplicado al redimensionar a 256
        scale_x = self.unet_input_size / float(raw_w)
        scale_y = self.unet_input_size / float(raw_h)

        caries_box_focal_256 = (
            caries_box_focal_raw[0] * scale_x,
            caries_box_focal_raw[1] * scale_y,
            caries_box_focal_raw[2] * scale_x,
            caries_box_focal_raw[3] * scale_y
        )

        # Coordenadas locales dentro del diente asociado (si está disponible)
        caries_box_tooth_local = None
        if tooth_roi is not None:
            tx_orig, ty_orig = tooth_roi['origin_global']
            caries_box_tooth_local = (
                cx1 - tx_orig, cy1 - ty_orig,
                cx2 - tx_orig, cy2 - ty_orig
            )

        return {
            'caries_id': caries_id,
            'caries_conf': float(caries_conf),
            'focal_box_global': (fx1, fy1, fx2, fy2),
            'caries_box_global': (float(cx1), float(cy1), float(cx2), float(cy2)),
            'raw_focal_crop': focal_crop_raw,
            'raw_dimensions': (raw_h, raw_w),
            'model_input_256': focal_crop_256,
            'scale_factors': (scale_x, scale_y),
            'caries_box_focal_raw': caries_box_focal_raw,
            'caries_box_focal_256': caries_box_focal_256,
            'caries_box_tooth_local': caries_box_tooth_local,
            'associated_fdi': tooth_roi['fdi'] if tooth_roi else None
        }

