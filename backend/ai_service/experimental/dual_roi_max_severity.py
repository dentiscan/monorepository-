"""
dual_roi_max_severity.py
========================
Implementación de las políticas experimentales candidatas recomendadas por odontólogo:
  1. Histórica V1–V4: `DUAL_ROI_MAX_SEVERITY_V1`
     Regla: suggested_severity = max(severity_a, severity_b)
  2. Nueva predeterminada QA V5: `DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1`
     Regla:
       - Prioridad 1: seleccionar la predicción con mayor confianza original sin redondear.
       - Prioridad 2: si confidence_a == confidence_b exactamente, seleccionar max(severity_a, severity_b).

Orden ordinal: D0 < D1 < D2 < D3 < D4.

Modos de contrato explícitos y diferenciados:
1. `CONTRACT_MODE_LIVE_STRICT` (`"LIVE_STRICT"`, obligatorio en ejecución experimental en vivo):
   Exige de forma fail-closed (`DualRoiContractError` ante ausencia o incoherencia):
   - Identificador de radiografía (`radiograph_id`) idéntico en cabecera y ambas ramas.
   - Hash SHA-256 de 64 hex del raster original (`reference_raster_sha256`) idéntico en ambas ramas.
   - Identificador del análisis (`analysis_id` y `analysis_run_id`) consistente en ambas ramas.
   - Identificador de detección (`detection_id`) idéntico en ambas ramas.
   - Identificador (`roi_id`) distinto entre A y B y hash `roi_sha256` (64 hex) en cada ROI válido.
   - Dimensiones `dimensions_wh` enteras válidas según contrato A3.2 (`min >= 32 px`, sin aspecto panorámico).
   - Versión (`OFFICIAL_CLASSIFIER_VERSION`) y hash real (`OFFICIAL_CLASSIFIER_SHA256`) del clasificador.
   - Predicciones y diccionario `softmax_probabilities` válido (`D0..D4` finitas, [0, 1], suma ~ 1.0,
     consistente con `predicted_class`, `predicted_index` y `confidence`).
   - Asociación dental confirmada para emitir clasificación (si no, abstención segura o error si faltan metadatos).
2. `CONTRACT_MODE_RETROSPECTIVE` (`"RETROSPECTIVE_HISTORICAL"`):
   Exclusivo para reevaluar registros históricos congelados de V3.1/V3.2 sin fabricar
   campos ausentes en los archivos históricos originales, conservando validación de
   dimensiones, inferencias válidas, consistencia cuando el campo existe y asociación FDI.
"""

from __future__ import annotations

import math
import re
from typing import Any, Dict, Optional, Tuple

SEVERITY_ORDER: Tuple[str, ...] = ("D0", "D1", "D2", "D3", "D4")
CLASS_TO_IDX: Dict[str, int] = {c: i for i, c in enumerate(SEVERITY_ORDER)}

POLICY_DUAL_ROI_MAX_SEVERITY_V1 = "DUAL_ROI_MAX_SEVERITY_V1"
POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1 = "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1"
POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_VERSION = "1.0.0"
DEFAULT_QA_EXPERIMENTAL_POLICY = POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1
POLICY_DUAL_CONCORDANT_ABSTAIN = "DUAL_CONCORDANT_OR_ABSTAIN_ON_MAJOR_DISCREPANCY"
DEFAULT_EXPERIMENTAL_PAIR = ("A_Tooth_Crown65", "E_AttUNet_Mask_20pct")

SELECTION_REASON_HIGHER_CONFIDENCE_A = "HIGHER_CONFIDENCE_A"
SELECTION_REASON_HIGHER_CONFIDENCE_B = "HIGHER_CONFIDENCE_B"
SELECTION_REASON_EQUAL_CONF_HIGHER_SEV_A = "EQUAL_CONFIDENCE_HIGHER_SEVERITY_A"
SELECTION_REASON_EQUAL_CONF_HIGHER_SEV_B = "EQUAL_CONFIDENCE_HIGHER_SEVERITY_B"
SELECTION_REASON_EXACT_AGREEMENT = "EXACT_AGREEMENT"
SELECTION_REASON_ABSTAINED = "ABSTAINED"

CONTRACT_MODE_LIVE_STRICT = "LIVE_STRICT"
CONTRACT_MODE_RETROSPECTIVE = "RETROSPECTIVE_HISTORICAL"
VALID_CONTRACT_MODES = frozenset({CONTRACT_MODE_LIVE_STRICT, CONTRACT_MODE_RETROSPECTIVE})

CONFIRMED_ASSOC_STATUSES = frozenset({"CONFIRMED", "CONFIRMED_SINGLE", "DOMINANT_WITH_NEIGHBORS"})

OFFICIAL_CLASSIFIER_VERSION = "VERSION_A3_2_INTEGRACION_20261122"
OFFICIAL_CLASSIFIER_SHA256 = "6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc"

_SHA256_RE = re.compile(r"^[a-fA-F0-9]{64}$")


class DualRoiContractError(ValueError):
    """Error fail-closed ante metadatos incompletos, inconsistentes, falsificados o cruzados en ejecución en vivo."""


