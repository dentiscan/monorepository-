#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
letterbox_transforms.py — Transformación Letterbox Determinista para DentiScan EXP3
Conserva estrictamente la relación de aspecto de radiografías panorámicas y periapicales
mediante redimensionamiento uniforme y relleno simétrico (padding negro).
Aplica transformaciones idénticas y sincrónicas a pares (imagen, máscara).
"""

from typing import Tuple, Union
import numpy as np
from PIL import Image
import torch


def letterbox_image_and_mask(
    image: Image.Image,
    mask: Image.Image,
    target_size: Tuple[int, int] = (640, 640),
    fill_image: int = 0,
    fill_mask: int = 0
) -> Tuple[Image.Image, Image.Image, dict]:
    """
    Aplica redimensionamiento Letterbox manteniendo relación de aspecto:
    1. Calcula escala mínima para encajar dentro de target_size.
    2. Redimensiona imagen con BILINEAR y máscara con NEAREST.
    3. Pega en un lienzo de target_size centrado con padding simétrico.
    
    Retorna:
        (image_letterboxed, mask_letterboxed, transform_metadata)
    """
    orig_w, orig_h = image.size
    target_w, target_h = target_size

    scale = min(target_w / orig_w, target_h / orig_h)
    new_w = int(round(orig_w * scale))
    new_h = int(round(orig_h * scale))

    # Asegurar dimensiones mínimas de 1px
    new_w = max(1, min(new_w, target_w))
    new_h = max(1, min(new_h, target_h))

    # Redimensionamiento sincrónico
    img_resized = image.resize((new_w, new_h), Image.Resampling.BILINEAR)
    mask_resized = mask.resize((new_w, new_h), Image.Resampling.NEAREST)

    # Cálculo de offsets de relleno simétrico
    pad_left = (target_w - new_w) // 2
    pad_top = (target_h - new_h) // 2

    # Lienzos en blanco
    new_img = Image.new(image.mode, (target_w, target_h), fill_image)
    new_mask = Image.new(mask.mode, (target_w, target_h), fill_mask)

    new_img.paste(img_resized, (pad_left, pad_top))
    new_mask.paste(mask_resized, (pad_left, pad_top))

    metadata = {
        "original_size": (orig_w, orig_h),
        "target_size": (target_w, target_h),
        "scale": scale,
        "new_size": (new_w, new_h),
        "pad_offsets": (pad_left, pad_top),
        "aspect_ratio": orig_w / max(1, orig_h)
    }

    return new_img, new_mask, metadata


class LetterboxTransform:
    """Clase callable para usar en DataLoaders de PyTorch."""
    def __init__(self, target_size: int = 640):
        self.target_size = (target_size, target_size)

    def __call__(self, image: Image.Image, mask: Image.Image) -> Tuple[torch.Tensor, torch.Tensor, dict]:
        img_lb, mask_lb, meta = letterbox_image_and_mask(
            image, mask, target_size=self.target_size, fill_image=0, fill_mask=0
        )
        img_arr = np.array(img_lb, dtype=np.float32) / 255.0
        mask_arr = (np.array(mask_lb, dtype=np.float32) > 127).astype(np.float32)

        img_t = torch.from_numpy(img_arr).unsqueeze(0)   # (1, H, W)
        mask_t = torch.from_numpy(mask_arr).unsqueeze(0) # (1, H, W)

        return img_t, mask_t, meta
