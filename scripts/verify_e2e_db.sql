\x on

\echo '=== 1. IDENTITY SCHEMA (USER) ==='
SELECT id, email, role, status, created_at, 
       substring(password_hash from 1 for 15) || '...' as password_hash_sample
FROM identity_schema.users 
WHERE email = 'dr.valentin.e2e@dentiscan.pe';

\echo '=== 2. PROFESSIONAL SCHEMA ==='
SELECT id, user_id, first_name, last_name, cop_number, status, consent_version, consent_accepted_at
FROM professional_schema.professionals
WHERE cop_number = '68124';

\echo '=== 3. CREDENTIAL DOCUMENTS ==='
SELECT id, professional_id, original_filename, mime_type, file_size_bytes, storage_key, sha256_checksum, uploaded_at
FROM professional_schema.credential_documents
WHERE professional_id IN (SELECT id FROM professional_schema.professionals WHERE cop_number = '68124');

\echo '=== 4. CLINIC SCHEMA ==='
SELECT id, professional_id, name, address, latitude, longitude, created_at
FROM clinic_schema.clinics
WHERE professional_id IN (SELECT id FROM professional_schema.professionals WHERE cop_number = '68124');

\echo '=== 5. CLINIC SCHEDULES (SAMPLE) ==='
SELECT id, clinic_id, day_of_week, interval_index, opening_time, closing_time, is_closed
FROM clinic_schema.schedules
WHERE clinic_id IN (
    SELECT id FROM clinic_schema.clinics 
    WHERE professional_id IN (SELECT id FROM professional_schema.professionals WHERE cop_number = '68124')
)
ORDER BY day_of_week, interval_index LIMIT 7;

\echo '=== 6. SUBSCRIPTION SCHEMA ==='
SELECT s.id, s.user_id, p.code as plan_code, p.trial_duration_value, p.trial_duration_unit, s.status, s.start_date, s.end_date, s.created_at
FROM subscription_schema.subscriptions s
JOIN subscription_schema.plans p ON s.plan_id = p.id
WHERE s.user_id IN (SELECT id FROM identity_schema.users WHERE email = 'dr.valentin.e2e@dentiscan.pe');

\echo '=== 7. SAGA SCHEMA ==='
SELECT id, idempotency_key, status, current_step, user_id, professional_id, clinic_id, subscription_id,
       sanitized_request_payload ? 'password' as contains_clear_password,
       sanitized_request_payload ? 'password_hash' as contains_password_hash
FROM saga_schema.registration_sagas
WHERE user_id IN (SELECT id FROM identity_schema.users WHERE email = 'dr.valentin.e2e@dentiscan.pe');
