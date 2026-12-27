-- Applied by the migration subsystem (db/migration) before ddl-auto runs.
CREATE TABLE IF NOT EXISTS workshop_migration_notes (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  note TEXT NOT NULL
);

INSERT INTO workshop_migration_notes (note) VALUES ('created-by-v1');
