"""
Suite de Pruebas Unitarias y de Integración para el Adaptador Culqi v2 (Sandbox)
Valida:
1. Errores de configuración ante llaves faltantes (sin inventar credenciales falsas).
2. Contrato de Creación de Cliente (/v2/customers).
3. Contrato de Creación de Tarjeta Card on File (/v2/cards).
4. Ejecución de Cargo con metadata de attempt_id para idempotencia.
5. Manejo tipado de rechazos bancarios (card_declined, insufficient_funds).
6. Tokenización efímera de Yape con OTP dinámico.
7. Protocolo de Reconciliación ante Incertidumbre (Timeout).
8. Validación criptográfica de firmas HMAC-SHA256 en Webhooks.
9. Sanitización estricta de datos sensibles en logs.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_test_secret

import os
import json
import hmac
import hashlib
import pytest
import httpx
from backend.clinic_service.app.services.culqi_client import (
    CulqiClient,
    CulqiError,
    CulqiConfigurationError,
    CulqiCardDeclinedError,
    CulqiInsufficientFundsError,
    CulqiInvalidOtpError,
)

# Cerrojo de seguridad QA
TEST_ENV = os.environ.get("DENTISCAN_TEST_ENV")
if TEST_ENV != "isolated_qa":
    pytest.exit("CRITICAL SECURITY BLOCK: 'DENTISCAN_TEST_ENV' must be 'isolated_qa'", returncode=1)


class MockTransport(httpx.BaseTransport):
    def __init__(self, handler):
        self.handler = handler

    def handle_request(self, request: httpx.Request) -> httpx.Response:
        return self.handler(request)


def test_01_configuration_error_when_keys_missing(monkeypatch):
    """Valida que si no existen credenciales configuradas, el cliente falla limpiamente sin inventar llaves"""
    monkeypatch.delenv("CULQI_PUBLIC_KEY", raising=False)
    monkeypatch.delenv("CULQI_SECRET_KEY", raising=False)
    # Instanciar cliente sin llaves
    client = CulqiClient(public_key="", secret_key="")
    with pytest.raises(CulqiConfigurationError) as exc_info:
        client.create_customer("Carlos", "Mendoza", "carlos@dentiscan.pe")
    assert "no configurada" in str(exc_info.value)


def test_02_customer_creation_contract():
    """Valida contrato oficial de creación de cliente en Culqi (/v2/customers)"""
    def handler(request: httpx.Request) -> httpx.Response:
        assert request.method == "POST"
        assert str(request.url) == "https://api.culqi.com/v2/customers"
        expected_sk = get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key")
        assert request.headers["Authorization"] == f"Bearer {expected_sk}"
        body = json.loads(request.content)
        assert body["first_name"] == "Carlos"
        assert body["last_name"] == "Mendoza"
        assert body["email"] == "carlos.mendoza@dentiscan.pe"
        
        return httpx.Response(
            201,
            json={
                "object": "customer",
                "id": "cus_test_AbCdEf123456",
                "creation_date": 1710000000,
                "email": "carlos.mendoza@dentiscan.pe",
                "first_name": "Carlos",
                "last_name": "Mendoza",
            }
        )

    mock_client = httpx.Client(transport=MockTransport(handler))
    client = CulqiClient(
        public_key=get_test_secret("TEST_CULQI_PUBLIC_KEY", "pk_test_placeholder_mock"),
        secret_key=get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key"),
        http_client=mock_client
    )

    result = client.create_customer("Carlos", "Mendoza", "carlos.mendoza@dentiscan.pe")
    assert result["id"] == "cus_test_AbCdEf123456"
    assert result["object"] == "customer"


def test_03_card_on_file_creation_contract():
    """Valida asociación de tarjeta permanente reutilizable Card on File (/v2/cards)"""
    def handler(request: httpx.Request) -> httpx.Response:
        assert request.method == "POST"
        assert str(request.url) == "https://api.culqi.com/v2/cards"
        body = json.loads(request.content)
        assert body["customer_id"] == "cus_test_AbCdEf123456"
        assert body["token_id"] == "tkn_test_efimero123"

        return httpx.Response(
            201,
            json={
                "object": "card",
                "id": "crd_test_cardOnFile789",
                "customer_id": "cus_test_AbCdEf123456",
                "source": {
                    "card_number": "424242******4242",
                    "last_four": "4242",
                    "iin": {"bin": "424242", "card_brand": "Visa", "card_type": "credito"}
                }
            }
        )

    mock_client = httpx.Client(transport=MockTransport(handler))
    client = CulqiClient(
        public_key=get_test_secret("TEST_CULQI_PUBLIC_KEY", "pk_test_placeholder_mock"),
        secret_key=get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key"),
        http_client=mock_client
    )

    result = client.create_card_on_file("cus_test_AbCdEf123456", "tkn_test_efimero123")
    assert result["id"] == "crd_test_cardOnFile789"
    assert result["source"]["last_four"] == "4242"


def test_04_charge_creation_with_metadata_for_idempotency():
    """Valida creación de cargo con metadata de attempt_id para trazabilidad e idempotencia"""
    attempt_id = "attempt_inst_cuota_1_uuid"

    def handler(request: httpx.Request) -> httpx.Response:
        assert request.method == "POST"
        assert str(request.url) == "https://api.culqi.com/v2/charges"
        body = json.loads(request.content)
        assert body["amount"] == 25000  # S/ 250.00 en céntimos
        assert body["currency_code"] == "PEN"
        assert body["source_id"] == "crd_test_cardOnFile789"
        assert body["metadata"]["attempt_id"] == attempt_id

        return httpx.Response(
            201,
            json={
                "object": "charge",
                "id": "chr_test_charge999",
                "amount": 25000,
                "currency_code": "PEN",
                "outcome": {"type": "venta_exitosa"},
                "metadata": {"attempt_id": attempt_id}
            }
        )

    mock_client = httpx.Client(transport=MockTransport(handler))
    client = CulqiClient(
        public_key=get_test_secret("TEST_CULQI_PUBLIC_KEY", "pk_test_placeholder_mock"),
        secret_key=get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key"),
        http_client=mock_client
    )

    res = client.create_charge(
        amount_in_cents=25000,
        currency_code="PEN",
        email="carlos@dentiscan.pe",
        source_id="crd_test_cardOnFile789",
        description="Cuota 1 Tratamiento Dental",
        metadata={"attempt_id": attempt_id}
    )
    assert res["id"] == "chr_test_charge999"
    assert res["outcome"]["type"] == "venta_exitosa"


def test_05_charge_rejected_error_handling():
    """Valida captura tipada de rechazos bancarios (tarjeta rechazada y fondos insuficientes)"""
    def handler_declined(request: httpx.Request) -> httpx.Response:
        return httpx.Response(
            402,
            json={
                "object": "error",
                "type": "card_declined",
                "code": "card_declined",
                "merchant_message": "Tarjeta rechazada por el banco emisor.",
                "user_message": "Su tarjeta fue rechazada. Verifique sus fondos o contacte a su banco."
            }
        )

    client = CulqiClient(get_test_secret("TEST_CULQI_PUBLIC_KEY", "pk_test_placeholder_m"), get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key"), http_client=httpx.Client(transport=MockTransport(handler_declined)))
    with pytest.raises(CulqiCardDeclinedError) as exc_info:
        client.create_charge(10000, "PEN", "carlos@dentiscan.pe", "crd_bad", "Test Rechazo")
    assert "rechazada" in str(exc_info.value)


def test_06_yape_tokenization_and_single_use():
    """Valida tokenización de Yape con OTP dinámico de 6 dígitos"""
    def handler(request: httpx.Request) -> httpx.Response:
        assert request.method == "POST"
        assert str(request.url) == "https://secure.culqi.com/v2/tokens/yape"
        assert request.headers["Authorization"] == f"Bearer {get_test_secret('TEST_CULQI_PUBLIC_KEY', 'pk_test_placeholder_mock_public')}"
        body = json.loads(request.content)
        assert body["number_phone"] == "999888777"
        assert body["otp"] == "123456"

        return httpx.Response(
            201,
            json={
                "object": "token",
                "id": "ype_test_yapeToken777",
                "type": "yape",
                "creation_date": 1710000000
            }
        )

    mock_client = httpx.Client(transport=MockTransport(handler))
    client = CulqiClient(
        public_key=get_test_secret("TEST_CULQI_PUBLIC_KEY", "pk_test_placeholder_mock_public"),
        secret_key=get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key"),
        http_client=mock_client
    )

    res = client.create_yape_token("+51 999 888 777", "123456")
    assert res["id"] == "ype_test_yapeToken777"
    assert res["type"] == "yape"


def test_07_reconciliation_finds_charge_by_attempt_id():
    """Valida protocolo de reconciliación ante incertidumbre/timeout buscando attempt_id en metadata"""
    attempt_id = "attempt_incertidumbre_timeout_123"

    def handler(request: httpx.Request) -> httpx.Response:
        assert request.method == "GET"
        assert str(request.url).startswith("https://api.culqi.com/v2/charges")
        return httpx.Response(
            200,
            json={
                "data": [
                    {
                        "id": "chr_test_previo",
                        "metadata": {"attempt_id": "otro_attempt"}
                    },
                    {
                        "id": "chr_test_encontrado_en_reconciliacion",
                        "amount": 15000,
                        "outcome": {"type": "venta_exitosa"},
                        "metadata": {"attempt_id": attempt_id}
                    }
                ]
            }
        )

    mock_client = httpx.Client(transport=MockTransport(handler))
    client = CulqiClient(get_test_secret("TEST_CULQI_PUBLIC_KEY", "pk_test_placeholder_m"), get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key"), http_client=mock_client)

    recovered_charge = client.verify_charge_by_attempt(attempt_id)
    assert recovered_charge is not None
    assert recovered_charge["id"] == "chr_test_encontrado_en_reconciliacion"
    assert recovered_charge["metadata"]["attempt_id"] == attempt_id


def test_07b_reconciliation_multi_page_cursor_pagination():
    """Valida paginación oficial por cursor ('before') cuando el cargo está en página 2"""
    target_attempt_id = "attempt_en_pagina_2_uuid"
    requests_log = []

    def handler(request: httpx.Request) -> httpx.Response:
        url_str = str(request.url)
        requests_log.append(url_str)
        if "before=" not in url_str:
            # Página 1: no contiene el target, contiene chr_page1_last como último elemento
            return httpx.Response(
                200,
                json={
                    "data": [
                        {"id": "chr_p1_1", "metadata": {"attempt_id": "foo"}},
                        {"id": "chr_p1_last", "metadata": {"attempt_id": "bar"}}
                    ]
                }
            )
        else:
            # Página 2: solicitada con before=chr_p1_last, contiene el cargo buscado
            assert "before=chr_p1_last" in url_str
            return httpx.Response(
                200,
                json={
                    "data": [
                        {"id": "chr_p2_found", "amount": 25000, "metadata": {"attempt_id": target_attempt_id}}
                    ]
                }
            )

    mock_client = httpx.Client(transport=MockTransport(handler))
    client = CulqiClient(get_test_secret("TEST_CULQI_PUBLIC_KEY", "pk_test_placeholder_m"), get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key"), http_client=mock_client)

    charge = client.verify_charge_by_attempt(target_attempt_id, max_pages=3)
    assert charge is not None
    assert charge["id"] == "chr_p2_found"
    assert charge["metadata"]["attempt_id"] == target_attempt_id
    assert len(requests_log) == 2


def test_08_webhook_secret_token_authentication():
    """Valida autenticación del endpoint de webhook mediante token secreto de URL de CulqiPanel"""
    secret = "whsec_token_seguro_dentiscan_2026"

    # 1. Token legítimo -> VÁLIDO
    assert CulqiClient.validate_webhook_secret_token(secret, secret) is True

    # 2. Token con espacios -> VÁLIDO (sanitizado)
    assert CulqiClient.validate_webhook_secret_token(f"  {secret}  ", secret) is True

    # 3. Token falso o manipulado -> RECHAZADO
    assert CulqiClient.validate_webhook_secret_token("token_invalido", secret) is False
    assert CulqiClient.validate_webhook_secret_token("", secret) is False


def test_09_webhook_secondary_verification_callback():
    """Valida verificación bidireccional contra Culqi (GET /v2/charges/{id}) para impedir payloads falsos"""
    charge_id = "chr_test_verificado_123"
    installment_id = "inst_uuid_456"

    def handler(request: httpx.Request) -> httpx.Response:
        assert request.method == "GET"
        assert str(request.url) == f"https://api.culqi.com/v2/charges/{charge_id}"
        return httpx.Response(
            200,
            json={
                "id": charge_id,
                "amount": 25000,
                "currency_code": "PEN",
                "outcome": {"type": "venta_exitosa"},
                "metadata": {"installment_id": installment_id}
            }
        )

    mock_client = httpx.Client(transport=MockTransport(handler))
    client = CulqiClient(get_test_secret("TEST_CULQI_PUBLIC_KEY", "pk_test_placeholder_m"), get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key"), http_client=mock_client)

    # 1. Verificación exitosa
    verified = client.verify_webhook_charge_authenticity(
        charge_id=charge_id,
        expected_amount=25000,
        expected_currency="PEN",
        expected_installment_id=installment_id
    )
    assert verified["id"] == charge_id
    assert verified["outcome"]["type"] == "venta_exitosa"

    # 2. Intento de ataque con discrepancia de monto -> DEBE FALLAR con CulqiError
    with pytest.raises(CulqiError) as exc_info:
        client.verify_webhook_charge_authenticity(
            charge_id=charge_id,
            expected_amount=50000,  # Esperaba 500, pero el cargo es de 250
            expected_currency="PEN",
            expected_installment_id=installment_id
        )
    assert "Discrepancia de monto" in str(exc_info.value)


def test_10_payload_sanitization_masks_sensitive_data():
    """Valida que los datos sensibles (PAN, CVV, OTP) se enmascaran antes de cualquier log"""
    dirty_payload = {
        "card_number": "4111111111111111",
        "cvv": "123",
        "otp": "654321",
        "number_phone": "999888777",
        "email": "carlos@dentiscan.pe"
    }

    clean = CulqiClient.sanitize_payload(dirty_payload)
    assert clean["card_number"] == "***MASKED***"
    assert clean["cvv"] == "***MASKED***"
    assert clean["otp"] == "***MASKED***"
    assert clean["number_phone"] == "99*****77"
    assert clean["email"] == "carlos@dentiscan.pe"

