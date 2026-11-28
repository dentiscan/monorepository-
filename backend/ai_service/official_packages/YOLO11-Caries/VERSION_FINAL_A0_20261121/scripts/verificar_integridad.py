"""
DentiScan - YOLO11-Caries
Script de Verificación Autónoma de Integridad Criptográfica del Paquete
Versión de Entrega: VERSION_FINAL_A0_20261121
"""

import sys
import json
import hashlib
from pathlib import Path

EXPECTED_BEST_BYTES: int = 19263194
EXPECTED_BEST_SHA256: str = "193e65bc076ccfd63f0cd4c5e990e57aabf0407f442ac4db472511ebae5d88af"


def compute_sha256(filepath: Path) -> str:
    """Calcula el hash SHA-256 de un archivo en bloques de 1 MiB."""
    sha = hashlib.sha256()
    with open(filepath, "rb") as f:
        while chunk := f.read(1024 * 1024):
            sha.update(chunk)
    return sha.hexdigest()


def verificar_paquete(base_dir: Path) -> bool:
    print("=" * 80)
    print("DENTISCAN — VERIFICADOR DE INTEGRIDAD DEL PAQUETE YOLO11-CARIES")
    print(f"Ruta Base del Paquete: {base_dir}")
    print("=" * 80)

    errores = []

    # 1. Comprobación del Checkpoint Oficial
    ckpt_path = base_dir / "modelo" / "best.pt"
    if not ckpt_path.is_file():
        errores.append(f"FALTA CHECKPOINT: No existe {ckpt_path}")
    else:
        size = ckpt_path.stat().st_size
        sha = compute_sha256(ckpt_path)
        print(f"\n[1] Verificación del Checkpoint 'modelo/best.pt':")
        print(f"    - Tamaño: {size:,} bytes | Esperado: {EXPECTED_BEST_BYTES:,} bytes")
        print(f"    - SHA-256: {sha}")
        print(f"    - Esperado: {EXPECTED_BEST_SHA256}")

        if size != EXPECTED_BEST_BYTES:
            errores.append(f"TAMAÑO INCORRECTO en best.pt: {size} != {EXPECTED_BEST_BYTES}")
        if sha != EXPECTED_BEST_SHA256:
            errores.append(f"HASH INCORRECTO en best.pt: {sha} != {EXPECTED_BEST_SHA256}")
        if not errores:
            print("    -> ESTADO CHECKPOINT: PASS")

    # 2. Comprobación de Manifiesto de Instalación
    manifest_path = base_dir / "MANIFIESTO_INSTALACION.json"
    if not manifest_path.is_file():
        errores.append(f"FALTA MANIFIESTO: No existe {manifest_path}")
    else:
        print(f"\n[2] Verificación del Manifiesto 'MANIFIESTO_INSTALACION.json':")
        try:
            with open(manifest_path, "r", encoding="utf-8") as f:
                manifest_data = json.load(f)
            print(f"    - Modelo: {manifest_data.get('modelo')}")
            print(f"    - Rol: {manifest_data.get('rol')}")
            print(f"    - Versión de Entrenamiento: {manifest_data.get('version_entrenamiento')}")
            print(f"    - Checkpoint Seleccionado: {manifest_data.get('checkpoint_seleccionado')}")
            print(f"    - Estado de Selección: {manifest_data.get('estado_seleccion')}")
            print(f"    - Estado de Entrega: {manifest_data.get('estado_entrega')}")
            print(f"    - Estado de Implementación Actual: {manifest_data.get('estado_implementacion_actual')}")
            print(f"    - Versión de Entrega: {manifest_data.get('version_entrega')}")
            print(f"    - Checkpoint Registrado: {manifest_data.get('checkpoint', {}).get('sha256')}")

            # Validar archivos inventariados en el manifiesto
            inventario = manifest_data.get("inventario_archivos", {})
            print(f"\n[3] Verificación de Archivos del Inventario ({len(inventario)} archivos):")
            
            for rel_path, meta in inventario.items():
                fpath = base_dir / rel_path
                if not fpath.is_file():
                    errores.append(f"ARCHIVO FALTANTE: {rel_path}")
                    print(f"    [FAIL] {rel_path} - NO ENCONTRADO")
                    continue

                actual_size = fpath.stat().st_size
                actual_sha = compute_sha256(fpath)
                exp_size = meta.get("size_bytes")
                exp_sha = meta.get("sha256")

                if actual_size != exp_size or actual_sha != exp_sha:
                    errores.append(f"DISCREPANCIA en {rel_path}: size({actual_size} vs {exp_size}), sha({actual_sha} vs {exp_sha})")
                    print(f"    [FAIL] {rel_path} - Discrepancia criptográfica")
                else:
                    print(f"    [PASS] {rel_path} ({actual_size:,} bytes)")

        except Exception as e:
            errores.append(f"ERROR AL PARSEAR MANIFIESTO: {type(e).__name__} - {e}")

    # 3. Resumen Final
    print("\n" + "=" * 80)
    if errores:
        print(f"DICTAMEN: FALLO DE INTEGRIDAD ({len(errores)} anomalías detectadas)")
        for err in errores:
            print(f"  * {err}")
        print("=" * 80)
        return False
    else:
        print("DICTAMEN: INTEGRIDAD DEL PAQUETE 100% CERTIFICADA (PASS)")
        print("Todos los archivos coinciden con el canon oficial y el manifiesto.")
        print("=" * 80)
        return True


if __name__ == "__main__":
    pkg_root = Path(__file__).resolve().parent.parent
    exito = verificar_paquete(pkg_root)
    sys.exit(0 if exito else 1)
