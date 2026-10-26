SELECT jsonb_pretty(sanitized_request_payload) 
FROM saga_schema.registration_sagas 
WHERE id = 'cc29f0ba-d707-4375-916c-18566422b620';
