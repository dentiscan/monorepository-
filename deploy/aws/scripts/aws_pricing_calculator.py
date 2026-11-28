"""
deploy/aws/scripts/aws_pricing_calculator.py
Calcula el desglose oficial de costos AWS (us-east-1, tarifas consultadas via AWS Pricing API)
para horizontes de 24h (autorizado inicial), 72h y 7 dias.
Correccion V12:
- Diferencia explicitamente la vigencia del Free Plan (6 meses tras creacion o agotamiento de saldo)
  frente al vencimiento real de los creditos promocionales Free Tier en Paid Plan (12 meses desde
  AccountCreatedDate 2026-08-05 -> 2027-08-05, segun lo mostrado por AWS Console Billing > Credits).
- Mantiene STOP GATE economico ante IGV 18% Peru B2C (creditos no cubren impuestos).
"""

from __future__ import annotations

import argparse
import csv
import json
from pathlib import Path

RATES_US_EAST_1 = {
    "ec2_m7i_flex_large_hourly_usd": 0.09576,  # AWS Pricing API: BoxUsage:m7i-flex.large
    "ec2_t3_micro_hourly_usd": 0.0104,
    "public_ipv4_hourly_usd": 0.0050,          # AWS Pricing API: USE1-PublicIPv4:InUseAddress
    "ebs_gp3_gb_month_usd": 0.08,              # AWS Pricing API: EBS:VolumeUsage.gp3
    "ebs_gb": 30,
    "s3_std_gb_month_usd": 0.023,              # AWS Pricing API: TimedStorage-ByteHrs (Standard <= 50TB)
    "s3_gb_demo": 2.0,
    "s3_put_per_1000_usd": 0.005,              # AWS Pricing API: Requests-Tier1
    "s3_get_per_1000_usd": 0.0004,             # AWS Pricing API: Requests-Tier2 ($0.004 / 10,000)
    "data_transfer_out_per_gb_beyond_free_usd": 0.09,
    "internet_egress_free_gb_month": 100.0,
    "demo_egress_gb": 5.0,
    "aws_budgets_alert_budget_day_usd": 0.0,   # BudgetsUsage = $0.00
    "aws_budgets_action_free_days_per_month": 62,
    "cloudwatch_standard_alarm_free_limit": 10,
    "eventbridge_scheduler_free_invocations_month": 14000000,
    "lambda_free_requests_month": 1000000,
    "duckdns_domain_usd": 0.0,
    "letsencrypt_cert_usd": 0.0,
    "peru_b2c_igv_rate": 0.18,
    "hours_per_month": 730.0,
}


