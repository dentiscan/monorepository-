# DentiScan — Auditoría independiente del código financiero (ZIP de QA)

**Fecha:** 31-10-2026  
**Alcance:** revisión estática independiente de 42 entradas del ZIP `DentiScan_MercadoPago_QA_Auditoria_Codigo.zip` (41 archivos documentados más `MANIFEST.json`). No se ejecutó un servidor QA, no se usaron credenciales de pago ni se accedió a la base principal.  
**Integridad del ZIP:** SHA-256 `20da19417eb293b95088325508f193193cd255612ded531e8d43bbad2822bb0a`. Los 41 archivos del manifiesto tienen tamaño y SHA-256 coincidentes. Los 22 Python incluidos superaron compilación sintáctica local sin ejecutar código.

## Dictamen
**NO-GO para activar cobros, suscripciones pagadas o confiar en la contabilidad de cuotas.** Es trabajo de QA útil, pero los 54 tests reportados no demuestran pagos autenticados oficiales. Mantener `dentiscan_db` en Alembic 0010 y no usar credenciales LIVE.

## Hallazgos de seguridad y lógica

### CRÍTICO-01 — Suscripción pagada sin confirmación del proveedor
`backend/subscription_service/app/api/internal_subscriptions.py:205-253,259-299`: ante ausencia de credenciales o error de Mercado Pago (distinto de timeout), inventa `preapproval_id`, crea `SubscriptionPayment(status="PAID")` y establece `Subscription(status="ACTIVE")`. Debe fallar cerrado, con mock restringido a QA y explícito, o activar exclusivamente tras verificar estado externo.

### CRÍTICO-02 — Pagos de cuotas marcados como cobrados sin cargo
`backend/clinic_service/app/api/patient_finances.py:971-980,1122-1124,1231-1277`: cuando no existen credenciales, se generan identificadores de cargo ficticios y se amortizan cuotas reales de QA como `PAID`. Se admite un pago `MANUAL` sin verificar autoridad del actor o un proceso contable de aprobación. Desacoplar simulación, impedir transición a `PAID` en flujo proveedor sin confirmación verificable.

### CRÍTICO-03 — Webhook no autenticado puede afectar contabilidad
`backend/clinic_service/app/api/patient_finances.py:1543-1562,1583-1616,1637-1693`: si falta secreto o token del proveedor, no se exige firma ni comprobación externa; el payload recibido determina monto/cuota y puede liquidarla; incluso convierte un monto de 0 a saldo total. `backend/subscription_service/app/api/internal_subscriptions.py:560-595` sigue la misma pauta para suscripciones. El test `tests/test_mercadopago_security_and_webhooks_qa.py:160-172` acepta HTTP 200 para webhook sin firma. Todo webhook externo debe fallar cerrado cuando no hay secretos y verificar el recurso exacto del proveedor antes de alterar estados.

### CRÍTICO-04 — PAN y CVV viajan por los microservicios
`frontend/lib/features/finances/presentation/p026_add_card_screen.dart:151-163` y `frontend/lib/features/finances/data/patient_payment_repository.dart:240-292` envían `card_number`/`card_cvv` al Gateway; `backend/gateway/app/api/v1/patient_payments.py:25-55,245-286` los recibe, procesa y reemplaza por un token sintético. También `backend/gateway/app/api/v1/subscriptions.py:12-22` define PAN/CVV. El hecho de que no se guarden en BD no elimina la exposición. Sustituir por SDK/Checkout oficial con tokenización cliente, no procesar PAN ni CVV en DentiScan.

### ALTO-05 — Yape no tokenizado de forma oficial
`backend/clinic_service/app/services/mercadopago_client.py:250-290`: crea `token = "ype_token_" + otp`, que no es una respuesta autenticada de Mercado Pago; consultar la documentación de Orders Yape, obtener token mediante flujo oficial y no transitar OTP por FastAPI cuando la integración cliente lo permita. `backend/gateway/app/api/v1/patient_payments.py:289-305` registra Yape con token inventado como `ACTIVE` y lo llama `Autopago`.

