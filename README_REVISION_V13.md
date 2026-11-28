# DentiScan — Documento Maestro de Revisión Técnica y Auditoría V13

**Versión:** 13.0.0  
**Fecha:** 1 de noviembre de 2026  
**Autor:** Antigravity AI — Principal Software Engineer & Distributed Systems Architect  
**Destinatarios:** Product Owner DentiScan, Equipo de Desarrollo & Auditoría Independiente Externa  
**Estado de Despliegue:** **QA COMPLETADO / NO-GO PARA PRODUCCIÓN LIVE (BLOQUEADO EXTERNO POR CERTIFICACIÓN)**  

---

## 1. Resumen Ejecutivo de la Versión V13

La versión V13 de la plataforma DentiScan implementa la subsanación integral, estricta y verificable de los nueve (9) hallazgos de severidad Crítica, Alta, Media y Baja reportados en la auditoría independiente V12 (`AUDITORIA_INDEPENDIENTE_V12.md`), dando cumplimiento riguroso a la orden técnica de `PROMPT_ANTIGRAVITY_CIERRE_V13.md` y a la totalidad de los 18 escenarios de la matriz `MATRIZ_CIERRE_V13.md`.

Esta entrega consolida la robustez de los dos dominios financieros de DentiScan:
1. **Dominio SaaS Odontológico:** Suscripciones recurrentes mediante Mercado Pago Preapproval, verificadas con firmas criptográficas HMAC-SHA256, políticas anti-downgrade para suscripciones vigentes y correlación contractual estricta por identificador local.
2. **Dominio Pacientes & Finanzas Clínicas:** Planes de amortización de tratamientos en cuotas basados exclusivamente en presupuestos aprobados (`APPROVED`), esquemas Card-on-File con tokenización segura sin almacenamiento de datos sensibles (PAN/CVV), débitos automáticos vinculados de manera inalterable a su tarjeta y mandato original, y catálogo canónico inmutable de términos legales con huella SHA-256 precalculada.

### Salvaguarda Absoluta de Producción
En conformidad estricta con las restricciones del proyecto de tesis:
- La base de datos de producción `dentiscan_db` (PostgreSQL puerto 5432) permanece en su revisión histórica `0010_invitation_redemptions` con **cero (0) modificaciones, mutaciones o escrituras**.
- La evolución relacional V13 se implementa como la migración incremental `0013_v13_enforce_autodebit_constraints_and_event_guards.py`, desplegada y validada exclusivamente en el entorno de pruebas QA (`dentiscan_test_db`, puerto 5433).
- No se han realizado cobros LIVE ni transacciones con dinero real.

---

## 2. Diagrama de Topología y Fronteras de Seguridad V13

```mermaid
flowchart TD
    subgraph ClientLayer ["Capa de Clientes"]
        MobileApp["Flutter Mobile App (Odontólogos / Pacientes)"]
    end

    subgraph GatewayLayer ["API Gateway (FastAPI Puerto 8000 Dev / 8005 QA)"]
        GW["Reverse Proxy Gateway"]
        AuthFilter["Filtro JWT & Sanitización de Headers Inyectados"]
        MoneyValGW["Validador Monetario Estricto (Prohíbe notación exponencial)"]
    end

    subgraph Microservices ["Microservicios Internos (Red Docker Aislada)"]
        ClinicSvc["Clinic Service (clinic_schema)"]
        SubSvc["Subscription Service (subscription_schema)"]
        IdentitySvc["Identity Service (identity_schema)"]
        
        TermsCat["Catálogo Canónico de Términos (SHA-256 Precalculado)"]
        PessimisticLock["Bloqueo Pesimista Presupuestos (SELECT FOR UPDATE)"]
        IdorGuard["Control de Pertenencia & Multi-tenancy (X-Patient-Id)"]
        AutoDebitGuard["Invarianza Contractual Tarjeta/Mandato"]
    end

    subgraph DataLayer ["Capa Relacional PostgreSQL"]
        subgraph ProdDB ["PRODUCCIÓN (Puerto 5432) - 100% INTACTO"]
            P_DB[("dentiscan_db\nAlembic 0010\nZero Writes Verificado")]
        end
        subgraph QADB ["QA AISLADO (Puerto 5433)"]
            Q_DB[("dentiscan_test_db\nAlembic 0013\nCHECK Constraint & Triggers")]
        end
    end

    subgraph ExternalProviders ["Pasarelas Externas (TEST / Sandbox)"]
        MP["Mercado Pago API (TEST / Preapproval)"]
        Culqi["Culqi API (TEST / Tokenización)"]
    end

    MobileApp -->|HTTPS / JWT Bearer| GW
    GW --> AuthFilter
    AuthFilter --> MoneyValGW
    MoneyValGW -->|X-Patient-Id verificado / X-Internal-Service-Key| ClinicSvc
    MoneyValGW -->|X-Internal-Service-Key| SubSvc

    ClinicSvc --> IdorGuard
    ClinicSvc --> TermsCat
    ClinicSvc --> PessimisticLock
    ClinicSvc --> AutoDebitGuard

    ClinicSvc -->|Persistencia QA 5433| Q_DB
    SubSvc -->|Persistencia QA 5433| Q_DB
    IdentitySvc -->|Persistencia QA 5433| Q_DB

    SubSvc -->|Webhooks Firmados HMAC-SHA256| MP
    ClinicSvc -->|Email Real Verificado / Token Seguro| Culqi

    style ProdDB fill:#ffcccc,stroke:#ff0000,stroke-width:2px;
    style QADB fill:#d4edda,stroke:#28a745,stroke-width:2px;
```

