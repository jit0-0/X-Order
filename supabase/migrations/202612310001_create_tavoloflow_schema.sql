-- X-Order / TavoloFlow private application schema.
-- The X-Order tables in public are intentionally left untouched.
CREATE SCHEMA IF NOT EXISTS tavoloflow;
REVOKE ALL ON SCHEMA tavoloflow FROM PUBLIC, anon, authenticated;
GRANT USAGE, CREATE ON SCHEMA tavoloflow TO postgres;
GRANT USAGE ON SCHEMA tavoloflow TO service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA tavoloflow
  REVOKE ALL ON TABLES FROM PUBLIC, anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA tavoloflow
  REVOKE ALL ON SEQUENCES FROM PUBLIC, anon, authenticated;
COMMENT ON SCHEMA tavoloflow IS
  'Private X-Order/TavoloFlow application schema; accessed only by the trusted backend.';
