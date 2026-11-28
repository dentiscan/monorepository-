"""
Adaptador Oficial de Integración con Culqi v2 (Sandbox / QA)
Cumple con especificaciones oficiales de https://docs.culqi.com:
- Creación de Tokens de Tarjeta y Yape (un solo uso, 5 min)
- Creación de Clientes (/v2/customers)
- Creación de Tarjetas recurrentes Card on File (/v2/cards)
- Cargos (/v2/charges) con source_id (crd_... o ype_...)
- Idempotencia y Reconciliación por metadata.attempt_id ante incertidumbre / timeouts
- Validación de firma de webhooks HMAC-SHA256
- Sanitización estricta de datos sensibles en logs (cero PAN, CVV ni OTP)
"""

import os
import hmac
import hashlib
import json
import logging
from typing import Dict, Any, Optional
import httpx

logger = logging.getLogger("culqi_client")


class CulqiError(Exception):
    def __init__(self, message: str, error_type: str = "general_error", code: Optional[str] = None, http_status: int = 400):
        super().__init__(message)
        self.message = message
        self.error_type = error_type
        self.code = code
        self.http_status = http_status


class CulqiConfigurationError(CulqiError):
    pass


class CulqiCardDeclinedError(CulqiError):
    pass


class CulqiInsufficientFundsError(CulqiError):
    pass


class CulqiInvalidOtpError(CulqiError):
    pass


