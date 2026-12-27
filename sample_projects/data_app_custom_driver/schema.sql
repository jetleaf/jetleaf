-- SQL init (schema.sql) runs after migrations when jetleaf.data.sql.init is on.
CREATE TABLE IF NOT EXISTS workshop_sql_init (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  phase TEXT NOT NULL
);
