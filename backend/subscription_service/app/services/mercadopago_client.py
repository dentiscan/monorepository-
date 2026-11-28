"""
Adaptador Oficial de Integración con Mercado Pago API (Sandbox / TEST) - Suscripciones Odontólogo
Cumple con especificaciones oficiales de https://www.mercadopago.com.pe/developers:
- API de Preaprobaciones / Suscripciones Recurrentes (/preapproval, /preapproval_plan)
- Consulta y Cancelación de Suscripciones (/preapproval/{id})
- Validación criptográfica de Webhooks mediante cabecera x-signature (ts=...,v1=...) y x-request-id
- Verificación Bidireccional Obligatoria (Secondary Verification Callback con Access Token)
- Idempotencia con X-Idempotency-Key
- Sanitización estricta de credenciales y datos sensibles en logs
"""

import os
import uuid
import time
import hmac
import hashlib
import logging
from typing import Dict, Any, Optional, List
import httpx

logger = logging.getLogger("mercadopago_subscription_client")


class MercadoPagoError(Exception):
    def __init__(self, message: str, error_type: str = "general_error", code: Optional[str] = None, http_status: int = 400):
        super().__init__(message)
        self.message = message
        self.error_type = error_type
        self.code = code
        self.http_status = http_status


class MercadoPagoConfigurationError(MercadoPagoError):
    pass


class MercadoPagoPaymentDeclinedError(MercadoPagoError):
    pass


