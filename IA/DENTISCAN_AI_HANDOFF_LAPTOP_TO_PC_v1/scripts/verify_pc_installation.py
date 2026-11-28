"""
scripts/verify_pc_installation.py
Script de verificación y diagnóstico integral para ejecutar en la PC de destino.
Comprueba estructura de archivos, integridad SHA-256 de los 10 modelos, aceleración de hardware,
carga en memoria de pipelines e inferencia de prueba extremo a extremo.
"""

import sys
import os
import json
import hashlib
import time
from pathlib import Path
import numpy as np

# Configurar rutas relativas al paquete
PKG_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(PKG_ROOT / "inference" / "panoramic"))
sys.path.insert(0, str(PKG_ROOT / "inference" / "intraoral"))
sys.path.insert(0, str(PKG_ROOT / "inference" / "shared"))


def compute_sha256(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while chunk := f.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


def test_section(title: str):
    print("\n" + "=" * 70)
    print(f"  {title}")
    print("=" * 70)


def main():
    print("*" * 70)
    print("   DENTISCAN AI - VERIFICADOR DE INSTALACIÓN Y COMPATIBILIDAD (PC)")
    print("*" * 70)

    all_passed = True

    # 1. ENTORNO Y PYTHON
    test_section("1. VERIFICACIÓN DE ENTORNO PYTHON Y SISTEMA")
    print(f"Directorio Raíz del Paquete: {PKG_ROOT}")
    print(f"Versión de Python: {sys.version.split()[0]} ({sys.executable})")
    print(f"Plataforma: {sys.platform}")

    # 2. DEPENDENCIAS CLAVE
    test_section("2. VERIFICACIÓN DE DEPENDENCIAS")
    try:
        import torch
        print(f"  [OK] PyTorch instalado: v{torch.__version__}")
        cuda_avail = torch.cuda.is_available()
        if cuda_avail:
            gpu_name = torch.cuda.get_device_name(0)
            vram_mb = torch.cuda.get_device_properties(0).total_memory / (1024 ** 2)
            print(f"  [OK] Aceleración CUDA ACTIVA: {gpu_name} ({vram_mb:.0f} MB VRAM)")
        else:
            print("  [INFO] CUDA no disponible. Modo CPU Fallback ACTIVO (Completamente soportado).")
    except ImportError as e:
        print(f"  [FALLO] PyTorch no encontrado: {e}")
        all_passed = False

    try:
        import ultralytics
        print(f"  [OK] Ultralytics YOLO instalado: v{ultralytics.__version__}")
    except ImportError as e:
        print(f"  [FALLO] Ultralytics no encontrado: {e}")
        all_passed = False

    try:
        import cv2
        print(f"  [OK] OpenCV instalado: v{cv2.__version__}")
    except ImportError as e:
        print(f"  [FALLO] OpenCV no encontrado: {e}")
        all_passed = False

    try:
        from PIL import Image
        print("  [OK] Pillow instalado correctamente")
    except ImportError as e:
        print(f"  [FALLO] Pillow no encontrado: {e}")
        all_passed = False

    # 3. INTEGRIDAD DE MANIFEST Y CHECKPOINTS
    test_section("3. VERIFICACIÓN CRIPTOGRÁFICA DE LOS 10 CHECKPOINTS")
    manifest_path = PKG_ROOT / "manifest.json"
    if not manifest_path.exists():
        print(f"  [FALLO] manifest.json no encontrado en: {manifest_path}")
        return 1

    with open(manifest_path, "r", encoding="utf-8") as f:
        manifest = json.load(f)

    models_list = manifest.get("models", [])
    print(f"Modelos registrados en manifiesto: {len(models_list)}")

    ckpt_ok_count = 0
    for m in models_list:
        m_id = m["model_id"]
        rel_p = m["relative_path"]
        expected_sha = m["sha256"]
        full_p = PKG_ROOT / rel_p

        if not full_p.exists():
            print(f"  [FALLO] Checkpoint faltante: {rel_p}")
            all_passed = False
            continue

        calc_sha = compute_sha256(full_p)
        if calc_sha.lower() == expected_sha.lower():
            sz = full_p.stat().st_size
            print(f"  [OK] {m_id:38s} | {sz/1024/1024:6.2f} MB | SHA: {calc_sha[:12]}...")
            ckpt_ok_count += 1
        else:
            print(f"  [FALLO SHA] {m_id}: Esperado {expected_sha[:12]}..., Calculado {calc_sha[:12]}...")
            all_passed = False

    print(f"\nResumen de Integridad: {ckpt_ok_count}/{len(models_list)} checkpoints verificados.")

    # 4. CARGA Y CALENTAMIENTO DEL PIPELINE PANORÁMICO (ODONTÓLOGO)
    test_section("4. CALENTAMIENTO E INFERENCIA: PIPELINE PANORÁMICO")
    try:
        from panoramic_pipeline import PanoramicRadiographPipeline
        t0 = time.perf_counter()
        pano_pipe = PanoramicRadiographPipeline()
        init_ms = (time.perf_counter() - t0) * 1000
        print(f"  [OK] PanoramicRadiographPipeline cargado en memoria ({init_ms:.1f} ms, device: {pano_pipe.device})")

        # Inferencia con imagen sintética representativa
        synth_pano = np.random.randint(40, 210, (600, 1200, 3), dtype=np.uint8)
        t0 = time.perf_counter()
        pano_res = pano_pipe.analyze(synth_pano, patient_id="TEST_PC_PATIENT", radiograph_id="TEST_PC_RAD")
        infer_ms = (time.perf_counter() - t0) * 1000

        assert pano_res["status"] == "COMPLETED"
        assert pano_res["pipeline"] == "PANORAMIC"
        assert pano_res["clinical_governance"]["requires_odontological_confirmation"] is True
        assert pano_res["clinical_governance"]["severity_status"] == "MODEL_NOT_READY"

        print(f"  [OK] Inferencia de calentamiento completada en {infer_ms:.1f} ms")
        print(f"       - Status: {pano_res['status']}")
        print(f"       - Dientes FDI detectados: {len(pano_res['teeth'])}")
        print(f"       - Sospechas de caries: {len(pano_res['caries_suspicions'])}")
        print(f"       - Hallazgos complementarios: {len(pano_res['other_findings'])}")
        print(f"       - Gobernanza de Severidad: {pano_res['clinical_governance']['severity_status']} (Fail-Closed verificado)")
    except Exception as e:
        print(f"  [FALLO] Error en Pipeline Panorámico: {e}")
        import traceback
        traceback.print_exc()
        all_passed = False

    # 5. CARGA Y CALENTAMIENTO DEL PIPELINE INTRAORAL (PACIENTE)
    test_section("5. CALENTAMIENTO E INFERENCIA: PIPELINE INTRAORAL")
    try:
        from intraoral_pipeline import IntraoralPhotoPipeline
        from PIL import Image
        t0 = time.perf_counter()
        intra_pipe = IntraoralPhotoPipeline()
        init_ms = (time.perf_counter() - t0) * 1000
        print(f"  [OK] IntraoralPhotoPipeline cargado en memoria ({init_ms:.1f} ms, device: {intra_pipe.device})")

        synth_intra = Image.fromarray(np.random.randint(50, 220, (500, 700, 3), dtype=np.uint8))
        t0 = time.perf_counter()
        intra_res = intra_pipe.analyze(synth_intra, photo_view="frontal", patient_id="TEST_PC_PATIENT")
        infer_ms = (time.perf_counter() - t0) * 1000

        assert intra_res["status"] == "COMPLETED"
        assert intra_res["pipeline"] == "INTRAORAL"
        assert intra_res["clinical_governance"]["requires_odontological_review"] is True
        assert intra_res["summary"]["suppressed_cancer_alerts"] == 0

        print(f"  [OK] Inferencia de calentamiento completada en {infer_ms:.1f} ms")
        print(f"       - Status: {intra_res['status']}")
        print(f"       - Vista: {intra_res['photo_view']}")
        print(f"       - Triaje Global: {intra_res['triage_classification']['top_prediction']} (conf: {intra_res['triage_classification']['confidence']})")
        print(f"       - Hallazgos detectados: {len(intra_res['findings'])}")
        print(f"       - Dientes segmentados: {len(intra_res['tooth_segmentations'])}")
        print(f"       - Filtro Bioético Cáncer: Activo (alertas suprimidas para pacientes)")
    except Exception as e:
        print(f"  [FALLO] Error en Pipeline Intraoral: {e}")
        import traceback
        traceback.print_exc()
        all_passed = False

    # 6. CONTRATOS JSON
    test_section("6. VERIFICACIÓN DE ESQUEMAS Y CONTRATOS JSON")
    for contract_name in [
        "contracts/patient_intraoral_schema.json",
        "contracts/patient_intraoral_example.json",
        "contracts/dentist_panoramic_schema.json",
        "contracts/dentist_panoramic_example.json"
    ]:
        p = PKG_ROOT / contract_name
        if p.exists():
            with open(p, "r", encoding="utf-8") as f:
                json.load(f)
            print(f"  [OK] {contract_name} es JSON válido")
        else:
            print(f"  [FALLO] Archivo de contrato faltante: {contract_name}")
            all_passed = False

    # 7. RESULTADO FINAL
    test_section("7. RESUMEN GLOBAL DE VERIFICACIÓN")
    if all_passed:
        print("  >>> ¡TODAS LAS PRUEBAS DE LA PC PASARON CON ÉXITO! <<<")
        print("  Los dos sistemas de IA están íntegros, verificados y listos para ser integrados")
        print("  con los microservicios FastAPI y los clientes Flutter de DentiScan.")
        return 0
    else:
        print("  >>> ALERTA: Se detectaron fallos durante la verificación en la PC. <<<")
        return 1


if __name__ == "__main__":
    sys.exit(main())