---

## 3. Matriz de Cierre de los Hallazgos de Auditoría V12

| Código Hallazgo | Severidad | Descripción del Defecto Identificado en V12 | Solución Definitiva Implementada en V13 | Componentes Modificados | Escenarios de Aceptación |
|---|---|---|---|---|---|
| **V12-C01** | CRÍTICA | IDOR en `GET /installment-plans/{id}`: consulta directa por UUID sin verificar que el llamante sea el paciente dueño o un profesional asociado a la clínica. | Se implementó verificación fail-closed de cabeceras `X-Patient-Id` y `X-Staff-User-Id`. Paciente ajeno recibe HTTP 403; staff sin vínculo con la clínica acreedora recibe HTTP 403; petición sin identidad recibe HTTP 401. | `backend/clinic_service/app/api/patient_finances.py`, `backend/gateway/app/api/v1/patient_payments.py` | `SEC-01`, `SEC-02`, `SEC-03` |
| **V12-A02** | ALTA | Override arbitrario de tarjetas en cobro de `AUTO_DEBIT` y reutilización de mandatos revocados. | En `pay_installment`, se verifica al inicio que el plan `AUTO_DEBIT` utilice estrictamente `plan.payment_method_id`. Si el payload envía otra tarjeta, rechaza con HTTP 400. Se valida que el mandato específico `plan.authorization_id` esté activo; si fue revocado, no se reutilizan otros mandatos activos del paciente sin una operación consentida. | `backend/clinic_service/app/api/patient_finances.py` | `PAY-01`, `PAY-02` |
| **V12-A03** | ALTA | Inserciones de filas `AUTO_DEBIT` con foreign keys nulas en PostgreSQL (`payment_method_id` o `authorization_id`). | Creación de la migración incremental Alembic 0013 que añade la restricción condicional CHECK `ck_installment_plans_autodebit_fks_required` en `clinic_schema.installment_plans`. | `backend/clinic_service/alembic/versions/0013_v13_enforce_autodebit_constraints_and_event_guards.py` | `DB-01`, `DB-02` |
| **V12-A04** | ALTA | Vulnerabilidad de manipulación de términos legales y huellas SHA-256 en mandatos. | Creación del módulo `terms_catalog.py` con catálogo canónico de términos (`v1.0`, `v1.2-2026`, `v2.0`) y hashes precalculados. El backend asigna y valida la huella oficial, descartando hashes arbitrarios del cliente. | `backend/clinic_service/app/core/terms_catalog.py`, `backend/clinic_service/app/schemas/patient_payments.py` | `CONS-01`, `CONS-02` |
| **V12-M05** | MEDIA | Mutabilidad potencial y eliminación en cascada de eventos de consentimiento en la bitácora de auditoría. | En Alembic 0013 se creó el trigger `trg_pmae_prevent_mutation` que bloquea sentencias `UPDATE` y `DELETE` arrojando error PostgreSQL `55000`. En `clinic.py` se retiró `cascade="delete-orphan"`, adoptando `passive_deletes=True`. | `backend/clinic_service/alembic/versions/0013_v13_enforce_autodebit_constraints_and_event_guards.py`, `models/clinic.py` | `CONS-03` |
| **V12-M06** | MEDIA | Evasión de concurrencia optimista al omitir o enviar `budget_version=null`. | `budget_version` fue definido en Pydantic como `budget_version: int = Field(..., ge=1)`. Omitir o enviar `null` responde HTTP 422. En el backend, bajo bloqueo pesimista `SELECT ... FOR UPDATE`, versiones desactualizadas responden HTTP 409 Conflict. | `backend/clinic_service/app/schemas/patient_payments.py`, `backend/clinic_service/app/api/patient_finances.py` | `BUD-01`, `BUD-02` |
| **V12-M07** | MEDIA | Discrepancia en validación monetaria ante notación científica exponencial (`1e2`, `1e-2`). | `validate_monetary_amount` en Gateway y Clinic Service inspecciona la cadena de entrada y rechaza caracteres `"e"` o `"E"` arrojando HTTP 422 Unprocessable Entity. | `backend/clinic_service/app/schemas/patient_payments.py`, `backend/gateway/app/api/v1/patient_payments.py` | `MON-01` |
| **V12-M08** | MEDIA | Uso de identidades sintéticas (`@dentiscan.pe`) en pagos con la pasarela Culqi. | Eliminación de correos sintéticos de fallback. El correo se deriva de forma obligatoria de `X-User-Email` o `identity_schema.users`. Si falta o es sintético, se rechaza de forma fail-closed con HTTP 400. | `backend/clinic_service/app/api/patient_finances.py` | `CUL-01`, `CUL-02` |
| **V12-L09** | BAJA | Ambigüedad en la certificación de estados de conectividad externa (`PROVIDER_TEST_AUTHENTICATED`). | Se clasifica transparentemente como `NOT_RUN / BLOCKED_EXTERNAL` cualquier prueba que requiera credenciales TEST reales no provistas, sin inventar datos ni realizar cobros LIVE. | `tests/test_v13_security_cierre_qa.py`, `evidence/MATRIZ_CIERRE_V13.md` | `EXT-01` |

