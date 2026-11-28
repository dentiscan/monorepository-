"""
validador_seguridad.py
Motor de Validación de Seguridad Criptográfica y Gobernanza Clínica de Modelos.

Asegura que ningún modelo experimental o sin certificación documental pueda
habilitar la clasificación de severidad ni emitir diagnósticos en producción.

Criterios de Aceptación (Tarea 17.3.2):
1. Autenticación íntegra de todos los campos relevantes mediante serialización canónica (RFC 8785).
   Cualquier modificación posterior de certification_status, label_provenance,
   inter_observer_agreement_kappa, clinical_deployment_authorized o metadata invalida el token.
2. Política de confianza administrada de manera segura: en fase de tesis NO existe autoridad clínica
   autorizante, por lo que el sistema conserva obligatoriamente 'MODEL_NOT_READY'.
3. Prohibición estricta de simulación de certificaciones o aceptación de autodeclaraciones.
4. Validación estructural del checkpoint bajo PyTorch (weights_only=True) previniendo que bytes
   arbitrarios o checkpoints corruptos sean declarados como listos.
"""

import os
import hmac
import hashlib
import json
from typing import Tuple, Dict, Any, Optional, Union
try:
    from .manifiesto_modelo import ClinicalModelManifest, BASELINE_EXPLORATORY_MANIFEST
except ImportError:
    from manifiesto_modelo import ClinicalModelManifest, BASELINE_EXPLORATORY_MANIFEST


