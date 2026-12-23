# Supabase example

`main.dart` demonstrates both surfaces of `jetleaf_data_supabase`. It never
opens a connection when the environment is empty: it prints the variables it
understands and exits with status 0.

## Run without credentials

```bash
dart run example/main.dart
```

## PostgREST surface

```bash
export SUPABASE_URL="https://<ref>.supabase.co"
export SUPABASE_KEY="<publishable-or-anon-key>"
# Optional:
export SUPABASE_SCHEMA="public"
export SUPABASE_TABLE="todos"
dart run example/main.dart
```

The example reads up to five rows from `SUPABASE_TABLE` through
`SupabasePostgrestDatabaseClient`. Row Level Security applies to the key you
use; a service key bypasses it.

## Direct Postgres surface

```bash
export SUPABASE_DB_HOST="db.<ref>.supabase.co"   # or <region>.pooler.supabase.com
export SUPABASE_DB_PORT="5432"                   # 6543 for the transaction pooler
export SUPABASE_DB_NAME="postgres"
export SUPABASE_DB_USER="postgres"               # postgres.<ref> for the pooler
export SUPABASE_DB_PASSWORD="<database-password>"
export SUPABASE_DB_SSL="true"
dart run example/main.dart
```

The example leases a connection from `SupabasePostgresConnectionFactory`, runs
`SELECT current_database(), version()`, prints the row and returns the lease.

Both groups may be set at once; the example runs each configured surface in
turn. In an application, configure only one surface through auto-configuration
because JetLeaf Data expects one `ConnectionFactory` pod.
