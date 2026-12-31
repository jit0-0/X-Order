# X-Order database deployment on Supabase

## Layout

X-Order's existing tables remain in the `public` schema. TavoloFlow's EF Core tables belong in the private `tavoloflow` schema. Do not run the upstream `supabase.sql`: it assumes a different public schema and can alter policies on X-Order tables.

The connected Supabase project has had the `tavoloflow` schema created. Browser roles `anon` and `authenticated` have no schema usage; `service_role` has usage. The schema is currently empty: EF Core migrations still need to be applied by the backend deployment.

## API server configuration

Set these on the API server only:

```dotenv
Database__Schema=tavoloflow
ConnectionStrings__Default=Host=<SUPABASE_DB_HOST>;Port=5432;Database=postgres;Username=postgres;Password=<DATABASE_PASSWORD>;SSL Mode=Require;Trust Server Certificate=true
```

Use the Supabase dashboard's direct connection details or session pooler if direct IPv6 connectivity is unavailable. Keep the database password in server-side secrets only. Never put it in browser code, frontend environment variables, or Git.

The backend must use Npgsql search path `tavoloflow,public` and store EF history in `tavoloflow.__EFMigrationsHistory`. This does not rename, drop, or migrate existing X-Order public tables.

## Migration sequence

1. Back up the Supabase project.
2. Apply the schema migration in `supabase/migrations`.
3. Configure the backend with `Database__Schema=tavoloflow`.
4. Run TavoloFlow EF migrations against a disposable staging database first, review generated SQL, then apply to Supabase.
5. Verify the EF history and application tables exist in `tavoloflow`.
6. Verify `anon` and `authenticated` still have no schema usage or table grants.

The API backend must enforce restaurant-level authorization. Do not expose the `tavoloflow` schema through the Supabase Data API.

## Authentication status

Supabase Auth is not yet integrated into TavoloFlow's owner/staff API. Its existing username/password cookie login is still active. Do not disable it or onboard production users until JWT validation, membership lookup, tenant mapping, role permissions, and frontend session handling are implemented and tested together.

Guest QR ordering must remain anonymous and continue using the existing join-code/session flow. Customers should not need Supabase accounts to browse a menu or order.