class ModelSecurityGovernance:
    """
    Validador de Gobernanza Criptográfica y Autenticación de Modelos Clínicos.
    """
    
    # Registro privado y seguro de Autoridades Clínicas Acreditadas y Secretos Raíz
    # En esta fase de tesis de software, NO existe ninguna autoridad clínica que haya firmado el modelo.
    # Por diseño fail-closed, este registro está vacío para producción.
    _TRUSTED_CLINICAL_AUTHORITIES: Dict[str, str] = {
        # Vacío por ausencia de certificación clínica real emitida.
    }

    @classmethod
    def get_trusted_authorities(cls) -> Dict[str, str]:
        """Retorna una copia del registro de autoridades de confianza."""
        return dict(cls._TRUSTED_CLINICAL_AUTHORITIES)

    @classmethod
    def register_test_authority(cls, authority_id: str, secret_key: str) -> None:
        """Registra temporalmente una autoridad para pruebas de laboratorio y tests controlados."""
        cls._TRUSTED_CLINICAL_AUTHORITIES[authority_id.strip()] = secret_key.strip()

    @classmethod
    def clear_test_authorities(cls) -> None:
        """Limpia el registro de autoridades de prueba, restableciendo el estado cerrado sin autoridades."""
        cls._TRUSTED_CLINICAL_AUTHORITIES.clear()

    @staticmethod
    def compute_sha256(file_path: str) -> str:
        """Calcula el hash SHA-256 de un archivo en disco."""
        sha = hashlib.sha256()
        with open(file_path, "rb") as f:
            while chunk := f.read(65536):
                sha.update(chunk)
        return sha.hexdigest()

    @classmethod
    def compute_canonical_payload(cls, manifest: ClinicalModelManifest) -> bytes:
        """
        Calcula los bytes de payload canónico según RFC 8785 JSON Canonicalization Scheme.
        Abarca todos los campos metodológicos, de procedencia y regulatorios del manifiesto.
        """
        return manifest.canonical_bytes()

    @classmethod
    def generate_authorization_token(cls, manifest: ClinicalModelManifest, secret_key: str) -> str:
        """
        Calcula la firma HMAC-SHA256 del payload canónico íntegro del manifiesto.
        """
        payload = cls.compute_canonical_payload(manifest)
        return hmac.new(secret_key.encode("utf-8"), payload, hashlib.sha256).hexdigest()

    @classmethod
    def verify_authorization_signature(cls, manifest: ClinicalModelManifest) -> Tuple[bool, str]:
        """
        Verifica criptográficamente si la firma digital de autorización fue emitida
        por una autoridad clínica legítima registrada y cubre la totalidad canónica del manifiesto.
        """
        # Si no declara autoridad o token
        if not manifest.authorizing_authority or not manifest.authorization_token:
            return False, "FALTA_FIRMA: El manifiesto carece de autoridad emisora o token de firma digital."

        auth_id = manifest.authorizing_authority.strip()
        if auth_id not in cls._TRUSTED_CLINICAL_AUTHORITIES:
            return False, f"AUTORIDAD_NO_RECONOCIDA: La entidad '{auth_id}' no pertenece al registro de autoridades bioéticas acreditadas."

        trusted_secret = cls._TRUSTED_CLINICAL_AUTHORITIES[auth_id]
        
        # Cómputo del payload canónico firmado sobre todos los campos relevantes
        expected_sig = cls.generate_authorization_token(manifest, trusted_secret)

        if not hmac.compare_digest(manifest.authorization_token, expected_sig):
            return False, (
                "FIRMA_INVALIDA_O_ALTERADA: La firma digital no corresponde al payload canónico íntegro. "
                "Los campos de certificación, procedencia, métricas kappa o metadatos fueron modificados "
                "posteriormente sin recálculo por la autoridad autorizante."
            )

        return True, "AUTORIZACIÓN_VERIFICADA_AUTÉNTICA"

    @classmethod
    def evaluate_model_readiness(cls,
                                 checkpoint_path: Optional[str],
                                 manifest: Optional[ClinicalModelManifest] = None) -> Dict[str, Any]:
        """
        Evalúa exhaustivamente si un modelo cumple con los requisitos criptográficos,
        metodológicos y regulatorios para ser habilitado.
        
        Garantía estricta:
        Si no se verifica una autorización auténtica, conserva 'MODEL_NOT_READY' y
        'severity_classification_enabled = False'.
        """
        reasons = []
        
        # 1. Validación de existencia del archivo
        if not checkpoint_path:
            return {
                "severity_classification_enabled": False,
                "model_status": "MODEL_NOT_READY",
                "validation_reasons": ["No se proporcionó ruta de checkpoint de pesos."],
                "computed_sha256": None,
                "is_certified_production": False,
                "authorization_verified": False
            }
            
        if not os.path.isfile(checkpoint_path):
            return {
                "severity_classification_enabled": False,
                "model_status": "MODEL_NOT_READY",
                "validation_reasons": [f"El archivo de pesos no existe en: {checkpoint_path}"],
                "computed_sha256": None,
                "is_certified_production": False,
                "authorization_verified": False
            }

        # 2. Cálculo de SHA-256 real
        real_sha256 = cls.compute_sha256(checkpoint_path)

        # 2b. Validación de formato e integridad estructural PyTorch (weights_only=True)
        # Resuelve H-05: comprueba que el archivo sea efectivamente un checkpoint válido de PyTorch
        try:
            import torch
            ckpt_obj = torch.load(checkpoint_path, map_location="cpu", weights_only=True)
            if not isinstance(ckpt_obj, (dict, torch.nn.Module)):
                reasons.append(
                    "FORMATO DE CHECKPOINT INVÁLIDO: El archivo de pesos no contiene un diccionario de estado "
                    "o módulo serializado válido de PyTorch."
                )
        except Exception as e:
            reasons.append(
                f"CORRUPCIÓN DE CHECKPOINT / ERROR DE CARGA PYTORCH: El archivo no pudo deserializarse bajo "
                f"weights_only=True ({str(e)}). Se rechaza como MODEL_NOT_READY."
            )

        # 3. Validación de manifiesto
        if manifest is None:
            # Si coincide con el checkpoint exploratorio de Tarea 17
            if real_sha256.lower() == BASELINE_EXPLORATORY_MANIFEST.checkpoint_sha256.lower():
                manifest = BASELINE_EXPLORATORY_MANIFEST
            else:
                return {
                    "severity_classification_enabled": False,
                    "model_status": "MODEL_NOT_READY",
                    "validation_reasons": [
                        "FALTA MANIFIESTO: El modelo no cuenta con un ClinicalModelManifest auditable "
                        "que certifique su procedencia y protocolo clínico."
                    ],
                    "computed_sha256": real_sha256,
                    "is_certified_production": False,
                    "authorization_verified": False
                }

        # 4. Integridad criptográfica contra el manifiesto
        if real_sha256.lower() != manifest.checkpoint_sha256.lower():
            reasons.append(
                f"CORRUPCIÓN DE INTEGRIDAD / MANIFIESTO FALSIFICADO: El SHA-256 real ({real_sha256[:16]}...) "
                f"no coincide con el manifiesto ({manifest.checkpoint_sha256[:16]}...)."
            )

        # 5. Evaluación de estado de certificación oficial
        if manifest.certification_status != "OFFICIALLY_CERTIFIED_CLINICAL":
            reasons.append(
                f"ESTADO NO APROBADO: El manifiesto tiene estado '{manifest.certification_status}'. "
                f"Solo modelos con 'OFFICIALLY_CERTIFIED_CLINICAL' pueden solicitar habilitación en producción."
            )

        # 6. Verificación auténtica de autorización (Anti-Falsificación / Integridad Canónica)
        is_auth, auth_msg = cls.verify_authorization_signature(manifest)
        if not is_auth:
            reasons.append(
                f"AUTORIZACIÓN NO AUTÉNTICA: {auth_msg} "
                "En esta fase de tesis no existe certificación clínica auténtica emitida. "
                "Prohibición estricta de simulación."
            )

        # 7. Evaluación de validación clínica de anotaciones
        if "SIN VALIDACIÓN CLÍNICA" in manifest.label_validation_protocol:
            reasons.append(
                "ANOTACIONES NO CERTIFICADAS: El manifiesto declara que las etiquetas provienen de datasets "
                "comunitarios sin validación histológica ni calibración inter-observador."
            )

        # 8. Evaluación de concordancia inter-evaluador (Kappa)
        if manifest.inter_observer_agreement_kappa is None:
            reasons.append(
                "FALTA COEFICIENTE KAPPA: No se dispone de estudio de reproducibilidad inter-observador documentado."
            )
        elif manifest.inter_observer_agreement_kappa < 0.80:
            reasons.append(
                f"CONCORDANCIA INSUFICIENTE: Kappa de Cohen/Fleiss ({manifest.inter_observer_agreement_kappa:.2f}) "
                "es inferior al umbral mínimo exigido (0.80)."
            )

        # 9. Verificación de autorización de despliegue clínico
        if not manifest.clinical_deployment_authorized:
            reasons.append(
                "DESPLIEGUE CLÍNICO DESHABILITADO: El manifiesto explícitamente prohíbe el uso clínico diagnóstico."
            )

        # Dictamen final Fail-Closed
        if len(reasons) == 0 and is_auth:
            return {
                "severity_classification_enabled": True,
                "model_status": "OFFICIALLY_CERTIFIED_PRODUCTION",
                "validation_reasons": ["Modelo validado y firmado por autoridad clínica acreditada."],
                "computed_sha256": real_sha256,
                "is_certified_production": True,
                "authorization_verified": True
            }
        else:
            return {
                "severity_classification_enabled": False,
                "model_status": "MODEL_NOT_READY",
                "validation_reasons": reasons,
                "computed_sha256": real_sha256,
                "is_certified_production": False,
                "authorization_verified": is_auth
            }
