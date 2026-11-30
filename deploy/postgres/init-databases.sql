-- Idempotent initialization of all TripSense PostgreSQL databases on first cluster startup.
SELECT 'CREATE DATABASE tripsense_user'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'tripsense_user')\gexec

SELECT 'CREATE DATABASE tripsense_trip'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'tripsense_trip')\gexec

SELECT 'CREATE DATABASE tripsense_social'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'tripsense_social')\gexec

SELECT 'CREATE DATABASE tripsense_context'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'tripsense_context')\gexec

SELECT 'CREATE DATABASE tripsense_recommendation'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'tripsense_recommendation')\gexec

SELECT 'CREATE DATABASE tripsense_ai'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'tripsense_ai')\gexec

SELECT 'CREATE DATABASE tripsense_ai_v2'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'tripsense_ai_v2')\gexec