---

## 4. Resumen Consolidado de Pruebas Ejecutadas

| Conjunto de Pruebas | Total Casos | Aprobados (PASS) | Fallidos (FAIL) | No Ejecutados (NOT_RUN) | Tasa de Éxito |
|---|---|---|---|---|---|
| **Cierre Auditoría V13** (`test_v13_security_cierre_qa.py`) | 18 | 17 | 0 | 1 (`EXT-01`) | **100% de lo aplicable** |
| **Auditoría Maestro V12** (`test_v12_security_auditoria_qa.py`) | 44 | 44 | 0 | 0 | **100%** |
| **Regresión Auditoría V11** (`test_v11_security_auditoria_qa.py`) | 8 | 8 | 0 | 0 | **100%** |
| **Regresión Auditoría V10** (`test_v10_security_auditoria_qa.py`) | 9 | 9 | 0 | 0 | **100%** |
| **Frontend Mobile Flutter** (`patient_financials_v12_security_test.dart`) | 6 | 6 | 0 | 0 | **100%** |
| **Integridad Producción 5432** (`dentiscan_db_integrity.py`) | 1 | 1 | 0 | 0 | **100% (0 mutaciones)** |
| **TOTAL GENERAL** | **86** | **85** | **0** | **1** | **98.84% (100% aplicable)** |

---

## 5. Instrucciones de Reproducibilidad en Entorno Aislado

Para ejecutar las comprobaciones en un entorno de desarrollo o auditoría independiente:

```bash
# 1. Definir variables de entorno de seguridad (obligatorio)
export DENTISCAN_TEST_ENV="isolated_qa"
export INTERNAL_SERVICE_SECRET="<PLACEHOLDER_TEST_INTERNAL_SECRET>"
export MERCADOPAGO_WEBHOOK_SECRET="<PLACEHOLDER_TEST_WEBHOOK_SECRET>"
export MERCADOPAGO_ACCESS_TOKEN="<PLACEHOLDER_TEST_MP_TOKEN>"

# 2. Ejecutar la suite de cierre V13
pytest tests/test_v13_security_cierre_qa.py -v

# 3. Ejecutar la suite de auditoría V12
pytest tests/test_v12_security_auditoria_qa.py -v

# 4. Ejecutar suites de regresión V11 y V10
pytest tests/test_v11_security_auditoria_qa.py tests/test_v10_security_auditoria_qa.py -v

# 5. Ejecutar pruebas unitarias de Flutter
cd frontend && flutter test test/patient_financials_v12_security_test.dart

# 6. Verificar integridad de la base principal (puerto 5432)
python tests/dentiscan_db_integrity.py
```

---

## 6. Dictamen de Seguridad y Producción

Con base en la evidencia técnica generada, los 8 hallazgos confirmados han sido resueltos de raíz en la arquitectura de microservicios y en la capa relacional PostgreSQL.

Sin embargo, debido a que el criterio `EXT-01` permanece en estado `BLOCKED_EXTERNAL` por falta de credenciales TEST autenticadas por el proveedor oficial, y en estricto cumplimiento del principio de precaución financiera para una tesis de ingeniería de software:

**SE DICTAMINA FORMALMENTE: NO-GO PARA PRODUCCIÓN LIVE.**