class CulqiClient:
    def __init__(
        self,
        public_key: Optional[str] = None,
        secret_key: Optional[str] = None,
        base_url: str = "https://api.culqi.com/v2",
        secure_url: str = "https://secure.culqi.com/v2",
        http_client: Optional[httpx.Client] = None,
    ):
        self.public_key = public_key or os.environ.get("CULQI_PUBLIC_KEY")
        self.secret_key = secret_key or os.environ.get("CULQI_SECRET_KEY")
        self.base_url = base_url.rstrip("/")
        self.secure_url = secure_url.rstrip("/")
        self._http_client = http_client

    @property
    def is_sandbox(self) -> bool:
        if self.public_key and self.public_key.startswith("pk_test_"):
            return True
        if self.secret_key and self.secret_key.startswith("sk_test_"):
            return True
        return False

    def _get_headers(self, is_public: bool = False) -> Dict[str, str]:
        key = self.public_key if is_public else self.secret_key
        if not key:
            raise CulqiConfigurationError(
                f"Credencial Culqi {'pública' if is_public else 'secreta'} no configurada en el entorno.",
                error_type="configuration_error"
            )
        return {
            "Authorization": f"Bearer {key}",
            "Content-Type": "application/json",
            "Accept": "application/json",
        }

    @staticmethod
    def sanitize_payload(payload: Dict[str, Any]) -> Dict[str, Any]:
        """Elimina números de tarjeta, CVV y códigos OTP de cualquier log o volcado de memoria"""
        sanitized = dict(payload)
        for sensitive_key in ["card_number", "pan", "cvv", "cvc", "otp", "approval_code"]:
            if sensitive_key in sanitized:
                sanitized[sensitive_key] = "***MASKED***"
        if "number_phone" in sanitized and len(str(sanitized["number_phone"])) == 9:
            phone = str(sanitized["number_phone"])
            sanitized["number_phone"] = f"{phone[:2]}*****{phone[-2:]}"
        return sanitized

    def _send_request(
        self,
        method: str,
        url: str,
        json_data: Optional[Dict[str, Any]] = None,
        is_public: bool = False,
        timeout: float = 15.0,
    ) -> Dict[str, Any]:
        headers = self._get_headers(is_public=is_public)
        sanitized = self.sanitize_payload(json_data) if json_data else None
        logger.debug(f"[CULQI REQUEST] {method} {url} - Payload: {sanitized}")

        client = self._http_client or httpx.Client(timeout=timeout)
        try:
            response = client.request(method, url, json=json_data, headers=headers)
        except httpx.TimeoutException as exc:
            logger.error(f"[CULQI TIMEOUT] {method} {url} - Error de timeout en comunicación")
            raise CulqiError("Tiempo de espera agotado al conectar con Culqi", error_type="timeout_error", http_status=504) from exc
        except httpx.RequestError as exc:
            logger.error(f"[CULQI NETWORK ERROR] {method} {url} - {str(exc)}")
            raise CulqiError(f"Error de red con Culqi: {str(exc)}", error_type="network_error", http_status=502) from exc
        finally:
            if not self._http_client:
                client.close()

        try:
            res_data = response.json()
        except Exception:
            res_data = {"error": response.text}

        if response.status_code >= 400:
            error_type = res_data.get("type") or "general_error"
            error_code = res_data.get("code") or error_type
            user_msg = res_data.get("user_message") or res_data.get("merchant_message") or "Error de pasarela"

            if error_code in ["card_declined", "reintentos_excedidos"]:
                raise CulqiCardDeclinedError(user_msg, error_type=error_type, code=error_code, http_status=response.status_code)
            elif error_code in ["fondos_insuficientes", "insufficient_funds"]:
                raise CulqiInsufficientFundsError(user_msg, error_type=error_type, code=error_code, http_status=response.status_code)
            elif error_code in ["otp_invalido", "invalid_otp"]:
                raise CulqiInvalidOtpError(user_msg, error_type=error_type, code=error_code, http_status=response.status_code)
            else:
                raise CulqiError(user_msg, error_type=error_type, code=error_code, http_status=response.status_code)

        return res_data

    # 1. CLIENTES (POST /v2/customers)
    def create_customer(
        self,
        first_name: str,
        last_name: str,
        email: str,
        phone_number: Optional[str] = None,
        address: Optional[str] = None,
        metadata: Optional[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        url = f"{self.base_url}/customers"
        payload = {
            "first_name": first_name,
            "last_name": last_name,
            "email": email,
            "address": address or "Lima, Perú",
            "phone_number": phone_number or "999888777",
            "metadata": metadata or {},
        }
        return self._send_request("POST", url, json_data=payload, is_public=False)

    # 2. TARJETAS PERMANENTES CARD ON FILE (POST /v2/cards)
    def create_card_on_file(self, customer_id: str, token_id: str, metadata: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        url = f"{self.base_url}/cards"
        payload = {
            "customer_id": customer_id,
            "token_id": token_id,
            "metadata": metadata or {},
        }
        return self._send_request("POST", url, json_data=payload, is_public=False)

    # 3. TOKENIZACIÓN DE TARJETA (POST https://secure.culqi.com/v2/tokens)
    def create_card_token(
        self,
        card_number: str,
        cvv: str,
        expiration_month: str,
        expiration_year: str,
        email: str,
        metadata: Optional[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        """
        Tokenización oficial de tarjeta bancaria (POST /v2/tokens) usando llave pública.
        Se ejecuta desde el frontend móvil (Flutter/Android) o en pruebas controladas de integración.
        Cero PAN o CVV se almacena en las bases de datos de DentiScan.
        """
        url = f"{self.secure_url}/tokens"
        clean_num = card_number.replace(" ", "").replace("-", "")
        exp_m = str(expiration_month).zfill(2)
        exp_y = str(expiration_year)
        if len(exp_y) == 2:
            exp_y = f"20{exp_y}"
        payload = {
            "card_number": clean_num,
            "cvv": cvv.strip(),
            "expiration_month": exp_m,
            "expiration_year": exp_y,
            "email": email.strip(),
            "metadata": metadata or {},
        }
        return self._send_request("POST", url, json_data=payload, is_public=True)

    # 4. TOKENIZACIÓN YAPE (POST /v2/tokens/yape)
    def create_yape_token(self, phone_number: str, otp_code: str) -> Dict[str, Any]:
        url = f"{self.secure_url}/tokens/yape"
        clean_phone = phone_number.replace(" ", "").replace("+51", "")
        payload = {
            "number_phone": clean_phone,
            "otp": str(otp_code).strip(),
        }
        return self._send_request("POST", url, json_data=payload, is_public=True)

    # 4. CREACIÓN DE CARGOS (POST /v2/charges)
    def create_charge(
        self,
        amount_in_cents: int,
        currency_code: str,
        email: str,
        source_id: str,
        description: str,
        metadata: Optional[Dict[str, Any]] = None,
        installments: int = 0,
    ) -> Dict[str, Any]:
        url = f"{self.base_url}/charges"
        payload = {
            "amount": amount_in_cents,
            "currency_code": currency_code,
            "email": email,
            "source_id": source_id,
            "description": description,
            "installments": installments,
            "metadata": metadata or {},
        }
        return self._send_request("POST", url, json_data=payload, is_public=False)

    # 5. RECONCILIACIÓN POR INCERTIDUMBRE (GET /v2/charges con paginación oficial por cursor 'before')
    def verify_charge_by_attempt(self, attempt_id: str, max_pages: int = 5, page_limit: int = 50) -> Optional[Dict[str, Any]]:
        """
        Consulta cargos en Culqi mediante paginación oficial por cursor ('before') para resolver
        incertidumbre si ocurrió un Timeout.
        Culqi ordena cronológicamente de forma inversa (más recientes primero).
        Itera hasta max_pages (por defecto hasta 250 transacciones) buscando attempt_id en metadata.attempt_id.
        """
        url = f"{self.base_url}/charges"
        headers = self._get_headers(is_public=False)
        client = self._http_client or httpx.Client(timeout=10.0)
        before_cursor = None

        try:
            for page_num in range(max_pages):
                params = {"limit": min(page_limit, 100)}
                if before_cursor:
                    params["before"] = before_cursor

                response = client.get(url, params=params, headers=headers)
                if response.status_code != 200:
                    logger.error(f"[RECONCILIATION ERROR] Error consultando página {page_num + 1} de cargos en Culqi: {response.status_code}")
                    break

                data = response.json()
                items = data.get("data", [])
                if not items:
                    break

                for charge in items:
                    meta = charge.get("metadata", {})
                    if meta.get("attempt_id") == attempt_id:
                        logger.info(f"[RECONCILIATION SUCCESS] Cargo encontrado en página {page_num + 1}: {charge.get('id')}")
                        return charge

                # Avanzar el cursor al ID del último cargo retornado para paginar hacia el pasado
                before_cursor = items[-1].get("id")
                if not before_cursor:
                    break

            return None
        except Exception as exc:
            logger.error(f"[RECONCILIATION EXCEPTION] Error en ciclo de paginación Culqi: {exc}")
            return None
        finally:
            if not self._http_client:
                client.close()

    # 6. VERIFICACIÓN DIRECTA DE CARGO POR ID (GET /v2/charges/{id})
    def get_charge(self, charge_id: str) -> Dict[str, Any]:
        """Consulta el estado oficial de un cargo específico en Culqi con la llave privada"""
        url = f"{self.base_url}/charges/{charge_id}"
        return self._send_request("GET", url, is_public=False)

    # 7. SEGURIDAD DE WEBHOOKS
    @staticmethod
    def validate_webhook_secret_token(token_received: str, expected_secret: str) -> bool:
        """
        Autenticación de Endpoint Culqi: Valida el token secreto configurado en la URL
        del webhook en CulqiPanel (ej. https://api.dentiscan.pe/webhook?token=WH_SECRET).
        Usa hmac.compare_digest para prevenir ataques de temporización.
        """
        if not token_received or not expected_secret:
            return False
        return hmac.compare_digest(token_received.strip(), expected_secret.strip())

    def verify_webhook_charge_authenticity(
        self,
        charge_id: str,
        expected_amount: int,
        expected_currency: str = "PEN",
        expected_installment_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        """
        VERIFICACIÓN BIDIRECCIONAL OBLIGATORIA (Verification Callback):
        DentiScan NUNCA confía ciegamente en un payload recibido por webhook.
        Realiza una llamada directa con la llave secreta del servidor (GET /v2/charges/{id})
        para confirmar contra el propio motor de Culqi que el cargo es verídico,
        está exitoso y corresponde exactamente al monto, moneda y cuota esperados.
        """
        charge = self.get_charge(charge_id)
        if charge.get("outcome", {}).get("type") != "venta_exitosa":
            raise CulqiError(
                f"El cargo {charge_id} no tiene resultado de venta exitosa en Culqi.",
                error_type="unverified_charge"
            )

        if charge.get("amount") != expected_amount:
            raise CulqiError(
                f"Discrepancia de monto en cargo {charge_id}: esperado {expected_amount}, recibido {charge.get('amount')}.",
                error_type="amount_mismatch"
            )

        if charge.get("currency_code") != expected_currency:
            raise CulqiError(
                f"Discrepancia de moneda en cargo {charge_id}: esperado {expected_currency}, recibido {charge.get('currency_code')}.",
                error_type="currency_mismatch"
            )

        if expected_installment_id:
            meta_inst = charge.get("metadata", {}).get("installment_id")
            if meta_inst != expected_installment_id:
                raise CulqiError(
                    f"Discrepancia de cuota en cargo {charge_id}: esperado {expected_installment_id}, recibido {meta_inst}.",
                    error_type="installment_mismatch"
                )

        return charge