def ordinal_severity_diff(sev_a: Optional[str], sev_b: Optional[str]) -> Optional[int]:
    """Calcula la diferencia absoluta ordinal |idx(a) - idx(b)| en D0..D4."""
    if sev_a not in CLASS_TO_IDX or sev_b not in CLASS_TO_IDX:
        return None
    return abs(CLASS_TO_IDX[sev_a] - CLASS_TO_IDX[sev_b])


def _is_nonempty_str(val: Any) -> bool:
    return isinstance(val, str) and bool(val.strip())


def _is_sha256_hex(val: Any) -> bool:
    return isinstance(val, str) and bool(_SHA256_RE.match(val.strip()))


def _validate_dimensions_a32(dims: Any, acceptance_status: str, strategy_name: str, strict: bool) -> Optional[str]:
    """Valida dimensiones [w, h] conforme contrato A3.2 (>= 32 px y sin aspecto panorámico)."""
    if not isinstance(dims, (list, tuple)) or len(dims) != 2:
        if strict:
            raise DualRoiContractError(f"{strategy_name}: dimensions_wh faltante o inválido ({dims!r}).")
        return f"INVALID_DIMENSIONS_{strategy_name}"
    try:
        cw, ch = int(dims[0]), int(dims[1])
    except (TypeError, ValueError) as exc:
        if strict:
            raise DualRoiContractError(f"{strategy_name}: dimensions_wh no numérico ({dims!r}).") from exc
        return f"INVALID_DIMENSIONS_{strategy_name}"
    if cw <= 0 or ch <= 0:
        if strict:
            raise DualRoiContractError(f"{strategy_name}: dimensions_wh no positivo ({cw}x{ch}).")
        return f"INVALID_DIMENSIONS_{strategy_name}"

    min_dim = min(cw, ch)
    max_dim = max(cw, ch)
    ar = max_dim / max(1, min_dim)
    if min_dim < 32:
        if strict and acceptance_status.startswith("ACCEPTED"):
            raise DualRoiContractError(
                f"{strategy_name}: incoherencia A3.2 ({cw}x{ch} < 32 px marcado como {acceptance_status})."
            )
        return f"REJECTED_LT_32PX_A3_2_CONTRACT_{strategy_name}"
    if max_dim >= 1600 and ar > 1.8:
        if strict and acceptance_status.startswith("ACCEPTED"):
            raise DualRoiContractError(
                f"{strategy_name}: imagen panorámica ({cw}x{ch}, AR={ar:.2f}) marcada como {acceptance_status}."
            )
        return f"REJECTED_PANORAMIC_ASPECT_{strategy_name}"
    return None


def _validate_inference_payload(inf: Any, strategy_name: str, strict: bool) -> Optional[str]:
    """Valida predicción ordinal y distribución de probabilidades Softmax D0..D4."""
    if not isinstance(inf, dict):
        if strict:
            raise DualRoiContractError(f"{strategy_name}: bloque 'inference' ausente o no es dict.")
        return f"MISSING_INFERENCE_{strategy_name}"

    pred_cls = inf.get("predicted_class")
    if pred_cls not in CLASS_TO_IDX:
        if strict:
            raise DualRoiContractError(f"{strategy_name}: predicted_class inválido ({pred_cls!r}).")
        return f"INVALID_PREDICTED_CLASS_{strategy_name}"

    probs = inf.get("softmax_probabilities")
    if not isinstance(probs, dict):
        if strict:
            raise DualRoiContractError(f"{strategy_name}: softmax_probabilities obligatorio ausente.")
        return f"MISSING_PROBS_{strategy_name}"

    missing_classes = [c for c in SEVERITY_ORDER if c not in probs]
    if missing_classes:
        if strict:
            raise DualRoiContractError(f"{strategy_name}: softmax_probabilities omite clases {missing_classes}.")
        return f"INCOMPLETE_PROBS_{strategy_name}"

    prob_vals: Dict[str, float] = {}
    for c in SEVERITY_ORDER:
        try:
            v = float(probs[c])
        except (TypeError, ValueError) as exc:
            if strict:
                raise DualRoiContractError(f"{strategy_name}: probabilidad no numérica para {c}: {probs[c]!r}.") from exc
            return f"INVALID_PROB_VALUE_{strategy_name}"
        if not math.isfinite(v) or v < -1e-6 or v > 1.0 + 1e-6:
            if strict:
                raise DualRoiContractError(f"{strategy_name}: probabilidad fuera de [0,1] para {c}: {v}.")
            return f"OUT_OF_RANGE_PROB_{strategy_name}"
        prob_vals[c] = v

    prob_sum = sum(prob_vals.values())
    if abs(prob_sum - 1.0) > 1e-2:
        if strict:
            raise DualRoiContractError(f"{strategy_name}: suma de probabilidades ({prob_sum:.4f}) != 1.0.")
        return f"INVALID_PROB_SUM_{strategy_name}"

    argmax_cls = max(SEVERITY_ORDER, key=lambda c: prob_vals[c])
    if strict and argmax_cls != pred_cls:
        raise DualRoiContractError(
            f"{strategy_name}: predicted_class ({pred_cls}) discrepa con argmax(softmax) ({argmax_cls})."
        )
    raw_conf = inf.get("confidence")
    if raw_conf is not None:
        try:
            conf_f = float(raw_conf)
        except (TypeError, ValueError) as exc:
            if strict:
                raise DualRoiContractError(f"{strategy_name}: confidence no numérico ({raw_conf!r}).") from exc
            return f"INVALID_CONFIDENCE_{strategy_name}"
        if not math.isfinite(conf_f) or conf_f < -1e-6 or conf_f > 1.0 + 1e-6:
            if strict:
                raise DualRoiContractError(f"{strategy_name}: confidence fuera de [0,1] ({conf_f}).")
            return f"OUT_OF_RANGE_CONFIDENCE_{strategy_name}"
        if abs(conf_f - prob_vals[pred_cls]) > 1e-4:
            if strict:
                raise DualRoiContractError(
                    f"{strategy_name}: confidence ({conf_f}) discrepa con softmax_probabilities[{pred_cls}] ({prob_vals[pred_cls]})."
                )
            return f"INCONSISTENT_CONFIDENCE_{strategy_name}"
    if strict:
        pred_idx = inf.get("predicted_index")
        if pred_idx != CLASS_TO_IDX[pred_cls]:
            raise DualRoiContractError(
                f"{strategy_name}: predicted_index ({pred_idx!r}) != índice esperado ({CLASS_TO_IDX[pred_cls]})."
            )
    return None


