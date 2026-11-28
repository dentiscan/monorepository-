--
-- PostgreSQL database dump
--

\restrict LNsbJkwcvPd8TuN26LKqxgi2xkT3cT4k1N6le89WP22pchk3KdSXXiDCS79Ylf6

-- Dumped from database version 16.15
-- Dumped by pg_dump version 16.15

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: clinic_schema; Type: SCHEMA; Schema: -; Owner: dentiscan_test_admin
--

CREATE SCHEMA clinic_schema;


ALTER SCHEMA clinic_schema OWNER TO dentiscan_test_admin;

--
-- Name: identity_schema; Type: SCHEMA; Schema: -; Owner: dentiscan_test_admin
--

CREATE SCHEMA identity_schema;


ALTER SCHEMA identity_schema OWNER TO dentiscan_test_admin;

--
-- Name: professional_schema; Type: SCHEMA; Schema: -; Owner: dentiscan_test_admin
--

CREATE SCHEMA professional_schema;


ALTER SCHEMA professional_schema OWNER TO dentiscan_test_admin;

--
-- Name: saga_schema; Type: SCHEMA; Schema: -; Owner: dentiscan_test_admin
--

CREATE SCHEMA saga_schema;


ALTER SCHEMA saga_schema OWNER TO dentiscan_test_admin;

--
-- Name: subscription_schema; Type: SCHEMA; Schema: -; Owner: dentiscan_test_admin
--

CREATE SCHEMA subscription_schema;


ALTER SCHEMA subscription_schema OWNER TO dentiscan_test_admin;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: alembic_version; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.alembic_version (
    version_num character varying(32) NOT NULL
);


ALTER TABLE clinic_schema.alembic_version OWNER TO clinic_user;

