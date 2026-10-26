SELECT table_schema, table_name, column_name, data_type 
FROM information_schema.columns 
WHERE table_schema IN ('identity_schema', 'professional_schema', 'clinic_schema', 'subscription_schema', 'saga_schema') 
ORDER BY table_schema, table_name, ordinal_position;
