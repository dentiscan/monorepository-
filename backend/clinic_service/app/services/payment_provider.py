"""
Arquitectura de Proveedores de Pago Desacoplada (PaymentProvider Interface)
Cumple con la separación arquitectónica exigida por el Product Owner:
- PaymentProvider (Interfaz base abstracta)
- MercadoPagoProvider (Adaptador oficial Mercado Pago API v2)
- CulqiProvider (Adaptador oficial Culqi API v2)
- MockPaymentProvider (Simulador determinista en memoria para pruebas unitarias)
"""

from abc import ABC, abstractmethod
from typing import Dict, Any, Optional
import uuid
import logging

from app.services.mercadopago_client import (
    MercadoPagoClinicClient,
    MercadoPagoError,
    MercadoPagoPaymentDeclinedError,
)
from app.services.culqi_client import (
    CulqiClient,
    CulqiError,
    CulqiCardDeclinedError,
)

logger = logging.getLogger("payment_provider")


class PaymentResult:
    def __init__(
        self,
        success: bool,
        charge_id: Optional[str] = None,
        provider: str = "UNKNOWN",
        status: str = "COMPLETED",
        error_message: Optional[str] = None,
        raw_response: Optional[Dict[str, Any]] = None,
        is_pending_reconciliation: bool = False,
    ):
        self.success = success
        self.charge_id = charge_id
        self.provider = provider
        self.status = status
        self.error_message = error_message
        self.raw_response = raw_response or {}
        self.is_pending_reconciliation = is_pending_reconciliation


class BasePaymentProvider(ABC):
    @property
    @abstractmethod
    def provider_name(self) -> str:
        pass

    @abstractmethod
    def charge_installment(
        self,
        amount: float,
        source_token: str,
        patient_email: str,
        description: str,
        attempt_id: str,
        installment_id: str,
        plan_id: str,
        clinic_id: str,
        payment_method_type: str = "TARJETA",
        yape_otp: Optional[str] = None,
        yape_phone: Optional[str] = None,
    ) -> PaymentResult:
        pass


class MercadoPagoProvider(BasePaymentProvider):
    def __init__(self, client: Optional[MercadoPagoClinicClient] = None):
        self.client = client or MercadoPagoClinicClient()

    @property
    def provider_name(self) -> str:
        return "MERCADOPAGO"

    def charge_installment(
        self,
        amount: float,
        source_token: str,
        patient_email: str,
        description: str,
        attempt_id: str,
        installment_id: str,
        plan_id: str,
        clinic_id: str,
        payment_method_type: str = "TARJETA",
        yape_otp: Optional[str] = None,
        yape_phone: Optional[str] = None,
    ) -> PaymentResult:
        metadata = {
            "attempt_id": attempt_id,
            "installment_id": installment_id,
            "plan_id": plan_id,
            "clinic_id": clinic_id,
        }

        if payment_method_type == "YAPE":
            return PaymentResult(
                success=False,
                provider=self.provider_name,
                status="FAILED",
                error_message="La integración de Yape con Mercado Pago está en estado BLOCKED_EXTERNAL pendiente de acreditación bancaria oficial.",
            )

        try:
            res = self.client.create_card_payment(
                    amount=amount,
                    token=source_token,
                    payment_method_id="visa",  # Autodetectado por token en MP
                    payer_email=patient_email,
                    description=description,
                    external_reference=attempt_id,
                    installments=1,
                    metadata=metadata,
                    idempotency_key=attempt_id,
                )

            status = res.get("status")
            if status in ("approved", "accredited"):
                return PaymentResult(
                    success=True,
                    charge_id=str(res.get("id")),
                    provider=self.provider_name,
                    status="COMPLETED",
                    raw_response=res,
                )
            elif status in ("in_process", "pending"):
                return PaymentResult(
                    success=False,
                    charge_id=str(res.get("id")),
                    provider=self.provider_name,
                    status="PENDING_RECONCILIATION",
                    is_pending_reconciliation=True,
                    raw_response=res,
                )
            else:
                detail = res.get("status_detail") or "Pago no aprobado"
                return PaymentResult(
                    success=False,
                    provider=self.provider_name,
                    status="FAILED",
                    error_message=f"Mercado Pago: {detail}",
                    raw_response=res,
                )

        except MercadoPagoPaymentDeclinedError as exc:
            return PaymentResult(
                success=False,
                provider=self.provider_name,
                status="FAILED",
                error_message=exc.message,
            )
        except MercadoPagoError as exc:
            if exc.error_type == "timeout_error":
                return PaymentResult(
                    success=False,
                    provider=self.provider_name,
                    status="PENDING_RECONCILIATION",
                    is_pending_reconciliation=True,
                    error_message=exc.message,
                )
            return PaymentResult(
                success=False,
                provider=self.provider_name,
                status="FAILED",
                error_message=exc.message,
            )


