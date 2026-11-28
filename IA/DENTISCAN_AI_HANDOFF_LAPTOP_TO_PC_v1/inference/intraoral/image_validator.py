"""
inference/intraoral/image_validator.py
Validador robusto de imágenes para fotografías intraorales tomadas por pacientes o personal de salud.
Implementa aislamiento estricto de modalidad, prevención de ataques DoS/decompression bomb,
detección de monocromía y triaje de calidad diagnóstica.
"""

import io
import hashlib
from typing import Tuple, Dict, Any, Union
from pathlib import Path
from PIL import Image, ImageOps
import numpy as np

# Constantes de validación
MAX_IMAGE_SIZE_BYTES = 15 * 1024 * 1024   # 15 MB
MIN_IMAGE_DIM = 32                        # 32 píxeles mínimo
MIN_DIAGNOSTIC_DIM = 300                  # 300 píxeles para calidad diagnóstica
MIN_DIAGNOSTIC_PIXELS = 150_000           # 150,000 píxeles
TARGET_MAX_IMAGE_DIM = 2048               # 2048 px reescalado Lanczos
MAX_RAW_IMAGE_PIXELS = 35_000_000         # 35 MP límite anti-bomba de descompresión
ALLOWED_FORMATS = {"JPEG", "PNG", "WEBP"}
FORBIDDEN_MODALITIES = {"panoramic_radiograph", "periapical_radiograph", "bitewing_radiograph", "cbct"}


class ImageValidationError(Exception):
    """Excepción de validación de imágenes intraorales."""
    pass


