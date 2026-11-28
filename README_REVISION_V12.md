# DentiScan — Documento Maestro de Revisión Técnica y Auditoría V12

**Versión:** 12.0.0  
**Fecha:** 31 de octubre de 2026 / 1 de noviembre de 2026  
**Autor:** Antigravity AI — Principal Software Engineer & Distributed Systems Architect  
**Destinatarios:** Product Owner DentiScan, Equipo de Desarrollo & Auditoría Independiente Externa  
**Estado de Despliegue:** **QA COMPLETADO / NO-GO PARA PRODUCCIÓN LIVE (BLOQUEADO EXTERNO POR CERTIFICACIÓN)**  

---

## 1. Resumen Ejecutivo de la Versión V12

La versión V12 de la plataforma DentiScan implementa la subsanación exhaustiva y verificable de los ocho (8) hallazgos de severidad Crítica, Alta y Media detectados en la auditoría independiente V11 (`AUDITORIA_INDEPENDIENTE_V11.md`), así como la ejecución y aprobación del 100% de los 44 escenarios mandatorios de validación establecidos en `MATRIZ_ACEPTACION_V12.md`.

Esta versión garantiza la integridad financiera estricta y desacoplada de los dos dominios de la plataforma:
1. **Dominio SaaS Odontológico:** Suscripciones recurrentes del odontólogo mediante Mercado Pago Preapproval (con verificación criptográfica HMAC-SHA256, anti-downgrade y vinculación contractual estricta por `preapproval_id` e id de pago local).
2. **Dominio Pacientes & Finanzas Clínicas:** Métodos de pago Card-on-File, débitos recurrentes bajo mandatos informados explícitos, y planes de amortización en cuotas basados exclusivamente en presupuestos clínicos aprobados (`APPROVED`).

Se mantiene la garantía absoluta de **aislamiento de entornos**: la base de datos de producción `dentiscan_db` (puerto 5432) permanece en la migración `0010_invitation_redemptions` con **cero (0) escrituras o mutaciones**. La evolución estructural V12 reside en la migración aditiva `0012_v12_financial_mandates_and_plans_schema.py` desplegada exclusivamente en el clúster QA (`dentiscan_test_db`, puerto 5433).

---

## 2. Diagrama de Arquitectura y Topología de Servicios

```mermaid
flowchart TD
    subgraph ClientLayer ["Capa de Clientes"]
        MobileApp["Flutter Mobile App (Odontólogos / Pacientes)"]
    end

    subgraph GatewayLayer ["API Gateway (Puerto 8000 Dev / 8005 QA)"]
        GW["FastAPI Gateway"]
        AuthFilter["Filtro de Seguridad JWT & Sanitización de Headers"]
    end

    subgraph Microservices ["Microservicios Internos (Red Aislada Docker)"]
        IdentitySvc["Identity Service (identity_schema)"]
        ClinicSvc["Clinic Service (clinic_schema)"]
        SubSvc["Subscription Service (subscription_schema)"]
    end

    subgraph DataLayer ["Capa de Datos Relacional PostgreSQL"]
        subgraph ProdDB ["PRODUCCIÓN (Puerto 5432) - 100% INTACTO"]
            P_DB[("dentiscan_db\nAlembic 0010\nZero Writes")]
        end
        subgraph QADB ["QA AISLADO (Puerto 5433)"]
            Q_DB[("dentiscan_test_db\nAlembic 0012\nMandatos & Cuotas")]
        end
    end

    subgraph ExternalProviders ["Pasarelas Externas (TEST / Sandbox)"]
        MP["Mercado Pago API (TEST / Preapproval)"]
        Culqi["Culqi API (TEST / Tokenización)"]
    end

    MobileApp -->|HTTPS / JWT Bearer| GW
    GW --> AuthFilter
    AuthFilter -->|X-Patient-Id / X-Internal-Service-Key| ClinicSvc
    AuthFilter -->|X-Internal-Service-Key| SubSvc
    AuthFilter -->|X-Internal-Service-Key| IdentitySvc

    ClinicSvc -->|Persistencia QA 5433| Q_DB
    SubSvc -->|Persistencia QA 5433| Q_DB
    IdentitySvc -->|Persistencia QA 5433| Q_DB

    SubSvc -->|Webhooks Firmados & Verificación GET| MP
    ClinicSvc -->|Tokenización Segura Sin PAN/CVV| Culqi

    style ProdDB fill:#ffcccc,stroke:#ff0000,stroke-width:2px;
    style QADB fill:#d4edda,stroke:#28a745,stroke-width:2px;
```

---

## 3. Matriz de Corrección de Hallazgos V11

