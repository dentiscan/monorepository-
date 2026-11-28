# DentiScan — Auditoría independiente del ZIP v2 (31-10-2026)

## Alcance y dictamen
Se examinó estáticamente el paquete `DentiScan_MercadoPago_QA_Auditoria_Codigo_v2.zip` aportado por el Product Owner. SHA-256 confirmado: `76ac35d130dd65d0890e4281eff9901adde5c63097a97a5ad56ed3c3957a1f94`. Contiene 43 entradas (42 archivos más `MANIFEST.json`), con estructura interna comprobable. **Dictamen: NO-GO para cobros externos autenticados y para producción. Continúa permitido el desarrollo en QA aislado.** Las pruebas 70/70 son afirmaciones de Antigravity; no se ejecutaron aquí contra Docker o la API del proveedor.

## Defectos críticos y evidencia del código

1. **Credenciales de prueba reveladas en el ZIP.** `docs/integraciones/GUIA_MERCADO_PAGO_DENTISCAN.md:60-61` contiene valores `APP_USR-...` completos que coinciden en formato y extensión con credenciales de Mercado Pago, incluyendo un token privado. El informe de Antigravity dice «0 secretos»; esa afirmación es incorrecta. No reproduzca esos valores. Considerar las claves expuestas; solicitar regeneración/revocación en Mercado Pago. Crear ZIP nuevo revisado, sin secretos en el documento ni en histórico de staging compartido.

2. **Token de tarjeta falso desde Flutter.** `frontend/lib/features/finances/data/patient_payment_repository.dart:281-301` genera `mp_tok_...` con timestamp y `cardNumber.hashCode` y lo envía al Gateway como si fuera un token del proveedor. No hay tokenización oficial en esa ruta. El hash es derivado de la tarjeta y no se debe incorporar a identificadores que se almacenan. Implementar SDK/Checkout o flujo oficial que entregue token real; en ausencia, rechazar o mostrar DEMO aislada, nunca `ACTIVE` cobrable.

3. **Ingreso de PAN/CVV todavía posible en Gateway.** `backend/gateway/app/api/v1/patient_payments.py:49-61` contiene `card_number` y `card_cvv` en `UnifiedPaymentMethodPayload`. La ruta `:240-246` lee un PAN y genera `tkn_test_<uuid>`; `:264-272` persiste el token ficticio como `ACTIVE`. Eliminar los campos, usar `extra='forbid'` en payloads financieros y testear que solicitudes con PAN/CVV reciban 422 sin efectos.

4. **Webhook de Clinic Service no falla cerrado sin secretos.** `backend/clinic_service/app/api/patient_finances.py:1594-1607` solo verifica firma si existe un secret configurado; `:1630-1659` omite la verificación del recurso con Mercado Pago si falta Access Token, sustituyéndola por campos declarados en el payload. `:1688-1741` actualiza saldos y registra transacción `COMPLETED`. Un entorno con secretos ausentes es vulnerable a confirmaciones sin validación bancaria. Rechazar TODO webhook que no pueda autenticarse y conciliarse. Sin fallback al payload en rutas ordinarias.

5. **Webhook de suscripciones con omisión análoga.** `backend/subscription_service/app/api/internal_subscriptions.py:607-624`: firma y GET al proveedor son condicionales a disponibilidad de secretos. `:633-640` activa suscripción según `payload.action` sin consultar el estado acreditado del proveedor. Exigir secreto y consulta verificable, y distinguir suscripción autorizada de cobro acreditado.

6. **Simulación accesible desde petición pública.** `backend/gateway/app/api/v1/subscriptions.py:12-27` define `is_qa_simulation` como campo enviado por cualquier cliente autenticado y `:87-95` lo remite al microservicio. `backend/subscription_service/app/api/internal_subscriptions.py:213-222` permite suplantar pago con `qa_sim_pre_...` y `:276-305` crear `PAID`/`ACTIVE`. La simulación debe ser permitida solo por configuración del servidor QA, con `provider=MOCK` segregado, sin posibilidad de habilitarla por flags enviados por clientes públicos. Verificar que nunca active derechos pagos reales.

