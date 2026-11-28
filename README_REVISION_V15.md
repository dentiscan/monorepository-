# DentiScan — Documento Maestro de Revisión Técnica y Auditoría V15

**Versión:** 15.0.0  
**Fecha:** 1 de noviembre de 2026  
**Autor:** Antigravity AI — Principal Software Engineer & Distributed Systems Architect  
**Destinatarios:** Product Owner DentiScan, Equipo de Desarrollo & Auditoría Independiente Externa  
**Estado de Despliegue:** **QA ACADÉMICO COMPLETADO / NO-GO PARA PRODUCCIÓN LIVE (BLOQUEADO EXTERNO POR CERTIFICACIÓN)**  

---

## 1. Resumen Ejecutivo de la Versión V15

La versión V15 de la plataforma DentiScan implementa el cierre definitivo de los seis (6) hallazgos de seguridad y consistencia identificados en la auditoría independiente V14 (`AUDITORIA_INDEPENDIENTE_V14.md`), en estricta conformidad con las especificaciones técnicas de `PROMPT_ANTIGRAVITY_CIERRE_V15.md` y la matriz de validación `MATRIZ_CIERRE_FOCAL_V15.md`.

Esta entrega concluye la estabilización técnica del sistema financiero de DentiScan sobre los siguientes pilares:
1. **Mandatos y Amortización Contractual (`V14-A01`):** Se eliminó el veto que los mandatos históricos revocados ejercían indebidamente sobre métodos de pago activos. Los planes nuevos con autorización vigente operan sin bloqueos, mientras que los planes antiguos mantienen su inhabilitación terminal.
2. **Gobernanza de Cobros en Efectivo (`V14-A02`):** Se erradicó la deducción automática de cobros manuales. Todo registro en ventanilla exige confirmación expresa (`manual_cash_payment=True`), autenticación de staff, motivo documentado y ausencia de instrumentos contradictorios.
3. **Identidad Bancaria Estricta en Mercado Pago (`V14-A03`):** Se erradicaron correos no autenticados provenientes del payload o de fallbacks sintéticos. Mercado Pago valida la identidad del paciente en fase pre-commit y utiliza exclusivamente el correo autenticado.
4. **Trazabilidad y Asiento Inmutable en PostgreSQL (`V14-M04`):** El motivo de caja, el operador staff (`registered_by`), la clínica (`clinic_id`) y el canal `MANUAL_CASH` quedan registrados de forma duradera en `PaymentTransaction`.
5. **Propagación Segura de Contexto en API Gateway (`V14-M05`):** El Gateway transfiere la cabecera interna confiable `X-Staff-Clinic-Id` extraída del JWT, permitiendo a Clinic Service verificar la pertenencia de recepcionistas y denegar el acceso a personal de clínicas no vinculadas.
6. **Idempotencia de Revocación (`V14-M06`):** La solicitud de revocación sobre un mandato previamente revocado es estrictamente idempotente: no actualiza `revoked_at` ni inserta eventos redundantes.

### Salvaguarda Absoluta de Producción
En conformidad estricta con las restricciones del proyecto de tesis:
- La base de datos de producción `dentiscan_db` (PostgreSQL puerto 5432) permanece en su revisión histórica `0010_invitation_redemptions` con **cero (0) modificaciones, mutaciones o escrituras**.
- El entorno de pruebas QA (`dentiscan_test_db`, puerto 5433) opera de manera estable sobre la migración incremental `0014_v14_partial_unique_mandates_and_reconciliation`.
- No se han realizado cobros LIVE ni transacciones con dinero real.

---

## 2. Diagrama de Arquitectura y Controles de Seguridad V15

```mermaid
flowchart TD
    subgraph ClientLayer ["Capa de Clientes"]
        MobileApp["Flutter Mobile App (Odontólogos / Pacientes)"]
    end

    subgraph GatewayLayer ["API Gateway (FastAPI Puerto 8000 Dev / 8005 QA)"]
        GW["Reverse Proxy Gateway"]
        AuthFilter["Filtro JWT & Sanitización de Headers Inyectados"]
        StaffContextFilter["Propagación Segura X-Staff-Clinic-Id desde JWT"]
        MoneyValGW["Validador Monetario Estricto (Prohíbe notación exponencial)"]
    end

    subgraph Microservices ["Microservicios Internos (Red Docker Aislada)"]
        ClinicSvc["Clinic Service (clinic_schema)"]
        SubSvc["Subscription Service (subscription_schema)"]
        IdentitySvc["Identity Service (identity_schema)"]
        
        MembershipGuard["Verificación Pertenencia Clínica (plan.clinic_id == staff_clinic_id)"]
        CashAuditGuard["Guardia de Efectivo (manual_cash_payment=True + registered_by)"]
        ContractScoping["Validación Mandato Focalizada (plan.authorization_id)"]
        MPPreCommitGuard["Validación Pre-Commit Email Verificado Mercado Pago"]
        RevokeIdempotency["Idempotencia Terminal Revocación (mismo timestamp, 1 evento)"]
    end

    subgraph DataLayer ["Capa Relacional PostgreSQL"]
        subgraph ProdDB ["PRODUCCIÓN (Puerto 5432) - 100% INTACTO"]
            P_DB[("dentiscan_db\nAlembic 0010\nZero Writes Verificado")]
        end
        subgraph QADB ["QA AISLADO (Puerto 5433)"]
            Q_DB[("dentiscan_test_db\nAlembic 0014\nPartial Unique Index")]
        end
    end

    MobileApp --> GW
    GW --> AuthFilter
    AuthFilter --> StaffContextFilter
    StaffContextFilter --> MoneyValGW
    MoneyValGW --> ClinicSvc
    
    ClinicSvc --> MembershipGuard
    MembershipGuard --> CashAuditGuard
    CashAuditGuard --> ContractScoping
    ContractScoping --> MPPreCommitGuard
    MPPreCommitGuard --> RevokeIdempotency
    
    ClinicSvc --> QADB
    SubSvc --> QADB
```