| Código Hallazgo | Severidad | Descripción del Hallazgo Original | Corrección Implementada en V12 | Archivos Clave Modificados | Escenarios de Prueba Aprobados |
|---|---|---|---|---|---|
| **V11-C01** | CRÍTICA | Creación de planes de cuotas sobre presupuestos en estados no ejecutables (`DRAFT`, `SENT`, `REJECTED`). | Bloqueo pesimista `SELECT ... FOR UPDATE` sobre el presupuesto; rechazo fail-closed (`HTTP 409 Conflict`) si el estado no es estrictamente `APPROVED`. | `backend/clinic_service/app/api/patient_finances.py` | `BUD-01`, `BUD-02`, `BUD-03`, `BUD-04` |
| **V11-C02** | CRÍTICA | Creación de planes `AUTO_DEBIT` sin validación estricta de titularidad de tarjeta o con mandatos revueltos/revocados. | Validación obligatoria de `payment_method_id` activo del paciente titular y verificación de mandato `AUTHORIZED`/`ACTIVE` específico para la clínica acreedora con consentimiento expreso vigente. | `backend/clinic_service/app/schemas/patient_payments.py`, `backend/clinic_service/app/api/patient_finances.py` | `PLAN-01`, `PLAN-02`, `PLAN-03`, `PLAN-04` |
| **V11-C03** | CRÍTICA | Omisión de persistencia de columnas relacionales y foreign keys en `installment_plans`. | Evolución relacional en Alembic 0012: adición de `charge_mode`, `payment_method_id` (FK RESTRICT), `authorization_id` (FK RESTRICT), `currency`, `budget_version` e índices de integridad. | `backend/clinic_service/alembic/versions/0012_v12_financial_mandates_and_plans_schema.py`, `models/clinic.py` | `PLAN-04`, `PLAN-05`, `PLAN-06`, `MIG-04` |
| **V11-A04** | ALTA | Desvinculación de suscripciones SaaS frente a eventos `preapproval` remotos cruzados o con external_reference ajena. | Verificación de vínculo contractual local mediante `SubscriptionPayment` (`payment_method == f"MP:{preapproval_id}"` o delimitador estricto). Anti-downgrade ante eventos tardíos en suscripciones `PAID`/`CANCELLED`. | `backend/subscription_service/app/api/internal_subscriptions.py` | `MP-01`, `MP-02`, `MP-03`, `MP-04`, `MP-05`, `MP-06` |
| **V11-A05** | ALTA | Desajustes de redondeo y milésimas en importes monetarios (`Decimal` vs `float`). | Tipo estricto `MonetaryAmount` con validación previa que prohíbe `NaN`, `Infinity`, notación científica infinita y más de 2 posiciones decimales. Validación de cuadre exacto de cuotas al céntimo. | `backend/clinic_service/app/schemas/patient_payments.py`, `backend/gateway/app/api/v1/patient_payments.py` | `MON-01`, `MON-02`, `MON-03`, `MON-04`, `MON-05`, `MON-06` |
| **V11-A06** | ALTA | Inyección de cabeceras de identidad (`X-Patient-Id`, `X-Staff-Role`) en autorizaciones comerciales. | Gateway elimina incondicionalmente cabeceras de contexto inyectadas por clientes públicos y las genera a partir de tokens JWT criptográficamente válidos. El endpoint interno rechaza solicitudes sin `X-Patient-Id` (401/403) o emitidas por staff (403). | `backend/gateway/app/api/v1/patient_payments.py`, `backend/clinic_service/app/api/patient_finances.py` | `AUTH-01`, `AUTH-02`, `AUTH-03`, `AUTH-04` |
| **V11-M07** | MEDIA | Valores por defecto permisivos en `patient_merchant_authorizations` que favorecían consentimiento implícito. | Modificación en Alembic 0012: `status` con server_default `'PENDING'`, `consent_given` con server_default `false`. Inserto sin datos queda explícitamente pendiente y no consentido. | `backend/clinic_service/alembic/versions/0012_v12_financial_mandates_and_plans_schema.py` | `AUTH-05` |
| **V11-M08** | MEDIA | Ausencia de bitácora append-only para auditoría inmutable de consentimientos y revocaciones. | Creación de tabla `clinic_schema.patient_merchant_authorization_events` con hash criptográfico SHA-256 de términos legales, versión, actor, canal y marca de tiempo. | `backend/clinic_service/alembic/versions/0012_v12_financial_mandates_and_plans_schema.py`, `models/clinic.py` | `AUTH-06`, `AUTH-07`, `AUTH-08` |

---

## 4. Procedimiento de Despliegue y Reproducibilidad en QA

Para reproducir la verificación completa en el entorno de pruebas sin interactuar con la base de datos principal:

1. **Configuración de Variables de Entorno de Seguridad:**
   ```bash
   export DENTISCAN_TEST_ENV="isolated_qa"
   export INTERNAL_SERVICE_SECRET="<PLACEHOLDER_TEST_INTERNAL_SECRET>"
   export MERCADOPAGO_WEBHOOK_SECRET="<PLACEHOLDER_TEST_WEBHOOK_SECRET>"
   export MERCADOPAGO_ACCESS_TOKEN="<PLACEHOLDER_TEST_MP_TOKEN>"
   ```

2. **Aplicación de Migraciones en Base QA (Puerto 5433):**
   ```bash
   alembic -c backend/clinic_service/alembic.ini upgrade head
   ```

3. **Ejecución de la Suite V12 Completa (44 escenarios):**
   ```bash
   pytest tests/test_v12_security_auditoria_qa.py -v
   ```

4. **Verificación de No Afectación en Base Principal (Puerto 5432):**
   ```bash
   python tests/dentiscan_db_integrity.py
   # Salida esperada: PRIMARY DB INTEGRITY VERIFIED 100%: 0 modifications detected.
   ```

---

## 5. Declaración de Dictamen Técnico

- **Entorno de Pruebas (QA Aislado):** **APROBADO (GO EN QA / 44 DE 44 ESCENARIOS PASADOS)**.
- **Entorno Productivo (LIVE Payments):** **NO-GO / BLOQUEO EXTERNO DE SEGURIDAD (QA_PARTIAL_BLOCKED_EXTERNAL)**. No se autoriza el paso a pagos reales hasta que la auditoría externa ratifique formalmente esta entrega y se completen las credenciales productivas oficiales de Mercado Pago y Culqi con los comercios habilitados.

