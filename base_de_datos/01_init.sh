#!/bin/sh
set -e

# ==============================================================================
# DentiScan - PostgreSQL Database Initialization Script
# Executed automatically by postgres:16-alpine entrypoint in $POSTGRES_DB
# ==============================================================================

echo "==> [PostgreSQL Init] Starting DentiScan schema and role initialization..."

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    -- 1. Create independent schemas
    CREATE SCHEMA IF NOT EXISTS saga_schema;
    CREATE SCHEMA IF NOT EXISTS identity_schema;
    CREATE SCHEMA IF NOT EXISTS professional_schema;
    CREATE SCHEMA IF NOT EXISTS clinic_schema;
    CREATE SCHEMA IF NOT EXISTS subscription_schema;

    -- 2. Create microservice service accounts safely
    DO \$\$
    BEGIN
        -- Gateway user
        IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'gateway_user') THEN
            CREATE ROLE gateway_user WITH LOGIN ENCRYPTED PASSWORD '${GATEWAY_DB_PASS}';
        ELSE
            ALTER ROLE gateway_user WITH ENCRYPTED PASSWORD '${GATEWAY_DB_PASS}';
        END IF;

        -- Identity service user
        IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'identity_user') THEN
            CREATE ROLE identity_user WITH LOGIN ENCRYPTED PASSWORD '${IDENTITY_DB_PASS}';
        ELSE
            ALTER ROLE identity_user WITH ENCRYPTED PASSWORD '${IDENTITY_DB_PASS}';
        END IF;

        -- Professional service user
        IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'prof_user') THEN
            CREATE ROLE prof_user WITH LOGIN ENCRYPTED PASSWORD '${PROF_DB_PASS}';
        ELSE
            ALTER ROLE prof_user WITH ENCRYPTED PASSWORD '${PROF_DB_PASS}';
        END IF;

        -- Clinic service user
        IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'clinic_user') THEN
            CREATE ROLE clinic_user WITH LOGIN ENCRYPTED PASSWORD '${CLINIC_DB_PASS}';
        ELSE
            ALTER ROLE clinic_user WITH ENCRYPTED PASSWORD '${CLINIC_DB_PASS}';
        END IF;

        -- Subscription service user
        IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'subs_user') THEN
            CREATE ROLE subs_user WITH LOGIN ENCRYPTED PASSWORD '${SUBS_DB_PASS}';
        ELSE
            ALTER ROLE subs_user WITH ENCRYPTED PASSWORD '${SUBS_DB_PASS}';
        END IF;
    END
    \$\$;

    -- 3. Set default search path for each service role
    ALTER ROLE gateway_user SET search_path TO saga_schema, public;
    ALTER ROLE identity_user SET search_path TO identity_schema, public;
    ALTER ROLE prof_user SET search_path TO professional_schema, public;
    ALTER ROLE clinic_user SET search_path TO clinic_schema, public;
    ALTER ROLE subs_user SET search_path TO subscription_schema, public;

    -- 4. Revoke public permissions to enforce strict isolation
    REVOKE ALL ON SCHEMA public FROM PUBLIC;
    REVOKE ALL ON DATABASE "${POSTGRES_DB}" FROM PUBLIC;

    -- 5. Grant connection to each service user
    GRANT CONNECT ON DATABASE "${POSTGRES_DB}" TO gateway_user, identity_user, prof_user, clinic_user, subs_user;

    -- 6. Grant schema usage and creation strictly to respective owners
    -- SAGA SCHEMA -> gateway_user
    GRANT USAGE, CREATE ON SCHEMA saga_schema TO gateway_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE gateway_user IN SCHEMA saga_schema GRANT ALL ON TABLES TO gateway_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE gateway_user IN SCHEMA saga_schema GRANT ALL ON SEQUENCES TO gateway_user;

    -- IDENTITY SCHEMA -> identity_user
    GRANT USAGE, CREATE ON SCHEMA identity_schema TO identity_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE identity_user IN SCHEMA identity_schema GRANT ALL ON TABLES TO identity_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE identity_user IN SCHEMA identity_schema GRANT ALL ON SEQUENCES TO identity_user;

    -- PROFESSIONAL SCHEMA -> prof_user
    GRANT USAGE, CREATE ON SCHEMA professional_schema TO prof_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE prof_user IN SCHEMA professional_schema GRANT ALL ON TABLES TO prof_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE prof_user IN SCHEMA professional_schema GRANT ALL ON SEQUENCES TO prof_user;

    -- CLINIC SCHEMA -> clinic_user
    GRANT USAGE, CREATE ON SCHEMA clinic_schema TO clinic_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE clinic_user IN SCHEMA clinic_schema GRANT ALL ON TABLES TO clinic_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE clinic_user IN SCHEMA clinic_schema GRANT ALL ON SEQUENCES TO clinic_user;

    -- Cross-schema read-only grants for patient/user ownership resolution (clinic_user -> identity_schema)
    GRANT USAGE ON SCHEMA identity_schema TO clinic_user;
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

    -- SUBSCRIPTION SCHEMA -> subs_user
    GRANT USAGE, CREATE ON SCHEMA subscription_schema TO subs_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE subs_user IN SCHEMA subscription_schema GRANT ALL ON TABLES TO subs_user;
    ALTER DEFAULT PRIVILEGES FOR ROLE subs_user IN SCHEMA subscription_schema GRANT ALL ON SEQUENCES TO subs_user;
EOSQL

echo "==> [PostgreSQL Init] Completed successfully."
