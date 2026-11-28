"""
Ejemplo portable de inferencia aislada para YOLO11-Findings (V29_A2_20261125).

Emite a stdout por defecto o guarda en una ruta externa fuera del paquete.
Rechaza escribir dentro de V29_A2_20261125 para preservar la integridad SHA-256.
"""

from __future__ import annotations

import argparse
import contextlib
import json
import os
import sys
import tempfile
from pathlib import Path
from typing import Any, Optional

sys.dont_write_bytecode = True

import numpy as np
from PIL import Image, ImageDraw

PACKAGE_ROOT = Path(__file__).resolve().parent.parent
if str(PACKAGE_ROOT) not in sys.path:
    sys.path.insert(0, str(PACKAGE_ROOT))

from adaptador import YOLO11FindingsAdapter  # noqa: E402


def build_synthetic_panoramic_phantom(width: int = 1280, height: int = 640) -> Image.Image:
    """Construye un fantoma geometrico sintetico (sin datos clinicos ni radiografias reales)."""
    rng = np.random.default_rng(42)
    base = rng.integers(14, 28, size=(height, width), dtype=np.uint8)
    img = Image.fromarray(np.stack([base, base, base], axis=-1), mode="RGB")
    draw = ImageDraw.Draw(img)

    for col in range(10):
        x = 260 + col * 76
        draw.rounded_rectangle([x, 190, x + 52, 295], radius=10, fill=(205, 205, 205))
        draw.rounded_rectangle([x + 12, 202, x + 40, 232], radius=4, fill=(242, 242, 242))
        draw.rounded_rectangle([x, 345, x + 52, 450], radius=10, fill=(195, 195, 195))
    return img


def _is_within_directory(path: Path, directory: Path) -> bool:
    try:
        path.resolve().relative_to(directory.resolve())
        return True
    except ValueError:
        return False


def execute_isolated_demo(
    package_root: Path = PACKAGE_ROOT,
    image_id: str = "SYNTHETIC_PHANTOM_EXEC_V29_A2_001",
    device: str = "cpu",
    half: Optional[bool] = None,
) -> dict[str, Any]:
    """Ejecuta una inferencia aislada limpiando el adaptador antes de retornar."""
    adapter = YOLO11FindingsAdapter(package_root=package_root, device=device, auto_load=True)
    try:
        phantom = build_synthetic_panoramic_phantom()
        response = adapter.predict(
            phantom,
            image_id=image_id,
            half=half,
            device=adapter.device,
        )
        response["synthetic_example"] = True
        return response
    finally:
        adapter.unload()


def main(argv: Optional[list[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Demo aislada YOLO11-Findings V29_A2")
    parser.add_argument("--device", default="cpu", choices=["cpu", "cuda:0", "cuda"])
    parser.add_argument("--half", action="store_true", help="Solicitar FP16 (solo permitido en cuda:0)")
    parser.add_argument("--no-half", action="store_true", help="Solicitar FP32 explicitamente")
    parser.add_argument("--output", type=str, default=None, help="Ruta externa fuera del paquete")
    parser.add_argument("--temp-output", action="store_true", help="Guardar en directorio temporal")
    args = parser.parse_args(argv)

    if args.device == "cpu":
        os.environ.setdefault("CUDA_VISIBLE_DEVICES", "")

    if args.half and args.no_half:
        raise ValueError("No combine --half y --no-half.")
    half_arg: Optional[bool] = True if args.half else (False if args.no_half else None)

    target_path: Optional[Path] = None
    if args.output and args.temp_output:
        raise ValueError("No combine --output y --temp-output simultaneamente.")
    if args.output:
        candidate = Path(args.output).resolve()
        if _is_within_directory(candidate, PACKAGE_ROOT):
            raise ValueError(
                f"Operacion rechazada para preservar la integridad del paquete: --output ({candidate}) "
                f"apunta dentro de {PACKAGE_ROOT}."
            )
        target_path = candidate
    elif args.temp_output:
        target_path = Path(tempfile.gettempdir()) / "yolo11_findings_v29_a2_demo_output.json"

    with contextlib.redirect_stdout(sys.stderr):
        response = execute_isolated_demo(package_root=PACKAGE_ROOT, device=args.device, half=half_arg)
    serialized = json.dumps(response, indent=2, ensure_ascii=False, allow_nan=False)

    if target_path is not None:
        target_path.parent.mkdir(parents=True, exist_ok=True)
        target_path.write_text(serialized + "\n", encoding="utf-8")
        print(
            json.dumps(
                {
                    "status": "OK",
                    "external_output_path": str(target_path),
                    "inference_status": response["inference_status"],
                    "device_executed": response["inference_parameters"]["device_executed"],
                    "precision_mode": response["inference_parameters"]["precision_mode"],
                    "technical_status": response["technical_status"],
                },
                indent=2,
                ensure_ascii=False,
            )
        )
    else:
        print(serialized)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
