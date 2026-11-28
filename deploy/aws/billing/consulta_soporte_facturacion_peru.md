# Consulta Gratuita a Soporte de Facturación AWS (Account & Billing — Plan Basic Support USD 0.00)

> **Cómo enviarla sin costo:** Consola AWS -> **Support Center** -> **Create case** -> **Account and billing** -> Category: **Billing** / **Tax & VAT** (soporte de cuentas y facturación es **100 % gratuito** bajo Basic Support).
> **Nota previa V12:** Antes de enviar la consulta, confirmar visualmente en **AWS Billing and Cost Management -> Credits** la línea exacta de vencimiento (`2027-08-05`, vigencia de 12 meses para créditos Free Tier bajo Paid Plan desde `2026-08-05`, distinta a la ventana de 6 meses del Free Plan).

---

## Datos verificados previamente por AWS CLI (NO adjuntar credenciales)
- **Tipo de plan actual (`aws freetier get-account-plan-state`):** `PAID` / `ACTIVE`
- **Saldo de crédito promocional observado:** `USD 100.00`
- **Fecha de creación de cuenta (`aws account get-account-information`):** `2026-08-05T07:57:32+00:00`
- **Vencimiento mostrado en Consola Billing > Credits (a confirmar):** `2027-08-05` (12 meses de vigencia de crédito en Paid Plan)
- **País de facturación y perfil tributario (`aws taxsettings list-tax-registrations`):** Perú (`PE`), sin RUC registrado en Tax Settings (**B2C**)
- **Región objetivo:** `us-east-1` (`N. Virginia`)
- **Uso objetivo temporal (24 h, proyecto académico):** EC2 `m7i-flex.large`, EBS `gp3` `30 GiB`, 1 IPv4 pública asociada, Amazon S3 Standard (`< 2 GB`), `< 5 GB` DTO, EventBridge Scheduler + Lambda para auto-retirada y AWS Budgets (alertas).

---

## Texto listo para enviar (Versión en Español / Inglés)

### Asunto (Subject)
`Confirmacion de vigencia de creditos (2027-08-05) en Paid Plan e IGV 18% Peru B2C / Confirmation of Free Tier credits expiry & Peru 18% B2C VAT`

### Mensaje (Description)
```text
Hola equipo de AWS Billing & Tax Support,

Tengo una cuenta creada el 2026-08-05 en plan PAID con USD 100.00 de crédito promocional activo de AWS Free Tier (con fecha de vencimiento mostrada en consola hacia el 2027-08-05), registrada con dirección de facturación en Perú (consumidor B2C, sin RUC). Planeo ejecutar una demostración académica temporal de 24 horas en us-east-1 utilizando:
- 1 instancia EC2 Linux On-Demand m7i-flex.large (~24 horas)
- 1 volumen EBS gp3 de 30 GiB
- 1 dirección IPv4 pública en uso (~24 horas)
- Amazon S3 Standard (< 2 GiB y pocas miles de solicitudes PUT/GET)
- 1 ejecución EventBridge Scheduler + AWS Lambda y alertas AWS Budgets

Antes de crear cualquier recurso, necesito confirmar por escrito con tope estricto S/ 0.00 de desembolso:
1. Confirmen si la expiración exacta del saldo de USD 100.00 corresponde efectivamente al 2027-08-05 (12 meses bajo Paid Plan, distinto al límite de 6 meses del Free Plan) y si todos los servicios listados arriba son 100 % elegibles para descontarse de ese crédito.
2. Dado que Perú aplica IGV del 18 % a servicios digitales B2C desde el 1 de diciembre de 2024 y los créditos promocionales no cubren impuestos: cuando el 100 % del consumo elegible en us-east-1 queda compensado por el crédito Free Tier dejando el subtotal neto en USD 0.00, ¿la factura final emitida para Perú resulta exactamente en USD 0.00 (base imponible = neto post-crédito) o se factura IGV 18 % sobre el cargo bruto previo al crédito?

---

Hello AWS Billing & Tax Support team,

My account (created 2026-08-05) is on the PAID plan with USD 100.00 of active AWS Free Tier promotional credits (console previously showed credit expiration 2027-08-05) and a Peru billing address (B2C customer, no RUC/TRN). Before launching a 24-hour academic workload in us-east-1 (m7i-flex.large Linux On-Demand, 30 GiB gp3 EBS, in-use public IPv4, S3 Standard < 2 GiB, EventBridge Scheduler + Lambda, AWS Budgets), I need written confirmation on two points:
1. Please confirm the exact expiration date of my USD 100.00 promotional credit balance (distinguishing the 12-month Paid Plan credit validity through 2027-08-05 from the 6-month Free Plan window) and confirm that all services listed above are 100% covered.
2. Under Peru's 18% B2C VAT/IGV rules (effective Dec 1, 2024) and AWS Promotional Credit Terms (credits do not pay for taxes): when eligible service charges are fully offset by Free Tier credits down to a USD 0.00 net subtotal, is the resulting Peru VAT/IGV on the invoice USD 0.00 (taxed on post-credit net base), or is 18% VAT/IGV still billed against the pre-credit gross usage?

Thank you.
```

---

## Regla del STOP GATE (Obligatoria)
- **Mientras no se confirme en Billing > Credits ni exista respuesta escrita de AWS Billing Support asegurando USD 0.00 real de impuestos/factura** (o autorización humana expresa), queda prohibido crear EC2, S3, EBS, Lambda, Scheduler, activar GitHub Actions o generar el APK final.
