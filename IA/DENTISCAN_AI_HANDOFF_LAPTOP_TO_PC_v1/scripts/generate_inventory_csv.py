"""
scripts/generate_inventory_csv.py
Genera INVENTARIO_COMPLETO_MODELOS.csv a partir de manifest.json.
"""

import csv
import json
from pathlib import Path

pkg_root = Path(__file__).resolve().parent.parent

with open(pkg_root / "manifest.json", "r", encoding="utf-8") as f:
    manifest = json.load(f)

csv_path = pkg_root / "INVENTARIO_COMPLETO_MODELOS.csv"
fields = [
    "model_id", "name", "pipeline", "functional_flow", "task",
    "architecture", "relative_path", "bytes_size", "sha256",
    "input_resolution", "classes_count", "clinical_readiness_status", "validation_level"
]

with open(csv_path, "w", encoding="utf-8", newline="") as f:
    writer = csv.DictWriter(f, fieldnames=fields)
    writer.writeheader()
    for m in manifest["models"]:
        res_str = f"{m['input_resolution'][0]}x{m['input_resolution'][1]}"
        flow_str = "ODONTOLOGIST" if m["pipeline"] == "PANORAMIC" else "PATIENT"
        row = {
            "model_id": m["model_id"],
            "name": m["name"],
            "pipeline": m["pipeline"],
            "functional_flow": flow_str,
            "task": m["task"],
            "architecture": m["architecture"],
            "relative_path": m["relative_path"],
            "bytes_size": m["bytes_size"],
            "sha256": m["sha256"],
            "input_resolution": res_str,
            "classes_count": m["classes_count"],
            "clinical_readiness_status": m["clinical_readiness_status"],
            "validation_level": m["validation_level"]
        }
        writer.writerow(row)

print("Generated INVENTARIO_COMPLETO_MODELOS.csv successfully!")
