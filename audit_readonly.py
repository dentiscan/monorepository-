import subprocess

def query_psql(sql):
    cmd = ['docker', 'exec', 'dentiscan-postgres', 'psql', '-U', 'dentiscan_admin', '-d', 'dentiscan_db', '-c', sql]
    res = subprocess.run(cmd, capture_output=True, text=True, encoding='utf-8')
    return res.stdout

print("=== 1. CONTEO DE USUARIOS CREADOS HOY POR ROL ===")
print(query_psql("""
SELECT role, count(*), min(created_at) as primer_registro, max(created_at) as ultimo_registro
FROM identity_schema.users
WHERE created_at >= '2026-10-28 00:00:00+00'
GROUP BY role;
"""))

print("=== 2. LISTA ENMASCARADA DE USUARIOS CREADOS HOY ===")
print(query_psql("""
SELECT id, role, status, 
       CONCAT(SUBSTRING(email, 1, 6), '***@***.', SPLIT_PART(email, '.', 3)) AS email_enmascarado,
       created_at
FROM identity_schema.users
WHERE created_at >= '2026-10-28 00:00:00+00'
ORDER BY created_at ASC;
"""))

print("=== 3. PERFILES DE PACIENTES CREADOS HOY Y SU VINCULACIÓN ===")
print(query_psql("""
SELECT p.id, p.user_id, 
       CONCAT(SUBSTRING(p.full_name, 1, 3), '***') as nombre_enmascarado,
       p.clinic_id, p.clinic_name, p.created_at
FROM identity_schema.patient_profiles p
WHERE p.created_at >= '2026-10-28 00:00:00+00'
ORDER BY p.created_at ASC;
"""))

print("=== 4. INVITACIONES CREADAS HOY EN CLINIC_INVITATIONS ===")
print(query_psql("""
SELECT type, status, max_uses, used_count, count(*)
FROM clinic_schema.clinic_invitations
WHERE created_at >= '2026-10-28 00:00:00+00'
GROUP BY type, status, max_uses, used_count;
"""))

print("=== 5. DETALLE DE INVITACIONES INDIVIDUALES CREADAS HOY ===")
print(query_psql("""
SELECT id, clinic_id, type, code, max_uses, used_count, status, expires_at, created_at
FROM clinic_schema.clinic_invitations
WHERE created_at >= '2026-10-28 00:00:00+00' AND type = 'INDIVIDUAL'
ORDER BY created_at ASC;
"""))

print("=== 6. VINCULACIONES PACIENTE-CLÍNICA EN PATIENT_MEDICAL_RECORDS HOY ===")
print(query_psql("""
SELECT id, patient_id, clinic_id, priority, treatment_status, payment_status, created_at
FROM clinic_schema.patient_medical_records
WHERE created_at >= '2026-10-28 00:00:00+00'
ORDER BY created_at ASC;
"""))

print("=== 7. DETECCIÓN DE REGISTROS HUÉRFANOS O INCONSISTENTES ===")
print("-- Pacientes en users sin patient_profiles:")
print(query_psql("""
SELECT u.id, u.email, u.created_at
FROM identity_schema.users u
LEFT JOIN identity_schema.patient_profiles p ON u.id = p.user_id
WHERE u.role = 'PATIENT' AND p.id IS NULL AND u.created_at >= '2026-10-28 00:00:00+00';
"""))

print("-- Patient profiles sin usuario correspondiente:")
print(query_psql("""
SELECT p.id, p.user_id, p.created_at
FROM identity_schema.patient_profiles p
LEFT JOIN identity_schema.users u ON p.user_id = u.id
WHERE u.id IS NULL AND p.created_at >= '2026-10-28 00:00:00+00';
"""))

print("-- Pacientes vinculados a clínica pero sin record en clinic_schema:")
print(query_psql("""
SELECT p.id, p.user_id, p.clinic_id, p.clinic_name
FROM identity_schema.patient_profiles p
LEFT JOIN clinic_schema.patient_medical_records pmr ON p.id = pmr.patient_id AND p.clinic_id = pmr.clinic_id
WHERE p.clinic_id IS NOT NULL AND pmr.id IS NULL AND p.created_at >= '2026-10-28 00:00:00+00';
"""))

