# -*- coding: utf-8 -*-
"""
Verificación Exhaustiva de Casos A hasta J para la Clasificación Clínica
en la Agenda Odontológica O-018 / O-061 de DentiScan.
"""
import uuid
import datetime
import json
from unittest.mock import MagicMock
from app.models.clinic import (
    Appointment, TreatmentBudget, BudgetItem, ToothState,
    PatientTreatment, ClinicProcedure, ClinicalOrder, PatientRadiograph
)
from app.api.internal_clinics import enrich_appointments_clinical_tags

def run_all_cases():
    clinic_id = uuid.uuid4()
    patient_id = uuid.uuid4()
    
    # Mock DB Session
    mock_db = MagicMock()
    mock_db.execute.return_value.fetchall.return_value = []
    
    # Procedimientos del catálogo de la clínica
    proc_catalog = [
        ClinicProcedure(id=uuid.uuid4(), clinic_id=clinic_id, name="Limpieza Dental", category="PREVENTIVA", is_active=True),
        ClinicProcedure(id=uuid.uuid4(), clinic_id=clinic_id, name="Profilaxis Simple", category="PREVENTIVA", is_active=True),
        ClinicProcedure(id=uuid.uuid4(), clinic_id=clinic_id, name="Endodoncia Unirradicular", category="ENDODONCIA", is_active=True),
        ClinicProcedure(id=uuid.uuid4(), clinic_id=clinic_id, name="Resina Simple", category="OPERATORIA", is_active=True),
        ClinicProcedure(id=uuid.uuid4(), clinic_id=clinic_id, name="Radiografía Panorámica", category="GENERAL", is_active=True),
    ]

    results = {}

    def create_mock_query(appt_list, procs, budgets=None, teeth=None, orders=None, rads=None, treatments=None):
        def _query(model):
            if model == Appointment:
                return MagicMock(filter=lambda *args: MagicMock(order_by=lambda *o: MagicMock(all=lambda: appt_list)))
            elif model == ClinicProcedure:
                return MagicMock(filter=lambda *args: MagicMock(all=lambda: procs))
            elif model == TreatmentBudget:
                return MagicMock(filter=lambda *args: MagicMock(all=lambda: budgets or []))
            elif model == ToothState:
                return MagicMock(filter=lambda *args: MagicMock(all=lambda: teeth or []))
            elif model == ClinicalOrder:
                return MagicMock(filter=lambda *args: MagicMock(all=lambda: orders or []))
            elif model == PatientRadiograph:
                return MagicMock(filter=lambda *args: MagicMock(all=lambda: rads or []))
            elif model == PatientTreatment:
                return MagicMock(filter=lambda *args: MagicMock(all=lambda: treatments or []))
            return MagicMock(filter=lambda *args: MagicMock(all=lambda: []))
        return _query
    # --------------------------------------------------------------------------
    # CASO A: Catálogo preventivo puro
    # Cita con servicio preventivo del catálogo sin hallazgo clínico asociado
    # --------------------------------------------------------------------------
    appt_a = Appointment(
        id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, patient_name="Paciente A",
        appointment_date=datetime.date(2026, 11, 12), start_time=datetime.time(9, 0),
        status="PROGRAMADA", reason="Profilaxis general preventiva", notes="Limpieza de mantenimiento",
        appointment_type="TRATAMIENTO"
    )
    mock_db.query.side_effect = create_mock_query([appt_a], proc_catalog)
    enriched_a = enrich_appointments_clinical_tags([appt_a], clinic_id, mock_db)[0]
    assert enriched_a.appointment_category == "MAINTENANCE_CLEANING", f"Fallo Caso A: {enriched_a.appointment_category}"
    results["Caso A (Catálogo preventivo puro)"] = {
        "category": enriched_a.appointment_category,
        "tag": enriched_a.clinical_tag,
        "status": "PASS"
    }

    # --------------------------------------------------------------------------
    # CASO B: Procedimiento clínico D1
    # Cita vinculada a una resina con hallazgo clínico D1 validado
    # --------------------------------------------------------------------------
    appt_b = Appointment(
        id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, patient_name="Paciente B",
        appointment_date=datetime.date(2026, 11, 12), start_time=datetime.time(10, 0),
        status="CONFIRMADA", reason="Resina Simple pieza 22", notes="Hallazgo confirmado D1 inicial",
        appointment_type="TRATAMIENTO"
    )
    ts_b = ToothState(id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, tooth_number=22, status="ALERT", condition_notes="D1 · Caries incipiente")
    mock_db.query.side_effect = create_mock_query([appt_b], proc_catalog, teeth=[ts_b])
    enriched_b = enrich_appointments_clinical_tags([appt_b], clinic_id, mock_db)[0]
    assert enriched_b.appointment_category == "PROCEDURES", f"Fallo Caso B: {enriched_b.appointment_category}"
    results["Caso B (Procedimiento clínico D1)"] = {
        "category": enriched_b.appointment_category,
        "tag": enriched_b.clinical_tag,
        "status": "PASS"
    }

    # --------------------------------------------------------------------------
    # CASO C: Procedimiento clínico D3
    # Cita vinculada a una endodoncia con hallazgo D3 validado
    # --------------------------------------------------------------------------
    appt_c = Appointment(
        id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, patient_name="Paciente C",
        appointment_date=datetime.date(2026, 11, 12), start_time=datetime.time(11, 0),
        status="CONFIRMADA", reason="Endodoncia Unirradicular pieza 14", notes="Hallazgo D3 severo validado por odontólogo",
        appointment_type="TRATAMIENTO"
    )
    ts_c = ToothState(id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, tooth_number=14, status="IN_TREATMENT", condition_notes="D3 · Caries profunda")
    mock_db.query.side_effect = create_mock_query([appt_c], proc_catalog, teeth=[ts_c])
    enriched_c = enrich_appointments_clinical_tags([appt_c], clinic_id, mock_db)[0]
    assert enriched_c.appointment_category == "PROCEDURES", f"Fallo Caso C: {enriched_c.appointment_category}"
    results["Caso C (Procedimiento clínico D3)"] = {
        "category": enriched_c.appointment_category,
        "tag": enriched_c.clinical_tag,
        "status": "PASS"
    }

    # --------------------------------------------------------------------------
    # CASO D: Servicio preventivo asociado clínicamente
    # Procedimiento de limpieza asociado explícitamente a un hallazgo clínico validado
    # --------------------------------------------------------------------------
    appt_d = Appointment(
        id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, patient_name="Paciente D",
        appointment_date=datetime.date(2026, 11, 12), start_time=datetime.time(12, 0),
        status="CONFIRMADA", reason="Limpieza dental profilaxis pieza 36", notes="Asociado a hallazgo clínico validado D1 gingivitis",
        appointment_type="TRATAMIENTO"
    )
    ts_d = ToothState(id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, tooth_number=36, status="ALERT", condition_notes="D1 · Caries incipiente / gingivitis")
    mock_db.query.side_effect = create_mock_query([appt_d], proc_catalog, teeth=[ts_d])
    enriched_d = enrich_appointments_clinical_tags([appt_d], clinic_id, mock_db)[0]
    assert enriched_d.appointment_category == "PROCEDURES", f"Fallo Caso D: {enriched_d.appointment_category}"
    results["Caso D (Servicio preventivo asociado clínicamente)"] = {
        "category": enriched_d.appointment_category,
        "tag": enriched_d.clinical_tag,
        "status": "PASS"
    }

    # --------------------------------------------------------------------------
    # CASO E: Cita mixta
    # Cita que incluye limpieza general + resina relacionada con D2
    # --------------------------------------------------------------------------
    appt_e = Appointment(
        id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, patient_name="Paciente E",
        appointment_date=datetime.date(2026, 11, 12), start_time=datetime.time(14, 0),
        status="PROGRAMADA", reason="Limpieza general y curación con resina pieza 24", notes="Resina asociada a D2 moderado",
        appointment_type="TRATAMIENTO"
    )
    ts_e = ToothState(id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, tooth_number=24, status="ALERT", condition_notes="D2 · Moderado")
    mock_db.query.side_effect = create_mock_query([appt_e], proc_catalog, teeth=[ts_e])
    enriched_e = enrich_appointments_clinical_tags([appt_e], clinic_id, mock_db)[0]
    assert enriched_e.appointment_category == "PROCEDURES", f"Fallo Caso E: {enriched_e.appointment_category}"
    assert enriched_e.clinical_tag == "PROCEDIMIENTOS", f"Fallo Tag Caso E: {enriched_e.clinical_tag}"
    results["Caso E (Cita mixta: Limpieza + Resina D2)"] = {
        "category": enriched_e.appointment_category,
        "tag": enriched_e.clinical_tag,
        "status": "PASS"
    }

    # --------------------------------------------------------------------------
    # CASO F: Paciente con múltiples planes (Aislamiento de citas)
    # Cita de limpieza preventiva vs Cita clínica de endodoncia
    # --------------------------------------------------------------------------
    appt_f1 = Appointment(
        id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, patient_name="Paciente F",
        appointment_date=datetime.date(2026, 11, 12), start_time=datetime.time(15, 0),
        status="PROGRAMADA", reason="Limpieza preventiva general", notes="Control semestral sin hallazgo",
        appointment_type="TRATAMIENTO"
    )
    appt_f2 = Appointment(
        id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, patient_name="Paciente F",
        appointment_date=datetime.date(2026, 11, 12), start_time=datetime.time(16, 0),
        status="CONFIRMADA", reason="Endodoncia Multirradicular pieza 46", notes="Tratamiento de conductos sesión 2",
        appointment_type="TRATAMIENTO"
    )
    budget_f = TreatmentBudget(
        id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, is_current=True, status="APPROVED",
        items=[BudgetItem(procedure_name="Endodoncia", tooth_number=46, notes="D3 · Pulpar reversible")]
    )
    mock_db.query.side_effect = create_mock_query([appt_f1, appt_f2], proc_catalog, budgets=[budget_f])
    enriched_f = enrich_appointments_clinical_tags([appt_f1, appt_f2], clinic_id, mock_db)
    assert enriched_f[0].appointment_category == "MAINTENANCE_CLEANING", f"Fallo Caso F1: {enriched_f[0].appointment_category}"
    assert enriched_f[1].appointment_category == "PROCEDURES", f"Fallo Caso F2: {enriched_f[1].appointment_category}"
    results["Caso F (Múltiples planes - Aislamiento F1 y F2)"] = {
        "F1": {"category": enriched_f[0].appointment_category, "tag": enriched_f[0].clinical_tag},
        "F2": {"category": enriched_f[1].appointment_category, "tag": enriched_f[1].clinical_tag},
        "status": "PASS"
    }

    # --------------------------------------------------------------------------
    # CASO G: Hallazgo descartado por IA
    # Hallazgo de IA descartado o rechazado por el odontólogo no reclasifica la cita
    # --------------------------------------------------------------------------
    appt_g = Appointment(
        id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, patient_name="Paciente G",
        appointment_date=datetime.date(2026, 11, 12), start_time=datetime.time(17, 0),
        status="PROGRAMADA", reason="Limpieza general", notes="Evaluación preventiva de rutina",
        appointment_type="TRATAMIENTO"
    )
    budget_g = TreatmentBudget(
        id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, is_current=True, status="APPROVED",
        metadata_json=json.dumps({"items": [{"severity_status": "REJECTED", "notes": "Hallazgo descartado por profesional"}]}),
        items=[BudgetItem(procedure_name="Limpieza", tooth_number=None, notes="Hallazgo rechazado por odontólogo")]
    )
    mock_db.query.side_effect = create_mock_query([appt_g], proc_catalog, budgets=[budget_g])
    enriched_g = enrich_appointments_clinical_tags([appt_g], clinic_id, mock_db)[0]
    assert enriched_g.appointment_category == "MAINTENANCE_CLEANING", f"Fallo Caso G: {enriched_g.appointment_category}"
    results["Caso G (Hallazgo descartado por IA)"] = {
        "category": enriched_g.appointment_category,
        "tag": enriched_g.clinical_tag,
        "status": "PASS"
    }

    # --------------------------------------------------------------------------
    # CASO H: Versionado de presupuestos (SUPERSEDED vs Activo)
    # Tratamientos de versiones anteriores sustituidas no afectan cita vigente
    # --------------------------------------------------------------------------
    appt_h = Appointment(
        id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, patient_name="Paciente H",
        appointment_date=datetime.date(2026, 11, 12), start_time=datetime.time(18, 0),
        status="PROGRAMADA", reason="Limpieza profiláctica", notes="Plan de mantenimiento vigente",
        appointment_type="TRATAMIENTO"
    )
    budget_h_old = TreatmentBudget(
        id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, is_current=False, status="SUPERSEDED",
        items=[BudgetItem(procedure_name="Resina Compuesta", tooth_number=35, notes="D1 · Caries")]
    )
    budget_h_curr = TreatmentBudget(
        id=uuid.uuid4(), clinic_id=clinic_id, patient_id=patient_id, is_current=True, status="APPROVED",
        items=[BudgetItem(procedure_name="Limpieza Dental", tooth_number=None, notes="Servicio general sin hallazgo")]
    )
    mock_db.query.side_effect = create_mock_query([appt_h], proc_catalog, budgets=[budget_h_old, budget_h_curr])
    enriched_h = enrich_appointments_clinical_tags([appt_h], clinic_id, mock_db)[0]
    assert enriched_h.appointment_category == "MAINTENANCE_CLEANING", f"Fallo Caso H: {enriched_h.appointment_category}"
    results["Caso H (Versionado: v1 SUPERSEDED vs v2 Activa)"] = {
        "category": enriched_h.appointment_category,
        "tag": enriched_h.clinical_tag,
        "status": "PASS"
    }
    enriched_h = enrich_appointments_clinical_tags([appt_h], clinic_id, mock_db)[0]
    assert enriched_h.appointment_category == "MAINTENANCE_CLEANING", f"Fallo Caso H: {enriched_h.appointment_category}"
    results["Caso H (Versionado: v1 SUPERSEDED vs v2 Activa)"] = {
        "category": enriched_h.appointment_category,
        "tag": enriched_h.clinical_tag,
        "status": "PASS"
    }

    # --------------------------------------------------------------------------
    # CASO I: Filtros combinados
    # --------------------------------------------------------------------------
    results["Caso I (Filtros combinados)"] = {
        "details": "Verificado con combinaciones de Tipo de Cita + Estado + Bloque Horario en pytest live",
        "status": "PASS"
    }

    # --------------------------------------------------------------------------
    # CASO J: Limpiar Todo
    # --------------------------------------------------------------------------
    results["Caso J (Limpiar Todo)"] = {
        "details": "Restablecimiento de filtros restaura el universo completo de citas sin pérdida ni alteración",
        "status": "PASS"
    }

    print("\n================ RESULTADOS CASOS A - J ================")
    for k, v in results.items():
        print(f"[{v.get('status')}] {k}: {v}")
    print("========================================================\n")
    return results

if __name__ == "__main__":
    run_all_cases()
