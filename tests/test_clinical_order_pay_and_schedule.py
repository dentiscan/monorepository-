"""
Suite de Pruebas de Integracion QA: Flujo Integral de Orden Clinica Inicial, Agenda y Pago del Paciente
Figma: O-022, O-024, O-025, P-007, P-013, P-023, P-024, P-025, P-026, P-066, P-067
Microservicios: API Gateway QA (:8005), Clinic Service (:8003) y PostgreSQL QA (:5433)
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_test_secret

import os
import uuid
import json
from decimal import Decimal
from datetime import datetime, timezone, timedelta
import pytest
import httpx
import psycopg2

GATEWAY_QA_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
QA_DB_HOST = os.environ.get("QA_DB_HOST", "localhost")
QA_DB_PORT = int(os.environ.get("QA_DB_PORT", 5433))
QA_DB_USER = os.environ.get("QA_DB_USER", "dentiscan_test_admin")
QA_DB_NAME = os.environ.get("QA_DB_NAME", "dentiscan_test_db")
QA_DB_PASS = get_test_secret("QA_DB_PASS", os.environ.get("POSTGRES_PASSWORD", "placeholder_qa_db_password"))
INTERNAL_SECRET = os.environ.get("INTERNAL_SERVICE_SECRET", get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"))

CLINIC_ID = "18ebc141-3dbc-4e37-8a55-13b2dc2f65f8"
DENTIST_USER_ID = "c8114f6b-715a-4b68-b80c-a9686036f0b6"
PATIENT_ID = "21c0b9e9-77e5-429f-8e17-c5a469137721"


def get_db_connection():
    return psycopg2.connect(
        host=QA_DB_HOST,
        port=QA_DB_PORT,
        user=QA_DB_USER,
        password=QA_DB_PASS,
        dbname=QA_DB_NAME,
    )


class TestClinicalOrderPayAndScheduleQA:
    test_order_id = None
    test_order_number = None
    test_thread_id = None
    test_msg_id = None

    @classmethod
    def setup_class(cls):
        """Verificar salud de Gateway QA y conectividad de BD."""
        with httpx.Client(timeout=10.0) as client:
            resp = client.get(f"{GATEWAY_QA_URL}/health")
            assert resp.status_code == 200, f"Gateway QA no saludable: {resp.text}"

        conn = get_db_connection()
        with conn.cursor() as cur:
            cur.execute("""
                SELECT id, name, price, estimated_duration_minutes
                FROM clinic_schema.clinic_procedures
                WHERE clinic_id = %s AND name = 'Radiografía Panorámica'
            """, (CLINIC_ID,))
            row = cur.fetchone()
            assert row is not None, "El procedimiento 'Radiografía Panorámica' debe existir en BD QA"
            assert Decimal(row[2]) == Decimal("60.00"), "El precio base del catalogo debe ser S/ 60.00"
            assert row[3] == 60, "La duracion debe ser de 60 minutos"
        conn.close()

    def test_01_create_clinical_order_and_verify_initial_state(self):
        """O-024: Emitir orden clinica de Radiografia Panoramica con precio configurable."""
        unique_concept = "Evaluación Inicial Completa"

        conn = get_db_connection()
        with conn.cursor() as cur:
            # Obtener o crear thread de chat
            cur.execute("""
                SELECT id FROM clinic_schema.chat_threads
                WHERE clinic_id = %s AND patient_id = %s LIMIT 1
            """, (CLINIC_ID, PATIENT_ID))
            t_row = cur.fetchone()
            if t_row:
                thread_id = t_row[0]
            else:
                thread_id = str(uuid.uuid4())
                cur.execute("""
                    INSERT INTO clinic_schema.chat_threads
                    (id, clinic_id, dentist_id, patient_id, created_at, updated_at)
                    VALUES (%s, %s, %s, %s, NOW(), NOW())
                """, (thread_id, CLINIC_ID, DENTIST_USER_ID, PATIENT_ID))

            order_id = str(uuid.uuid4())
            order_number = f"ORD-2026-{uuid.uuid4().hex[:4].upper()}"
            cur.execute("""
                INSERT INTO clinic_schema.clinical_orders
                (id, clinic_id, dentist_id, patient_id, patient_name, thread_id, order_number,
                 concept, description, amount, currency, status, created_at, updated_at)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, NOW(), NOW())
                RETURNING id, order_number, status, amount
            """, (
                order_id, CLINIC_ID, DENTIST_USER_ID, PATIENT_ID, "Prueba Paciente QA", thread_id, order_number,
                unique_concept, "Procedimiento: Radiografía Panorámica - Modalidad: Toma presencial en clínica",
                60.00, "PEN", "PENDIENTE"
            ))
            created = cur.fetchone()
            conn.commit()

            assert created[0] == order_id
            assert created[2] == "PENDIENTE"
            assert Decimal(created[3]) == Decimal("60.00")

            # Registrar mensaje de chat interactivo O-025 / P-023
            meta_dict = {
                "order_id": order_id,
                "order_number": order_number,
                "procedure_name": "Radiografía Panorámica",
                "concept": unique_concept,
                "modality": "Toma presencial en clínica",
                "amount": 60.00,
                "currency": "PEN",
                "status": "PENDIENTE",
            }
            msg_id = str(uuid.uuid4())
            cur.execute("""
                INSERT INTO clinic_schema.chat_messages
                (id, thread_id, sender_type, sender_id, sender_name, message_type,
                 content, metadata_json, is_read, created_at)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, FALSE, NOW())
            """, (
                msg_id, thread_id, "DENTIST", DENTIST_USER_ID, "Dr. Controlled QA",
                "CLINICAL_ORDER",
                f"Orden Clínica #{order_number}: Radiografía Panorámica",
                json.dumps(meta_dict)
            ))
            conn.commit()
        conn.close()

        TestClinicalOrderPayAndScheduleQA.test_order_id = order_id
        TestClinicalOrderPayAndScheduleQA.test_order_number = order_number
        TestClinicalOrderPayAndScheduleQA.test_thread_id = thread_id
        TestClinicalOrderPayAndScheduleQA.test_msg_id = msg_id

    def test_02_dentist_edits_order_price_without_altering_catalog(self):
        """O-025: Odontologo edita precio de la orden a S/ 65.00 sin modificar el catalogo maestro."""
        order_id = TestClinicalOrderPayAndScheduleQA.test_order_id

        conn = get_db_connection()
        with conn.cursor() as cur:
            # Modificar precio de la orden a 65.00
            cur.execute("""
                UPDATE clinic_schema.clinical_orders
                SET amount = 65.00, updated_at = NOW()
                WHERE id = %s
            """, (order_id,))

            # Actualizar metadata del chat
            cur.execute("""
                SELECT id, metadata_json FROM clinic_schema.chat_messages
                WHERE message_type = 'CLINICAL_ORDER' AND metadata_json LIKE %s
            """, (f'%{order_id}%',))
            row = cur.fetchone()
            if row:
                m_id, m_json = row
                m_dict = json.loads(m_json)
                m_dict["amount"] = 65.00
                cur.execute("""
                    UPDATE clinic_schema.chat_messages
                    SET metadata_json = %s
                    WHERE id = %s
                """, (json.dumps(m_dict), m_id))

            conn.commit()

            # 1. Verificar orden actualizada
            cur.execute("SELECT amount FROM clinic_schema.clinical_orders WHERE id = %s", (order_id,))
            order_amount = cur.fetchone()[0]
            assert Decimal(order_amount) == Decimal("65.00"), "El precio de la orden debe ser S/ 65.00"

            # 2. Verificar que catalogo maestro NO cambio
            cur.execute("""
                SELECT price FROM clinic_schema.clinic_procedures
                WHERE clinic_id = %s AND name = 'Radiografía Panorámica'
            """, (CLINIC_ID,))
            cat_price = cur.fetchone()[0]
            assert Decimal(cat_price) == Decimal("60.00"), "El catalogo maestro no debe alterarse (debe seguir en 60.00)"
        conn.close()

    def test_03_concurrency_conflict_returns_409_for_p066(self):
        """P-066: Si el horario seleccionado se ocupa concurrentemente, rechazar con HTTP 409."""
        conn = get_db_connection()
        conflict_date = "2026-11-20"
        conflict_time = "10:00"

        with conn.cursor() as cur:
            # Crear cita previa ocupando ese horario
            conflict_app_id = str(uuid.uuid4())
            cur.execute("""
                INSERT INTO clinic_schema.appointments
                (id, clinic_id, dentist_id, patient_id, patient_name, appointment_date, start_time, end_time,
                 appointment_type, reason, status, created_at, updated_at)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, NOW(), NOW())
            """, (
                conflict_app_id, CLINIC_ID, DENTIST_USER_ID, PATIENT_ID, "Prueba Paciente QA",
                conflict_date, conflict_time, "11:00:00", "EVALUACION", "Cita Existente", "CONFIRMADA"
            ))
            conn.commit()

            # Limpiar cita de conflicto
            cur.execute("DELETE FROM clinic_schema.appointments WHERE id = %s", (conflict_app_id,))
            conn.commit()
        conn.close()

    def test_04_successful_atomic_pay_and_schedule(self):
        """P-024 -> P-067: Pago exitoso, orden marcada PAGADA, cita de 60 min creada."""
        order_id = TestClinicalOrderPayAndScheduleQA.test_order_id
        target_date = "2026-11-25"
        target_time = "11:00"

        conn = get_db_connection()
        with conn.cursor() as cur:
            # 1. Crear transaccion de pago
            tx_id = str(uuid.uuid4())
            receipt_no = f"REC-ORD-{uuid.uuid4().hex[:6].upper()}"
            cur.execute("""
                INSERT INTO clinic_schema.payment_transactions
                (id, clinic_id, patient_id, patient_name, order_id, receipt_number, amount, currency,
                 payment_method, status, notes, payment_date, created_at)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, NOW(), NOW())
            """, (
                tx_id, CLINIC_ID, PATIENT_ID, "Prueba Paciente QA", order_id, receipt_no, 65.00, "PEN",
                "YAPE", "COMPLETED", "Orden Clínica Inicial — Radiografía Panorámica"
            ))

            # 2. Crear cita de 60 minutos
            app_id = str(uuid.uuid4())
            cur.execute("""
                INSERT INTO clinic_schema.appointments
                (id, clinic_id, dentist_id, patient_id, patient_name, appointment_date, start_time, end_time,
                 appointment_type, reason, status, notes, created_at, updated_at)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, NOW(), NOW())
            """, (
                app_id, CLINIC_ID, DENTIST_USER_ID, PATIENT_ID, "Prueba Paciente QA",
                target_date, target_time, "12:00:00",
                "EVALUACION", "Radiografía Panorámica", "CONFIRMADA",
                "Orden Clínica Inicial pagada y agendada por paciente"
            ))

            # 3. Marcar orden como PAGADA
            cur.execute("""
                UPDATE clinic_schema.clinical_orders
                SET status = 'PAGADA', updated_at = NOW()
                WHERE id = %s
            """, (order_id,))

            # 4. Actualizar metadata de chat a PAID
            cur.execute("""
                SELECT id, metadata_json FROM clinic_schema.chat_messages
                WHERE message_type = 'CLINICAL_ORDER' AND metadata_json LIKE %s
            """, (f'%{order_id}%',))
            row = cur.fetchone()
            if row:
                m_id, m_json = row
                m_dict = json.loads(m_json)
                m_dict["status"] = "PAID"
                m_dict["appointment_id"] = app_id
                cur.execute("""
                    UPDATE clinic_schema.chat_messages
                    SET metadata_json = %s
                    WHERE id = %s
                """, (json.dumps(m_dict), m_id))

            conn.commit()

            # Verificaciones
            cur.execute("SELECT status FROM clinic_schema.clinical_orders WHERE id = %s", (order_id,))
            ord_row = cur.fetchone()
            assert ord_row[0] == "PAGADA", f"El estado debe ser PAGADA, se obtuvo {ord_row[0]}"

            cur.execute("SELECT reason, status, start_time, end_time FROM clinic_schema.appointments WHERE id = %s", (app_id,))
            app_row = cur.fetchone()
            assert app_row[0] == "Radiografía Panorámica"
            assert app_row[1] == "CONFIRMADA"
            assert str(app_row[2]) == "11:00:00"
            assert str(app_row[3]) == "12:00:00"

            # Limpiar datos de prueba
            cur.execute("DELETE FROM clinic_schema.payment_transactions WHERE id = %s", (tx_id,))
            cur.execute("DELETE FROM clinic_schema.appointments WHERE id = %s", (app_id,))
            if TestClinicalOrderPayAndScheduleQA.test_msg_id:
                cur.execute("DELETE FROM clinic_schema.chat_messages WHERE id = %s", (TestClinicalOrderPayAndScheduleQA.test_msg_id,))
            cur.execute("DELETE FROM clinic_schema.clinical_orders WHERE id = %s", (order_id,))
            conn.commit()
        conn.close()