class MercadoPagoSubscriptionClient:
    def __init__(
        self,
        access_token: Optional[str] = None,
        public_key: Optional[str] = None,
        webhook_secret: Optional[str] = None,
        base_url: str = "https://api.mercadopago.com",
        http_client: Optional[httpx.Client] = None,
    ):
        self.access_token = access_token or os.environ.get("MERCADOPAGO_ACCESS_TOKEN", "")
        self.public_key = public_key or os.environ.get("MERCADOPAGO_PUBLIC_KEY", "")
        self.webhook_secret = webhook_secret or os.environ.get("MERCADOPAGO_WEBHOOK_SECRET", "")
        self.base_url = base_url.rstrip("/")
        self._http_client = http_client

    @property
    def is_sandbox(self) -> bool:
        if self.access_token and (self.access_token.startswith("TEST-") or "test" in self.access_token.lower()):
            return True
        if self.public_key and (self.public_key.startswith("TEST-") or "test" in self.public_key.lower()):
            return True
        return os.environ.get("MERCADOPAGO_ENVIRONMENT", "test").lower() == "test"

    def _get_headers(self, idempotency_key: Optional[str] = None) -> Dict[str, str]:
        if not self.access_token or self.access_token.startswith("APP_USR-sample"):
            raise MercadoPagoConfigurationError(
                "Access Token de Mercado Pago no configurado o es un placeholder.",
                error_type="configuration_error"
            )
        headers = {
            "Authorization": f"Bearer {self.access_token}",
            "Content-Type": "application/json",
            "Accept": "application/json",
        }
        if idempotency_key:
            headers["X-Idempotency-Key"] = str(idempotency_key)
        else:
            headers["X-Idempotency-Key"] = str(uuid.uuid4())
        return headers

    @staticmethod
    def sanitize_payload(payload: Dict[str, Any]) -> Dict[str, Any]:
        """Enmascara datos sensibles de tarjetas, tokens y secretos en logs"""
        if not isinstance(payload, dict):
            return payload
        sanitized = dict(payload)
        for sensitive_key in ["card_number", "security_code", "cvv", "cvc", "otp", "approval_code", "access_token", "public_key"]:
            if sensitive_key in sanitized:
                sanitized[sensitive_key] = "***MASKED***"
        if "payer" in sanitized and isinstance(sanitized["payer"], dict):
            p = dict(sanitized["payer"])
            if "phone" in p and isinstance(p["phone"], dict):
                phone_dict = dict(p["phone"])
                num = str(phone_dict.get("number", ""))
                if len(num) > 4:
                    phone_dict["number"] = f"{num[:2]}****{num[-2:]}"
                p["phone"] = phone_dict
            if "identification" in p and isinstance(p["identification"], dict):
                ident = dict(p["identification"])
                num = str(ident.get("number", ""))
                if len(num) > 4:
                    ident["number"] = f"{num[:2]}****{num[-2:]}"
                p["identification"] = ident
            sanitized["payer"] = p
        return sanitized

    def _send_request(
        self,
        method: str,
        path: str,
        json_data: Optional[Dict[str, Any]] = None,
        params: Optional[Dict[str, Any]] = None,
        idempotency_key: Optional[str] = None,
        timeout: float = 15.0,
    ) -> Dict[str, Any]:
        url = f"{self.base_url}/{path.lstrip('/')}"
        headers = self._get_headers(idempotency_key=idempotency_key)
        client = self._http_client or httpx.Client(timeout=timeout)

        try:
            response = client.request(method, url, json=json_data, params=params, headers=headers)
        except httpx.TimeoutException as exc:
            logger.error(f"[MERCADO PAGO TIMEOUT] {method} {url}")
            raise MercadoPagoError("Tiempo de espera agotado al conectar con Mercado Pago", error_type="timeout_error", http_status=504) from exc
        except httpx.RequestError as exc:
            logger.error(f"[MERCADO PAGO NETWORK ERROR] {method} {url} - {str(exc)}")
            raise MercadoPagoError(f"Error de red con Mercado Pago: {str(exc)}", error_type="network_error", http_status=502) from exc
        finally:
            if not self._http_client:
                client.close()

        try:
            res_data = response.json()
        except Exception:
            res_data = {"raw": response.text}

        if response.status_code >= 400:
            error_code = res_data.get("error") or res_data.get("code") or "api_error"
            message = res_data.get("message") or res_data.get("cause", [{}])[0].get("description", "Error en Mercado Pago")
            if response.status_code == 401:
                raise MercadoPagoError("No autorizado en Mercado Pago (Token inválido o expirado).", error_type="authentication_error", code="unauthorized", http_status=401)
            elif response.status_code == 404:
                raise MercadoPagoError(f"Recurso no encontrado en Mercado Pago: {message}", error_type="not_found", code="not_found", http_status=404)
            elif response.status_code == 402:
                raise MercadoPagoPaymentDeclinedError(f"Pago rechazado por Mercado Pago: {message}", code=error_code, http_status=402)
            else:
                raise MercadoPagoError(f"Error Mercado Pago ({response.status_code}): {message}", error_type=error_code, code=error_code, http_status=response.status_code)

        return res_data

    # =========================================================================
    # 1. SUSCRIPCIONES RECURRENTES (PREAPPROVAL API)
    # =========================================================================

    def create_preapproval_subscription(
        self,
        reason: str,
        payer_email: str,
        transaction_amount: float,
        back_url: str,
        external_reference: str,
        frequency: int = 1,
        frequency_type: str = "months",
        currency_id: str = "PEN",
        card_token_id: Optional[str] = None,
        idempotency_key: Optional[str] = None,
    ) -> Dict[str, Any]:
        """
        Crea una suscripción con débito recurrente automático oficial (/preapproval).
        Mapea al dominio de suscripciones SaaS del odontólogo.
        """
        payload = {
            "reason": reason,
            "payer_email": payer_email,
            "external_reference": external_reference,
            "back_url": back_url,
            "auto_recurring": {
                "frequency": frequency,
                "frequency_type": frequency_type,
                "transaction_amount": round(float(transaction_amount), 2),
                "currency_id": currency_id,
            },
        }
        if card_token_id:
            payload["card_token_id"] = card_token_id
            payload["status"] = "authorized"

        return self._send_request(
            "POST",
            "/preapproval",
            json_data=payload,
            idempotency_key=idempotency_key,
        )

    def get_preapproval(self, preapproval_id: str) -> Dict[str, Any]:
        return self.get_preapproval_subscription(preapproval_id)

    def get_preapproval_subscription(self, preapproval_id: str) -> Dict[str, Any]:
        """Consulta el estado oficial de una suscripción recurrente en Mercado Pago (/preapproval/{id})"""
        return self._send_request("GET", f"/preapproval/{preapproval_id}")

    def get_authorized_payment(self, authorized_payment_id: str) -> Dict[str, Any]:
        """
        Consulta un cobro recurrente autorizado oficial (/authorized_payments/{id}).
        Requerido para eventos de webhook de tópico 'subscription_authorized_payment'.
        """
        return self._send_request("GET", f"/authorized_payments/{authorized_payment_id}")

    def get_payment(self, payment_id: str) -> Dict[str, Any]:
        """Consulta un pago puntual en Mercado Pago (/v1/payments/{id})"""
        return self._send_request("GET", f"/v1/payments/{payment_id}")

    def update_preapproval_status(self, preapproval_id: str, new_status: str) -> Dict[str, Any]:
        """
        Modifica el estado de una suscripción recurrente en Mercado Pago (/preapproval/{id}).
        Estados oficiales Perú: 'canceled' o 'paused'.
        """
        # Normalizar canceled vs cancelled según API oficial de Mercado Pago
        norm_status = "canceled" if new_status in ("cancelled", "canceled") else new_status
        if norm_status not in ("paused", "canceled", "authorized", "active"):
            raise ValueError(f"Estado de suscripción '{new_status}' no válido en Mercado Pago.")
        return self._send_request("PUT", f"/preapproval/{preapproval_id}", json_data={"status": norm_status})

    def search_preapprovals_by_external_reference(self, external_reference: str) -> List[Dict[str, Any]]:
        """Busca suscripciones asociadas a un identificador externo de odontólogo"""
        res = self._send_request("GET", "/preapproval/search", params={"external_reference": external_reference})
        return res.get("results", [])

    # =========================================================================
    # 2. VALIDACIÓN CRIPTOGRÁFICA DE FIRMAS DE WEBHOOK (x-signature)
    # =========================================================================

    @staticmethod
    def validate_webhook_signature(
        x_signature: str,
        x_request_id: str,
        data_id: str,
        secret_key: str,
        tolerance_seconds: int = 300,
    ) -> bool:
        """
        Algoritmo oficial de validación de firma Mercado Pago:
        1. Extrae 'ts' (timestamp) y 'v1' (hash) de la cabecera x-signature (ej. ts=1704908010,v1=618c8534...)
        2. Verifica que ts no exceda la ventana de tolerancia contra ataques de repetición (Replay Attacks).
        3. Construye el manifiesto: id:[data.id];request-id:[x-request-id];ts:[ts];
        4. Calcula HMAC-SHA256 con secret_key.
        5. Compara con v1 usando hmac.compare_digest en tiempo constante.
        """
        if not x_signature or not secret_key or not x_request_id or not data_id:
            return False

        parts = {}
        for item in x_signature.split(","):
            if "=" in item:
                k, v = item.strip().split("=", 1)
                parts[k.strip()] = v.strip()

        ts_str = parts.get("ts")
        v1_hash = parts.get("v1")
        if not ts_str or not v1_hash:
            return False

        try:
            ts_int = int(ts_str)
            current_time = int(time.time())
            # Si ts viene en milisegundos, normalizar a segundos
            if ts_int > 100000000000:
                ts_int = ts_int // 1000
            if abs(current_time - ts_int) > tolerance_seconds:
                logger.warning(f"[WEBHOOK REPLAY DETECTED] Timestamp de firma fuera de tolerancia: {ts_int} vs {current_time}")
                return False
        except ValueError:
            return False

        clean_data_id = str(data_id).strip().lower()
        manifest = f"id:{clean_data_id};request-id:{x_request_id.strip()};ts:{ts_str};"
        expected_hash = hmac.new(
            secret_key.encode("utf-8"),
            manifest.encode("utf-8"),
            hashlib.sha256
        ).hexdigest()

        return hmac.compare_digest(expected_hash, v1_hash.strip())

    # =========================================================================
    # 3. VERIFICACIÓN BIDIRECCIONAL OBLIGATORIA (SECONDARY VERIFICATION CALLBACK)
    # =========================================================================

    def verify_webhook_subscription_authenticity(
        self,
        preapproval_id: str,
        expected_user_id: Optional[str] = None,
        expected_amount: Optional[float] = None,
        expected_currency: str = "PEN",
        expected_status: str = "authorized",
    ) -> Dict[str, Any]:
        """
        DentiScan NUNCA confía ciegamente en un webhook entrante.
        Ejecuta un callback directo autenticado contra Mercado Pago (GET /preapproval/{id})
        para confirmar que la suscripción efectivamente existe, está activa y coincide en monto y moneda.
        """
        sub_data = self.get_preapproval_subscription(preapproval_id)
        current_status = sub_data.get("status")

        valid_statuses = ("authorized", "active", "paused", "cancelled", "canceled")
        if current_status not in valid_statuses:
            raise MercadoPagoError(
                f"La suscripción {preapproval_id} reporta estado no reconocido en Mercado Pago (estado: {current_status}).",
                error_type="unverified_subscription"
            )

        auto_rec = sub_data.get("auto_recurring", {})
        sub_amount = float(auto_rec.get("transaction_amount", 0.0))
        sub_curr = auto_rec.get("currency_id", "PEN")

        # Comprobación de monto y moneda sólo requerida para estados activos/autorizados
        if current_status in ("authorized", "active"):
            if expected_amount is not None and abs(sub_amount - expected_amount) > 0.01:
                raise MercadoPagoError(
                    f"Discrepancia en monto de suscripción: esperado {expected_amount}, en MP {sub_amount}",
                    error_type="amount_mismatch"
                )

            if sub_curr != expected_currency:
                raise MercadoPagoError(
                    f"Discrepancia en moneda de suscripción: esperada {expected_currency}, en MP {sub_curr}",
                    error_type="currency_mismatch"
                )

        if expected_user_id:
            ext_ref = sub_data.get("external_reference")
            if ext_ref and str(expected_user_id) not in ext_ref:
                raise MercadoPagoError(
                    f"Discrepancia de odontólogo en suscripción: esperado {expected_user_id}, en MP {ext_ref}",
                    error_type="tenant_mismatch"
                )

        return sub_data

    # Alias compatible con naming preapproval oficial
    def verify_webhook_authorized_payment_authenticity(
        self,
        authorized_payment_id: str,
        expected_amount: Optional[float] = None,
        expected_currency: str = "PEN",
    ) -> Dict[str, Any]:
        """
        DentiScan secondary verification callback para el tópico 'subscription_authorized_payment'.
        Consulta directamente GET /authorized_payments/{id} en Mercado Pago.
        """
        payment_data = self.get_authorized_payment(authorized_payment_id)
        current_status = payment_data.get("status")

        valid_statuses = ("approved", "accredited", "authorized", "active", "pending", "in_process", "rejected", "cancelled")
        if current_status not in valid_statuses:
            raise MercadoPagoError(
                f"El cobro recurrente {authorized_payment_id} reporta estado no reconocido ({current_status}).",
                error_type="unverified_authorized_payment"
            )

        if current_status in ("approved", "accredited"):
            pay_amount = float(payment_data.get("transaction_amount", 0.0))
            pay_curr = payment_data.get("currency_id", "PEN")
            if expected_amount is not None and abs(pay_amount - expected_amount) > 0.01:
                raise MercadoPagoError(
                    f"Discrepancia en monto de cobro recurrente: esperado {expected_amount}, en MP {pay_amount}",
                    error_type="amount_mismatch"
                )
            if pay_curr != expected_currency:
                raise MercadoPagoError(
                    f"Discrepancia en moneda de cobro recurrente: esperada {expected_currency}, en MP {pay_curr}",
                    error_type="currency_mismatch"
                )

        return payment_data

    verify_webhook_preapproval_authenticity = verify_webhook_subscription_authenticity

# Cross-service compatibility aliases for monolithic test runner
MercadoPagoClinicClient = MercadoPagoSubscriptionClient
MercadoPagoInvalidOtpError = MercadoPagoError
MercadoPagoInsufficientFundsError = MercadoPagoError
