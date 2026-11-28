INSERT INTO subscription_schema.plans (id, code, name, trial_duration_value, trial_duration_unit, price_cents, currency, features, is_active)
VALUES 
  ('340525bd-b1ee-4049-b36f-93962f304ca9', 'TRIAL', 'Periodo de Prueba Profesional', 6, 'MONTHS', 0, 'PEN', '{}'::jsonb, true),
  ('1a28fdfa-d9f2-46d4-ae81-3605bc7739bc', 'PRO_MONTHLY', 'Plan Profesional Mensual', 1, 'MONTHS', 7900, 'PEN', '{"description": "Ideal para odontólogos independientes y consultorios privados.", "chat_enabled": true, "export_reports": true, "patients_limit": 500, "cloud_storage_gb": 50, "priority_support": true, "radiographs_per_month": 100}'::jsonb, true),
  ('a9dea369-e4a6-4146-a378-80eba36d29d1', 'CLINIC_ANNUAL', 'Plan Clínica Anual', 12, 'MONTHS', 79000, 'PEN', '{"description": "Para clínicas multidisciplinarias con múltiples sillones dentales y ahorro de 2 meses.", "multi_chair": true, "chat_enabled": true, "export_reports": true, "patients_limit": 5000, "custom_branding": true, "cloud_storage_gb": 500, "priority_support": true, "radiographs_per_month": 1000}'::jsonb, true)
ON CONFLICT (code) DO NOTHING;

