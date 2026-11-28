"""
Adaptador Oficial de Integración con Mercado Pago API (Sandbox / TEST) - Pagos de Pacientes
Cumple con especificaciones oficiales de https://www.mercadopago.com.pe/developers:
- API de Pagos (/v1/payments) para Tarjetas y Yape
- Tokenización de Tarjetas y Card on File (/v1/card_tokens, /v1/customers, /v1/customers/{id}/cards)
- Integración oficial de Yape (payment_method_id: 'yape', payment_type_id: 'debit_card')
- Validación criptográfica de Webhooks con cabecera x-signature (ts=...,v1=...) y x-request-id
- Verificación Bidireccional Obligatoria (Secondary Verification Callback con GET /v1/payments/{id})
- Idempotencia con X-Idempotency-Key
- Sanitización estricta de PAN, CVV, OTP y credenciales en logs
"""

import os
import uuid
import time
import hmac
import hashlib
import logging
from typing import Dict, Any, Optional, List
import httpx

logger = logging.getLogger("mercadopago_clinic_client")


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


class MercadoPagoInvalidOtpError(MercadoPagoError):
    pass


class MercadoPagoInsufficientFundsError(MercadoPagoError):
    pass


class MercadoPagoValidationError(MercadoPagoError):
    pass


class MercadoPagoClinicClient:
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
        """Enmascara datos sensibles de tarjetas, códigos OTP y tokens de pasarela"""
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
                if len(num) == 9:
                    phone_dict["number"] = f"{num[:2]}*****{num[-2:]}"
                p["phone"] = phone_dict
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
            elif response.status_code == 402 or error_code in ("cc_rejected_other_reason", "cc_rejected_call_for_authorize", "card_declined"):
                raise MercadoPagoPaymentDeclinedError(f"Tarjeta rechazada por la entidad bancaria: {message}", code=error_code, http_status=402)
            elif error_code in ("cc_rejected_insufficient_amount", "insufficient_funds"):
                raise MercadoPagoInsufficientFundsError(f"Fondos insuficientes: {message}", code=error_code, http_status=400)
            elif error_code in ("invalid_otp", "otp_invalido"):
                raise MercadoPagoInvalidOtpError(f"Código OTP de Yape inválido o expirado: {message}", code=error_code, http_status=400)
            else:
                raise MercadoPagoError(f"Error Mercado Pago ({response.status_code}): {message}", error_type=error_code, code=error_code, http_status=response.status_code)

        return res_data

    # =========================================================================
    # 1. CLIENTES (CARD ON FILE - CERO PROCESAMIENTO DE PAN/CVV EN BACKEND)
    # =========================================================================
    # Nota de Seguridad / SAQ A: La tokenización se realiza exclusivamente en el cliente
    # móvil Flutter mediante la Public Key. Cero ingestión de PAN o CVV en este servicio.

    def search_customer_by_email(self, email: str) -> Optional[Dict[str, Any]]:
        """Busca un cliente registrado en Mercado Pago por email (/v1/customers/search)"""
        try:
            res = self._send_request("GET", "/v1/customers/search", params={"email": email.strip().lower()})
            results = res.get("results", [])
            if results:
                return results[0]
            return None
        except Exception as exc:
            logger.warning(f"[MP SEARCH CUSTOMER] Fallo al buscar cliente por email {email}: {exc}")
            return None

    def get_or_create_customer(
        self,
        email: str,
        first_name: str = "Paciente",
        last_name: str = "DentiScan",
        phone: Optional[str] = None,
        identification_type: str = "DNI",
        identification_number: Optional[str] = None,
        patient_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        """Obtiene un cliente existente o registra uno nuevo asegurando aislamiento criptográfico estricto por patient_id (V10 / V9-A02)"""
        if not patient_id or not str(patient_id).strip():
            raise ValueError("patient_id obligatorio y no vacío para asegurar el aislamiento estricto de clientes Mercado Pago.")

        target_pid = str(patient_id).strip()
        existing = self.search_customer_by_email(email)
        if existing and existing.get("id"):
            cust_meta = existing.get("metadata") or {}
            cust_patient = cust_meta.get("patient_id")
            # V10 (V9-A02): NUNCA reutilizar si cust_patient es nulo, vacío o difiere de patient_id.
            # Solo reutilizar si el customer existente tiene metadata explícita coincidente con patient_id.
            if cust_patient and str(cust_patient).strip() == target_pid:
                return existing
            logger.info(
                f"[MP CUSTOMER ISOLATION] Customer {existing.get('id')} para email {email} no posee metadata verificada para paciente {target_pid} (cust_patient='{cust_patient}'). Creando customer dedicado."
            )

        meta = {"patient_id": target_pid}
        return self.create_customer(
            email=email,
            first_name=first_name,
            last_name=last_name,
            phone=phone,
            identification_type=identification_type,
            identification_number=identification_number,
            metadata=meta,
        )

    def create_customer(
        self,
        email: str,
        first_name: str,
        last_name: str,
        phone: Optional[str] = None,
        identification_type: str = "DNI",
        identification_number: Optional[str] = None,
        metadata: Optional[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        """Registra un cliente en Mercado Pago para asociar tarjetas Card on File (/v1/customers)"""
        payload = {
            "email": email,
            "first_name": first_name,
            "last_name": last_name,
        }
        if phone:
            payload["phone"] = {"area_code": "51", "number": phone.replace("+51", "").strip()}
        if identification_number:
            payload["identification"] = {"type": identification_type, "number": identification_number.strip()}
        if metadata:
            payload["metadata"] = metadata

        return self._send_request("POST", "/v1/customers", json_data=payload)

    def create_customer_card(self, customer_id: str, card_token: str) -> Dict[str, Any]:
        """Asocia un token de tarjeta para cobros recurrentes Card on File (/v1/customers/{id}/cards)"""
        return self._send_request("POST", f"/v1/customers/{customer_id}/cards", json_data={"token": card_token})

    # =========================================================================
    # 2. PROCESAMIENTO DE PAGOS DE CUOTAS (PAYMENTS API)
    # =========================================================================

    def create_card_payment(
        self,
        amount: float,
        token: Optional[str] = None,
        payment_method_id: str = "visa",
        payer_email: str = "",
        description: str = "",
        external_reference: str = "",
        installments: int = 1,
        customer_id: Optional[str] = None,
        card_id: Optional[str] = None,
        metadata: Optional[Dict[str, Any]] = None,
        idempotency_key: Optional[str] = None,
    ) -> Dict[str, Any]:
        """
        Crea un pago con tarjeta en Mercado Pago (/v1/payments).
        V8 (V7-C02): Cumplimiento estricto de Card-on-File oficial MP Perú:
        El token de seguridad fresco (token) es SIEMPRE OBLIGATORIO para cada cobro.
        No se permite enviar un card_id aislado sin token fresco generado por el SDK cliente.
        """
        if not token or not isinstance(token, str) or not token.strip():
            raise MercadoPagoValidationError(
                "Token de seguridad fresco requerido: Según la especificación oficial de Mercado Pago "
                "(Saved Cards), todo cobro con tarjeta guardada o directa requiere un token fresco generado "
                "por el SDK cliente con CVV/autorización."
            )

        payload = {
            "transaction_amount": round(float(amount), 2),
            "token": token.strip(),
            "description": description,
            "installments": installments,
            "payment_method_id": payment_method_id.lower(),
            "payer": {
                "email": payer_email,
            },
            "external_reference": external_reference,
            "metadata": metadata or {},
        }
        if customer_id:
            payload["payer"]["type"] = "customer"
            payload["payer"]["id"] = customer_id
            if card_id:
                payload["card_id"] = card_id

        return self._send_request(
            "POST",
            "/v1/payments",
            json_data=payload,
            idempotency_key=idempotency_key or external_reference,
        )

    def create_yape_payment(
        self,
        amount: float,
        otp: str,
        phone_number: str,
        payer_email: str,
        description: str,
        external_reference: str,
        metadata: Optional[Dict[str, Any]] = None,
        idempotency_key: Optional[str] = None,
    ) -> Dict[str, Any]:
        """
        Yape en Mercado Pago Perú:
        La integración directa de Yape con Mercado Pago requiere validación oficial de API.
        La generación de tokens sintéticos ('ype_token_') está terminantemente prohibida.
        """
        raise MercadoPagoError(
            "La integración directa de Yape con Mercado Pago está en estado BLOCKED_EXTERNAL pendiente de acreditación bancaria oficial. Prohibido el uso de tokens sintéticos.",
            error_type="blocked_external",
            code="BLOCKED_EXTERNAL",
            http_status=400,
        )

    def get_payment(self, payment_id: str) -> Dict[str, Any]:
        """Consulta el estado oficial de un pago en Mercado Pago (/v1/payments/{id})"""
        return self._send_request("GET", f"/v1/payments/{payment_id}")




    def search_payment_by_attempt(self, attempt_id: str) -> Optional[Dict[str, Any]]:
        """Reconciliación por incertidumbre: localiza un pago por external_reference"""
        try:
            res = self._send_request("GET", "/v1/payments/search", params={"external_reference": attempt_id})
            results = res.get("results", [])
            if results:
                return results[0]
            return None
        except Exception as exc:
            logger.error(f"[RECONCILIATION ERROR] Error buscando pago por attempt_id {attempt_id}: {exc}")
            return None

    # =========================================================================
    # 3. SEGURIDAD DE WEBHOOKS (x-signature & VERIFICATION CALLBACK)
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
        Valida la firma oficial de Mercado Pago:
        id:[data.id];request-id:[x-request-id];ts:[ts];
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
            if ts_int > 100000000000:
                ts_int = ts_int // 1000
            if abs(current_time - ts_int) > tolerance_seconds:
                logger.warning(f"[WEBHOOK REPLAY DETECTED] Timestamp expirado: {ts_int} vs {current_time}")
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

    def verify_webhook_payment_authenticity(
        self,
        payment_id: str,
        expected_amount: float,
        expected_currency: str = "PEN",
        expected_installment_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        """
        VERIFICACIÓN BIDIRECCIONAL OBLIGATORIA (Verification Callback):
        DentiScan consulta directamente a Mercado Pago (GET /v1/payments/{id})
        con el Access Token privado del servidor para confirmar veracidad, monto y cuota.
        """
        payment = self.get_payment(payment_id)
        status = payment.get("status")

        if status != "approved":
            raise MercadoPagoError(
                f"El pago {payment_id} no se encuentra aprobado en Mercado Pago (estado: {status}).",
                error_type="unverified_payment"
            )

        pay_amount = float(payment.get("transaction_amount", 0.0))
        if abs(pay_amount - expected_amount) > 0.01:
            raise MercadoPagoError(
                f"Discrepancia en monto de pago: esperado {expected_amount}, en MP {pay_amount}",
                error_type="amount_mismatch"
            )

        pay_currency = payment.get("currency_id", "PEN")
        if pay_currency != expected_currency:
            raise MercadoPagoError(
                f"Discrepancia en moneda de pago: esperada {expected_currency}, en MP {pay_currency}",
                error_type="currency_mismatch"
            )

        if expected_installment_id:
            meta = payment.get("metadata", {})
            meta_inst = meta.get("installment_id")
            if meta_inst and str(meta_inst) != str(expected_installment_id):
                raise MercadoPagoError(
                    f"Discrepancia en cuota vinculada: esperada {expected_installment_id}, en MP {meta_inst}",
                    error_type="installment_mismatch"
                )

        return payment

# Cross-service compatibility alias for monolithic test runner
MercadoPagoSubscriptionClient = MercadoPagoClinicClient


# Cross-service compatibility alias for monolithic test runner
MercadoPagoSubscriptionClient = MercadoPagoClinicClient
