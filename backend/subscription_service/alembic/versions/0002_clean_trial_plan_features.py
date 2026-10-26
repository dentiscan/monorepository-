"""clean_trial_plan_features

Revision ID: 0002_clean_trial_plan_features
Revises: 0001_initial_subs
Create Date: 2026-10-23 03:40:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "0002_clean_trial_plan_features"
down_revision: Union[str, None] = "0001_initial_subs"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "subscription_schema"


def upgrade() -> None:
    # Clear invented limits in TRIAL plan to strictly adhere to HU0002
    op.execute(
        f"""
        UPDATE {SCHEMA_NAME}.plans
        SET features = '{{}}'::jsonb
        WHERE code = 'TRIAL';
        """
    )


def downgrade() -> None:
    op.execute(
        f"""
        UPDATE {SCHEMA_NAME}.plans
        SET features = '{{"max_patients": 50, "ai_radiograph_analysis": true}}'::jsonb
        WHERE code = 'TRIAL';
        """
    )
