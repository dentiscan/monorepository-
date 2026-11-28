#!/bin/sh
set -e

echo "==> [PostgreSQL Test Init] Starting DentiScan TEST schema and role initialization..."

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    -- 1. Create microservice service accounts safely with test passwords
    DO \$\$
    BEGIN
        IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'gateway_user') THEN
            CREATE ROLE gateway_user WITH LOGIN ENCRYPTED PASSWORD '${GATEWAY_DB_PASS}';
        ELSE
            ALTER ROLE gateway_user WITH ENCRYPTED PASSWORD '${GATEWAY_DB_PASS}';
        END IF;

        IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'identity_user') THEN
            CREATE ROLE identity_user WITH LOGIN ENCRYPTED PASSWORD '${IDENTITY_DB_PASS}';
        ELSE
            ALTER ROLE identity_user WITH ENCRYPTED PASSWORD '${IDENTITY_DB_PASS}';
        END IF;

        IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'prof_user') THEN
            CREATE ROLE prof_user WITH LOGIN ENCRYPTED PASSWORD '${PROF_DB_PASS}';
        ELSE
            ALTER ROLE prof_user WITH ENCRYPTED PASSWORD '${PROF_DB_PASS}';
        END IF;

        IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'clinic_user') THEN
            CREATE ROLE clinic_user WITH LOGIN ENCRYPTED PASSWORD '${CLINIC_DB_PASS}';
        ELSE
            ALTER ROLE clinic_user WITH ENCRYPTED PASSWORD '${CLINIC_DB_PASS}';
        END IF;

        IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'subs_user') THEN
            CREATE ROLE subs_user WITH LOGIN ENCRYPTED PASSWORD '${SUBS_DB_PASS}';
        ELSE
            ALTER ROLE subs_user WITH ENCRYPTED PASSWORD '${SUBS_DB_PASS}';
        END IF;
    END
    \$\$;

    -- 2. Set default search path for each service role
    ALTER ROLE gateway_user SET search_path TO saga_schema, public;
    ALTER ROLE identity_user SET search_path TO identity_schema, public;
    ALTER ROLE prof_user SET search_path TO professional_schema, public;
    ALTER ROLE clinic_user SET search_path TO clinic_schema, public;
    ALTER ROLE subs_user SET search_path TO subscription_schema, public;

    -- 3. Connect permissions
    GRANT CONNECT ON DATABASE "${POSTGRES_DB}" TO gateway_user, identity_user, prof_user, clinic_user, subs_user;
EOSQL

echo "==> [PostgreSQL Test Init] Applying test schema DDL..."
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" -f /docker-init/02_test_schema.sql

echo "==> [PostgreSQL Test Init] Applying static plans catalog..."
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" -f /docker-init/03_seed_plans.sql

echo "==> [PostgreSQL Test Init] Applying Alembic version seeds and table privileges..."
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    -- Insert Alembic baseline versions matching current production head
    INSERT INTO clinic_schema.alembic_version (version_num) VALUES ('0009_payments_and_finances') ON CONFLICT DO NOTHING;
    INSERT INTO identity_schema.alembic_version (version_num) VALUES ('0007_token_version') ON CONFLICT DO NOTHING;
    INSERT INTO professional_schema.alembic_version (version_num) VALUES ('0003_specialty_and_bio') ON CONFLICT DO NOTHING;
    INSERT INTO subscription_schema.alembic_version (version_num) VALUES ('0003_plans_payments_invoices') ON CONFLICT DO NOTHING;
    INSERT INTO saga_schema.alembic_version (version_num) VALUES ('0001_initial_saga') ON CONFLICT DO NOTHING;

    -- Grant permissions on tables and sequences
    GRANT USAGE, CREATE ON SCHEMA saga_schema TO gateway_user;
    GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA saga_schema TO gateway_user;
    GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA saga_schema TO gateway_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE ${POSTGRES_USER} IN SCHEMA saga_schema GRANT ALL ON TABLES TO gateway_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE ${POSTGRES_USER} IN SCHEMA saga_schema GRANT ALL ON SEQUENCES TO gateway_user;

    GRANT USAGE, CREATE ON SCHEMA identity_schema TO identity_user;
    GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA identity_schema TO identity_user;
    GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA identity_schema TO identity_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE ${POSTGRES_USER} IN SCHEMA identity_schema GRANT ALL ON TABLES TO identity_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE ${POSTGRES_USER} IN SCHEMA identity_schema GRANT ALL ON SEQUENCES TO identity_user;

    GRANT USAGE, CREATE ON SCHEMA professional_schema TO prof_user;
    GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA professional_schema TO prof_user;
    GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA professional_schema TO prof_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE ${POSTGRES_USER} IN SCHEMA professional_schema GRANT ALL ON TABLES TO prof_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE ${POSTGRES_USER} IN SCHEMA professional_schema GRANT ALL ON SEQUENCES TO prof_user;

    GRANT USAGE, CREATE ON SCHEMA clinic_schema TO clinic_user;
    GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA clinic_schema TO clinic_user;
    GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA clinic_schema TO clinic_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE ${POSTGRES_USER} IN SCHEMA clinic_schema GRANT ALL ON TABLES TO clinic_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE ${POSTGRES_USER} IN SCHEMA clinic_schema GRANT ALL ON SEQUENCES TO clinic_user;

    -- Cross-schema read-only grants for patient/user ownership resolution (clinic_user -> identity_schema)
    GRANT USAGE ON SCHEMA identity_schema TO clinic_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE ${POSTGRES_USER} IN SCHEMA identity_schema GRANT SELECT ON TABLES TO clinic_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE identity_user IN SCHEMA identity_schema GRANT SELECT ON TABLES TO clinic_user;
    DO \$\$
    BEGIN
        IF to_regclass('identity_schema.patient_profiles') IS NOT NULL THEN
            EXECUTE 'GRANT SELECT ON TABLE identity_schema.patient_profiles TO clinic_user';
        END IF;
        IF to_regclass('identity_schema.users') IS NOT NULL THEN
            EXECUTE 'GRANT SELECT ON TABLE identity_schema.users TO clinic_user';
        END IF;
    END \$\$;

    GRANT USAGE, CREATE ON SCHEMA subscription_schema TO subs_user;
    GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA subscription_schema TO subs_user;
    GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA subscription_schema TO subs_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE ${POSTGRES_USER} IN SCHEMA subscription_schema GRANT ALL ON TABLES TO subs_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE ${POSTGRES_USER} IN SCHEMA subscription_schema GRANT ALL ON SEQUENCES TO subs_user;
EOSQL

echo "==> [PostgreSQL Test Init] Completed successfully."