def _validate_live_branch_provenance(
    branch_eval: Dict[str, Any],
    strategy_name: str,
    *,
    expect_inference: bool,
) -> None:
    """Valida metadatos obligatorios de procedencia y clasificador en ejecución en vivo."""
    for req_str in ("radiograph_id", "analysis_id", "analysis_run_id", "detection_id", "roi_id"):
        if not _is_nonempty_str(branch_eval.get(req_str)):
            raise DualRoiContractError(f"{strategy_name}: campo obligatorio '{req_str}' ausente o vacío en LIVE_STRICT.")

    if not _is_sha256_hex(branch_eval.get("reference_raster_sha256")):
        raise DualRoiContractError(
            f"{strategy_name}: 'reference_raster_sha256' inválido o ausente en LIVE_STRICT."
        )

    cls_ver = branch_eval.get("classifier_version")
    if cls_ver != OFFICIAL_CLASSIFIER_VERSION:
        raise DualRoiContractError(
            f"{strategy_name}: classifier_version inválido ({cls_ver!r} != {OFFICIAL_CLASSIFIER_VERSION!r})."
        )

    cls_sha = str(branch_eval.get("checkpoint_sha256") or branch_eval.get("classifier_sha256") or "").strip().lower()
    if cls_sha != OFFICIAL_CLASSIFIER_SHA256:
        raise DualRoiContractError(
            f"{strategy_name}: classifier checkpoint SHA-256 inválido ({cls_sha!r} != {OFFICIAL_CLASSIFIER_SHA256})."
        )

    if expect_inference and not _is_sha256_hex(branch_eval.get("roi_sha256")):
        raise DualRoiContractError(f"{strategy_name}: 'roi_sha256' SHA-256 inválido o ausente en ROI activo.")


def _extract_valid_branch(
    branch_eval: Optional[Dict[str, Any]],
    strategy_name: str,
    *,
    contract_mode: str,
) -> Tuple[Optional[Dict[str, Any]], Optional[str]]:
    strict = contract_mode == CONTRACT_MODE_LIVE_STRICT
    if branch_eval is None or not isinstance(branch_eval, dict):
        if strict:
            raise DualRoiContractError(f"{strategy_name}: diccionario de evaluación ausente en LIVE_STRICT.")
        return None, f"MISSING_BRANCH_{strategy_name}"

    acc = str(branch_eval.get("acceptance_status") or "").strip()
    is_non_eligible_status = (
        branch_eval.get("applicable") is False
        or acc == "NO_APLICABLE"
        or (acc and not acc.startswith("ACCEPTED"))
    )

    if strict:
        _validate_live_branch_provenance(
            branch_eval,
            strategy_name,
            expect_inference=not is_non_eligible_status,
        )

    if branch_eval.get("applicable") is False or acc == "NO_APLICABLE":
        return None, f"NOT_APPLICABLE_{strategy_name}"
    if acc and not acc.startswith("ACCEPTED"):
        # Aunque sea REJECTED_LT_32PX, si tiene dimensiones deben ser coherentes en LIVE_STRICT
        if "dimensions_wh" in branch_eval and branch_eval["dimensions_wh"] is not None:
            _validate_dimensions_a32(branch_eval["dimensions_wh"], acc, strategy_name, strict=strict)
        return None, f"{acc}_{strategy_name}"

    if strict and not acc:
        raise DualRoiContractError(f"{strategy_name}: acceptance_status obligatorio ausente en LIVE_STRICT.")

    dim_err = _validate_dimensions_a32(branch_eval.get("dimensions_wh"), acc, strategy_name, strict=strict)
    if dim_err:
        return None, dim_err

    inf_err = _validate_inference_payload(branch_eval.get("inference"), strategy_name, strict=strict)
    if inf_err:
        return None, inf_err

    return branch_eval, None