--
-- Name: appointments; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.appointments (
    id uuid NOT NULL,
    clinic_id uuid NOT NULL,
    patient_id uuid NOT NULL,
    patient_name character varying(150) NOT NULL,
    dentist_id uuid,
    appointment_date date NOT NULL,
    start_time time without time zone NOT NULL,
    end_time time without time zone NOT NULL,
    appointment_type character varying(50) DEFAULT 'EVALUACION'::character varying NOT NULL,
    status character varying(30) DEFAULT 'PROGRAMADA'::character varying NOT NULL,
    reason character varying(255),
    notes text,
    cancellation_reason text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE clinic_schema.appointments OWNER TO clinic_user;

--
-- Name: budget_items; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.budget_items (
    id uuid NOT NULL,
    budget_id uuid NOT NULL,
    treatment_id uuid,
    procedure_name character varying(150) NOT NULL,
    tooth_number integer,
    tooth_surface character varying(20) DEFAULT 'GENERAL'::character varying,
    unit_price double precision NOT NULL,
    quantity integer DEFAULT 1 NOT NULL,
    subtotal double precision NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE clinic_schema.budget_items OWNER TO clinic_user;

--
-- Name: chat_messages; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.chat_messages (
    id uuid NOT NULL,
    thread_id uuid NOT NULL,
    sender_type character varying(20) NOT NULL,
    sender_id uuid NOT NULL,
    sender_name character varying(150) NOT NULL,
    message_type character varying(30) DEFAULT 'TEXT'::character varying NOT NULL,
    content text NOT NULL,
    metadata_json text,
    is_read boolean DEFAULT false NOT NULL,
    read_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE clinic_schema.chat_messages OWNER TO clinic_user;

--
-- Name: chat_threads; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.chat_threads (
    id uuid NOT NULL,
    clinic_id uuid NOT NULL,
    patient_id uuid NOT NULL,
    patient_name character varying(150) NOT NULL,
    dentist_id uuid,
    last_message_text text,
    last_message_at timestamp with time zone,
    unread_dentist_count integer DEFAULT 0 NOT NULL,
    unread_patient_count integer DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE clinic_schema.chat_threads OWNER TO clinic_user;

--
-- Name: clinic_invitations; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.clinic_invitations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    clinic_id uuid NOT NULL,
    type character varying(20) NOT NULL,
    code character varying(50) NOT NULL,
    qr_payload text NOT NULL,
    max_uses integer DEFAULT 1 NOT NULL,
    used_count integer DEFAULT 0 NOT NULL,
    patient_name character varying(150),
    expires_at timestamp with time zone,
    status character varying(20) DEFAULT 'ACTIVE'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE clinic_schema.clinic_invitations OWNER TO clinic_user;

--
-- Name: clinic_procedures; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.clinic_procedures (
    id uuid NOT NULL,
    clinic_id uuid NOT NULL,
    name character varying(150) NOT NULL,
    category character varying(50) DEFAULT 'GENERAL'::character varying NOT NULL,
    price double precision NOT NULL,
    currency character varying(3) DEFAULT 'PEN'::character varying NOT NULL,
    estimated_duration_minutes integer DEFAULT 45 NOT NULL,
    description text,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE clinic_schema.clinic_procedures OWNER TO clinic_user;

--
-- Name: clinical_events; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.clinical_events (
    id uuid NOT NULL,
    patient_id uuid NOT NULL,
    clinic_id uuid NOT NULL,
    dentist_id uuid,
    event_type character varying(50) NOT NULL,
    title character varying(150) NOT NULL,
    description text NOT NULL,
    details_json text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE clinic_schema.clinical_events OWNER TO clinic_user;

--
-- Name: clinical_orders; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.clinical_orders (
    id uuid NOT NULL,
    clinic_id uuid NOT NULL,
    patient_id uuid NOT NULL,
    patient_name character varying(150) NOT NULL,
    dentist_id uuid,
    thread_id uuid,
    concept character varying(150) NOT NULL,
    description text,
    amount double precision NOT NULL,
    currency character varying(3) DEFAULT 'PEN'::character varying NOT NULL,
    status character varying(30) DEFAULT 'PENDIENTE'::character varying NOT NULL,
    order_number character varying(50) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE clinic_schema.clinical_orders OWNER TO clinic_user;

--
-- Name: clinics; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.clinics (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    professional_id uuid NOT NULL,
    name character varying(150) NOT NULL,
    address character varying(255) NOT NULL,
    city character varying(100) DEFAULT 'Huánuco'::character varying NOT NULL,
    district character varying(100) DEFAULT 'Huánuco'::character varying NOT NULL,
    reference character varying(255),
    latitude double precision NOT NULL,
    longitude double precision NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE clinic_schema.clinics OWNER TO clinic_user;

--
-- Name: patient_medical_records; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.patient_medical_records (
    id uuid NOT NULL,
    patient_id uuid NOT NULL,
    clinic_id uuid NOT NULL,
    dentist_id uuid,
    blood_type character varying(10) DEFAULT 'O+'::character varying NOT NULL,
    allergies text DEFAULT 'Ninguna reportada'::text NOT NULL,
    systemic_conditions text DEFAULT 'Ninguna condición sistémica'::text NOT NULL,
    current_balance double precision DEFAULT '0'::double precision NOT NULL,
    next_appointment_date timestamp with time zone,
    treatment_summary text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE clinic_schema.patient_medical_records OWNER TO clinic_user;

--
-- Name: patient_radiographs; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.patient_radiographs (
    id uuid NOT NULL,
    patient_id uuid NOT NULL,
    clinic_id uuid NOT NULL,
    dentist_id uuid,
    original_filename character varying(255) NOT NULL,
    anonymized_filename character varying(255) NOT NULL,
    file_format character varying(20) NOT NULL,
    file_size_bytes integer NOT NULL,
    image_url character varying(500) NOT NULL,
    is_anonymized boolean DEFAULT true NOT NULL,
    ai_status character varying(30) DEFAULT 'NO_AI_ANALYSIS'::character varying NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE clinic_schema.patient_radiographs OWNER TO clinic_user;

--
-- Name: patient_treatments; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.patient_treatments (
    id uuid NOT NULL,
    patient_id uuid NOT NULL,
    clinic_id uuid NOT NULL,
    dentist_id uuid,
    procedure_id uuid,
    procedure_name character varying(150) NOT NULL,
    procedure_category character varying(50) DEFAULT 'GENERAL'::character varying NOT NULL,
    tooth_number integer,
    tooth_surface character varying(20) DEFAULT 'GENERAL'::character varying,
    price double precision NOT NULL,
    status character varying(30) DEFAULT 'PLANNED'::character varying NOT NULL,
    clinical_notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE clinic_schema.patient_treatments OWNER TO clinic_user;

--
-- Name: payment_transactions; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.payment_transactions (
    id uuid NOT NULL,
    clinic_id uuid NOT NULL,
    patient_id uuid NOT NULL,
    patient_name character varying(150) NOT NULL,
    order_id uuid,
    budget_id uuid,
    receipt_number character varying(50) NOT NULL,
    amount double precision NOT NULL,
    currency character varying(3) DEFAULT 'PEN'::character varying NOT NULL,
    payment_method character varying(30) NOT NULL,
    reference_code character varying(100),
    notes text,
    status character varying(20) DEFAULT 'COMPLETED'::character varying NOT NULL,
    payment_date timestamp with time zone NOT NULL,
    registered_by uuid,
    created_at timestamp with time zone NOT NULL
);


ALTER TABLE clinic_schema.payment_transactions OWNER TO clinic_user;

--
-- Name: schedules; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.schedules (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    clinic_id uuid NOT NULL,
    day_of_week smallint NOT NULL,
    interval_index smallint DEFAULT '1'::smallint NOT NULL,
    opening_time time without time zone,
    closing_time time without time zone,
    is_closed boolean DEFAULT false NOT NULL
);


ALTER TABLE clinic_schema.schedules OWNER TO clinic_user;

--
-- Name: special_schedules; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.special_schedules (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    clinic_id uuid NOT NULL,
    specific_date date NOT NULL,
    opening_time time without time zone,
    closing_time time without time zone,
    is_closed boolean DEFAULT true NOT NULL,
    reason character varying(150)
);


ALTER TABLE clinic_schema.special_schedules OWNER TO clinic_user;

--
-- Name: tooth_states; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.tooth_states (
    id uuid NOT NULL,
    patient_id uuid NOT NULL,
    clinic_id uuid NOT NULL,
    tooth_number integer NOT NULL,
    status character varying(30) DEFAULT 'HEALTHY'::character varying NOT NULL,
    condition_notes character varying(255) DEFAULT 'Pieza en estado saludable'::character varying NOT NULL,
    treatments_count integer DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE clinic_schema.tooth_states OWNER TO clinic_user;

--
-- Name: treatment_budgets; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.treatment_budgets (
    id uuid NOT NULL,
    clinic_id uuid NOT NULL,
    patient_id uuid NOT NULL,
    dentist_id uuid,
    title character varying(150) DEFAULT 'Presupuesto Integral'::character varying NOT NULL,
    version integer DEFAULT 1 NOT NULL,
    subtotal double precision DEFAULT '0'::double precision NOT NULL,
    discount_type character varying(20) DEFAULT 'NONE'::character varying NOT NULL,
    discount_value double precision DEFAULT '0'::double precision NOT NULL,
    discount_amount double precision DEFAULT '0'::double precision NOT NULL,
    tax_rate double precision DEFAULT '0'::double precision NOT NULL,
    tax_amount double precision DEFAULT '0'::double precision NOT NULL,
    total_amount double precision DEFAULT '0'::double precision NOT NULL,
    currency character varying(3) DEFAULT 'PEN'::character varying NOT NULL,
    status character varying(30) DEFAULT 'DRAFT'::character varying NOT NULL,
    sent_at timestamp with time zone,
    approved_at timestamp with time zone,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE clinic_schema.treatment_budgets OWNER TO clinic_user;

--
-- Name: user_notifications; Type: TABLE; Schema: clinic_schema; Owner: clinic_user
--

CREATE TABLE clinic_schema.user_notifications (
    id uuid NOT NULL,
    clinic_id uuid NOT NULL,
    recipient_user_id uuid NOT NULL,
    recipient_role character varying(20) NOT NULL,
    title character varying(150) NOT NULL,
    message text NOT NULL,
    notification_type character varying(50) NOT NULL,
    resource_type character varying(50),
    resource_id character varying(100),
    is_read boolean DEFAULT false NOT NULL,
    read_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE clinic_schema.user_notifications OWNER TO clinic_user;

--
-- Name: alembic_version; Type: TABLE; Schema: identity_schema; Owner: identity_user
--

CREATE TABLE identity_schema.alembic_version (
    version_num character varying(32) NOT NULL
);


ALTER TABLE identity_schema.alembic_version OWNER TO identity_user;

--
-- Name: password_reset_otps; Type: TABLE; Schema: identity_schema; Owner: identity_user
--

CREATE TABLE identity_schema.password_reset_otps (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    email character varying(255) NOT NULL,
    otp_hash character varying(255) NOT NULL,
    otp_code_dev character varying(10),
    reset_token character varying(255),
    failed_attempts integer DEFAULT 0 NOT NULL,
    locked_until timestamp with time zone,
    expires_at timestamp with time zone NOT NULL,
    is_used boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE identity_schema.password_reset_otps OWNER TO identity_user;

--
-- Name: patient_profiles; Type: TABLE; Schema: identity_schema; Owner: identity_user
--

CREATE TABLE identity_schema.patient_profiles (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    full_name character varying(200) NOT NULL,
    phone character varying(25),
    clinic_name character varying(200),
    consent_accepted boolean DEFAULT true NOT NULL,
    consent_version character varying(20) DEFAULT '1.0'::character varying,
    consent_accepted_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    clinic_id uuid,
    priority character varying(20) DEFAULT 'NORMAL'::character varying NOT NULL,
    treatment_status character varying(30) DEFAULT 'EN_EVALUACION'::character varying NOT NULL,
    payment_status character varying(30) DEFAULT 'AL_DIA'::character varying NOT NULL,
    notes character varying(255)
);


ALTER TABLE identity_schema.patient_profiles OWNER TO identity_user;

--
-- Name: refresh_tokens; Type: TABLE; Schema: identity_schema; Owner: identity_user
--

CREATE TABLE identity_schema.refresh_tokens (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    token_hash character varying(255) NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    revoked boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE identity_schema.refresh_tokens OWNER TO identity_user;

--
-- Name: user_preferences; Type: TABLE; Schema: identity_schema; Owner: identity_user
--

CREATE TABLE identity_schema.user_preferences (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    theme_mode character varying(20) DEFAULT 'SYSTEM'::character varying NOT NULL,
    push_notifications_enabled boolean DEFAULT true NOT NULL,
    email_notifications_enabled boolean DEFAULT true NOT NULL,
    appointment_reminders_enabled boolean DEFAULT true NOT NULL,
    share_anonymous_telemetry boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE identity_schema.user_preferences OWNER TO identity_user;

--
-- Name: users; Type: TABLE; Schema: identity_schema; Owner: identity_user
--

CREATE TABLE identity_schema.users (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    email character varying(255) NOT NULL,
    password_hash character varying(255) NOT NULL,
    role character varying(50) DEFAULT 'DENTIST'::character varying NOT NULL,
    status character varying(50) DEFAULT 'PENDING_SETUP'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    failed_login_attempts integer DEFAULT 0,
    locked_until timestamp with time zone,
    token_version integer DEFAULT 1 NOT NULL
);


ALTER TABLE identity_schema.users OWNER TO identity_user;

--
-- Name: alembic_version; Type: TABLE; Schema: professional_schema; Owner: prof_user
--

CREATE TABLE professional_schema.alembic_version (
    version_num character varying(32) NOT NULL
);


ALTER TABLE professional_schema.alembic_version OWNER TO prof_user;

--
-- Name: credential_documents; Type: TABLE; Schema: professional_schema; Owner: prof_user
--

CREATE TABLE professional_schema.credential_documents (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    professional_id uuid NOT NULL,
    original_filename character varying(255) NOT NULL,
    mime_type character varying(100) NOT NULL,
    file_size_bytes bigint NOT NULL,
    storage_key character varying(500) NOT NULL,
    sha256_checksum character varying(64) NOT NULL,
    uploaded_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE professional_schema.credential_documents OWNER TO prof_user;

--
-- Name: professionals; Type: TABLE; Schema: professional_schema; Owner: prof_user
--

CREATE TABLE professional_schema.professionals (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    first_name character varying(100) NOT NULL,
    last_name character varying(100) NOT NULL,
    cop_number character varying(30) NOT NULL,
    phone character varying(25),
    status character varying(50) DEFAULT 'REGISTERED'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    consent_version character varying(20) DEFAULT '1.0'::character varying,
    consent_accepted_at timestamp with time zone,
    specialty character varying(100) DEFAULT 'Odontología General'::character varying NOT NULL,
    bio character varying(500),
    secondary_phone character varying(25),
    email_visible boolean DEFAULT true NOT NULL,
    phone_visible boolean DEFAULT true NOT NULL,
    profile_photo_url character varying(500)
);


ALTER TABLE professional_schema.professionals OWNER TO prof_user;

--
-- Name: alembic_version; Type: TABLE; Schema: saga_schema; Owner: gateway_user
--

CREATE TABLE saga_schema.alembic_version (
    version_num character varying(32) NOT NULL
);


ALTER TABLE saga_schema.alembic_version OWNER TO gateway_user;

--
-- Name: registration_sagas; Type: TABLE; Schema: saga_schema; Owner: gateway_user
--

CREATE TABLE saga_schema.registration_sagas (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    idempotency_key character varying(64) NOT NULL,
    request_fingerprint_sha256 character varying(64) NOT NULL,
    status character varying(50) NOT NULL,
    current_step character varying(50) NOT NULL,
    user_id uuid,
    professional_id uuid,
    clinic_id uuid,
    subscription_id uuid,
    sanitized_request_payload jsonb NOT NULL,
    response_metadata jsonb,
    error_detail text,
    retry_count integer DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE saga_schema.registration_sagas OWNER TO gateway_user;

--
-- Name: alembic_version; Type: TABLE; Schema: subscription_schema; Owner: subs_user
--

CREATE TABLE subscription_schema.alembic_version (
    version_num character varying(32) NOT NULL
);


ALTER TABLE subscription_schema.alembic_version OWNER TO subs_user;

--
-- Name: plans; Type: TABLE; Schema: subscription_schema; Owner: subs_user
--

CREATE TABLE subscription_schema.plans (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    code character varying(50) NOT NULL,
    name character varying(100) NOT NULL,
    trial_duration_value integer DEFAULT 6 NOT NULL,
    trial_duration_unit character varying(10) DEFAULT 'MONTHS'::character varying NOT NULL,
    price_cents integer DEFAULT 0 NOT NULL,
    currency character varying(10) DEFAULT 'PEN'::character varying NOT NULL,
    features jsonb DEFAULT '{}'::jsonb NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE subscription_schema.plans OWNER TO subs_user;

--
-- Name: subscription_invoices; Type: TABLE; Schema: subscription_schema; Owner: subs_user
--

CREATE TABLE subscription_schema.subscription_invoices (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    payment_id uuid NOT NULL,
    user_id uuid NOT NULL,
    invoice_number character varying(50) NOT NULL,
    customer_name character varying(200) NOT NULL,
    customer_ruc_dni character varying(20) NOT NULL,
    subtotal_cents integer NOT NULL,
    igv_cents integer NOT NULL,
    total_cents integer NOT NULL,
    currency character varying(10) DEFAULT 'PEN'::character varying NOT NULL,
    status character varying(30) DEFAULT 'EMITTED'::character varying NOT NULL,
    download_url character varying(500),
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE subscription_schema.subscription_invoices OWNER TO subs_user;

--
-- Name: subscription_payments; Type: TABLE; Schema: subscription_schema; Owner: subs_user
--

CREATE TABLE subscription_schema.subscription_payments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    subscription_id uuid NOT NULL,
    user_id uuid NOT NULL,
    plan_id uuid NOT NULL,
    amount_cents integer NOT NULL,
    currency character varying(10) DEFAULT 'PEN'::character varying NOT NULL,
    payment_method character varying(50) DEFAULT 'TARJETA'::character varying NOT NULL,
    card_last_four character varying(4),
    status character varying(30) DEFAULT 'PAID'::character varying NOT NULL,
    transaction_code character varying(100) NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE subscription_schema.subscription_payments OWNER TO subs_user;

--
-- Name: subscriptions; Type: TABLE; Schema: subscription_schema; Owner: subs_user
--

CREATE TABLE subscription_schema.subscriptions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    plan_id uuid NOT NULL,
    status character varying(50) DEFAULT 'TRIAL'::character varying NOT NULL,
    start_date timestamp with time zone NOT NULL,
    end_date timestamp with time zone NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE subscription_schema.subscriptions OWNER TO subs_user;

--
-- Name: alembic_version alembic_version_pkc; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.alembic_version
    ADD CONSTRAINT alembic_version_pkc PRIMARY KEY (version_num);


--
-- Name: appointments appointments_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.appointments
    ADD CONSTRAINT appointments_pkey PRIMARY KEY (id);


--
-- Name: budget_items budget_items_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.budget_items
    ADD CONSTRAINT budget_items_pkey PRIMARY KEY (id);


--
-- Name: chat_messages chat_messages_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.chat_messages
    ADD CONSTRAINT chat_messages_pkey PRIMARY KEY (id);


--
-- Name: chat_threads chat_threads_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.chat_threads
    ADD CONSTRAINT chat_threads_pkey PRIMARY KEY (id);


--
-- Name: clinic_invitations clinic_invitations_code_key; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.clinic_invitations
    ADD CONSTRAINT clinic_invitations_code_key UNIQUE (code);


--
-- Name: clinic_invitations clinic_invitations_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.clinic_invitations
    ADD CONSTRAINT clinic_invitations_pkey PRIMARY KEY (id);


--
-- Name: clinic_procedures clinic_procedures_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.clinic_procedures
    ADD CONSTRAINT clinic_procedures_pkey PRIMARY KEY (id);


--
-- Name: clinical_events clinical_events_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.clinical_events
    ADD CONSTRAINT clinical_events_pkey PRIMARY KEY (id);


--
-- Name: clinical_orders clinical_orders_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.clinical_orders
    ADD CONSTRAINT clinical_orders_pkey PRIMARY KEY (id);


--
-- Name: clinics clinics_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.clinics
    ADD CONSTRAINT clinics_pkey PRIMARY KEY (id);


--
-- Name: patient_medical_records patient_medical_records_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.patient_medical_records
    ADD CONSTRAINT patient_medical_records_pkey PRIMARY KEY (id);


--
-- Name: patient_radiographs patient_radiographs_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.patient_radiographs
    ADD CONSTRAINT patient_radiographs_pkey PRIMARY KEY (id);


--
-- Name: patient_treatments patient_treatments_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.patient_treatments
    ADD CONSTRAINT patient_treatments_pkey PRIMARY KEY (id);


--
-- Name: payment_transactions payment_transactions_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.payment_transactions
    ADD CONSTRAINT payment_transactions_pkey PRIMARY KEY (id);


--
-- Name: schedules schedules_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.schedules
    ADD CONSTRAINT schedules_pkey PRIMARY KEY (id);


--
-- Name: special_schedules special_schedules_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.special_schedules
    ADD CONSTRAINT special_schedules_pkey PRIMARY KEY (id);


--
-- Name: tooth_states tooth_states_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.tooth_states
    ADD CONSTRAINT tooth_states_pkey PRIMARY KEY (id);


--
-- Name: treatment_budgets treatment_budgets_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.treatment_budgets
    ADD CONSTRAINT treatment_budgets_pkey PRIMARY KEY (id);


--
-- Name: schedules uq_clinic_day_interval; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.schedules
    ADD CONSTRAINT uq_clinic_day_interval UNIQUE (clinic_id, day_of_week, interval_index);


--
-- Name: chat_threads uq_clinic_patient_chat_thread; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.chat_threads
    ADD CONSTRAINT uq_clinic_patient_chat_thread UNIQUE (clinic_id, patient_id);


--
-- Name: special_schedules uq_clinic_special_date; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.special_schedules
    ADD CONSTRAINT uq_clinic_special_date UNIQUE (clinic_id, specific_date);


--
-- Name: tooth_states uq_patient_tooth_number; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.tooth_states
    ADD CONSTRAINT uq_patient_tooth_number UNIQUE (patient_id, tooth_number);


--
-- Name: user_notifications user_notifications_pkey; Type: CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.user_notifications
    ADD CONSTRAINT user_notifications_pkey PRIMARY KEY (id);


--
-- Name: alembic_version alembic_version_pkc; Type: CONSTRAINT; Schema: identity_schema; Owner: identity_user
--

ALTER TABLE ONLY identity_schema.alembic_version
    ADD CONSTRAINT alembic_version_pkc PRIMARY KEY (version_num);


--
-- Name: password_reset_otps password_reset_otps_pkey; Type: CONSTRAINT; Schema: identity_schema; Owner: identity_user
--

ALTER TABLE ONLY identity_schema.password_reset_otps
    ADD CONSTRAINT password_reset_otps_pkey PRIMARY KEY (id);


--
-- Name: patient_profiles patient_profiles_pkey; Type: CONSTRAINT; Schema: identity_schema; Owner: identity_user
--

ALTER TABLE ONLY identity_schema.patient_profiles
    ADD CONSTRAINT patient_profiles_pkey PRIMARY KEY (id);


--
-- Name: patient_profiles patient_profiles_user_id_key; Type: CONSTRAINT; Schema: identity_schema; Owner: identity_user
--

ALTER TABLE ONLY identity_schema.patient_profiles
    ADD CONSTRAINT patient_profiles_user_id_key UNIQUE (user_id);


--
-- Name: refresh_tokens refresh_tokens_pkey; Type: CONSTRAINT; Schema: identity_schema; Owner: identity_user
--

ALTER TABLE ONLY identity_schema.refresh_tokens
    ADD CONSTRAINT refresh_tokens_pkey PRIMARY KEY (id);


--
-- Name: refresh_tokens refresh_tokens_token_hash_key; Type: CONSTRAINT; Schema: identity_schema; Owner: identity_user
--

ALTER TABLE ONLY identity_schema.refresh_tokens
    ADD CONSTRAINT refresh_tokens_token_hash_key UNIQUE (token_hash);


--
-- Name: user_preferences user_preferences_pkey; Type: CONSTRAINT; Schema: identity_schema; Owner: identity_user
--

ALTER TABLE ONLY identity_schema.user_preferences
    ADD CONSTRAINT user_preferences_pkey PRIMARY KEY (id);


--
-- Name: user_preferences user_preferences_user_id_key; Type: CONSTRAINT; Schema: identity_schema; Owner: identity_user
--

ALTER TABLE ONLY identity_schema.user_preferences
    ADD CONSTRAINT user_preferences_user_id_key UNIQUE (user_id);


--
-- Name: users users_email_key; Type: CONSTRAINT; Schema: identity_schema; Owner: identity_user
--

ALTER TABLE ONLY identity_schema.users
    ADD CONSTRAINT users_email_key UNIQUE (email);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: identity_schema; Owner: identity_user
--

ALTER TABLE ONLY identity_schema.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: alembic_version alembic_version_pkc; Type: CONSTRAINT; Schema: professional_schema; Owner: prof_user
--

ALTER TABLE ONLY professional_schema.alembic_version
    ADD CONSTRAINT alembic_version_pkc PRIMARY KEY (version_num);


--
-- Name: credential_documents credential_documents_pkey; Type: CONSTRAINT; Schema: professional_schema; Owner: prof_user
--

ALTER TABLE ONLY professional_schema.credential_documents
    ADD CONSTRAINT credential_documents_pkey PRIMARY KEY (id);


--
-- Name: credential_documents credential_documents_storage_key_key; Type: CONSTRAINT; Schema: professional_schema; Owner: prof_user
--

ALTER TABLE ONLY professional_schema.credential_documents
    ADD CONSTRAINT credential_documents_storage_key_key UNIQUE (storage_key);


--
-- Name: professionals professionals_cop_number_key; Type: CONSTRAINT; Schema: professional_schema; Owner: prof_user
--

ALTER TABLE ONLY professional_schema.professionals
    ADD CONSTRAINT professionals_cop_number_key UNIQUE (cop_number);


--
-- Name: professionals professionals_pkey; Type: CONSTRAINT; Schema: professional_schema; Owner: prof_user
--

ALTER TABLE ONLY professional_schema.professionals
    ADD CONSTRAINT professionals_pkey PRIMARY KEY (id);


--
-- Name: professionals professionals_user_id_key; Type: CONSTRAINT; Schema: professional_schema; Owner: prof_user
--

ALTER TABLE ONLY professional_schema.professionals
    ADD CONSTRAINT professionals_user_id_key UNIQUE (user_id);


--
-- Name: alembic_version alembic_version_pkc; Type: CONSTRAINT; Schema: saga_schema; Owner: gateway_user
--

ALTER TABLE ONLY saga_schema.alembic_version
    ADD CONSTRAINT alembic_version_pkc PRIMARY KEY (version_num);


--
-- Name: registration_sagas registration_sagas_idempotency_key_key; Type: CONSTRAINT; Schema: saga_schema; Owner: gateway_user
--

ALTER TABLE ONLY saga_schema.registration_sagas
    ADD CONSTRAINT registration_sagas_idempotency_key_key UNIQUE (idempotency_key);


--
-- Name: registration_sagas registration_sagas_pkey; Type: CONSTRAINT; Schema: saga_schema; Owner: gateway_user
--

ALTER TABLE ONLY saga_schema.registration_sagas
    ADD CONSTRAINT registration_sagas_pkey PRIMARY KEY (id);


--
-- Name: alembic_version alembic_version_pkc; Type: CONSTRAINT; Schema: subscription_schema; Owner: subs_user
--

ALTER TABLE ONLY subscription_schema.alembic_version
    ADD CONSTRAINT alembic_version_pkc PRIMARY KEY (version_num);


--
-- Name: plans plans_code_key; Type: CONSTRAINT; Schema: subscription_schema; Owner: subs_user
--

ALTER TABLE ONLY subscription_schema.plans
    ADD CONSTRAINT plans_code_key UNIQUE (code);


--
-- Name: plans plans_pkey; Type: CONSTRAINT; Schema: subscription_schema; Owner: subs_user
--

ALTER TABLE ONLY subscription_schema.plans
    ADD CONSTRAINT plans_pkey PRIMARY KEY (id);


--
-- Name: subscription_invoices subscription_invoices_invoice_number_key; Type: CONSTRAINT; Schema: subscription_schema; Owner: subs_user
--

ALTER TABLE ONLY subscription_schema.subscription_invoices
    ADD CONSTRAINT subscription_invoices_invoice_number_key UNIQUE (invoice_number);


--
-- Name: subscription_invoices subscription_invoices_pkey; Type: CONSTRAINT; Schema: subscription_schema; Owner: subs_user
--

ALTER TABLE ONLY subscription_schema.subscription_invoices
    ADD CONSTRAINT subscription_invoices_pkey PRIMARY KEY (id);


--
-- Name: subscription_payments subscription_payments_pkey; Type: CONSTRAINT; Schema: subscription_schema; Owner: subs_user
--

ALTER TABLE ONLY subscription_schema.subscription_payments
    ADD CONSTRAINT subscription_payments_pkey PRIMARY KEY (id);


--
-- Name: subscription_payments subscription_payments_transaction_code_key; Type: CONSTRAINT; Schema: subscription_schema; Owner: subs_user
--

ALTER TABLE ONLY subscription_schema.subscription_payments
    ADD CONSTRAINT subscription_payments_transaction_code_key UNIQUE (transaction_code);


--
-- Name: subscriptions subscriptions_pkey; Type: CONSTRAINT; Schema: subscription_schema; Owner: subs_user
--

ALTER TABLE ONLY subscription_schema.subscriptions
    ADD CONSTRAINT subscriptions_pkey PRIMARY KEY (id);


--
-- Name: subscriptions subscriptions_user_id_key; Type: CONSTRAINT; Schema: subscription_schema; Owner: subs_user
--

ALTER TABLE ONLY subscription_schema.subscriptions
    ADD CONSTRAINT subscriptions_user_id_key UNIQUE (user_id);


--
-- Name: idx_clinic_invitations_clinic_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX idx_clinic_invitations_clinic_id ON clinic_schema.clinic_invitations USING btree (clinic_id);


--
-- Name: idx_clinic_invitations_code; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX idx_clinic_invitations_code ON clinic_schema.clinic_invitations USING btree (code);


--
-- Name: idx_clinic_invitations_status; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX idx_clinic_invitations_status ON clinic_schema.clinic_invitations USING btree (status);


--
-- Name: idx_clinics_professional; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX idx_clinics_professional ON clinic_schema.clinics USING btree (professional_id);


--
-- Name: ix_clinic_schema_appointments_appointment_date; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_appointments_appointment_date ON clinic_schema.appointments USING btree (appointment_date);


--
-- Name: ix_clinic_schema_appointments_clinic_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_appointments_clinic_id ON clinic_schema.appointments USING btree (clinic_id);


--
-- Name: ix_clinic_schema_appointments_dentist_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_appointments_dentist_id ON clinic_schema.appointments USING btree (dentist_id);


--
-- Name: ix_clinic_schema_appointments_patient_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_appointments_patient_id ON clinic_schema.appointments USING btree (patient_id);


--
-- Name: ix_clinic_schema_budget_items_budget_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_budget_items_budget_id ON clinic_schema.budget_items USING btree (budget_id);


--
-- Name: ix_clinic_schema_chat_messages_created_at; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_chat_messages_created_at ON clinic_schema.chat_messages USING btree (created_at);


--
-- Name: ix_clinic_schema_chat_messages_thread_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_chat_messages_thread_id ON clinic_schema.chat_messages USING btree (thread_id);


--
-- Name: ix_clinic_schema_chat_threads_clinic_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_chat_threads_clinic_id ON clinic_schema.chat_threads USING btree (clinic_id);


--
-- Name: ix_clinic_schema_chat_threads_dentist_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_chat_threads_dentist_id ON clinic_schema.chat_threads USING btree (dentist_id);


--
-- Name: ix_clinic_schema_chat_threads_patient_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_chat_threads_patient_id ON clinic_schema.chat_threads USING btree (patient_id);


--
-- Name: ix_clinic_schema_clinic_procedures_clinic_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_clinic_procedures_clinic_id ON clinic_schema.clinic_procedures USING btree (clinic_id);


--
-- Name: ix_clinic_schema_clinical_events_clinic_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_clinical_events_clinic_id ON clinic_schema.clinical_events USING btree (clinic_id);


--
-- Name: ix_clinic_schema_clinical_events_patient_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_clinical_events_patient_id ON clinic_schema.clinical_events USING btree (patient_id);


--
-- Name: ix_clinic_schema_clinical_orders_clinic_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_clinical_orders_clinic_id ON clinic_schema.clinical_orders USING btree (clinic_id);


--
-- Name: ix_clinic_schema_clinical_orders_dentist_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_clinical_orders_dentist_id ON clinic_schema.clinical_orders USING btree (dentist_id);


--
-- Name: ix_clinic_schema_clinical_orders_patient_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_clinical_orders_patient_id ON clinic_schema.clinical_orders USING btree (patient_id);


--
-- Name: ix_clinic_schema_patient_medical_records_clinic_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_patient_medical_records_clinic_id ON clinic_schema.patient_medical_records USING btree (clinic_id);


--
-- Name: ix_clinic_schema_patient_medical_records_patient_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE UNIQUE INDEX ix_clinic_schema_patient_medical_records_patient_id ON clinic_schema.patient_medical_records USING btree (patient_id);


--
-- Name: ix_clinic_schema_patient_radiographs_anonymized_filename; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE UNIQUE INDEX ix_clinic_schema_patient_radiographs_anonymized_filename ON clinic_schema.patient_radiographs USING btree (anonymized_filename);


--
-- Name: ix_clinic_schema_patient_radiographs_clinic_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_patient_radiographs_clinic_id ON clinic_schema.patient_radiographs USING btree (clinic_id);


--
-- Name: ix_clinic_schema_patient_radiographs_patient_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_patient_radiographs_patient_id ON clinic_schema.patient_radiographs USING btree (patient_id);


--
-- Name: ix_clinic_schema_patient_treatments_clinic_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_patient_treatments_clinic_id ON clinic_schema.patient_treatments USING btree (clinic_id);


--
-- Name: ix_clinic_schema_patient_treatments_patient_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_patient_treatments_patient_id ON clinic_schema.patient_treatments USING btree (patient_id);


--
-- Name: ix_clinic_schema_payment_transactions_budget_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_payment_transactions_budget_id ON clinic_schema.payment_transactions USING btree (budget_id);


--
-- Name: ix_clinic_schema_payment_transactions_clinic_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_payment_transactions_clinic_id ON clinic_schema.payment_transactions USING btree (clinic_id);


--
-- Name: ix_clinic_schema_payment_transactions_created_at; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_payment_transactions_created_at ON clinic_schema.payment_transactions USING btree (created_at);


--
-- Name: ix_clinic_schema_payment_transactions_order_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_payment_transactions_order_id ON clinic_schema.payment_transactions USING btree (order_id);


--
-- Name: ix_clinic_schema_payment_transactions_patient_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_payment_transactions_patient_id ON clinic_schema.payment_transactions USING btree (patient_id);


--
-- Name: ix_clinic_schema_payment_transactions_payment_date; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_payment_transactions_payment_date ON clinic_schema.payment_transactions USING btree (payment_date);


--
-- Name: ix_clinic_schema_payment_transactions_payment_method; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_payment_transactions_payment_method ON clinic_schema.payment_transactions USING btree (payment_method);


--
-- Name: ix_clinic_schema_payment_transactions_receipt_number; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE UNIQUE INDEX ix_clinic_schema_payment_transactions_receipt_number ON clinic_schema.payment_transactions USING btree (receipt_number);


--
-- Name: ix_clinic_schema_tooth_states_clinic_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_tooth_states_clinic_id ON clinic_schema.tooth_states USING btree (clinic_id);


--
-- Name: ix_clinic_schema_tooth_states_patient_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_tooth_states_patient_id ON clinic_schema.tooth_states USING btree (patient_id);


--
-- Name: ix_clinic_schema_treatment_budgets_clinic_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_treatment_budgets_clinic_id ON clinic_schema.treatment_budgets USING btree (clinic_id);


--
-- Name: ix_clinic_schema_treatment_budgets_patient_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_treatment_budgets_patient_id ON clinic_schema.treatment_budgets USING btree (patient_id);


--
-- Name: ix_clinic_schema_user_notifications_clinic_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_user_notifications_clinic_id ON clinic_schema.user_notifications USING btree (clinic_id);


--
-- Name: ix_clinic_schema_user_notifications_created_at; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_user_notifications_created_at ON clinic_schema.user_notifications USING btree (created_at);


--
-- Name: ix_clinic_schema_user_notifications_is_read; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_user_notifications_is_read ON clinic_schema.user_notifications USING btree (is_read);


--
-- Name: ix_clinic_schema_user_notifications_recipient_user_id; Type: INDEX; Schema: clinic_schema; Owner: clinic_user
--

CREATE INDEX ix_clinic_schema_user_notifications_recipient_user_id ON clinic_schema.user_notifications USING btree (recipient_user_id);


--
-- Name: idx_password_reset_otps_email; Type: INDEX; Schema: identity_schema; Owner: identity_user
--

CREATE INDEX idx_password_reset_otps_email ON identity_schema.password_reset_otps USING btree (email);


--
-- Name: idx_password_reset_otps_reset_token; Type: INDEX; Schema: identity_schema; Owner: identity_user
--

CREATE INDEX idx_password_reset_otps_reset_token ON identity_schema.password_reset_otps USING btree (reset_token);


--
-- Name: idx_password_reset_otps_user_id; Type: INDEX; Schema: identity_schema; Owner: identity_user
--

CREATE INDEX idx_password_reset_otps_user_id ON identity_schema.password_reset_otps USING btree (user_id);


--
-- Name: idx_refresh_tokens_user; Type: INDEX; Schema: identity_schema; Owner: identity_user
--

CREATE INDEX idx_refresh_tokens_user ON identity_schema.refresh_tokens USING btree (user_id);


--
-- Name: idx_user_preferences_user; Type: INDEX; Schema: identity_schema; Owner: identity_user
--

CREATE INDEX idx_user_preferences_user ON identity_schema.user_preferences USING btree (user_id);


--
-- Name: idx_users_email; Type: INDEX; Schema: identity_schema; Owner: identity_user
--

CREATE UNIQUE INDEX idx_users_email ON identity_schema.users USING btree (email);


--
-- Name: idx_credential_docs_prof; Type: INDEX; Schema: professional_schema; Owner: prof_user
--

CREATE INDEX idx_credential_docs_prof ON professional_schema.credential_documents USING btree (professional_id);


--
-- Name: idx_professionals_cop; Type: INDEX; Schema: professional_schema; Owner: prof_user
--

CREATE INDEX idx_professionals_cop ON professional_schema.professionals USING btree (cop_number);


--
-- Name: idx_sagas_idempotency_key; Type: INDEX; Schema: saga_schema; Owner: gateway_user
--

CREATE INDEX idx_sagas_idempotency_key ON saga_schema.registration_sagas USING btree (idempotency_key);


--
-- Name: idx_sagas_status; Type: INDEX; Schema: saga_schema; Owner: gateway_user
--

CREATE INDEX idx_sagas_status ON saga_schema.registration_sagas USING btree (status);


--
-- Name: idx_subscription_invoices_user; Type: INDEX; Schema: subscription_schema; Owner: subs_user
--

CREATE INDEX idx_subscription_invoices_user ON subscription_schema.subscription_invoices USING btree (user_id);


--
-- Name: idx_subscription_payments_user; Type: INDEX; Schema: subscription_schema; Owner: subs_user
--

CREATE INDEX idx_subscription_payments_user ON subscription_schema.subscription_payments USING btree (user_id);


--
-- Name: idx_subscriptions_user; Type: INDEX; Schema: subscription_schema; Owner: subs_user
--

CREATE INDEX idx_subscriptions_user ON subscription_schema.subscriptions USING btree (user_id);


--
-- Name: appointments appointments_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.appointments
    ADD CONSTRAINT appointments_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: budget_items budget_items_budget_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.budget_items
    ADD CONSTRAINT budget_items_budget_id_fkey FOREIGN KEY (budget_id) REFERENCES clinic_schema.treatment_budgets(id) ON DELETE CASCADE;


--
-- Name: budget_items budget_items_treatment_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.budget_items
    ADD CONSTRAINT budget_items_treatment_id_fkey FOREIGN KEY (treatment_id) REFERENCES clinic_schema.patient_treatments(id) ON DELETE SET NULL;


--
-- Name: chat_messages chat_messages_thread_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.chat_messages
    ADD CONSTRAINT chat_messages_thread_id_fkey FOREIGN KEY (thread_id) REFERENCES clinic_schema.chat_threads(id) ON DELETE CASCADE;


--
-- Name: chat_threads chat_threads_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.chat_threads
    ADD CONSTRAINT chat_threads_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: clinic_invitations clinic_invitations_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.clinic_invitations
    ADD CONSTRAINT clinic_invitations_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: clinic_procedures clinic_procedures_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.clinic_procedures
    ADD CONSTRAINT clinic_procedures_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: clinical_events clinical_events_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.clinical_events
    ADD CONSTRAINT clinical_events_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: clinical_orders clinical_orders_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.clinical_orders
    ADD CONSTRAINT clinical_orders_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: clinical_orders clinical_orders_thread_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.clinical_orders
    ADD CONSTRAINT clinical_orders_thread_id_fkey FOREIGN KEY (thread_id) REFERENCES clinic_schema.chat_threads(id) ON DELETE SET NULL;


--
-- Name: patient_medical_records patient_medical_records_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.patient_medical_records
    ADD CONSTRAINT patient_medical_records_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: patient_radiographs patient_radiographs_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.patient_radiographs
    ADD CONSTRAINT patient_radiographs_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: patient_treatments patient_treatments_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.patient_treatments
    ADD CONSTRAINT patient_treatments_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: patient_treatments patient_treatments_procedure_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.patient_treatments
    ADD CONSTRAINT patient_treatments_procedure_id_fkey FOREIGN KEY (procedure_id) REFERENCES clinic_schema.clinic_procedures(id) ON DELETE SET NULL;


--
-- Name: payment_transactions payment_transactions_budget_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.payment_transactions
    ADD CONSTRAINT payment_transactions_budget_id_fkey FOREIGN KEY (budget_id) REFERENCES clinic_schema.treatment_budgets(id) ON DELETE SET NULL;


--
-- Name: payment_transactions payment_transactions_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.payment_transactions
    ADD CONSTRAINT payment_transactions_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: payment_transactions payment_transactions_order_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.payment_transactions
    ADD CONSTRAINT payment_transactions_order_id_fkey FOREIGN KEY (order_id) REFERENCES clinic_schema.clinical_orders(id) ON DELETE SET NULL;


--
-- Name: schedules schedules_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.schedules
    ADD CONSTRAINT schedules_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: special_schedules special_schedules_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.special_schedules
    ADD CONSTRAINT special_schedules_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: tooth_states tooth_states_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.tooth_states
    ADD CONSTRAINT tooth_states_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: treatment_budgets treatment_budgets_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.treatment_budgets
    ADD CONSTRAINT treatment_budgets_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: user_notifications user_notifications_clinic_id_fkey; Type: FK CONSTRAINT; Schema: clinic_schema; Owner: clinic_user
--

ALTER TABLE ONLY clinic_schema.user_notifications
    ADD CONSTRAINT user_notifications_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE;


--
-- Name: password_reset_otps password_reset_otps_user_id_fkey; Type: FK CONSTRAINT; Schema: identity_schema; Owner: identity_user
--

ALTER TABLE ONLY identity_schema.password_reset_otps
    ADD CONSTRAINT password_reset_otps_user_id_fkey FOREIGN KEY (user_id) REFERENCES identity_schema.users(id) ON DELETE CASCADE;


--
-- Name: patient_profiles patient_profiles_user_id_fkey; Type: FK CONSTRAINT; Schema: identity_schema; Owner: identity_user
--

ALTER TABLE ONLY identity_schema.patient_profiles
    ADD CONSTRAINT patient_profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES identity_schema.users(id) ON DELETE CASCADE;


--
-- Name: refresh_tokens refresh_tokens_user_id_fkey; Type: FK CONSTRAINT; Schema: identity_schema; Owner: identity_user
--

ALTER TABLE ONLY identity_schema.refresh_tokens
    ADD CONSTRAINT refresh_tokens_user_id_fkey FOREIGN KEY (user_id) REFERENCES identity_schema.users(id) ON DELETE CASCADE;


--
-- Name: user_preferences user_preferences_user_id_fkey; Type: FK CONSTRAINT; Schema: identity_schema; Owner: identity_user
--

ALTER TABLE ONLY identity_schema.user_preferences
    ADD CONSTRAINT user_preferences_user_id_fkey FOREIGN KEY (user_id) REFERENCES identity_schema.users(id) ON DELETE CASCADE;


--
-- Name: credential_documents credential_documents_professional_id_fkey; Type: FK CONSTRAINT; Schema: professional_schema; Owner: prof_user
--

ALTER TABLE ONLY professional_schema.credential_documents
    ADD CONSTRAINT credential_documents_professional_id_fkey FOREIGN KEY (professional_id) REFERENCES professional_schema.professionals(id) ON DELETE CASCADE;


--
-- Name: subscription_invoices subscription_invoices_payment_id_fkey; Type: FK CONSTRAINT; Schema: subscription_schema; Owner: subs_user
--

ALTER TABLE ONLY subscription_schema.subscription_invoices
    ADD CONSTRAINT subscription_invoices_payment_id_fkey FOREIGN KEY (payment_id) REFERENCES subscription_schema.subscription_payments(id) ON DELETE CASCADE;


--
-- Name: subscription_payments subscription_payments_plan_id_fkey; Type: FK CONSTRAINT; Schema: subscription_schema; Owner: subs_user
--

ALTER TABLE ONLY subscription_schema.subscription_payments
    ADD CONSTRAINT subscription_payments_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES subscription_schema.plans(id);


--
-- Name: subscription_payments subscription_payments_subscription_id_fkey; Type: FK CONSTRAINT; Schema: subscription_schema; Owner: subs_user
--

ALTER TABLE ONLY subscription_schema.subscription_payments
    ADD CONSTRAINT subscription_payments_subscription_id_fkey FOREIGN KEY (subscription_id) REFERENCES subscription_schema.subscriptions(id) ON DELETE CASCADE;


--
-- Name: subscriptions subscriptions_plan_id_fkey; Type: FK CONSTRAINT; Schema: subscription_schema; Owner: subs_user
--

ALTER TABLE ONLY subscription_schema.subscriptions
    ADD CONSTRAINT subscriptions_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES subscription_schema.plans(id);


--
-- Name: SCHEMA clinic_schema; Type: ACL; Schema: -; Owner: dentiscan_test_admin
--

GRANT ALL ON SCHEMA clinic_schema TO clinic_user;


--
-- Name: SCHEMA identity_schema; Type: ACL; Schema: -; Owner: dentiscan_test_admin
--

GRANT ALL ON SCHEMA identity_schema TO identity_user;


--
-- Name: SCHEMA professional_schema; Type: ACL; Schema: -; Owner: dentiscan_test_admin
--

GRANT ALL ON SCHEMA professional_schema TO prof_user;


--
-- Name: SCHEMA public; Type: ACL; Schema: -; Owner: pg_database_owner
--

REVOKE USAGE ON SCHEMA public FROM PUBLIC;


--
-- Name: SCHEMA saga_schema; Type: ACL; Schema: -; Owner: dentiscan_test_admin
--

GRANT ALL ON SCHEMA saga_schema TO gateway_user;


--
-- Name: SCHEMA subscription_schema; Type: ACL; Schema: -; Owner: dentiscan_test_admin
--

GRANT ALL ON SCHEMA subscription_schema TO subs_user;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: clinic_schema; Owner: clinic_user
--

ALTER DEFAULT PRIVILEGES FOR ROLE clinic_user IN SCHEMA clinic_schema GRANT ALL ON SEQUENCES TO clinic_user;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: clinic_schema; Owner: clinic_user
--

ALTER DEFAULT PRIVILEGES FOR ROLE clinic_user IN SCHEMA clinic_schema GRANT ALL ON TABLES TO clinic_user;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: identity_schema; Owner: identity_user
--

ALTER DEFAULT PRIVILEGES FOR ROLE identity_user IN SCHEMA identity_schema GRANT ALL ON SEQUENCES TO identity_user;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: identity_schema; Owner: identity_user
--

ALTER DEFAULT PRIVILEGES FOR ROLE identity_user IN SCHEMA identity_schema GRANT ALL ON TABLES TO identity_user;


--
-- Cross-schema read-only grants needed by clinic_service (V19)
--

GRANT USAGE ON SCHEMA identity_schema TO clinic_user;
GRANT SELECT ON TABLE identity_schema.patient_profiles TO clinic_user;
GRANT SELECT ON TABLE identity_schema.users TO clinic_user;
ALTER DEFAULT PRIVILEGES FOR ROLE identity_user IN SCHEMA identity_schema GRANT SELECT ON TABLES TO clinic_user;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: professional_schema; Owner: prof_user
--

ALTER DEFAULT PRIVILEGES FOR ROLE prof_user IN SCHEMA professional_schema GRANT ALL ON SEQUENCES TO prof_user;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: professional_schema; Owner: prof_user
--

ALTER DEFAULT PRIVILEGES FOR ROLE prof_user IN SCHEMA professional_schema GRANT ALL ON TABLES TO prof_user;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: saga_schema; Owner: gateway_user
--

ALTER DEFAULT PRIVILEGES FOR ROLE gateway_user IN SCHEMA saga_schema GRANT ALL ON SEQUENCES TO gateway_user;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: saga_schema; Owner: gateway_user
--

ALTER DEFAULT PRIVILEGES FOR ROLE gateway_user IN SCHEMA saga_schema GRANT ALL ON TABLES TO gateway_user;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: subscription_schema; Owner: subs_user
--

ALTER DEFAULT PRIVILEGES FOR ROLE subs_user IN SCHEMA subscription_schema GRANT ALL ON SEQUENCES TO subs_user;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: subscription_schema; Owner: subs_user
--

ALTER DEFAULT PRIVILEGES FOR ROLE subs_user IN SCHEMA subscription_schema GRANT ALL ON TABLES TO subs_user;


--
-- PostgreSQL database dump complete
--

\unrestrict LNsbJkwcvPd8TuN26LKqxgi2xkT3cT4k1N6le89WP22pchk3KdSXXiDCS79Ylf6

