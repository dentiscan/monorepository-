"""
Catálogo inmutable de Términos y Condiciones Oficiales de DentiScan (V14 / TERMS-14).
Garantiza que el consentimiento informado se vincule exclusivamente a versiones aprobadas
y publicadas en el sistema, rechazando terminantemente huellas de prueba o documentos no oficiales.
"""

import hashlib
from typing import Dict, Optional

# Textos canónicos oficiales e inmutables por versión aprobada y publicada en DentiScan
TERMS_CATALOG: Dict[str, str] = {
    "v1.0": (
        "DENTISCAN - TÉRMINOS Y CONDICIONES DE DÉBITO AUTOMÁTICO RECURRENTE v1.0\n"
        "1. Objeto: Autorización expresa del paciente para el débito automático de cuotas acordadas en el plan de tratamiento odontológico.\n"
        "2. Modalidad: Cobro en las fechas pactadas a través de la pasarela de pagos integrada.\n"
        "3. Revocación: El paciente puede revocar el mandato en cualquier momento desde la aplicación móvil o en recepción de la clínica antes del procesamiento del ciclo.\n"
        "4. Notificación: Se enviará comprobante electrónico tras cada procesamiento exitoso o intento fallido.\n"
        "5. Jurisdicción: Leyes aplicables de la República del Perú y regulaciones pertinentes de protección al consumidor y servicios de salud."
    ),
    "v1.2-2026": (
        "DENTISCAN - TÉRMINOS Y CONDICIONES DE AUTORIZACIÓN DE DÉBITO AUTOMÁTICO ODONTOLÓGICO v1.2-2026\n"
        "1. Objeto: Autorización expresa condicionada para el cobro de cuotas pactadas en planes de financiamiento dental.\n"
        "2. Modalidad: Cargos recurrentes en PEN contra el medio de pago validado y tokenizado.\n"
        "3. Cancelación y Revocación: La revocación del mandato suspende cobros automáticos futuros sin extinguir la obligación de pago del tratamiento ejecutado.\n"
        "4. Seguridad de Datos: No se almacenan números completos de tarjeta (PAN) ni CVV en servidores de DentiScan conforme a PCI-DSS.\n"
        "5. Marco Regulatorio: República del Perú, protección de datos de salud y normativa financiera vigente."
    ),
    "v2.0": (
        "DENTISCAN - TÉRMINOS Y CONDICIONES GENERALES DE AUTORIZACIÓN FINANCIERA v2.0\n"
        "1. Consentimiento expreso e informado para débitos automáticos en tratamientos continuados.\n"
        "2. Políticas de seguridad y custodia de mandatos según estándares bancarios aplicables."
    ),
}

# Hash SHA-256 oficial calculado exclusivamente sobre el texto oficial publicado
TERMS_HASHES: Dict[str, str] = {
    ver: hashlib.sha256(text.encode("utf-8")).hexdigest()
    for ver, text in TERMS_CATALOG.items()
}

DEFAULT_TERMS_VERSION = "v1.2-2026"


def get_official_terms_text(version: str) -> Optional[str]:
    """Obtiene el texto canónico oficial de una versión de términos aprobada."""
    return TERMS_CATALOG.get(version)


def get_official_terms_hash(version: str) -> Optional[str]:
    """Obtiene el hash SHA-256 oficial calculado por el backend para una versión dada."""
    return TERMS_HASHES.get(version)


def validate_terms_consent(version: str, provided_hash: Optional[str] = None) -> str:
    """
    Valida la existencia de la versión de términos y que la huella proporcionada coincida
    estrictamente con el documento oficial publicado.
    - Si version no existe en TERMS_CATALOG: lanza ValueError (TERMS-14-03).
    - Si provided_hash es suministrado y no coincide exactamente con el texto publicado:
      lanza ValueError (TERMS-14-01).
    - Si coincide o es None, devuelve el hash oficial del servidor (TERMS-14-02).
    """
    if not version or version not in TERMS_CATALOG:
        valid_versions = ", ".join(repr(v) for v in TERMS_CATALOG.keys())
        raise ValueError(
            f"Versión de términos desconocida o no autorizada: '{version}'. Versiones vigentes aprobadas: [{valid_versions}]."
        )

    official_hash = TERMS_HASHES[version]

    if provided_hash is not None and provided_hash.strip():
        clean_provided = provided_hash.strip().lower()
        if clean_provided != official_hash.lower():
            raise ValueError(
                f"La huella criptográfica suministrada ({provided_hash}) no coincide con el documento oficial publicado de la versión {version}."
            )
        return official_hash

    return official_hash
