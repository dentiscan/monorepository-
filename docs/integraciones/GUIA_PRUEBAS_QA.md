# GUÍA DE EJECUCIÓN DE PRUEBAS FINANCIERAS EN ENTORNO QA (V2)
**Ambiente:** Contenedores QA de DentiScan en Docker Compose  
**Fecha:** 31 de Octubre de 2026  

---

## 1. PRE-REQUISITOS

- Docker Desktop activo en Windows.
- Contenedores QA levantados (`dentiscan-postgres-test`, `dentiscan-clinic-test`, `dentiscan-subscription-test`, `dentiscan-gateway-test`).
- Variable de entorno de seguridad obligatoria: `DENTISCAN_TEST_ENV=isolated_qa`.

---

## 2. EJECUCIÓN DE PRUEBAS AUDITADAS (70 PRUEBAS)

### Ejecutar las 5 suites consolidadas:
```cmd
set DENTISCAN_TEST_ENV=isolated_qa&& pytest tests/test_mercadopago_subscriptions_qa.py tests/test_mercadopago_patient_payments_qa.py tests/test_mercadopago_security_and_webhooks_qa.py tests/test_culqi_real_sandbox_and_installments_qa.py tests/test_patient_financial_security_and_failures_qa.py -v
```

### Ejecutar exclusivamente Mercado Pago Suscripciones (15 pruebas):
```cmd
set DENTISCAN_TEST_ENV=isolated_qa&& pytest tests/test_mercadopago_subscriptions_qa.py -v
```

### Ejecutar exclusivamente Mercado Pago Cuotas de Pacientes (15 pruebas):
```cmd
set DENTISCAN_TEST_ENV=isolated_qa&& pytest tests/test_mercadopago_patient_payments_qa.py -v
```

### Ejecutar Suite de Seguridad y Webhooks (13 pruebas):
```cmd
set DENTISCAN_TEST_ENV=isolated_qa&& pytest tests/test_mercadopago_security_and_webhooks_qa.py -v
```

### Ejecutar Suite de Culqi Sandbox y Cuotas (15 pruebas):
```cmd
set DENTISCAN_TEST_ENV=isolated_qa&& pytest tests/test_culqi_real_sandbox_and_installments_qa.py -v
```

### Ejecutar Suite de Concurrencia y Fallos (12 pruebas):
```cmd
set DENTISCAN_TEST_ENV=isolated_qa&& pytest tests/test_patient_financial_security_and_failures_qa.py -v
```

---

## 3. VERIFICACIÓN DE INVIOLABILIDAD PRODUCTIVA

Para comprobar que la base de datos principal (`dentiscan_db` :5432) no ha sufrido ninguna modificación:
```powershell
python scratch/verify_production_untouched.py
```
Resultado esperado:
- Base: `dentiscan_db`
- Versión Alembic: `0010_invitation_redemptions`
- Usuarios: 2,490
- Invitaciones: 658
- Registros clínicos: 32
- Tablas financieras: 0

