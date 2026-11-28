"""
Verificador portable integral de la entrega YOLO11-Findings (V29_A2_20261125).

Comprueba rutas relativas, hashes SHA-256, manifiestos, esquemas JSON v1.1.0,
ejemplos y la suite unitaria CPU (test_*_cpu.py) sin mutar archivos.
"""

from __future__ import annotations

import argparse
import contextlib
import hashlib
import json
import os
import sys
import unittest
from pathlib import Path

sys.dont_write_bytecode = True

PACKAGE_ROOT = Path(__file__).resolve().parent.parent
if str(PACKAGE_ROOT) not in sys.path:
    sys.path.insert(0, str(PACKAGE_ROOT))

from adaptador.schema_validator import validate_against_schema  # noqa: E402

EXPECTED_WEIGHTS_SHA256 = "68ffd63c0e157ae8dceedb375a674d58f30789ee552b30fbe1ae92b77a522de5"
EXPECTED_WEIGHTS_SIZE_BYTES = 20530084

REQUIRED_FILES = [
    "README_PRIMERO.md",
    "MANIFIESTO_INSTALACION.json",
    "MANIFEST_SHA256.txt",
    "modelo/best.pt",
    "modelo/METADATOS_CHECKPOINT.json",
    "modelo/LEER_ANTES_DE_USAR_PESOS.txt",
    "adaptador/__init__.py",
    "adaptador/adaptador_yolo11_findings.py",
    "adaptador/schema_validator.py",
    "adaptador/requirements_findings.txt",
    "configuracion/configuracion_inferencia_v29_a2.json",
    "configuracion/catalogo_35_clases.json",
    "configuracion/etiquetas_es_referencia.json",
    "configuracion/politica_umbrales_exploratoria.json",
    "contratos/contrato_entrada_v1_1.schema.json",
    "contratos/contrato_salida_v1_1.schema.json",
    "contratos/catalogo_errores.json",
    "contratos/ejemplo_entrada_sintetica.json",
    "contratos/ejemplo_salida_sintetica.json",
    "contratos/ejemplo_salida_parcial_sintetica.json",
    "contratos/ejemplo_salida_real_ejecucion.json",
    "documentacion/README_ARQUITECTURA_Y_TRANSFORMACIONES.md",
    "documentacion/ROL_PIPELINE_DENTISCAN.md",
    "documentacion/MODEL_CARD_METRICAS_V29.md",
    "documentacion/LIMITACIONES_CIENTIFICAS.md",
    "documentacion/GUIA_INTEGRACION_FASTAPI_FLUTTER.md",
    "evidencias/cand_a_ep12_v29_homogeneous.json",
    "evidencias/comparativa_canonica_reconciliada_4_modelos.json",
    "evidencias/exploratory_calibration_val_v29.json",
    "evidencias/test_consecutive_validations_v29_result.json",
    "evidencias/results_fase2_piloto_15epocas.csv",
    "evidencias/RESUMEN_EVIDENCIAS_RESPALDADAS.md",
    "scripts/verificar_entrega_v29_a2.py",
    "scripts/VERIFICAR_ENTREGA_PC.ps1",
    "scripts/ejemplo_inferencia_aislada.py",
    "pruebas/__init__.py",
    "pruebas/test_entrega_v29_a2_cpu.py",
    "pruebas/test_entrega_v29_a2_cuda.py",
    "pruebas/estado_arbitro_gpu_v29_a2.json",
    "pruebas/log_pruebas_cpu_v29_a2.txt",
    "pruebas/log_pruebas_cuda_v29_a2.txt",
]


def sha256_file(path: Path) -> tuple[int, str]:
    digest = hashlib.sha256()
    size = 0
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            size += len(chunk)
            digest.update(chunk)
    return size, digest.hexdigest().lower()


