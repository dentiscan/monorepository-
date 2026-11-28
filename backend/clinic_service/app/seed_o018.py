import uuid
from datetime import date, time
from app.core.database import SessionLocal
from app.models.clinic import Clinic, Appointment

def seed():
    session = SessionLocal()
    clinic = session.query(Clinic).filter(Clinic.name.ilike('%Controlada%')).first()
    assert clinic is not None, "Clínica controlada no encontrada"
    cid = clinic.id
    today = date(2026, 11, 12)

    # 1. Clean existing appointments on 2026-11-12
    session.query(Appointment).filter(
        Appointment.clinic_id == cid,
        Appointment.appointment_date == today,
    ).delete()
    session.commit()

    # 2. Add the 6 canonical scenarios
    appts_data = [
        # Paciente A: 09:00 - 09:30 -> PRIMERA CONSULTA | PROGRAMADA
        {
            "id": uuid.uuid4(),
            "clinic_id": cid,
            "patient_id": uuid.UUID("23f47b23-af8b-493f-8c03-5009a078c060"),
            "patient_name": "prueba01 prueba01",
            "appointment_date": today,
            "start_time": time(9, 0),
            "end_time": time(9, 30),
            "appointment_type": "EVALUACION",
            "status": "PROGRAMADA",
            "reason": "Evaluación general inicial",
            "notes": "Primera consulta de valoración",
        },
        # Paciente B: 10:00 - 11:00 -> REVISIÓN X-RAY | CONFIRMADA
        {
            "id": uuid.uuid4(),
            "clinic_id": cid,
            "patient_id": uuid.UUID("4d0ba228-bce9-4f7c-9cd0-7f5ed4182d8b"),
            "patient_name": "prueba08 prueba8",
            "appointment_date": today,
            "start_time": time(10, 0),
            "end_time": time(11, 0),
            "appointment_type": "EVALUACION",
            "status": "CONFIRMADA",
            "reason": "Toma de Radiografía Panorámica",
            "notes": "Orden Clínica: ORD-2026-0001",
        },
        # Paciente C: 11:30 - 12:30 -> ENDODONCIA | CONFIRMADA
        {
            "id": uuid.uuid4(),
            "clinic_id": cid,
            "patient_id": uuid.UUID("e9e93b92-733d-47f4-be34-5a184c624ef3"),
            "patient_name": "prueba02 prueba2",
            "appointment_date": today,
            "start_time": time(11, 30),
            "end_time": time(12, 30),
            "appointment_type": "TRATAMIENTO",
            "status": "CONFIRMADA",
            "reason": "Endodoncia Unirradicular pieza 14",
            "notes": "Tratamiento de conductos sesión 1",
        },
        # Paciente D: 14:00 - 15:00 -> PROCEDIMIENTOS | PROGRAMADA
        {
            "id": uuid.uuid4(),
            "clinic_id": cid,
            "patient_id": uuid.UUID("0ad8cbb7-3468-4ffd-ac7d-99f872214e77"),
            "patient_name": "prueba03 prueba3",
            "appointment_date": today,
            "start_time": time(14, 0),
            "end_time": time(15, 0),
            "appointment_type": "TRATAMIENTO",
            "status": "PROGRAMADA",
            "reason": "Limpieza dental y curación con resina",
            "notes": "Profilaxis y restauración múltiple",
        },
        # Paciente E: 15:00 - 16:00 -> DIAGNÓSTICO | CONFIRMADA
        {
            "id": uuid.uuid4(),
            "clinic_id": cid,
            "patient_id": uuid.UUID("21c0b9e9-77e5-429f-8e17-c5a469137721"),
            "patient_name": "prueba10 prueba10",
            "appointment_date": today,
            "start_time": time(15, 0),
            "end_time": time(16, 0),
            "appointment_type": "EVALUACION",
            "status": "CONFIRMADA",
            "reason": "Diagnóstico dental y plan de tratamiento",
            "notes": "Lectura de estudio radiográfico e interconsulta",
        },
        # Paciente F: 16:00 - 16:30 -> LIMPIEZA | CANCELADA
        {
            "id": uuid.uuid4(),
            "clinic_id": cid,
            "patient_id": uuid.UUID("a0da2045-6537-4db9-92a9-4009bda9c36e"),
            "patient_name": "prueba04 prueba4",
            "appointment_date": today,
            "start_time": time(16, 0),
            "end_time": time(16, 30),
            "appointment_type": "TRATAMIENTO",
            "status": "CANCELADA",
            "reason": "Limpieza dental profilaxis simple",
            "notes": "Cita cancelada por paciente",
            "cancellation_reason": "Paciente solicitó reprogramación por motivos laborales",
        },
    ]

    for data in appts_data:
        appt = Appointment(**data)
        session.add(appt)

    session.commit()
    print("Seed completed successfully with 6 canonical scenarios.")
    session.close()

if __name__ == "__main__":
    seed()

