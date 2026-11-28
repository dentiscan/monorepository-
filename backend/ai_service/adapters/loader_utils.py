"""
backend/ai_service/adapters/loader_utils.py
Cargador aislado de módulos con espacios de nombres únicos por modelo oficial,
evitando colisiones entre paquetes homónimos ('adaptador', etc.) sin modificar
los paquetes científicos congelados.
"""

from __future__ import annotations

import importlib.util
import sys
import types
from pathlib import Path


def load_isolated_package_module(alias_pkg: str, pkg_dir: Path, submodules: list[str], target_submodule: str):
    """Carga un paquete local bajo un nombre de espacio aislado en sys.modules."""
    full_target = f"{alias_pkg}.{target_submodule}"
    if full_target in sys.modules:
        return sys.modules[full_target]

    pkg_mod = types.ModuleType(alias_pkg)
    pkg_mod.__path__ = [str(pkg_dir)]
    pkg_mod.__package__ = alias_pkg
    sys.modules[alias_pkg] = pkg_mod

    for sub in submodules:
        fq_name = f"{alias_pkg}.{sub}"
        if fq_name in sys.modules:
            continue
        file_path = pkg_dir / f"{sub}.py"
        spec = importlib.util.spec_from_file_location(fq_name, str(file_path))
        if spec is None or spec.loader is None:
            raise ImportError(f"No se pudo crear spec para {file_path}")
        mod = importlib.util.module_from_spec(spec)
        mod.__package__ = alias_pkg
        sys.modules[fq_name] = mod
        spec.loader.exec_module(mod)

    return sys.modules[full_target]
