# DentiScan — Documento Maestro de Revisión Técnica y Auditoría V14

**Versión:** 14.0.0  
**Fecha:** 1 de noviembre de 2026  
**Autor:** Antigravity AI — Principal Software Engineer & Distributed Systems Architect  
**Destinatarios:** Product Owner DentiScan, Equipo de Desarrollo & Auditoría Independiente Externa  
**Estado de Despliegue:** **QA COMPLETADO / NO-GO PARA PRODUCCIÓN LIVE (BLOQUEADO EXTERNO POR CERTIFICACIÓN)**  

---

## 1. Resumen Ejecutivo de la Versión V14

La versión V14 de la plataforma DentiScan implementa la estabilización técnica focalizada requerida por la auditoría independiente V13 (`AUDITORIA_INDEPENDIENTE_V13.md`), dando cumplimiento riguroso a las especificaciones de `PROMPT_ANTIGRAVITY_ESTABILIZACION_V14.md` y a los 15 escenarios obligatorios de `MATRIZ_ACEPTACION_FOCAL_V14.md`.

Esta entrega consolida la robustez y consistencia de los dominios financiero, relacional y de identidad de DentiScan:
1. **Mandatos y Consentimiento por Épocas (`CONS-14`):** El estado `REVOKED` es terminal e irreversible. Si el paciente vuelve a otorgar consentimiento para la misma terna `(patient, clinic, payment_method)`, se crea un nuevo mandato con nuevo identificador UUID. Los planes antiguos asociados al mandato revocado quedan permanentemente inhabilitados para cobros automáticos y no pueden ser reactivados.
2. **Ciclo de Vida de Cuotas y Manejo Pre-Commit de Errores Culqi (`CUL-14`):** Se valida el correo electrónico de identidad del paciente *antes* de asentar el estado `IN_PROCESS` o crear transacciones relacionales. Ante errores no bancarios, la cuota permanece en `PENDING` y los reintentos posteriores proceden limpiamente sin colisiones de idempotencia (HTTP 409).
3. **Catálogo Canónico de Términos Criptográficos (`TERMS-14`):** Se depuraron todos los hashes de fixture de prueba del entorno de producción. Solo se admiten hashes exactos que correspondan al SHA-256 precalculado del documento legal publicado (`v1.2-2026`).
4. **Desambiguación de Pagos en Efectivo en Planes AUTO_DEBIT (`CASH-14`):** Se eliminó la inferencia implícita de pagos en ventanilla ante la omisión de token. Todo cobro manual en efectivo exige una confirmación explícita (`manual_cash_payment=True`), autenticación de staff, motivo justificado y emisión de recibo académico sin simulación bancaria.
5. **Autenticación e Identidad en Clientes Culqi (`ID-14`):** Se erradicó el uso de correos sintéticos de fallback (`patient_...@dentiscan.pe`). La vinculación de tarjetas en Culqi exige correo electrónico verificado de la cuenta del usuario.

### Salvaguarda Absoluta de Producción
En conformidad estricta con las restricciones del proyecto de tesis:
- La base de datos de producción `dentiscan_db` (PostgreSQL puerto 5432) permanece en su revisión histórica `0010_invitation_redemptions` con **cero (0) modificaciones, mutaciones o escrituras**.
- La evolución relacional V14 se implementa como la migración incremental `0014_v14_partial_unique_mandates_and_reconciliation.py`, desplegada y validada exclusivamente en el entorno de pruebas QA (`dentiscan_test_db`, puerto 5433).
- No se han realizado cobros LIVE ni transacciones con dinero real.

---

## 2. Diagrama de Arquitectura y Fronteras de Seguridad V14

```mermaid
flowchart TD
    subgraph ClientLayer ["Capa de Clientes"]
        MobileApp["Flutter Mobile App (Odontólogos / Pacientes)"]
    end

    subgraph GatewayLayer ["API Gateway (FastAPI Puerto 8000 Dev / 8005 QA)"]
        GW["Reverse Proxy Gateway"]
        AuthFilter["Filtro JWT & Sanitización de Headers Inyectados"]
        MoneyValGW["Validador Monetario Estricto (Prohíbe notación exponencial)"]
        CashGuardGW["Desambiguación Explícita de Efectivo (manual_cash_payment)"]
    end

    subgraph Microservices ["Microservicios Internos (Red Docker Aislada)"]
        ClinicSvc["Clinic Service (clinic_schema)"]
        SubSvc["Subscription Service (subscription_schema)"]
        IdentitySvc["Identity Service (identity_schema)"]
        
        TermsCat["Catálogo Canónico de Términos (SHA-256 Oficial Exclusivo)"]
        PessimisticLock["Bloqueo Pesimista (SELECT FOR UPDATE)"]
        MandateEpochGuard["Terminalidad de Mandatos & Nuevo UUID"]
        PreCommitGuard["Validación Pre-Commit de Email Real"]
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
    AuthFilter --> MoneyValGW
    MoneyValGW --> CashGuardGW
    CashGuardGW --> ClinicSvc
    CashGuardGW --> SubSvc
    
    ClinicSvc --> PreCommitGuard
    PreCommitGuard --> MandateEpochGuard
    MandateEpochGuard --> PessimisticLock
    PessimisticLock --> TermsCat
    
    ClinicSvc --> QADB
    SubSvc --> QADB
```