class CulqiProvider(BasePaymentProvider):
    def __init__(self, client: Optional[CulqiClient] = None):
        self.client = client or CulqiClient()

    @property
    def provider_name(self) -> str:
        return "CULQI"

    def charge_installment(
        self,
        amount: float,
        source_token: str,
        patient_email: str,
        description: str,
        attempt_id: str,
        installment_id: str,
        plan_id: str,
        clinic_id: str,
        payment_method_type: str = "TARJETA",
        yape_otp: Optional[str] = None,
        yape_phone: Optional[str] = None,
    ) -> PaymentResult:
        amount_cents = int(round(amount * 100))
        metadata = {
            "attempt_id": attempt_id,
            "installment_id": installment_id,
            "plan_id": plan_id,
            "clinic_id": clinic_id,
        }

        try:
            source_id = source_token
            if payment_method_type == "YAPE" and yape_phone and yape_otp:
                tok = self.client.create_yape_token(yape_phone, yape_otp)
                source_id = tok.get("id")

            charge = self.client.create_charge(
                amount_in_cents=amount_cents,
                currency_code="PEN",
                email=patient_email,
                source_id=source_id,
                description=description,
                metadata=metadata,
            )
            return PaymentResult(
                success=True,
                charge_id=charge.get("id"),
                provider=self.provider_name,
                status="COMPLETED",
                raw_response=charge,
            )
        except CulqiCardDeclinedError as exc:
            return PaymentResult(
                success=False,
                provider=self.provider_name,
                status="FAILED",
                error_message=exc.message,
            )
        except CulqiError as exc:
            if exc.error_type == "timeout_error":
                return PaymentResult(
                    success=False,
                    provider=self.provider_name,
                    status="PENDING_RECONCILIATION",
                    is_pending_reconciliation=True,
                    error_message=exc.message,
                )
            return PaymentResult(
                success=False,
                provider=self.provider_name,
                status="FAILED",
                error_message=exc.message,
            )


class MockPaymentProvider(BasePaymentProvider):
    def __init__(self, should_fail: bool = False, should_timeout: bool = False):
        self.should_fail = should_fail
        self.should_timeout = should_timeout

    @property
    def provider_name(self) -> str:
        return "MOCK"

    def charge_installment(
        self,
        amount: float,
        source_token: str,
        patient_email: str,
        description: str,
        attempt_id: str,
        installment_id: str,
        plan_id: str,
        clinic_id: str,
        payment_method_type: str = "TARJETA",
        yape_otp: Optional[str] = None,
        yape_phone: Optional[str] = None,
    ) -> PaymentResult:
        if self.should_timeout:
            return PaymentResult(
                success=False,
                provider=self.provider_name,
                status="PENDING_RECONCILIATION",
                is_pending_reconciliation=True,
                error_message="Simulated timeout for uncertainty testing",
            )
        if self.should_fail or source_token.endswith("0002"):
            return PaymentResult(
                success=False,
                provider=self.provider_name,
                status="FAILED",
                error_message="Tarjeta declinada por la entidad bancaria (Simulación)",
            )

        mock_id = f"mock_ch_{uuid.uuid4().hex[:12]}"
        return PaymentResult(
            success=True,
            charge_id=mock_id,
            provider=self.provider_name,
            status="COMPLETED",
            raw_response={"id": mock_id, "amount": amount, "currency": "PEN"},
        )


def get_payment_provider(provider_name: str = "MERCADOPAGO") -> BasePaymentProvider:
    name = (provider_name or "").upper().strip()
    if name == "MERCADOPAGO":
        return MercadoPagoProvider()
    elif name == "CULQI":
        return CulqiProvider()
    elif name == "MOCK":
        return MockPaymentProvider()
    return MercadoPagoProvider()

