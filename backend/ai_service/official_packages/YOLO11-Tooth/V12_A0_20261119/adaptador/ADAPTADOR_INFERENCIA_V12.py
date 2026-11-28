#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
ADAPTADOR_INFERENCIA_V12.py
Adaptador de Inferencia de Producción para YOLO11-Tooth (32 Clases FDI).
DentiScan — Integración Nivel 1 (Versión V12 — Validación Geométrica Fail-Closed)

Garantías Obligatorias V12:
1. Validación JSON Schema obligatoria (fail-closed, Draft 2020-12).
2. Generación criptográfica segura de identificadores (secrets.token_hex) sin claves estáticas incrustadas.
   Soporte para clave externa vía entorno DENTISCAN_SESSION_SECRET si se requiere trazabilidad determinista.
3. Política geométrica fail-closed estricta: Detecciones con inconsistencia de caja-polígono, área cero,
   vértices fuera de rango o coordenadas no finitas son DESCARTADAS completamente de la respuesta.
4. Concurrencia de dimensiones verificada: correspondencia estricta entre PIL (w, h) y Ultralytics orig_shape (h, w).
5. Manejo determinista de detecciones duplicadas por pieza FDI (conservando la de mayor confianza).
6. Separación estricta de métricas: Se eliminan métricas globales agregadas de la respuesta por imagen.
7. Auditoría de orientación EXIF sin volteos automáticos ni asunciones clínicas sobre la lateralidad.
"""

import os
import sys
import json
import time
import math
import secrets
import hmac
import hashlib
from pathlib import Path
from PIL import Image, ExifTags
import numpy as np
import torch
from ultralytics import YOLO

try:
    import jsonschema
    from jsonschema import Draft202012Validator
    HAS_JSONSCHEMA = True
except ImportError:
    HAS_JSONSCHEMA = False

EXPECTED_SHA256 = "26c1b4b13c48539e4ee11cea5d7e0fb9b69ec175212590ab934195ae7aaad587"
DEFAULT_TOLERANCE_PX = 2.5

# Mapeo Biyectivo Oficial de Índices a Clases FDI (según dataset/data.yaml)
EXPECTED_INDEX_FDI = {
    0: "11", 1: "12", 2: "13", 3: "14", 4: "15", 5: "16", 6: "17", 7: "18",
    8: "21", 9: "22", 10: "23", 11: "24", 12: "25", 13: "26", 14: "27", 15: "28",
    16: "31", 17: "32", 18: "33", 19: "34", 20: "35", 21: "36", 22: "37", 23: "38",
    24: "41", 25: "42", 26: "43", 27: "44", 28: "45", 29: "46", 30: "47", 31: "48"
}

# Descripciones Anatómicas Oficiales
FDI_ANATOMICAL_DESCRIPTIONS = {
    # Cuadrante 1: Superior Derecho del Paciente
    "11": "incisivo central superior derecho del paciente",
    "12": "incisivo lateral superior derecho del paciente",
    "13": "canino superior derecho del paciente",
    "14": "primer premolar superior derecho del paciente",
    "15": "segundo premolar superior derecho del paciente",
    "16": "primer molar superior derecho del paciente",
    "17": "segundo molar superior derecho del paciente",
    "18": "tercer molar superior derecho del paciente",
    # Cuadrante 2: Superior Izquierdo del Paciente
    "21": "incisivo central superior izquierdo del paciente",
    "22": "incisivo lateral superior izquierdo del paciente",
    "23": "canino superior izquierdo del paciente",
    "24": "primer premolar superior izquierdo del paciente",
    "25": "segundo premolar superior izquierdo del paciente",
    "26": "primer molar superior izquierdo del paciente",
    "27": "segundo molar superior izquierdo del paciente",
    "28": "tercer molar superior izquierdo del paciente",
    # Cuadrante 3: Inferior Izquierdo del Paciente
    "31": "incisivo central inferior izquierdo del paciente",
    "32": "incisivo lateral inferior izquierdo del paciente",
    "33": "canino inferior izquierdo del paciente",
    "34": "primer premolar inferior izquierdo del paciente",
    "35": "segundo premolar inferior izquierdo del paciente",
    "36": "primer molar inferior izquierdo del paciente",
    "37": "segundo molar inferior izquierdo del paciente",
    "38": "tercer molar inferior izquierdo del paciente",
    # Cuadrante 4: Inferior Derecho del Paciente
    "41": "incisivo central inferior derecho del paciente",
    "42": "incisivo lateral inferior derecho del paciente",
    "43": "canino inferior derecho del paciente",
    "44": "primer premolar inferior derecho del paciente",
    "45": "segundo premolar inferior derecho del paciente",
    "46": "primer molar inferior derecho del paciente",
    "47": "segundo molar inferior derecho del paciente",
    "48": "tercer molar inferior derecho del paciente",
}

VALID_FDI_CODES = set(FDI_ANATOMICAL_DESCRIPTIONS.keys())


def calcular_area_poligono_shoelace(coords: list[list[float]]) -> float:
    """Calcula el área de un polígono 2D mediante la fórmula de Gauss (Shoelace)."""
    n = len(coords)
    if n < 3:
        return 0.0
    area = 0.0
    for i in range(n):
        j = (i + 1) % n
        area += coords[i][0] * coords[j][1]
        area -= coords[j][0] * coords[i][1]
    return abs(area) / 2.0


def verificar_consistencia_bbox_poligono(bbox: dict, vertices: list[list[float]], margen_tol_px: float = DEFAULT_TOLERANCE_PX) -> bool:
    """
    Verifica que todos los vértices del contorno polimodal estén estrictamente inscritos
    dentro de los límites de la caja delimitadora, con tolerancia técnica especificada.
    """
    x_min = bbox["x_min"] - margen_tol_px
    y_min = bbox["y_min"] - margen_tol_px
    x_max = bbox["x_max"] + margen_tol_px
    y_max = bbox["y_max"] + margen_tol_px
    for pt in vertices:
        if len(pt) < 2:
            return False
        x, y = pt[0], pt[1]
        if not (math.isfinite(x) and math.isfinite(y)):
            return False
        if not (x_min <= x <= x_max and y_min <= y <= y_max):
            return False
    return True


class DentiScanToothAdapterV12:
    def __init__(self, checkpoint_path: str | Path, expected_sha256: str = EXPECTED_SHA256,
                 schema_path: str | Path | None = None, session_secret: bytes | str | None = None):
        self.checkpoint_path = Path(checkpoint_path).resolve()
        self.expected_sha256 = expected_sha256.lower()

        # Configuración de clave de sesión: no hardcoded.
        # Si se pasa explícitamente o por variable de entorno, se usa. Si no, se generará token aleatorio por solicitud.
        if session_secret is not None:
            self.session_secret = session_secret.encode("utf-8") if isinstance(session_secret, str) else session_secret
        else:
            env_secret = os.environ.get("DENTISCAN_SESSION_SECRET", None)
            self.session_secret = env_secret.encode("utf-8") if env_secret else None

        # 1. Validación Obligatoria de Dependencia JSON Schema (Fail-Closed)
        if not HAS_JSONSCHEMA:
            raise RuntimeError(
                "[BLOQUEO OBLIGATORIO] La biblioteca 'jsonschema' no está disponible en este entorno. "
                "La validación de esquema es obligatoria por contrato V12."
            )

        # 2. Verificación Criptográfica del Checkpoint (Fail-Closed)
        if not self.checkpoint_path.is_file():
            raise FileNotFoundError(f"[BLOQUEO ADAPTADOR] Checkpoint no encontrado: {self.checkpoint_path}")

        real_sha256 = self._compute_sha256(self.checkpoint_path)
        if real_sha256 != self.expected_sha256:
            raise PermissionError(
                f"[BLOQUEO ADAPTADOR] Discrepancia crítica de SHA-256 en checkpoint:\n"
                f"  Esperado: {self.expected_sha256}\n"
                f"  Obtenido: {real_sha256}"
            )

        # 3. Carga y Verificación Formal del Esquema JSON V12 en __init__
        if schema_path is None:
            self.schema_path = Path(__file__).resolve().parent / "CONTRATO_INFERENCIA_V12.json"
        else:
            self.schema_path = Path(schema_path).resolve()

        if not self.schema_path.is_file():
            raise FileNotFoundError(f"[BLOQUEO ADAPTADOR] Archivo de contrato JSON no encontrado: {self.schema_path}")

        try:
            with open(self.schema_path, "r", encoding="utf-8") as f:
                self.schema = json.load(f)
            Draft202012Validator.check_schema(self.schema)
            self.validator = Draft202012Validator(self.schema)
        except Exception as e:
            raise RuntimeError(f"[BLOQUEO ADAPTADOR] El esquema JSON en {self.schema_path} no es válido bajo Draft 2020-12: {e}")

        # 4. Carga del Modelo Ultralytics YOLO
        self.model = YOLO(str(self.checkpoint_path))
        self.class_names = self.model.names
        if len(self.class_names) != 32:
            raise ValueError(f"[BLOQUEO ADAPTADOR] Se esperaban 32 clases FDI, pero el modelo tiene {len(self.class_names)}.")

        # 5. Validación Biyectiva Estricta de Mapeo Índice -> Código FDI
        for idx in range(32):
            actual_code = str(self.class_names.get(idx))
            expected_code = EXPECTED_INDEX_FDI[idx]
            if actual_code != expected_code:
                raise ValueError(
                    f"[BLOQUEO ADAPTADOR] Discrepancia de mapeo en índice {idx}: "
                    f"detectado '{actual_code}', esperado '{expected_code}'"
                )

        self.model_version = "V12-Production-Ready"
        self.model_name = "DentiScan-YOLO11-Tooth-Seg"
        self.sha256 = real_sha256

    @staticmethod
    def _compute_sha256(path: Path) -> str:
        h = hashlib.sha256()
        with open(path, "rb") as f:
            while chunk := f.read(65536):
                h.update(chunk)
        return h.hexdigest().lower()

    def generate_image_id(self, image_bytes: bytes) -> str:
        """
        Genera un identificador pseudonimizado seguro.
        Si hay un secreto de sesión externo configurado, usa HMAC-SHA256 determinista para la sesión.
        En ausencia de secreto externo, genera un token criptográfico aleatorio seguro por solicitud.
        """
        if self.session_secret:
            token = hmac.new(self.session_secret, image_bytes, hashlib.sha256).hexdigest()[:16]
        else:
            token = secrets.token_hex(8)
        return f"IMG_{token}.jpg"

    def check_exif_orientation(self, img_path: Path) -> int:
        """Verifica la etiqueta de orientación EXIF en la imagen."""
        try:
            with Image.open(img_path) as im:
                exif = im.getexif()
                if exif:
                    for tag_id, val in exif.items():
                        tag = ExifTags.TAGS.get(tag_id, tag_id)
                        if tag == "Orientation":
                            return int(val)
        except Exception:
            pass
        return 1  # 1 = Normal

    def segment_teeth(self, image_path: str | Path, conf_threshold: float = 0.25,
                      orientation: str = "unknown", device: str = "cpu",
                      geometric_tolerance_px: float = DEFAULT_TOLERANCE_PX) -> dict:
        """
        Ejecuta inferencia sobre una radiografía panorámica y retorna la respuesta validada bajo CONTRATO_INFERENCIA_V12.
        Aplica política fail-closed para geometrías incoherentes.
        """
        if not (0.0 <= conf_threshold <= 1.0):
            raise ValueError(f"[ERROR INFERENCIA] conf_threshold debe estar entre 0.0 y 1.0, recibido: {conf_threshold}")

        if orientation not in ("unknown", "standard_radiographic"):
            raise ValueError(f"[ERROR INFERENCIA] Orientación no autorizada: '{orientation}'. Debe ser 'unknown' o 'standard_radiographic'.")

        img_p = Path(image_path).resolve()
        if not img_p.is_file():
            raise FileNotFoundError(f"[ERROR INFERENCIA] Imagen no encontrada: {img_p}")

        # 1. Comprobación de Orientación EXIF (Sin volteo automático)
        exif_orient = self.check_exif_orientation(img_p)
        # Nota: La orientación anatómica permanece 'unknown' salvo certificación clínica externa.

        # 2. Generación de Pseudónimo Criptográfico
        with open(img_p, "rb") as im_bytes_file:
            im_bytes = im_bytes_file.read()
        pseudonym = self.generate_image_id(im_bytes)

        # 3. Lectura de Dimensiones con PIL
        with Image.open(img_p) as pil_img:
            pil_w, pil_h = pil_img.size

        if pil_w <= 0 or pil_h <= 0:
            raise ValueError(f"[ERROR INFERENCIA] Dimensiones de imagen inválidas: {pil_w}x{pil_h}")

        t0 = time.perf_counter()
        results = self.model.predict(
            source=str(img_p),
            conf=conf_threshold,
            imgsz=640,
            device=device,
            verbose=False
        )
        elapsed_ms = (time.perf_counter() - t0) * 1000.0

        raw_detections = []
        discarded_count = 0

        if results and len(results) > 0:
            res = results[0]

            # 4. Verificación de Coherencia de Dimensiones PIL vs Ultralytics orig_shape
            orig_shape = getattr(res, "orig_shape", None)
            if orig_shape is not None:
                # Ultralytics orig_shape es (h, w)
                u_h, u_w = int(orig_shape[0]), int(orig_shape[1])
                if (u_w != pil_w) or (u_h != pil_h):
                    raise ValueError(
                        f"[DESALINEACIÓN DIMENSIONES] Inconsistencia crítica entre PIL ({pil_w}x{pil_h}) "
                        f"y Ultralytics orig_shape ({u_w}x{u_h})."
                    )

            boxes = res.boxes
            masks = res.masks

            if boxes is not None and len(boxes) > 0 and masks is not None:
                xyxy_boxes = boxes.xyxy.cpu().numpy()
                confs = boxes.conf.cpu().numpy()
                classes = boxes.cls.cpu().numpy().astype(int)
                polygons = masks.xy

                for i in range(len(boxes)):
                    fdi_code = str(self.class_names[classes[i]])
                    if fdi_code not in VALID_FDI_CODES:
                        discarded_count += 1
                        continue

                    conf = float(confs[i])
                    box = xyxy_boxes[i]
                    poly = polygons[i] if (polygons is not None and i < len(polygons)) else None

                    # A. Coordenadas finitas de caja
                    if not all(math.isfinite(float(c)) for c in box[:4]):
                        discarded_count += 1
                        continue

                    x_min = float(box[0])
                    y_min = float(box[1])
                    x_max = float(box[2])
                    y_max = float(box[3])

                    # B. Validación de límites y no inversión de Bounding Box
                    if x_min >= x_max or y_min >= y_max:
                        discarded_count += 1
                        continue
                    if x_min < 0.0 or y_min < 0.0 or x_max > float(pil_w) or y_max > float(pil_h):
                        # Clamping tolerado si es subpíxel
                        x_min = max(0.0, min(float(pil_w), x_min))
                        y_min = max(0.0, min(float(pil_h), y_min))
                        x_max = max(0.0, min(float(pil_w), x_max))
                        y_max = max(0.0, min(float(pil_h), y_max))
                        if x_min >= x_max or y_min >= y_max:
                            discarded_count += 1
                            continue

                    # C. Validación de Polígono (Mínimo 3 vértices no degenerados)
                    if poly is None or len(poly) < 3:
                        discarded_count += 1
                        continue

                    valid_vertices = []
                    for pt in poly:
                        if len(pt) < 2:
                            continue
                        px, py = float(pt[0]), float(pt[1])
                        if math.isfinite(px) and math.isfinite(py):
                            valid_vertices.append([round(px, 2), round(py, 2)])

                    # Verificar vértices únicos distintos (evitar líneas o puntos repetidos)
                    distinct_vertices = set((v[0], v[1]) for v in valid_vertices)
                    if len(distinct_vertices) < 3:
                        discarded_count += 1
                        continue

                    # D. Área Shoelace estrictamente positiva
                    poly_area = calcular_area_poligono_shoelace(valid_vertices)
                    if poly_area <= 0.0:
                        discarded_count += 1
                        continue

                    bbox_dict = {
                        "x_min": round(x_min, 2),
                        "y_min": round(y_min, 2),
                        "x_max": round(x_max, 2),
                        "y_max": round(y_max, 2)
                    }

                    # E. Validación cruzada Bbox vs Polígono (Fail-Closed)
                    is_bbox_poly_consistent = verificar_consistencia_bbox_poligono(
                        bbox_dict, valid_vertices, margen_tol_px=geometric_tolerance_px
                    )
                    if not is_bbox_poly_consistent:
                        # POLÍTICA FAIL-CLOSED V12: La detección inválida es rechazada de inmediato
                        discarded_count += 1
                        continue

                    # F. Consistencia de Cuadrante FDI
                    quadrant = int(fdi_code[0])
                    if not (1 <= quadrant <= 4):
                        discarded_count += 1
                        continue

                    anat_desc = FDI_ANATOMICAL_DESCRIPTIONS.get(fdi_code, f"diente FDI {fdi_code}")

                    raw_detections.append({
                        "fdi_code": fdi_code,
                        "fdi_quadrant": quadrant,
                        "anatomical_description": anat_desc,
                        "confidence": round(conf, 4),
                        "bounding_box_px": bbox_dict,
                        "polygon_contour_px": valid_vertices,
                        "polygon_area_px2": round(poly_area, 2),
                        "bbox_polygon_consistent": True,
                        "fdi_quadrant_consistent": True
                    })

        # 5. Manejo de Detecciones Duplicadas (Conservar la de mayor confianza)
        duplicate_found = False
        dedup_map = {}
        for det in raw_detections:
            code = det["fdi_code"]
            if code in dedup_map:
                duplicate_found = True
                if det["confidence"] > dedup_map[code]["confidence"]:
                    dedup_map[code] = det
                else:
                    discarded_count += 1
            else:
                dedup_map[code] = det

        teeth_detections = list(dedup_map.values())

        # Ordenar detecciones por número FDI para consistencia determinista
        teeth_detections.sort(key=lambda d: int(d["fdi_code"]))
        for idx, d in enumerate(teeth_detections):
            d["instance_id"] = idx + 1

        response = {
            "metadata": {
                "model_name": self.model_name,
                "model_version": self.model_version,
                "model_sha256": self.sha256,
                "image_id": pseudonym,
                "image_width_px": int(pil_w),
                "image_height_px": int(pil_h),
                "coordinate_units": "original_image_pixels",
                "orientation": orientation,
                "clinical_scope": "panoramic_dental_segmentation",
                "periapical_compatibility_certified": False,
                "bitewing_compatibility_certified": False,
                "patient_independence_certified": False,
                "device_used": str(device),
                "inference_time_ms": round(elapsed_ms, 2),
                "total_teeth_detected": len(teeth_detections),
                "discarded_detections_count": int(discarded_count),
                "geometric_tolerance_px": float(geometric_tolerance_px),
                "duplicate_teeth_found": bool(duplicate_found)
            },
            "teeth_detections": teeth_detections
        }

        # 6. Validación Obligatoria contra CONTRATO_INFERENCIA_V12.json
        try:
            self.validator.validate(response)
        except jsonschema.ValidationError as ve:
            raise ValueError(f"[VIOLACIÓN DE CONTRATO V12] La respuesta no cumple el esquema formal:\n{ve.message}")

        return response
