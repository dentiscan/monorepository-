# CHANGELOG — Implementación Técnica V10 (Auditoría V9)

Todas las remediaciones técnicas fueron verificadas directamente en el código fuente de los microservicios y validadas mediante pruebas automatizadas en el entorno aislado de QA (`localhost:5433` / `localhost:8005`).

---

### [10.0.0] - 2026-10-31

#### Corregido
- **[V9-C01] Consentimiento Informado Expreso en Débito Automático:**
  - Archivo modificado: `backend/clinic_service/app/schemas/patient_payments.py`.
    - En `MerchantAuthorizationCreate`: se eliminó el valor por defecto `consent_given = True`, haciéndolo un campo obligatorio `consent_given: bool = Field(..., description="Consentimiento informado y expreso otorgado por el paciente")`.
    - Se agregó `model_config = ConfigDict(extra="forbid")` para impedir campos inyectados no autorizados.
  - Archivo modificado: `backend/clinic_service/app/api/patient_finances.py`.
    - En `create_merchant_authorization()`: se verifica explícitamente `if payload.consent_given is not True:` y se rechaza con HTTP 400 Bad Request si el paciente no otorga su consentimiento expreso.
    - En `create_patient_installment_plan()`: se eliminó por completo la creación automática/implícita de mandatos. Si el plan se solicita en modalidad `AUTO_DEBIT`, se exige que el paciente cuente con un mandato previamente registrado con `status == "AUTHORIZED"` y `consent_given == True`. Si no existe, se rechaza inmediatamente con HTTP 400.

- **[V9-A02] Aislamiento Criptográfico de Clientes en Mercado Pago:**
  - Archivo modificado: `backend/clinic_service/app/services/mercadopago_client.py`.
    - En `get_or_create_customer()`: se valida obligatoriamente `patient_id`. Si la pasarela retorna un cliente coincidente por correo pero cuya metadata carece de `patient_id`, está vacía o pertenece a un paciente diferente (`cust_meta.get("patient_id") != patient_id`), el cliente remoto NO es reutilizado bajo ninguna circunstancia. En su lugar, se invoca `create_customer()` creando un cliente debidamente aislado con `metadata={"patient_id": patient_id}`.

- **[V9-A03] Fail-Closed en Registro Card-on-File Culqi:**
  - Archivo modificado: `backend/clinic_service/app/api/patient_finances.py`.
    - En `create_patient_payment_method()`: tras invocar los servicios de Culqi, se valida que el `customer_id` recibido no sea nulo, no esté vacío y comience con prefijo bancario reconocido (`"cus_"`, `"cst_"`), y que el `card_id` no sea nulo, no esté vacío y comience con `"crd_"` o `"card_"`.
    - Ante cualquier identificador inválido o respuesta anómala de la pasarela, se aborta la transacción con HTTP 502 Bad Gateway y la tarjeta jamás se persiste en estado `ACTIVE`.

- **[V9-A04] Validación Estricta de Contrato y Catálogo en Webhook Recurrente:**
  - Archivo modificado: `backend/subscription_service/app/api/internal_subscriptions.py`.
    - En el handler de `subscription_authorized_payment`:
      1. Se verifica la presencia de `preapproval_id`; si está ausente o vacío, se rechaza de inmediato con HTTP 400.
      2. Se valida el vínculo contractual (`contract_binding`): se verifica en `SubscriptionPayment` que dicho `preapproval_id` pertenezca legítimamente a la suscripción local. Pagos huérfanos o con IDs ajenos se rechazan con HTTP 400.
      3. Se busca el plan en el catálogo de suscripciones mediante `target_sub.plan_id`. Si el plan no existe, se rechaza con HTTP 400 (se eliminó el fallback arbitrario de asumir el monto recibido).
      4. Se valida que el monto y la divisa coincidan exactamente con la tarifa oficial del plan en el catálogo.

- **[V9-A05] Preservación de Estado y Fechas Activas Durante Checkout:**
  - Archivo modificado: `backend/subscription_service/app/api/internal_subscriptions.py`.
    - En `checkout_subscription()`: si el usuario posee una suscripción con `sub.status == "ACTIVE"` y fecha de finalización no expirada, no se altera su estado a `AUTHORIZED_PENDING_PAYMENT` ni se reinician sus fechas de cobertura contratada. La suscripción permanece `ACTIVE` y plenamente operativa hasta que el webhook bancario confirme la acreditación del pago del nuevo ciclo.

- **[V9-M06] Ciclo Completo de Migración Alembic y Salvaguarda de Auditoría:**
  - Archivo verificado: `backend/clinic_service/alembic/versions/0011_create_patient_payment_methods_and_installment_plans.py`.
  - Archivo de pruebas: `tests/test_v10_security_auditoria_qa.py`.
  - Se implementó la verificación exhaustiva `test_v10_m06_alembic_ephemeral_upgrade_downgrade_cycle_and_data_guard` en base de datos efímera aislada (`dentiscan_ephem_alembic_v10_db`):
    - Upgrade desde 0010 hasta 0011_patient_financials.
    - Detección de salvaguarda: aborta el downgrade si la tabla `consumed_card_tokens` contiene registros de tokens consumidos.
    - Vaciado de tabla y ejecución exitosa de downgrade limpio a 0010 (eliminando índices y tablas).
    - Upgrade subsiguiente de 0010 a 0011 retornando al estado final deseado.

- **[V9-M07] Categorización Formal de Pruebas y Cero Cobros en Vivo:**
  - Archivo de pruebas: `tests/test_v10_security_auditoria_qa.py`.
  - Documento de evidencia: `evidence/TEST_RESULTS_V10.md`.
  - Se estructuró formalmente la taxonomía de pruebas en 5 categorías obligatorias:
    1. `MOCK_UNIT`: Pruebas unitarias de pasarela con simulación en memoria.
    2. `HTTP_QA`: Pruebas de endpoints FastAPI reales mediante TestClient con serialización HTTP y validación de esquemas.
    3. `DB_QA`: Pruebas de constraints relacionales, unicidad, integridad y migraciones en PostgreSQL QA (puerto 5433).
    4. `PROVIDER_TEST_AUTHENTICATED`: Operaciones contra el entorno Sandbox oficial autenticado sin dinero real.
    5. `BLOCKED_EXTERNAL`: Bloqueo al 100% de cobros LIVE y cargos directos por pasarelas no autorizadas.