7. **Pago de cuotas aún permite simulación privilegiada por entrada.** `backend/clinic_service/app/schemas/patient_payments.py:94-106` contiene `is_qa_simulation`, `is_staff_override`, `simulate_fail`, `simulate_timeout`. `patient_finances.py:1008-1019` y `:1164-1179` generan `charge_id` sintético si se aprueba el flag de QA o la heurística de token. En especial `tkn_test_` y la variable de entorno `DENTISCAN_TEST_ENV` pueden habilitar caminos simulados. Bloquear paths por configuración de despliegue y autenticación de QA, nunca por datos del usuario.

8. **Yape sigue usando token inventado.** `backend/clinic_service/app/services/mercadopago_client.py:268-290` construye `"token": f"ype_token_{otp.strip()}"` y lo envía a `/v1/payments`. No constituye token oficial ni demuestra aprobación de Yape. Implementar el flujo oficial elegido conforme al producto y país, o mantenerlo como pendiente, nunca cobrar con tokens fabricados.

9. **Propiedad de cuota opcional en endpoint interno.** `backend/clinic_service/app/api/patient_finances.py:775-817` verifica `plan.patient_id == x_patient_id` únicamente `if x_patient_id:`. Aunque el router depende de `verify_internal_token`, llamadas internas con credencial de servicio y sin identidad del paciente no prueban esa propiedad. Exigir identidad verificada o separar endpoint de staff con RBAC fuerte; no confiar en roles arbitrarios de cabecera.

10. **La API de suscripciones confunde autorización y acreditación.** `backend/subscription_service/app/api/internal_subscriptions.py:242-246` marca `payment_status="PAID"` cuando el estado de preapproval es `authorized`/`active`. Se necesita verificar pago/cobro autorizado específico antes de contabilizar ingresos, distinguir suscripción activa de su pago y manejar la primera cuota conforme al contrato oficial.

11. **Tokenización de servidor potencialmente fuera del perímetro declarado.** `backend/clinic_service/app/services/mercadopago_client.py:158-183` acepta PAN/CVV y los transmite a `/v1/card_tokens`. Aun si no se llama actualmente, contradice una afirmación amplia de cero procesamiento backend. Debe eliminarse, protegerse estrictamente como no usada o justificarse con análisis de alcance PCI adecuado. No declarar automáticamente cumplimiento SAQ A.

## Prioridades de corrección y pruebas mínimas

- **P0 seguridad:** rotar test credentials y limpiar ZIP/docs; eliminar aceptación de PAN/CVV; tokenización real en Flutter; fail-closed absoluto en webhooks y verificación de proveedor; bloquear flags QA desde clientes; separar SIMULATED de COMPLETED.
- **P0 negocio:** suscripción no debe marcar PAID por `preapproval.status` solamente; impedir amortización de cuotas sin pago confirmado.
- **P1 interoperabilidad:** validar API de Orders/Payments y Yape con documentación oficial de Mercado Pago Perú, pruebas TEST autenticadas con credenciales nuevas; asegurar que IDs y metadatos correlacionen con el paciente/clínica.
- **P1 pruebas:** tests negativos para ausencia de secretos y proveedor, token inventado, `is_qa_simulation=true` desde Gateway, PAN/CVV en peticiones, suplantación de paciente, webhook firmado con token inválido, pago con monto alterado. La suite debe fallar sobre el código actual y pasar tras la corrección.
- **P1 evidencia:** adjuntar scripts/test outputs sanitizados, verificación de tokenización real y estado `approved` oficial (cuando se pueda), UI Flutter en emulador. Distinguir mocks de proveedor TEST real.

## Entregables revisados
- ZIP v2 recibido e inspeccionado, 43 entradas y SHA-256 verificado.
- Código de Gateway, Clinic, Subscription, Flutter, adaptadores, guía y 5 suites de pruebas revisados en sus rutas relevantes.
- Informe de auditoría independiente v2 (este documento).
- No se ejecutaron pagos, migraciones, pruebas Docker ni escritura sobre `dentiscan_db` durante esta revisión.

**Decisión:** solicitar ZIP v3 después de corregir P0, con MANIFEST y reporte de secretos sin revelar resultados sensibles; no autorizar despliegue financiero ni Alembic 0011 sobre la base principal por el momento.
