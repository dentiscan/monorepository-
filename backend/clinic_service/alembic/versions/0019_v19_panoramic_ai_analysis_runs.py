"""create radiograph_analysis_runs, radiograph_model_runs, and radiograph_professional_reviews

Revision ID: 0019_v19_ai_analysis_runs
Revises: 0018_v18_appointment_reasons
Create Date: 2026-11-26 07:10:00.000000

"""
from alembic import op
import sqlalchemy as sa

revision = '0019_v19_ai_analysis_runs'
down_revision = '0018_v18_appointment_reasons'
branch_labels = None
depends_on = None

SCHEMA_NAME = 'clinic_schema'


def upgrade():
    op.execute(sa.text(f"""
        CREATE TABLE IF NOT EXISTS {SCHEMA_NAME}.radiograph_analysis_runs (
            id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
            radiograph_id UUID NOT NULL REFERENCES {SCHEMA_NAME}.patient_radiographs(id) ON DELETE RESTRICT,
            clinic_id UUID NOT NULL REFERENCES {SCHEMA_NAME}.clinics(id) ON DELETE RESTRICT,
            patient_id UUID NOT NULL,
            dentist_id UUID NULL,
            legacy_analysis_id VARCHAR(64) NOT NULL,
            idempotency_key VARCHAR(128) NULL,
            contract_version VARCHAR(20) NOT NULL DEFAULT '2.0.0',
            aggregate_status VARCHAR(40) NOT NULL DEFAULT 'PARTIAL',
            severity_status VARCHAR(40) NOT NULL DEFAULT 'BLOCKED_PROVENANCE',
            reference_raster_sha256 VARCHAR(64) NOT NULL,
            image_width INTEGER NOT NULL,
            image_height INTEGER NOT NULL,
            active_models_count INTEGER NOT NULL DEFAULT 0,
            summary_json JSONB NOT NULL DEFAULT '{{}}'::jsonb,
            payload_json JSONB NOT NULL DEFAULT '{{}}'::jsonb,
            created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
        );

        CREATE INDEX IF NOT EXISTS ix_rad_analysis_runs_radiograph_id
        ON {SCHEMA_NAME}.radiograph_analysis_runs (radiograph_id, created_at DESC);

        CREATE INDEX IF NOT EXISTS ix_rad_analysis_runs_patient_id
        ON {SCHEMA_NAME}.radiograph_analysis_runs (patient_id, created_at DESC);

        CREATE UNIQUE INDEX IF NOT EXISTS uq_rad_analysis_runs_idempotency
        ON {SCHEMA_NAME}.radiograph_analysis_runs (radiograph_id, idempotency_key)
        WHERE idempotency_key IS NOT NULL;

        CREATE TABLE IF NOT EXISTS {SCHEMA_NAME}.radiograph_model_runs (
            id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
            analysis_run_id UUID NOT NULL REFERENCES {SCHEMA_NAME}.radiograph_analysis_runs(id) ON DELETE CASCADE,
            model_run_id VARCHAR(80) NOT NULL,
            model_id VARCHAR(50) NOT NULL,
            model_version VARCHAR(64) NOT NULL,
            provider_origin VARCHAR(32) NOT NULL,
            checkpoint_sha256 VARCHAR(64) NULL,
            status VARCHAR(40) NOT NULL,
            detections_count INTEGER NOT NULL DEFAULT 0,
            duration_ms DOUBLE PRECISION NULL,
            config_json JSONB NOT NULL DEFAULT '{{}}'::jsonb,
            roi_provenance_json JSONB NULL,
            raw_output_json JSONB NULL,
            created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
        );

        CREATE INDEX IF NOT EXISTS ix_rad_model_runs_analysis_run_id
        ON {SCHEMA_NAME}.radiograph_model_runs (analysis_run_id);

        CREATE TABLE IF NOT EXISTS {SCHEMA_NAME}.radiograph_professional_reviews (
            id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
            radiograph_id UUID NOT NULL REFERENCES {SCHEMA_NAME}.patient_radiographs(id) ON DELETE RESTRICT,
            analysis_run_id UUID NULL REFERENCES {SCHEMA_NAME}.radiograph_analysis_runs(id) ON DELETE RESTRICT,
            clinic_id UUID NOT NULL REFERENCES {SCHEMA_NAME}.clinics(id) ON DELETE RESTRICT,
            patient_id UUID NOT NULL,
            dentist_id UUID NOT NULL,
            status VARCHAR(40) NOT NULL DEFAULT 'VALIDATED_BY_DENTIST',
            reviewed_findings_json JSONB NOT NULL DEFAULT '[]'::jsonb,
            manual_findings_json JSONB NOT NULL DEFAULT '[]'::jsonb,
            additional_treatments_json JSONB NOT NULL DEFAULT '[]'::jsonb,
            general_notes TEXT NULL,
            created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
        );

        CREATE INDEX IF NOT EXISTS ix_rad_prof_reviews_radiograph_id
        ON {SCHEMA_NAME}.radiograph_professional_reviews (radiograph_id, created_at DESC);
    """))


def downgrade():
    op.execute(sa.text(f"""
        DROP TABLE IF EXISTS {SCHEMA_NAME}.radiograph_professional_reviews CASCADE;
        DROP TABLE IF EXISTS {SCHEMA_NAME}.radiograph_model_runs CASCADE;
        DROP TABLE IF EXISTS {SCHEMA_NAME}.radiograph_analysis_runs CASCADE;
    """))
