"""
tests/test_handoff_integrity.py
Conjunto de pruebas automatizadas con unittest (Python estándar) para verificar la integridad
del paquete de transferencia DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1.
"""

import sys
import os
import json
import hashlib
import unittest
from pathlib import Path
from PIL import Image
import numpy as np

PKG_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(PKG_ROOT / "inference" / "panoramic"))
sys.path.insert(0, str(PKG_ROOT / "inference" / "intraoral"))
sys.path.insert(0, str(PKG_ROOT / "inference" / "shared"))

from panoramic_pipeline import PanoramicRadiographPipeline
from intraoral_pipeline import IntraoralPhotoPipeline
from image_validator import IntraoralImageValidator, ImageValidationError
from geometry import compute_iou, clamp_box, normalize_box
from servicio_severidad_fail_closed import FailClosedSeverityService


def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        while chunk := f.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


class TestHandoffPackageIntegrity(unittest.TestCase):
    """Pruebas de integridad criptográfica y funcional del paquete DentiScan AI."""

    def test_01_manifest_exists_and_has_10_models(self):
        manifest_p = PKG_ROOT / "manifest.json"
        self.assertTrue(manifest_p.exists(), "manifest.json no existe")
        with open(manifest_p, "r", encoding="utf-8") as f:
            data = json.load(f)
        self.assertEqual(data["total_models_count"], 10)
        self.assertEqual(len(data["models"]), 10)
        panos = [m for m in data["models"] if m["pipeline"] == "PANORAMIC"]
        intras = [m for m in data["models"] if m["pipeline"] == "INTRAORAL"]
        self.assertEqual(len(panos), 5, f"Se esperaban 5 modelos panorámicos, hay {len(panos)}")
        self.assertEqual(len(intras), 5, f"Se esperaban 5 modelos intraorales, hay {len(intras)}")

    def test_02_all_checkpoints_exist_and_match_sha256(self):
        with open(PKG_ROOT / "manifest.json", "r", encoding="utf-8") as f:
            data = json.load(f)
        for m in data["models"]:
            ckpt_path = PKG_ROOT / m["relative_path"]
            self.assertTrue(ckpt_path.exists(), f"Checkpoint {m['relative_path']} no existe")
            calc_hash = sha256_file(ckpt_path)
            self.assertEqual(
                calc_hash.lower(),
                m["sha256"].lower(),
                f"Discrepancia de SHA-256 en {m['model_id']}: esperado {m['sha256']}, obtenido {calc_hash}"
            )

    def test_03_geometry_utilities(self):
        b1 = [10, 10, 50, 50]
        b2 = [10, 10, 50, 50]
        self.assertEqual(compute_iou(b1, b2), 1.0)

        b3 = [60, 60, 100, 100]
        self.assertEqual(compute_iou(b1, b3), 0.0)

        norm = normalize_box((50, 100, 150, 200), img_width=1000, img_height=1000)
        self.assertAlmostEqual(norm["x1_norm"], 0.05)
        self.assertAlmostEqual(norm["y1_norm"], 0.10)
        self.assertAlmostEqual(norm["x2_norm"], 0.15)
        self.assertAlmostEqual(norm["y2_norm"], 0.20)

    def test_04_panoramic_pipeline_execution_and_fail_closed_severity(self):
        pipeline = PanoramicRadiographPipeline()
        dummy_pano = np.random.randint(40, 200, (500, 1000, 3), dtype=np.uint8)
        res = pipeline.analyze(dummy_pano, patient_id="PAT_TEST_PANO")
        self.assertEqual(res["status"], "COMPLETED")
        self.assertEqual(res["pipeline"], "PANORAMIC")
        self.assertTrue(res["clinical_governance"]["requires_odontological_confirmation"])
        self.assertEqual(res["clinical_governance"]["severity_status"], "MODEL_NOT_READY")

    def test_05_intraoral_pipeline_execution_and_cancer_suppression(self):
        pipeline = IntraoralPhotoPipeline()
        dummy_intra = Image.fromarray(np.random.randint(40, 200, (480, 640, 3), dtype=np.uint8))
        res = pipeline.analyze(dummy_intra, photo_view="frontal", patient_id="PAT_TEST_INTRA")
        self.assertEqual(res["status"], "COMPLETED")
        self.assertEqual(res["pipeline"], "INTRAORAL")
        self.assertTrue(res["clinical_governance"]["requires_odontological_review"])
        for f in res["findings"]:
            self.assertNotEqual(f["label"].lower(), "cancer", "ALERTA: Fuga de predicción 'cancer' en flujo paciente")

    def test_06_image_validator_rejects_forbidden_modality(self):
        img_bytes = b"fake_bytes"
        with self.assertRaises(ImageValidationError) as ctx:
            IntraoralImageValidator.validate_and_decode(img_bytes, modality="panoramic_radiograph")
        self.assertIn("rechazada", str(ctx.exception))

    def test_07_image_validator_rejects_empty_image(self):
        with self.assertRaises(ImageValidationError) as ctx:
            IntraoralImageValidator.validate_and_decode(b"", modality="intraoral_photo")
        self.assertIn("vacío", str(ctx.exception))

    def test_08_fail_closed_severity_service_rejects_boolean_bypass(self):
        service = FailClosedSeverityService(checkpoint_path=None, is_certified_production=True)
        self.assertTrue(service.boolean_bypass_attempted)
        self.assertFalse(service.severity_classification_enabled)
        # readiness es un dict o dataclass
        auth = service.readiness.get("clinical_deployment_authorized") if isinstance(service.readiness, dict) else service.readiness.clinical_deployment_authorized
        self.assertFalse(auth)

    def test_09_contracts_are_valid_json(self):
        contracts = [
            "contracts/patient_intraoral_schema.json",
            "contracts/patient_intraoral_example.json",
            "contracts/dentist_panoramic_schema.json",
            "contracts/dentist_panoramic_example.json"
        ]
        for c in contracts:
            p = PKG_ROOT / c
            self.assertTrue(p.exists(), f"Falta {c}")
            with open(p, "r", encoding="utf-8") as f:
                data = json.load(f)
            self.assertIsInstance(data, dict)

    def test_10_inventory_csv_matches_manifest(self):
        import csv
        csv_p = PKG_ROOT / "INVENTARIO_COMPLETO_MODELOS.csv"
        self.assertTrue(csv_p.exists())
        with open(csv_p, "r", encoding="utf-8") as f:
            reader = list(csv.DictReader(f))
        self.assertEqual(len(reader), 10)
        model_ids_csv = {r["model_id"] for r in reader}
        with open(PKG_ROOT / "manifest.json", "r", encoding="utf-8") as f:
            manifest = json.load(f)
        model_ids_json = {m["model_id"] for m in manifest["models"]}
        self.assertEqual(model_ids_csv, model_ids_json)


if __name__ == "__main__":
    unittest.main(verbosity=2)