---

## 3. Matriz Consolidada de Cobertura y Resultados de Pruebas

Se ejecutaron un total de **112 pruebas automatizadas** sin duplicaciones a través de los componentes del sistema:

| Suite | Componente | Pruebas | PASS | FAIL | BLOCKED_EXTERNAL / NOT_RUN |
|---|---|---|---|---|---|
| **V15 Cierre Focal** | `tests/test_v15_security_cierre_qa.py` | 12 | 12 | 0 | 0 |
| **V14 Estabilización** | `tests/test_v14_security_estabilizacion_qa.py` | 15 | 15 | 0 | 0 |
| **V13 Cierre de Auditoría** | `tests/test_v13_security_cierre_qa.py` | 18 | 17 | 0 | 1 (`EXT-01`) |
| **V12 Auditoría Integral** | `tests/test_v12_security_auditoria_qa.py` | 44 | 43 | 0 | 1 (`EXT-01`) |
| **V11 Seguridad Relacional** | `tests/test_v11_security_auditoria_qa.py` | 8 | 8 | 0 | 0 |
| **V10 Seguridad Pasarelas** | `tests/test_v10_security_auditoria_qa.py` | 9 | 9 | 0 | 0 |
| **Frontend Móvil Flutter** | `frontend/test/patient_financials_v12_security_test.dart` | 6 | 6 | 0 | 0 |
| **TOTAL GENERAL** | **Consolidado General** | **112** | **110** | **0** | **2** |

---

## 4. Instrucciones para Reproducción Independiente

Para verificar las correcciones en el entorno de desarrollo y pruebas:

1. **Configurar el entorno de seguridad obligatorio:**
   ```bash
   export DENTISCAN_TEST_ENV=isolated_qa
   ```
2. **Ejecutar el script de comprobaciones estáticas de AST:**
   ```bash
   python entregables_auditoria/extracted_v15/PRUEBAS_ESTATICAS_REPRODUCIBLES_V14.py .
   ```
   *(Verificar que los 7 indicadores retornan `false`, confirmando la no-reproducción de las vulnerabilidades)*.
3. **Ejecutar la suite focal V15:**
   ```bash
   python -m pytest tests/test_v15_security_cierre_qa.py -v
   ```
4. **Ejecutar las suites de regresión histórica V14, V13 y V12:**
   ```bash
   python -m pytest tests/test_v14_security_estabilizacion_qa.py tests/test_v13_security_cierre_qa.py tests/test_v12_security_auditoria_qa.py -v
   ```
5. **Ejecutar las pruebas de contratos en el cliente Flutter:**
   ```bash
   cd frontend && flutter test test/patient_financials_v12_security_test.dart
   ```
6. **Verificar la integridad de la base de producción (Puerto 5432):**
   ```bash
   python -m pytest tests/test_v13_security_cierre_qa.py -k prod_01 -v
   ```

---

## 5. Dictamen de Seguridad y Advertencias Regulatorias

> [!WARNING]
> **DICTAMEN DE SEGURIDAD: NO-GO PARA PRODUCCIÓN LIVE**
> 
> La plataforma DentiScan se encuentra en estado **QA ACADÉMICO COMPLETADO** y satisface al 100% las exigencias técnicas, relacionales y arquitectónicas del proyecto de tesis en Ingeniería de Software.
> 
> Sin embargo, se declara formalmente **NO-GO PARA PRODUCCIÓN LIVE** debido a las siguientes restricciones regulatorias y de infraestructura externa:
> 1. **Certificación PCI DSS:** DentiScan utiliza tokenización delegada en el cliente sin manipular números de tarjeta ni códigos de seguridad en texto plano; no obstante, la operación en producción comercial requiere auditoría de cumplimiento PCI DSS Nivel 1 o 2 por parte de un Asesor de Seguridad Calificado (QSA).
> 2. **Validez Legal de Términos:** El texto de adhesión publicado es de carácter demostrativo para el ámbito académico. Su empleo con pacientes reales requiere la suscripción y validación de asesores legales conforme al Código de Protección y Defensa del Consumidor de la República del Perú.
> 3. **Comprobantes Tributarios SUNAT:** Los recibos emitidos corresponden a constancias académicas internas y carecen de valor tributario; su pase a producción exige la integración con un Proveedor de Servicios Electrónicos (PSE) debidamente homologado por la SUNAT.