### ALTO-06 — Autorización de pagos y monto controlado por cliente
`backend/gateway/app/api/v1/patient_payments.py:424-450`: autentica JWT pero no transmite al Clinic Service la identidad derivada para la operación de pago. `backend/clinic_service/app/api/patient_finances.py:773-805,843-854,856-885`: selecciona cuota por ID, acepta `payload.amount` y método por ID sin demostrar pertenencia a paciente ni consentimiento del comercio correspondiente. Verificar propiedad paciente-clínica, rol y amount ligado al saldo permitido, con prueba negativa paciente A -> cuota B.

### ALTO-07 — Pruebas confirman comportamiento simulado, no proveedor real
`tests/test_mercadopago_subscriptions_qa.py:276-312` usa token artificial `mp_tok_...` y espera `ACTIVE`. `tests/test_mercadopago_patient_payments_qa.py:350-385` paga sin método/token; `:509-568` inyecta webhook sintético para amortizar. `tests/test_mercadopago_security_and_webhooks_qa.py:160-172` permite que un webhook sin firma retorne 200. Las pruebas de conectividad TLS no son pagos autenticados.

### MEDIO-08 — Confusión entre Orders y Payments APIs
La app fue registrada como Checkout API vía Orders; la implementación principal usa `/v1/payments`, y la documentación del paquete dice erróneamente que `/v1/orders` se reserva a `merchant_orders` físicos. La referencia oficial describe Checkout API por Orders y por Payments como opciones distintas, y la guía Yape Orders utiliza POST `/v1/orders` y token oficial. Seleccionar conscientemente una vía compatible, alinear SDK, backend, webhooks y evidencia de prueba.

### MEDIO-09 — Montos y códigos de prueba insuficientemente separados
`backend/subscription_service/app/api/internal_subscriptions.py:276-299` crea comprobantes con identificación tributaria de demostración. Asegurar marca indeleble «comprobante interno sin validez tributaria»; prohibir simuladores en cualquier entorno no QA y evitar inputs públicos `simulate_fail`, `simulate_timeout` y `provider=MOCK` sin protección.

## Confirmación del paquete
- ZIP válido, 42 entradas, hash verificado, manifiesto con 41 archivos y huellas correctas.
- Sintaxis compilable de 22 archivos Python; esto **no** demuestra ejecución o integridad de lógica.
- No se observaron credenciales LIVE en una inspección por patrones; esa inspección no certifica ausencia universal de secretos. Continuar considerando el Access Token previamente divulgado como comprometido y rotarlo.
- La afirmación de `dentiscan_db` sin escrituras proviene de informes de Antigravity: no se conectó a la base principal durante esta auditoría.

## Orden recomendado de corrección
1. Bloquear falsa activación/contabilización de pagos y exigir prueba externa.
2. Fallar cerrado en webhooks, correlación única proveedor/intento y monto estricto.
3. Extraer PAN/CVV/OTP de FastAPI y usar tokenización real de cliente.
4. Rehacer Yape según API oficial y su disponibilidad para Perú.
5. Aplicar autorización estricta de cuota, paciente, clínica y cantidad.
6. Separar rigurosamente tests con mocks de respuestas reales autenticadas.
7. Validar flujo Android y suscripciones con test autorizado; no despliegue principal ni Alembic 0011 mientras tanto.

## Referencias públicas para validación
- Mercado Pago Checkout API Orders/Payments: https://www.mercadopago.com.pe/developers/es/reference/online-payments/checkout-api/overview
- Checkout API Orders Yape: https://www.mercadopago.com.pe/developers/es/docs/checkout-api-orders/payment-integration/websites/yape
- Checkout API Orders Android Cards: https://www.mercadopago.com.pe/developers/es/docs/checkout-api-orders/payment-integration/mobile/cards