def _branch_trace_snapshot(
    branch_eval: Optional[Dict[str, Any]],
    strategy_name: str,
) -> Dict[str, Any]:
    if not isinstance(branch_eval, dict):
        return {
            "strategy": strategy_name,
            "roi_id": None,
            "roi_sha256": None,
            "orig_coords_xyxy": None,
            "dimensions_wh": None,
            "acceptance_status": "MISSING",
            "predicted_class": None,
            "confidence_uncalibrated": None,
            "softmax_probabilities": None,
        }
    inf = branch_eval.get("inference") or {}
    return {
        "strategy": strategy_name,
        "roi_id": branch_eval.get("roi_id"),
        "roi_sha256": branch_eval.get("roi_sha256"),
        "orig_coords_xyxy": branch_eval.get("orig_coords_xyxy") or branch_eval.get("bbox_xyxy"),
        "dimensions_wh": branch_eval.get("dimensions_wh"),
        "acceptance_status": branch_eval.get("acceptance_status"),
        "generation_mode": branch_eval.get("generation_mode"),
        "predicted_class": inf.get("predicted_class"),
        "confidence_uncalibrated": inf.get("confidence"),
        "softmax_probabilities": inf.get("softmax_probabilities"),
        "is_calibrated": False,
    }


def _concordance_metadata(idx_a: int, idx_b: int) -> Tuple[str, bool, str]:
    diff = abs(idx_a - idx_b)
    if diff == 0:
        return "EXACT_AGREEMENT", False, "NONE_EQUAL"
    direction = "ELEVATED_BY_ROI_B" if idx_b > idx_a else "ELEVATED_BY_ROI_A"
    if diff == 1:
        return "MINOR_DISCREPANCY_1_GRADE", False, direction
    return "MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW", True, direction


def _verify_cross_entity_identity(
    roi_a_eval: Optional[Dict[str, Any]],
    roi_b_eval: Optional[Dict[str, Any]],
    *,
    contract_mode: str,
    radiograph_id: Optional[str],
    reference_raster_sha256: Optional[str],
    analysis_id: Optional[str],
    analysis_run_id: Optional[str],
    detection_id: Optional[str],
) -> Optional[str]:
    """
    Garantiza que ROI A y ROI B pertenecen exactamente a la misma radiografía, raster,
    análisis y detección. En LIVE_STRICT exige coincidencia obligatoria y lanza
    DualRoiContractError ante cualquier cruce o falta de identificador.
    """
    strict = contract_mode == CONTRACT_MODE_LIVE_STRICT
    branches = [b for b in (roi_a_eval, roi_b_eval) if isinstance(b, dict)]

    if strict:
        for param_name, param_val in (
            ("radiograph_id", radiograph_id),
            ("analysis_id", analysis_id),
            ("analysis_run_id", analysis_run_id),
            ("detection_id", detection_id),
        ):
            if not _is_nonempty_str(param_val):
                raise DualRoiContractError(f"Parámetro LIVE_STRICT obligatorio '{param_name}' ausente o vacío.")
        if not _is_sha256_hex(reference_raster_sha256):
            raise DualRoiContractError("Parámetro LIVE_STRICT obligatorio 'reference_raster_sha256' inválido.")

        checks = [
            ("radiograph_id", radiograph_id),
            ("reference_raster_sha256", reference_raster_sha256.strip().lower()),
            ("analysis_id", analysis_id),
            ("analysis_run_id", analysis_run_id),
            ("detection_id", detection_id),
        ]
        for b in branches:
            for fld, expected in checks:
                got = b.get(fld)
                got_norm = got.strip().lower() if isinstance(got, str) and fld == "reference_raster_sha256" else got
                if got_norm != expected:
                    raise DualRoiContractError(
                        f"Inconsistencia LIVE_STRICT en '{fld}': rama={got_norm!r} != esperado={expected!r}."
                    )
        if len(branches) == 2 and branches[0].get("roi_id") == branches[1].get("roi_id"):
            raise DualRoiContractError(
                f"ROI A y ROI B comparten el mismo roi_id ({branches[0].get('roi_id')}); deben ser recortes independientes."
            )
        return None

    # Modo retrospectivo: no fabrica campos faltantes, pero falla cerrado si existen valores distintos
    if len(branches) == 2:
        for fld in ("detection_id", "reference_raster_sha256", "radiograph_id", "analysis_run_id", "analysis_id"):
            va, vb = branches[0].get(fld), branches[1].get(fld)
            if va and vb and va != vb:
                return f"{fld.upper()}_MISMATCH ({va} != {vb})"
    return None


