"""
Benchmark reproducible (cold + warm p50/p95, RAM y VRAM pico) para el Orquestador v2
usando únicamente muestras autorizadas de Validación (NUNCA partición Test).
"""

from __future__ import annotations

import argparse
import json
import os
import statistics
import sys
import time
from pathlib import Path

import psutil
import torch

AI_SERVICE_DIR = Path(__file__).resolve().parent.parent
REPO_ROOT = AI_SERVICE_DIR.parent.parent
if str(AI_SERVICE_DIR) not in sys.path:
    sys.path.insert(0, str(AI_SERVICE_DIR))

from orchestrator_v2 import PanoramicOrchestratorV2

VAL_DIRS = [
    Path(r"C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\YOLO11-Tooth\dataset\images\val"),
    Path(r"C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\YOLO11-Caries\images\val"),
    Path(r"C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\YOLO11-Findings-V1\PAQUETE_COMPLETO_PC\DATASETS\images\valid"),
]
QA_CONTROL_IMG = REPO_ROOT / "frontend" / "assets" / "images" / "panoramica_autorizada_anonimizada_control_qa.jpg"


def _collect_non_test_samples() -> list[Path]:
    samples: list[Path] = []
    for vdir in VAL_DIRS:
        if vdir.is_dir():
            imgs = sorted(
                p for p in vdir.iterdir()
                if p.suffix.lower() in (".png", ".jpg", ".jpeg") and "test" not in p.stem.lower()
            )
            samples.extend(imgs[:2])
    if QA_CONTROL_IMG.is_file():
        samples.append(QA_CONTROL_IMG)
    if not samples:
        raise RuntimeError("No se encontraron muestras de validación no-Test para el benchmark.")
    return samples


def run_benchmark(requested_device: str = "auto"):
    samples = _collect_non_test_samples()

    proc = psutil.Process(os.getpid())
    rss_start_mb = proc.memory_info().rss / (1024 * 1024)

    if requested_device == "auto":
        device = "cuda:0" if torch.cuda.is_available() else "cpu"
    else:
        device = requested_device

    if device.startswith("cuda") and torch.cuda.is_available():
        torch.cuda.reset_peak_memory_stats()

    t_load0 = time.perf_counter()
    orch = PanoramicOrchestratorV2(device=device)
    load_ms = (time.perf_counter() - t_load0) * 1000.0

    # Cold run
    t0 = time.perf_counter()
    cold_res = orch.analyze(image_input=samples[0], radiograph_id="bench_cold")
    cold_total_ms = (time.perf_counter() - t0) * 1000.0

    # Warm runs across 5 Val non-Test panoramic images
    warm_totals = []
    warm_stage_sums = {
        "yolo11_tooth_ms": [],
        "yolo11_findings_ms": [],
        "yolo11_caries_ms": [],
        "unet_segmentation_ms": [],
        "association_ms": [],
    }
    detections_stats = []
    for idx, img_p in enumerate(samples):
        tw0 = time.perf_counter()
        res = orch.analyze(image_input=img_p, radiograph_id=f"bench_warm_{idx}")
        dt_ms = (time.perf_counter() - tw0) * 1000.0
        warm_totals.append(dt_ms)
        tm = res.get("timings_ms", {})
        for k in warm_stage_sums:
            if k in tm:
                warm_stage_sums[k].append(float(tm[k]))
        detections_stats.append({
            "image": img_p.name,
            "size_px": f"{res['image_metadata']['width']}x{res['image_metadata']['height']}",
            "teeth": res["summary"]["teeth_count"],
            "caries": res["summary"]["caries_count"],
            "other_findings": res["summary"]["other_findings_count"],
            "segmented_caries": res["summary"]["segmented_caries_count"],
            "empty_seg": res["summary"]["empty_segmentations_count"],
            "total_ms": round(dt_ms, 2),
        })

    rss_peak_mb = proc.memory_info().rss / (1024 * 1024)
    vram_peak_mb = 0.0
    vram_reserved_mb = 0.0
    if device.startswith("cuda"):
        vram_peak_mb = torch.cuda.max_memory_allocated() / (1024 * 1024)
        vram_reserved_mb = torch.cuda.max_memory_reserved() / (1024 * 1024)

    warm_sorted = sorted(warm_totals)
    p50 = statistics.median(warm_sorted)
    p95 = warm_sorted[min(len(warm_sorted) - 1, max(0, int(0.95 * (len(warm_sorted) - 1) + 0.99)))]

    report = {
        "device": device,
        "gpu_name": torch.cuda.get_device_name(0) if device.startswith("cuda") else "CPU",
        "model_load_cold_ms": round(load_ms, 2),
        "cold_first_inference_ms": round(cold_total_ms, 2),
        "warm_runs_count": len(warm_totals),
        "warm_p50_ms": round(p50, 2),
        "warm_p95_ms": round(p95, 2),
        "warm_stage_means_ms": {
            k: round(statistics.mean(v), 2) if v else 0.0 for k, v in warm_stage_sums.items()
        },
        "ram_start_mb": round(rss_start_mb, 1),
        "ram_peak_mb": round(rss_peak_mb, 1),
        "vram_peak_allocated_mb": round(vram_peak_mb, 1),
        "vram_peak_reserved_mb": round(vram_reserved_mb, 1),
        "samples": detections_stats,
    }
    orch.unload_all()
    print(json.dumps(report, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--device", default="auto", choices=["auto", "cuda:0", "cpu"])
    args = parser.parse_args()
    run_benchmark(args.device)
