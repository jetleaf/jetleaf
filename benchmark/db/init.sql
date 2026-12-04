-- Benchmark schema. Executed once by the official postgres image on an empty
-- data directory. All rows are deterministic so every framework sees the same
-- data and the same index selectivity.

CREATE TABLE IF NOT EXISTS users (
    id SERIAL PRIMARY KEY,
    name TEXT NOT NULL,
    email TEXT NOT NULL,
    active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS audit_events (
    id SERIAL PRIMARY KEY,
    actor TEXT NOT NULL,
    action TEXT NOT NULL,
    metadata TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_users_email ON users (email);
CREATE INDEX IF NOT EXISTS idx_audit_created_at ON audit_events (created_at);

INSERT INTO users (id, name, email, active)
SELECT
    g,
    'User ' || g,
    'user' || g || '@example.com',
    (g % 10 <> 0)
FROM generate_series(1, 10000) AS g
ON CONFLICT (id) DO NOTHING;

SELECT setval(pg_get_serial_sequence('users', 'id'), 10000, true);
SELECT setval(pg_get_serial_sequence('audit_events', 'id'), 1, false);