def evaluate_dual_roi_max_severity_v1(
    roi_a_eval: Optional[Dict[str, Any]],
    roi_b_eval: Optional[Dict[str, Any]],
    *,
    contract_mode: str = CONTRACT_MODE_LIVE_STRICT,
    roi_a_strategy: str = "A_Tooth_Crown65",
    roi_b_strategy: str = "E_AttUNet_Mask_20pct",
    radiograph_id: Optional[str] = None,
    reference_raster_sha256: Optional[str] = None,
    analysis_id: Optional[str] = None,
    analysis_run_id: Optional[str] = None,
    detection_id: Optional[str] = None,
    associated_fdi: Optional[str] = None,
    fdi_assoc_status: Optional[str] = None,
    require_confirmed_association: bool = True,
    fallback_used: bool = False,
    fallback_reason: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Aplica la política candidata DUAL_ROI_MAX_SEVERITY_V1 sobre dos evaluaciones independientes
    de EfficientNet-B0 A3.2 (ROI A dental y ROI B focal) aplicando el modo de contrato seleccionado:
      - `LIVE_STRICT`: validación criptográfica e identitaria obligatoria (lanza DualRoiContractError si falla).
      - `RETROSPECTIVE_HISTORICAL`: evaluación sobre artefactos V3.1/V3.2 sin inventar metadatos ausentes.
    """
    if contract_mode not in VALID_CONTRACT_MODES:
        raise DualRoiContractError(f"contract_mode inválido: {contract_mode!r}")

    mismatch_err = _verify_cross_entity_identity(
        roi_a_eval,
        roi_b_eval,
        contract_mode=contract_mode,
        radiograph_id=radiograph_id,
        reference_raster_sha256=reference_raster_sha256,
        analysis_id=analysis_id,
        analysis_run_id=analysis_run_id,
        detection_id=detection_id,
    )

    valid_a, err_a = _extract_valid_branch(roi_a_eval, roi_a_strategy, contract_mode=contract_mode)
    valid_b, err_b = _extract_valid_branch(roi_b_eval, roi_b_strategy, contract_mode=contract_mode)

    assoc_eff = fdi_assoc_status
    if assoc_eff is None and isinstance(roi_a_eval, dict):
        assoc_eff = roi_a_eval.get("fdi_assoc_status")

    assoc_ok = (not require_confirmed_association) or (assoc_eff in CONFIRMED_ASSOC_STATUSES)

    abstention_reason: Optional[str] = None
    if mismatch_err:
        abstention_reason = f"ABSTAINED_{mismatch_err}"
    elif err_a or err_b:
        parts = [p for p in (err_a, err_b) if p]
        abstention_reason = "ABSTAINED_" + "__AND__".join(parts)
    elif not assoc_ok:
        abstention_reason = f"ABSTAINED_UNCONFIRMED_LESION_ASSOCIATION ({assoc_eff or 'NONE'})"

    snap_a = _branch_trace_snapshot(roi_a_eval, roi_a_strategy)
    snap_b = _branch_trace_snapshot(roi_b_eval, roi_b_strategy)
    snap_b["fallback_used"] = bool(fallback_used)
    snap_b["fallback_reason"] = fallback_reason

    fdi_out = associated_fdi
    if fdi_out is None and isinstance(roi_a_eval, dict):
        fdi_out = roi_a_eval.get("fdi_code")

    rad_out = radiograph_id or (roi_a_eval.get("radiograph_id") if isinstance(roi_a_eval, dict) else None)
    sha_out = reference_raster_sha256 or (roi_a_eval.get("reference_raster_sha256") if isinstance(roi_a_eval, dict) else None)
    det_out = detection_id or (roi_a_eval.get("detection_id") if isinstance(roi_a_eval, dict) else None) or (roi_b_eval.get("detection_id") if isinstance(roi_b_eval, dict) else None)
    run_out = analysis_run_id or (roi_a_eval.get("analysis_run_id") if isinstance(roi_a_eval, dict) else None) or (roi_b_eval.get("analysis_run_id") if isinstance(roi_b_eval, dict) else None)

    base_meta = {
        "policy_id": POLICY_DUAL_ROI_MAX_SEVERITY_V1,
        "contract_mode": contract_mode,
        "experimental_status": "EXPERIMENTAL_ISOLATED_UNVALIDATED_NO_CLINICAL_CERTIFICATION",
        "radiograph_id": rad_out,
        "reference_raster_sha256": sha_out,
        "analysis_id": analysis_id,
        "analysis_run_id": run_out,
        "detection_id": det_out,
        "associated_fdi": fdi_out,
        "fdi_assoc_status": assoc_eff,
        "classifier_version": OFFICIAL_CLASSIFIER_VERSION,
        "classifier_sha256": OFFICIAL_CLASSIFIER_SHA256,
        "roi_a": snap_a,
        "roi_b": snap_b,
        "requires_professional_review": True,
    }

    if abstention_reason is not None:
        return {
            **base_meta,
            "suggested_severity": None,
            "suggested_index": None,
            "ordinal_difference": ordinal_severity_diff(snap_a["predicted_class"], snap_b["predicted_class"]),
            "concordance_status": "ABSTAINED",
            "major_discrepancy_flag": False,
            "severity_increased_vs_roi_a": False,
            "severity_increased_vs_roi_b": False,
            "increase_source": "ABSTAINED",
            "abstention_reason": abstention_reason,
            "professional_review_separation": {
                "ai_roi_a_prediction": snap_a["predicted_class"],
                "ai_roi_b_prediction": snap_b["predicted_class"],
                "ai_suggested_severity": None,
                "dentist_confirmed_or_corrected_severity": None,
                "severity_source": None,
                "auto_generate_procedures_or_budgets": False,
            },
        }

    cls_a = snap_a["predicted_class"]
    cls_b = snap_b["predicted_class"]
    idx_a = CLASS_TO_IDX[cls_a]
    idx_b = CLASS_TO_IDX[cls_b]
    max_idx = max(idx_a, idx_b)
    suggested = SEVERITY_ORDER[max_idx]
    concordance_status, major_flag, increase_source = _concordance_metadata(idx_a, idx_b)

    return {
        **base_meta,
        "suggested_severity": suggested,
        "suggested_index": max_idx,
        "ordinal_difference": abs(idx_a - idx_b),
        "concordance_status": concordance_status,
        "major_discrepancy_flag": major_flag,
        "severity_increased_vs_roi_a": max_idx > idx_a,
        "severity_increased_vs_roi_b": max_idx > idx_b,
        "increase_source": increase_source,
        "abstention_reason": None,
        "professional_review_separation": {
            "ai_roi_a_prediction": cls_a,
            "ai_roi_b_prediction": cls_b,
            "ai_suggested_severity": suggested,
            "dentist_confirmed_or_corrected_severity": None,
            "severity_source": None,
            "auto_generate_procedures_or_budgets": False,
        },
    }


def _extract_unrounded_branch_confidence(branch_eval: Dict[str, Any]) -> float:
    """
    Extrae la confianza original sin redondear del modelo para la clase predicha.
    Prefiere `softmax_probabilities[predicted_class]` cuando tiene precisión completa o `confidence`.
    """
    inf = branch_eval["inference"]
    pred_cls = inf["predicted_class"]
    raw_conf = inf.get("confidence")
    if raw_conf is not None:
        return float(raw_conf)
    return float(inf["softmax_probabilities"][pred_cls])


def evaluate_dual_roi_max_confidence_severity_tie_v1(
    roi_a_eval: Optional[Dict[str, Any]],
    roi_b_eval: Optional[Dict[str, Any]],
    *,
    contract_mode: str = CONTRACT_MODE_LIVE_STRICT,
    roi_a_strategy: str = "A_Tooth_Crown65",
    roi_b_strategy: str = "E_AttUNet_Mask_20pct",
    radiograph_id: Optional[str] = None,
    reference_raster_sha256: Optional[str] = None,
    analysis_id: Optional[str] = None,
    analysis_run_id: Optional[str] = None,
    detection_id: Optional[str] = None,
    associated_fdi: Optional[str] = None,
    fdi_assoc_status: Optional[str] = None,
    require_confirmed_association: bool = True,
    fallback_used: bool = False,
    fallback_reason: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Aplica la nueva política candidata DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1:
      - Prioridad 1: seleccionar la predicción con mayor confianza original sin redondear.
      - Prioridad 2: si ambas confianzas son exactamente iguales (sin tolerancia arbitraria),
        seleccionar max(severity_a, severity_b) según D0 < D1 < D2 < D3 < D4.
      - Acuerdo exacto solo cuando clase Y confianza original coinciden.
      - Discrepancia mayor (>=2 grados) preservada independientemente de la rama elegida.
    """
    if contract_mode not in VALID_CONTRACT_MODES:
        raise DualRoiContractError(f"contract_mode inválido: {contract_mode!r}")

    mismatch_err = _verify_cross_entity_identity(
        roi_a_eval,
        roi_b_eval,
        contract_mode=contract_mode,
        radiograph_id=radiograph_id,
        reference_raster_sha256=reference_raster_sha256,
        analysis_id=analysis_id,
        analysis_run_id=analysis_run_id,
        detection_id=detection_id,
    )

    valid_a, err_a = _extract_valid_branch(roi_a_eval, roi_a_strategy, contract_mode=contract_mode)
    valid_b, err_b = _extract_valid_branch(roi_b_eval, roi_b_strategy, contract_mode=contract_mode)

    assoc_eff = fdi_assoc_status
    if assoc_eff is None and isinstance(roi_a_eval, dict):
        assoc_eff = roi_a_eval.get("fdi_assoc_status")

    assoc_ok = (not require_confirmed_association) or (assoc_eff in CONFIRMED_ASSOC_STATUSES)

    abstention_reason: Optional[str] = None
    if mismatch_err:
        abstention_reason = f"ABSTAINED_{mismatch_err}"
    elif err_a or err_b:
        parts = [p for p in (err_a, err_b) if p]
        abstention_reason = "ABSTAINED_" + "__AND__".join(parts)
    elif not assoc_ok:
        abstention_reason = f"ABSTAINED_UNCONFIRMED_LESION_ASSOCIATION ({assoc_eff or 'NONE'})"

    snap_a = _branch_trace_snapshot(roi_a_eval, roi_a_strategy)
    snap_b = _branch_trace_snapshot(roi_b_eval, roi_b_strategy)
    snap_b["fallback_used"] = bool(fallback_used)
    snap_b["fallback_reason"] = fallback_reason

    fdi_out = associated_fdi
    if fdi_out is None and isinstance(roi_a_eval, dict):
        fdi_out = roi_a_eval.get("fdi_code")

    rad_out = radiograph_id or (roi_a_eval.get("radiograph_id") if isinstance(roi_a_eval, dict) else None)
    sha_out = reference_raster_sha256 or (roi_a_eval.get("reference_raster_sha256") if isinstance(roi_a_eval, dict) else None)
    det_out = detection_id or (roi_a_eval.get("detection_id") if isinstance(roi_a_eval, dict) else None) or (roi_b_eval.get("detection_id") if isinstance(roi_b_eval, dict) else None)
    run_out = analysis_run_id or (roi_a_eval.get("analysis_run_id") if isinstance(roi_a_eval, dict) else None) or (roi_b_eval.get("analysis_run_id") if isinstance(roi_b_eval, dict) else None)

    base_meta = {
        "policy_id": POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1,
        "policy_version": POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_VERSION,
        "contract_mode": contract_mode,
        "experimental_status": "EXPERIMENTAL_ISOLATED_UNVALIDATED_NO_CLINICAL_CERTIFICATION",
        "radiograph_id": rad_out,
        "reference_raster_sha256": sha_out,
        "analysis_id": analysis_id,
        "analysis_run_id": run_out,
        "detection_id": det_out,
        "associated_fdi": fdi_out,
        "fdi_assoc_status": assoc_eff,
        "classifier_version": OFFICIAL_CLASSIFIER_VERSION,
        "classifier_sha256": OFFICIAL_CLASSIFIER_SHA256,
        "roi_a": snap_a,
        "roi_b": snap_b,
        "requires_professional_review": True,
    }

    if abstention_reason is not None or valid_a is None or valid_b is None:
        ord_diff = ordinal_severity_diff(snap_a["predicted_class"], snap_b["predicted_class"])
        return {
            **base_meta,
            "suggested_severity": None,
            "suggested_index": None,
            "selected_confidence": None,
            "selected_branch": "ABSTAINED",
            "selected_strategy": None,
            "selection_reason": SELECTION_REASON_ABSTAINED,
            "confidence_difference": None,
            "confidence_difference_a_minus_b": None,
            "severity_difference": ord_diff,
            "ordinal_difference": ord_diff,
            "is_confidence_tie": False,
            "tie_broken_by_severity": False,
            "exact_class_agreement": False,
            "exact_class_and_confidence_agreement": False,
            "class_concordance_status": "ABSTAINED",
            "concordance_status": "ABSTAINED",
            "major_discrepancy_flag": False,
            "severity_increased_vs_roi_a": False,
            "severity_increased_vs_roi_b": False,
            "increase_source": "ABSTAINED",
            "abstention_reason": abstention_reason or "ABSTAINED_INVALID_BRANCH",
            "professional_review_separation": {
                "ai_roi_a_prediction": snap_a["predicted_class"],
                "ai_roi_a_confidence": snap_a["confidence_uncalibrated"],
                "ai_roi_b_prediction": snap_b["predicted_class"],
                "ai_roi_b_confidence": snap_b["confidence_uncalibrated"],
                "ai_suggested_severity": None,
                "ai_selected_confidence": None,
                "ai_selected_branch": "ABSTAINED",
                "ai_selection_reason": SELECTION_REASON_ABSTAINED,
                "policy_id": POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1,
                "policy_version": POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_VERSION,
                "dentist_confirmed_or_corrected_severity": None,
                "severity_source": None,
                "auto_generate_procedures_or_budgets": False,
            },
        }

    cls_a = snap_a["predicted_class"]
    cls_b = snap_b["predicted_class"]
    idx_a = CLASS_TO_IDX[cls_a]
    idx_b = CLASS_TO_IDX[cls_b]
    conf_a = _extract_unrounded_branch_confidence(valid_a)
    conf_b = _extract_unrounded_branch_confidence(valid_b)
    # Garantizar en snapshot el float original exacto sin redondeo
    snap_a["confidence_uncalibrated"] = conf_a
    snap_b["confidence_uncalibrated"] = conf_b

    if conf_a > conf_b:
        suggested = cls_a
        sel_idx = idx_a
        selected_conf = conf_a
        selected_branch = "ROI_A"
        selected_strategy = roi_a_strategy
        selection_reason = SELECTION_REASON_HIGHER_CONFIDENCE_A
    elif conf_b > conf_a:
        suggested = cls_b
        sel_idx = idx_b
        selected_conf = conf_b
        selected_branch = "ROI_B"
        selected_strategy = roi_b_strategy
        selection_reason = SELECTION_REASON_HIGHER_CONFIDENCE_B
    else:
        if idx_a > idx_b:
            suggested = cls_a
            sel_idx = idx_a
            selected_conf = conf_a
            selected_branch = "ROI_A"
            selected_strategy = roi_a_strategy
            selection_reason = SELECTION_REASON_EQUAL_CONF_HIGHER_SEV_A
        elif idx_b > idx_a:
            suggested = cls_b
            sel_idx = idx_b
            selected_conf = conf_b
            selected_branch = "ROI_B"
            selected_strategy = roi_b_strategy
            selection_reason = SELECTION_REASON_EQUAL_CONF_HIGHER_SEV_B
        else:
            suggested = cls_a
            sel_idx = idx_a
            selected_conf = conf_a
            selected_branch = "ROI_A_AND_ROI_B_EXACT"
            selected_strategy = f"{roi_a_strategy}+{roi_b_strategy}"
            selection_reason = SELECTION_REASON_EXACT_AGREEMENT

    sev_diff = abs(idx_a - idx_b)
    conf_diff_abs = abs(conf_a - conf_b)
    conf_diff_signed = conf_a - conf_b
    is_conf_tie = conf_a == conf_b
    tie_broken_by_sev = is_conf_tie and (idx_a != idx_b)
    exact_cls_match = idx_a == idx_b
    exact_cls_and_conf_match = exact_cls_match and is_conf_tie

    class_concordance_status, major_flag, _ = _concordance_metadata(idx_a, idx_b)
    if sev_diff >= 2:
        concordance_status = "MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW"
    elif sev_diff == 1:
        concordance_status = "MINOR_DISCREPANCY_1_GRADE"
    elif exact_cls_and_conf_match:
        concordance_status = "EXACT_AGREEMENT"
    else:
        concordance_status = "EXACT_CLASS_DIFFERENT_CONFIDENCE"

    return {
        **base_meta,
        "suggested_severity": suggested,
        "suggested_index": sel_idx,
        "selected_confidence": selected_conf,
        "selected_branch": selected_branch,
        "selected_strategy": selected_strategy,
        "selection_reason": selection_reason,
        "confidence_difference": conf_diff_abs,
        "confidence_difference_a_minus_b": conf_diff_signed,
        "severity_difference": sev_diff,
        "ordinal_difference": sev_diff,
        "is_confidence_tie": is_conf_tie,
        "tie_broken_by_severity": tie_broken_by_sev,
        "exact_class_agreement": exact_cls_match,
        "exact_class_and_confidence_agreement": exact_cls_and_conf_match,
        "class_concordance_status": class_concordance_status,
        "concordance_status": concordance_status,
        "major_discrepancy_flag": major_flag,
        "severity_increased_vs_roi_a": sel_idx > idx_a,
        "severity_increased_vs_roi_b": sel_idx > idx_b,
        "increase_source": f"SELECTED_{selected_branch}_{selection_reason}",
        "abstention_reason": None,
        "professional_review_separation": {
            "ai_roi_a_prediction": cls_a,
            "ai_roi_a_confidence": conf_a,
            "ai_roi_b_prediction": cls_b,
            "ai_roi_b_confidence": conf_b,
            "ai_suggested_severity": suggested,
            "ai_selected_confidence": selected_conf,
            "ai_selected_branch": selected_branch,
            "ai_selection_reason": selection_reason,
            "policy_id": POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1,
            "policy_version": POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_VERSION,
            "dentist_confirmed_or_corrected_severity": None,
            "severity_source": None,
            "auto_generate_procedures_or_budgets": False,
        },
    }


def apply_dual_roi_policy(
    record_evals: Dict[str, Any],
    policy_name: str,
    roi_a_key: str = "A_Tooth_Crown65",
    roi_b_key: str = "E_AttUNet_Mask_20pct",
    roi_c_key: str = "C_Combined",
    fdi_assoc_status: Optional[str] = None,
    require_confirmed_association: bool = True,
    contract_mode: str = CONTRACT_MODE_RETROSPECTIVE,
) -> Tuple[Optional[str], str]:
    """
    Aplica uniformemente políticas individuales y combinadas sobre el diccionario `evals`
    de un registro retrospectivo (por defecto `RETROSPECTIVE_HISTORICAL` para V3.1/V3.2) o en vivo.
    """
    ev_a = record_evals.get(roi_a_key)
    ev_b = record_evals.get(roi_b_key)
    ev_c = record_evals.get(roi_c_key)

    if policy_name == "ROI_A_DENTAL_ONLY":
        valid_a, err_a = _extract_valid_branch(ev_a, roi_a_key, contract_mode=contract_mode)
        return (valid_a["inference"]["predicted_class"], "EMITTED_ROI_A") if valid_a else (None, f"ABSTAINED_{err_a}")

    if policy_name == "ROI_B_FOCAL_ONLY":
        valid_b, err_b = _extract_valid_branch(ev_b, roi_b_key, contract_mode=contract_mode)
        return (valid_b["inference"]["predicted_class"], "EMITTED_ROI_B") if valid_b else (None, f"ABSTAINED_{err_b}")

    if policy_name == "ROI_C_COMBINED_ONLY":
        valid_c, err_c = _extract_valid_branch(ev_c, roi_c_key, contract_mode=contract_mode)
        return (valid_c["inference"]["predicted_class"], "EMITTED_ROI_C") if valid_c else (None, f"ABSTAINED_{err_c}")

    if policy_name == POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1:
        out = evaluate_dual_roi_max_confidence_severity_tie_v1(
            ev_a,
            ev_b,
            contract_mode=contract_mode,
            roi_a_strategy=roi_a_key,
            roi_b_strategy=roi_b_key,
            fdi_assoc_status=fdi_assoc_status,
            require_confirmed_association=require_confirmed_association,
        )
        if out["suggested_severity"] is None:
            return None, str(out["abstention_reason"])
        return out["suggested_severity"], out["selection_reason"]

    if policy_name in (POLICY_DUAL_ROI_MAX_SEVERITY_V1, "DUAL_CONSERVATIVE_MAX_SEVERITY_EXP"):
        out = evaluate_dual_roi_max_severity_v1(
            ev_a,
            ev_b,
            contract_mode=contract_mode,
            roi_a_strategy=roi_a_key,
            roi_b_strategy=roi_b_key,
            fdi_assoc_status=fdi_assoc_status,
            require_confirmed_association=require_confirmed_association,
        )
        if out["suggested_severity"] is None:
            return None, str(out["abstention_reason"])
        return out["suggested_severity"], out["concordance_status"]

    if policy_name == POLICY_DUAL_CONCORDANT_ABSTAIN:
        out = evaluate_dual_roi_max_severity_v1(
            ev_a,
            ev_b,
            contract_mode=contract_mode,
            roi_a_strategy=roi_a_key,
            roi_b_strategy=roi_b_key,
            fdi_assoc_status=fdi_assoc_status,
            require_confirmed_association=require_confirmed_association,
        )
        if out["suggested_severity"] is None:
            return None, str(out["abstention_reason"])
        if out["major_discrepancy_flag"]:
            return None, "ABSTAINED_MAJOR_DISCREPANCY_GE2"
        return out["suggested_severity"], out["concordance_status"]

    raise ValueError(f"Política desconocida: {policy_name}")