def verify_delivery(run_unit_tests: bool = True) -> dict:
    errors: list[str] = []

    for rel in REQUIRED_FILES:
        target = PACKAGE_ROOT / rel
        if not target.is_file():
            errors.append(f"Archivo requerido faltante: {rel}")
        elif target.stat().st_size == 0:
            errors.append(f"Archivo vacio prohibido: {rel}")

    ckpt_path = PACKAGE_ROOT / "modelo" / "best.pt"
    if ckpt_path.is_file():
        sz, actual_sha = sha256_file(ckpt_path)
        if sz != EXPECTED_WEIGHTS_SIZE_BYTES or actual_sha != EXPECTED_WEIGHTS_SHA256:
            errors.append(f"Hash o tamano de best.pt invalido: size={sz}, sha={actual_sha}")

    manifest_txt = PACKAGE_ROOT / "MANIFEST_SHA256.txt"
    manifest_entries: dict[str, str] = {}
    if manifest_txt.is_file():
        for lineno, raw_line in enumerate(manifest_txt.read_text(encoding="utf-8").splitlines(), start=1):
            line = raw_line.strip()
            if not line:
                continue
            parts = line.split("  ", 1)
            if len(parts) != 2 or not parts[0].strip() or not parts[1].strip():
                errors.append(f"Linea malformada en MANIFEST_SHA256.txt:{lineno}")
                continue
            expected_h, rel_posix = parts[0].strip().lower(), parts[1].strip()
            if rel_posix == "MANIFEST_SHA256.txt":
                errors.append("MANIFEST_SHA256.txt no debe incluirse a si mismo.")
                continue
            fpath = PACKAGE_ROOT / rel_posix
            if not fpath.is_file():
                errors.append(f"Archivo listado en MANIFEST_SHA256.txt ausente: {rel_posix}")
                continue
            _, real_h = sha256_file(fpath)
            if real_h != expected_h:
                errors.append(f"SHA-256 divergente en MANIFEST_SHA256.txt para {rel_posix}")
            manifest_entries[rel_posix] = real_h

        disk_files = sorted(
            p.relative_to(PACKAGE_ROOT).as_posix()
            for p in PACKAGE_ROOT.rglob("*")
            if p.is_file()
            and p.relative_to(PACKAGE_ROOT).as_posix() != "MANIFEST_SHA256.txt"
            and "__pycache__" not in p.parts
            and p.suffix != ".pyc"
        )
        missing_in_manifest = [f for f in disk_files if f not in manifest_entries]
        if missing_in_manifest:
            errors.append(f"Archivos sin hash en MANIFEST_SHA256.txt: {missing_in_manifest}")

    install_manifest_path = PACKAGE_ROOT / "MANIFIESTO_INSTALACION.json"
    if install_manifest_path.is_file():
        install_doc = json.loads(install_manifest_path.read_text(encoding="utf-8"))
        for item in install_doc.get("archivos_carga_util", []):
            rel_p = item.get("ruta_relativa", "")
            fpath = PACKAGE_ROOT / rel_p
            if not fpath.is_file():
                errors.append(f"Archivo faltante segun MANIFIESTO_INSTALACION.json: {rel_p}")
                continue
            fsize, fhash = sha256_file(fpath)
            if fsize != item.get("tamano_bytes") or fhash != item.get("sha256"):
                errors.append(f"Hash/tamano divergente en MANIFIESTO_INSTALACION.json: {rel_p}")

    input_schema = json.loads((PACKAGE_ROOT / "contratos" / "contrato_entrada_v1_1.schema.json").read_text(encoding="utf-8"))
    output_schema = json.loads((PACKAGE_ROOT / "contratos" / "contrato_salida_v1_1.schema.json").read_text(encoding="utf-8"))
    in_ex = json.loads((PACKAGE_ROOT / "contratos" / "ejemplo_entrada_sintetica.json").read_text(encoding="utf-8"))
    out_syn = json.loads((PACKAGE_ROOT / "contratos" / "ejemplo_salida_sintetica.json").read_text(encoding="utf-8"))
    out_par = json.loads((PACKAGE_ROOT / "contratos" / "ejemplo_salida_parcial_sintetica.json").read_text(encoding="utf-8"))
    out_real = json.loads((PACKAGE_ROOT / "contratos" / "ejemplo_salida_real_ejecucion.json").read_text(encoding="utf-8"))
    validate_against_schema(in_ex, input_schema)
    validate_against_schema(out_syn, output_schema)
    validate_against_schema(out_par, output_schema)
    validate_against_schema(out_real, output_schema)

    test_summary = None
    if run_unit_tests:
        os.environ.setdefault("CUDA_VISIBLE_DEVICES", "")
        suite = unittest.defaultTestLoader.discover(
            start_dir=str(PACKAGE_ROOT / "pruebas"),
            pattern="test_*_cpu.py",
            top_level_dir=str(PACKAGE_ROOT),
        )
        runner = unittest.TextTestRunner(verbosity=2)
        with contextlib.redirect_stdout(sys.stderr):
            res = runner.run(suite)
        test_summary = {
            "tests_run": res.testsRun,
            "failures": len(res.failures),
            "errors": len(res.errors),
            "skipped": len(res.skipped),
            "was_successful": res.wasSuccessful(),
        }
        if not res.wasSuccessful():
            errors.append(f"Fallaron pruebas unitarias CPU: {test_summary}")

    if errors:
        raise RuntimeError("VERIFICACION FALLIDA:\n- " + "\n- ".join(errors))

    return {
        "status": "OK",
        "package_version": PACKAGE_ROOT.name,
        "contract_schema_version": "1.1.0",
        "weights_sha256": EXPECTED_WEIGHTS_SHA256,
        "manifest_entries_verified": len(manifest_entries),
        "schemas_verified": 4,
        "cpu_unit_tests": test_summary,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Verificador portable YOLO11-Findings V29_A2")
    parser.add_argument("--no-tests", action="store_true", help="Verificar solo archivos, manifiestos y esquemas JSON")
    args = parser.parse_args()
    summary = verify_delivery(run_unit_tests=not args.no_tests)
    print(json.dumps(summary, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