class IntraoralImageValidator:
    """Valida y preprocesa de forma segura imágenes fotográficas intraorales."""

    @classmethod
    def validate_and_decode(cls,
                            image_input: Union[bytes, str, Path, Image.Image],
                            modality: str = "intraoral_photo") -> Tuple[Image.Image, Dict[str, Any]]:
        """
        Valida rigurosamente la imagen en memoria y extrae metadatos técnicos.
        """
        # 1. Obtener bytes o procesar entrada directa
        if isinstance(image_input, (str, Path)):
            path = Path(image_input)
            if not path.exists():
                raise ImageValidationError(f"Archivo no encontrado: {path}")
            with open(path, "rb") as f:
                image_bytes = f.read()
        elif isinstance(image_input, Image.Image):
            stream = io.BytesIO()
            image_input.convert("RGB").save(stream, format="PNG")
            image_bytes = stream.getvalue()
        elif isinstance(image_input, bytes):
            image_bytes = image_input
        else:
            raise ImageValidationError(f"Tipo de entrada no soportado: {type(image_input)}")

        size_bytes = len(image_bytes)
        if size_bytes == 0:
            raise ImageValidationError("El archivo de imagen está vacío (0 bytes).")
        if size_bytes > MAX_IMAGE_SIZE_BYTES:
            raise ImageValidationError(
                f"La imagen excede el límite permitido de {MAX_IMAGE_SIZE_BYTES / (1024*1024):.1f} MB "
                f"({size_bytes / (1024*1024):.2f} MB)."
            )

        # 2. Desacoplamiento explícito de modalidad radiográfica
        if modality != "intraoral_photo":
            if modality in FORBIDDEN_MODALITIES:
                raise ImageValidationError(
                    f"Modalidad '{modality}' rechazada para el pipeline de pacientes. "
                    "Las radiografías panorámicas o periapicales deben dirigirse al pipeline de ODONTÓLOGO. "
                    "Los modelos intraorales fueron entrenados exclusivamente sobre fotos RGB de boca."
                )
            else:
                raise ImageValidationError(
                    f"Modalidad desconocida '{modality}'. Se requiere 'intraoral_photo'."
                )

        # 3. Decodificación segura en memoria y control anti-bombas de descompresión
        try:
            stream = io.BytesIO(image_bytes)
            img = Image.open(stream)
            img_format = img.format
            if not img_format or img_format.upper() not in ALLOWED_FORMATS:
                raise ImageValidationError(
                    f"Formato no admitido '{img_format}'. Formatos aceptados: {', '.join(ALLOWED_FORMATS)}."
                )

            raw_w, raw_h = img.size
            if (raw_w * raw_h) > MAX_RAW_IMAGE_PIXELS:
                raise ImageValidationError(
                    f"La imagen excede el límite seguro de descompresión "
                    f"({raw_w * raw_h:,} px > {MAX_RAW_IMAGE_PIXELS:,} px)."
                )

            img.verify()
        except ImageValidationError:
            raise
        except Exception as e:
            raise ImageValidationError(f"Estructura de archivo de imagen dañada o corrupta: {str(e)}")

        # Reabrir stream tras verify() aplicando transposición EXIF
        stream.seek(0)
        raw_img = Image.open(stream)
        transposed_img = ImageOps.exif_transpose(raw_img)
        img_rgb = transposed_img.convert("RGB")
        width, height = img_rgb.size

        # 4. Validación de resolución mínima procesable
        if width < MIN_IMAGE_DIM or height < MIN_IMAGE_DIM:
            raise ImageValidationError(
                f"Resolución insuficiente ({width}x{height} px). Se requiere mínimo {MIN_IMAGE_DIM}x{MIN_IMAGE_DIM} px."
            )

        # 5. Preprocesamiento seguro: Redimensionamiento proporcional de alta resolución
        was_rescaled = False
        scale_factor = 1.0
        proc_w, proc_h = width, height
        img_proc = img_rgb

        if max(width, height) > TARGET_MAX_IMAGE_DIM:
            scale_factor = round(TARGET_MAX_IMAGE_DIM / float(max(width, height)), 6)
            proc_w = int(round(width * scale_factor))
            proc_h = int(round(height * scale_factor))
            img_proc = img_rgb.resize((proc_w, proc_h), resample=Image.Resampling.LANCZOS)
            was_rescaled = True

        # 6. Triaje de Calidad Fotográfica
        total_pixels = width * height
        if width >= MIN_DIAGNOSTIC_DIM and height >= MIN_DIAGNOSTIC_DIM and total_pixels >= MIN_DIAGNOSTIC_PIXELS:
            quality_grade = "DIAGNOSTIC_ACCEPTABLE"
            is_resolution_sufficient = True
            quality_advisory = "Calidad fotográfica suficiente para cribado visual preliminar."
        else:
            quality_grade = "SUBOPTIMAL_LOW_RESOLUTION"
            is_resolution_sufficient = False
            quality_advisory = (
                f"ADVERTENCIA DE CALIDAD: Imagen con resolución baja ({width}x{height} px < {MIN_DIAGNOSTIC_DIM} px). "
                "Aunque es técnicamente procesable, las microestructuras dentales y lesiones tempranas pueden perderse. "
                "Se recomienda al paciente recapturar con mejor enfoque e iluminación."
            )

        # 7. Detección de imagen monocromática / radiográfica sospechosa
        np_arr = np.array(img_proc)
        r, g, b = np_arr[:, :, 0], np_arr[:, :, 1], np_arr[:, :, 2]
        channel_diff = float(np.mean(np.abs(r.astype(np.float32) - g.astype(np.float32)) +
                                     np.abs(g.astype(np.float32) - b.astype(np.float32))))
        is_grayscale_suspect = bool(channel_diff < 1.5)

        img_hash = hashlib.sha256(image_bytes).hexdigest()
        metadata = {
            "image_sha256": img_hash,
            "original_width": width,
            "original_height": height,
            "processed_width": proc_w,
            "processed_height": proc_h,
            "was_rescaled": was_rescaled,
            "rescale_factor": scale_factor,
            "size_bytes": size_bytes,
            "format": img_format,
            "modality_validated": "intraoral_photo",
            "is_grayscale_suspect": is_grayscale_suspect,
            "image_quality_grade": quality_grade,
            "is_resolution_sufficient": is_resolution_sufficient,
            "quality_advisory": quality_advisory,
        }

        return img_proc, metadata