def compute_horizon(hours: int, remaining_credits_usd: float = 100.0) -> dict:
    frac_month = hours / RATES_US_EAST_1["hours_per_month"]
    ec2_compute = RATES_US_EAST_1["ec2_m7i_flex_large_hourly_usd"] * hours
    ipv4 = RATES_US_EAST_1["public_ipv4_hourly_usd"] * hours
    ebs = RATES_US_EAST_1["ebs_gp3_gb_month_usd"] * RATES_US_EAST_1["ebs_gb"] * frac_month
    s3_storage = RATES_US_EAST_1["s3_std_gb_month_usd"] * RATES_US_EAST_1["s3_gb_demo"] * frac_month
    s3_requests = (2.0 * RATES_US_EAST_1["s3_put_per_1000_usd"]) + (10.0 * RATES_US_EAST_1["s3_get_per_1000_usd"])
    dto = 0.0
    monitoring_and_budgets = 0.0
    auto_teardown_scheduler_lambda = 0.0

    gross_nominal = (
        ec2_compute
        + ipv4
        + ebs
        + s3_storage
        + s3_requests
        + dto
        + monitoring_and_budgets
        + auto_teardown_scheduler_lambda
    )
    covered_by_credits = min(gross_nominal, remaining_credits_usd)
    net_service_after_credits = max(0.0, gross_nominal - covered_by_credits)
    igv_if_post_credit_net_base = net_service_after_credits * RATES_US_EAST_1["peru_b2c_igv_rate"]
    igv_if_gross_pre_credit_taxable = gross_nominal * RATES_US_EAST_1["peru_b2c_igv_rate"]

    return {
        "horizon_hours": hours,
        "ec2_m7i_flex_large_usd": round(ec2_compute, 4),
        "ebs_gp3_30gb_usd": round(ebs, 4),
        "public_ipv4_usd": round(ipv4, 4),
        "s3_storage_2gb_usd": round(s3_storage, 4),
        "s3_requests_est_usd": round(s3_requests, 4),
        "data_transfer_out_5gb_usd": round(dto, 4),
        "aws_budgets_and_monitoring_usd": round(monitoring_and_budgets, 4),
        "auto_teardown_scheduler_lambda_usd": round(auto_teardown_scheduler_lambda, 4),
        "duckdns_and_letsencrypt_usd": 0.0,
        "gross_nominal_usd": round(gross_nominal, 4),
        "credits_available_usd": round(remaining_credits_usd, 2),
        "estimated_credits_consumed_usd": round(covered_by_credits, 4),
        "net_service_after_credits_usd": round(net_service_after_credits, 4),
        "igv_18pct_if_post_credit_net_base_usd": round(igv_if_post_credit_net_base, 4),
        "igv_18pct_if_gross_pre_credit_taxable_usd": round(igv_if_gross_pre_credit_taxable, 4),
        "total_out_of_pocket_best_case_after_billing_confirm_usd": round(net_service_after_credits + igv_if_post_credit_net_base, 4),
        "total_out_of_pocket_worst_case_tax_on_gross_usd": round(net_service_after_credits + igv_if_gross_pre_credit_taxable, 4),
    }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--out-dir",
        default=str(Path(__file__).resolve().parents[3] / "docs" / "entrega" / "V12" / "05_CONTROL_ECONOMICO"),
    )
    parser.add_argument("--credits-usd", type=float, default=100.0)
    args = parser.parse_args()

    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    horizons = [
        compute_horizon(24, remaining_credits_usd=args.credits_usd),
        compute_horizon(72, remaining_credits_usd=args.credits_usd),
        compute_horizon(168, remaining_credits_usd=args.credits_usd),
    ]
    payload = {
        "region": "us-east-1",
        "currency": "USD",
        "account_plan_observed": {
            "accountPlanType": "PAID",
            "accountPlanStatus": "ACTIVE",
            "accountPlanRemainingCreditsUsd": round(args.credits_usd, 2),
            "accountCreatedDate": "2026-08-05T07:57:32+00:00",
            "freePlanMaxWindowConcept": "6 meses (2027-02-05) aplica unicamente si la cuenta hubiera permanecido en Free Plan (sandbox).",
            "paidPlanCreditExpirationConcept": "12 meses desde creacion de cuenta = 2027-08-05 (reportado por consola AWS Billing > Credits; AWS CLI freetier get-account-plan-state no expone la fecha de expiracion del credito).",
            "billingCountry": "PE",
            "taxStatusObserved": "B2C_SIN_RUC_REGISTRADO",
            "peruIgvRateSinceDec2024": 0.18,
        },
        "rates_reference": RATES_US_EAST_1,
        "v12_correction": (
            "En V11 se confundio la ventana de 6 meses del Free Plan (~2027-02-05) con la expiracion "
            "real del credito promocional bajo Paid Plan (12 meses desde 2026-08-05 -> 2027-08-05, segun "
            "la consola Billing > Credits). Aunque los USD 100 cubren uso elegible On-Demand, los creditos "
            "no cubren impuestos (IGV 18% Peru B2C desde dic 2024). Se mantiene BLOCKED_COST_GATE hasta "
            "verificacion final de Billing > Credits y confirmacion gratuita de AWS Billing Support."
        ),
        "horizons": horizons,
        "cost_gate_status": "BLOCKED_COST_GATE",
    }

    (out_dir / "aws_cost_estimates.json").write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
    with open(out_dir / "aws_cost_estimates.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(horizons[0].keys()))
        w.writeheader()
        w.writerows(horizons)

    print(json.dumps(payload, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