---

## 3. Matriz de Cobertura y Resultados de Pruebas

Se ejecutaron un total de **100 pruebas automatizadas** sin duplicaciones a través de las distintas suites del sistema:

| Suite | Componente | Pruebas | PASS | FAIL | BLOCKED_EXTERNAL / NOT_RUN |
|---|---|---|---|---|---|
| **V14 Estabilización** | `tests/test_v14_security_estabilizacion_qa.py` | 15 | 15 | 0 | 0 |
| **V13 Cierre de Auditoría** | `tests/test_v13_security_cierre_qa.py` | 18 | 17 | 0 | 1 (`EXT-01`) |
| **V12 Auditoría Integral** | `tests/test_v12_security_auditoria_qa.py` | 44 | 43 | 0 | 1 (`EXT-01`) |
| **V11 Seguridad Relacional** | `tests/test_v11_security_auditoria_qa.py` | 8 | 8 | 0 | 0 |
| **V10 Seguridad Pasarelas** | `tests/test_v10_security_auditoria_qa.py` | 9 | 9 | 0 | 0 |
| **Frontend Móvil Flutter** | `frontend/test/patient_financials_v12_security_test.dart` | 6 | 6 | 0 | 0 |
| **TOTAL GENERAL** | **Consolidado General** | **100** | **98** | **0** | **2** |

---

## 4. Instrucciones para Reproducción Independiente

Para verificar las correcciones en un entorno limpio de desarrollo/QA:

1. **Configurar el entorno de seguridad obligatorio:**
   ```bash
   export DENTISCAN_TEST_ENV=isolated_qa
   ```
2. **Ejecutar la suite focal V14:**
   ```bash
   python -m pytest tests/test_v14_security_estabilizacion_qa.py -v
   ```
3. **Ejecutar las suites de regresión histórica V13 y V12:**
   ```bash
   python -m pytest tests/test_v13_security_cierre_qa.py tests/test_v12_security_auditoria_qa.py -v
   ```
4. **Ejecutar las pruebas de contratos en el cliente Flutter:**
   ```bash
   cd frontend && flutter test test/patient_financials_v12_security_test.dart
   ```
5. **Verificar la integridad de la base de producción (Puerto 5432):**
   ```bash
   python -m pytest tests/test_v13_security_cierre_qa.py -k prod_01 -v
   ```

---

## 5. Dictamen de Seguridad y Advertencias Regulatorias

> [!WARNING]
> **DICTAMEN DE SEGURIDAD: NO-GO PARA PRODUCCIÓN LIVE**
> 
> La plataforma DentiScan se encuentra en estado **QA COMPLETADO** y satisface al 100% las exigencias técnicas y académicas del proyecto de titulación en Ingeniería de Software.
> 
> Sin embargo, se declara formalmente **NO-GO PARA PRODUCCIÓN LIVE** debido a las siguientes restricciones regulatorias y de infraestructura externa:
> 1. **Certificación PCI DSS:** DentiScan utiliza tokenización en el cliente sin manipular números de tarjeta ni códigos de seguridad en texto plano; no obstante, la operación en producción comercial requiere auditoría de cumplimiento PCI DSS Nivel 1 o 2 por parte de un Asesor de Seguridad Calificado (QSA).
> 2. **Validez Legal de Términos:** El texto de adhesión publicado es de carácter demostrativo para el ámbito académico. Su empleo con pacientes reales requiere la suscripción y validación de asesores legales conforme al Código de Protección y Defensa del Consumidor (Ley N° 29571) de la República del Perú.
> 3. **Comprobantes Tributarios SUNAT:** Los recibos emitidos corresponden a constancias académicas internas y carecen de valor tributario; su pase a producción exige la integración con un Proveedor de Servicios Electrónicos (PSE) debidamente homologado por la SUNAT.

