"""
Validador estructural estricto de contratos JSON Schema Draft 2020-12 para YOLO11-Findings.

Utiliza ``jsonschema.Draft202012Validator`` cuando esta disponible en el entorno y
provee un validador autonomo estricto en Python puro para garantizar funcionamiento
fail-closed en entornos aislados sin dependencias adicionales.
"""

from __future__ import annotations

import math
import re
from typing import Any

try:
    import jsonschema  # type: ignore
    from jsonschema import Draft202012Validator  # type: ignore

    HAS_JSONSCHEMA = True
except ImportError:
    jsonschema = None
    Draft202012Validator = None
    HAS_JSONSCHEMA = False


class ContractValidationError(ValueError):
    """Error fail-closed cuando una entrada o salida viola el contrato JSON."""


def _is_int(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def _is_number(value: Any) -> bool:
    return (isinstance(value, (int, float)) and not isinstance(value, bool)) and math.isfinite(float(value))


def _resolve_ref(ref: str, root_schema: dict[str, Any]) -> dict[str, Any]:
    if not ref.startswith("#/"):
        raise ContractValidationError(f"Referencia $ref no soportada: {ref}")
    node: Any = root_schema
    for part in ref[2:].split("/"):
        if not isinstance(node, dict) or part not in node:
            raise ContractValidationError(f"Referencia $ref inexistente: {ref}")
        node = node[part]
    if not isinstance(node, dict):
        raise ContractValidationError(f"Destino $ref invalido: {ref}")
    return node


def _check_finite_numbers(value: Any, path: str = "$") -> None:
    if isinstance(value, float) and not math.isfinite(value):
        raise ContractValidationError(f"Valor float no finito en {path}: {value}")
    if isinstance(value, dict):
        for k, v in value.items():
            _check_finite_numbers(v, f"{path}.{k}")
    elif isinstance(value, list):
        for idx, item in enumerate(value):
            _check_finite_numbers(item, f"{path}[{idx}]")


def _matches_single_type(value: Any, expected_type: str) -> bool:
    if expected_type == "object":
        return isinstance(value, dict)
    if expected_type == "array":
        return isinstance(value, list)
    if expected_type == "string":
        return isinstance(value, str)
    if expected_type == "boolean":
        return isinstance(value, bool)
    if expected_type == "integer":
        return _is_int(value)
    if expected_type == "number":
        return _is_number(value)
    if expected_type == "null":
        return value is None
    raise ContractValidationError(f"Tipo de esquema no soportado: {expected_type}")


def _validate_node(value: Any, schema: dict[str, Any], root_schema: dict[str, Any], path: str) -> None:
    if "$ref" in schema:
        target = _resolve_ref(schema["$ref"], root_schema)
        _validate_node(value, target, root_schema, path)
        remaining = {k: v for k, v in schema.items() if k != "$ref"}
        if not remaining:
            return
        schema = remaining

    if "const" in schema and value != schema["const"]:
        raise ContractValidationError(f"En {path}: valor {value!r} != const {schema['const']!r}")

    if "enum" in schema and value not in schema["enum"]:
        raise ContractValidationError(f"En {path}: valor {value!r} fuera de enum permitido")

    expected_type = schema.get("type")
    if expected_type is not None:
        allowed_types = expected_type if isinstance(expected_type, list) else [expected_type]
        if not any(_matches_single_type(value, t) for t in allowed_types):
            raise ContractValidationError(
                f"En {path}: tipo {type(value).__name__} no coincide con {allowed_types}"
            )

    if isinstance(value, str):
        if "minLength" in schema and len(value) < int(schema["minLength"]):
            raise ContractValidationError(f"En {path}: longitud menor que minLength={schema['minLength']}")
        if "maxLength" in schema and len(value) > int(schema["maxLength"]):
            raise ContractValidationError(f"En {path}: longitud mayor que maxLength={schema['maxLength']}")
        if "pattern" in schema and re.search(schema["pattern"], value) is None:
            raise ContractValidationError(f"En {path}: cadena {value!r} no cumple patron {schema['pattern']!r}")

    if _is_number(value):
        num = float(value)
        if "minimum" in schema and num < float(schema["minimum"]):
            raise ContractValidationError(f"En {path}: {num} < minimum {schema['minimum']}")
        if "maximum" in schema and num > float(schema["maximum"]):
            raise ContractValidationError(f"En {path}: {num} > maximum {schema['maximum']}")
        if "exclusiveMinimum" in schema and num <= float(schema["exclusiveMinimum"]):
            raise ContractValidationError(f"En {path}: {num} <= exclusiveMinimum {schema['exclusiveMinimum']}")

    if isinstance(value, list):
        if "minItems" in schema and len(value) < int(schema["minItems"]):
            raise ContractValidationError(f"En {path}: cantidad {len(value)} < minItems {schema['minItems']}")
        if "maxItems" in schema and len(value) > int(schema["maxItems"]):
            raise ContractValidationError(f"En {path}: cantidad {len(value)} > maxItems {schema['maxItems']}")
        if "items" in schema and isinstance(schema["items"], dict):
            item_schema = schema["items"]
            for idx, item in enumerate(value):
                _validate_node(item, item_schema, root_schema, f"{path}[{idx}]")

    if isinstance(value, dict):
        props = schema.get("properties", {})
        for req_key in schema.get("required", []):
            if req_key not in value:
                raise ContractValidationError(f"En {path}: falta campo obligatorio {req_key!r}")
        add_props = schema.get("additionalProperties", True)
        if add_props is False:
            extras = [k for k in value if k not in props]
            if extras:
                raise ContractValidationError(f"En {path}: propiedades adicionales prohibidas {extras}")
        prop_names_schema = schema.get("propertyNames")
        for key, item in value.items():
            if isinstance(prop_names_schema, dict):
                _validate_node(key, prop_names_schema, root_schema, f"{path}<key:{key}>")
            if key in props:
                _validate_node(item, props[key], root_schema, f"{path}.{key}")
            elif isinstance(add_props, dict):
                _validate_node(item, add_props, root_schema, f"{path}.{key}")


def validate_against_schema(payload: dict[str, Any], schema: dict[str, Any]) -> str:
    """Valida ``payload`` contra ``schema`` en modo fail-closed.

    Retorna el backend utilizado: ``'jsonschema_draft2020_12'`` o ``'builtin_draft2020_12'``.
    """
    _check_finite_numbers(payload)
    if HAS_JSONSCHEMA and Draft202012Validator is not None:
        try:
            validator = Draft202012Validator(schema)
            validator.validate(payload)
            return "jsonschema_draft2020_12"
        except Exception as exc:
            raise ContractValidationError(f"Error de contrato JSON Schema: {exc}") from exc

    _validate_node(payload, schema, schema, "$")
    return "builtin_draft2020_12"
