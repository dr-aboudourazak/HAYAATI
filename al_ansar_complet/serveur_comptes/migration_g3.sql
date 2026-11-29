-- À appliquer une fois sur la base existante : npx wrangler d1 execute hayaati-comptes --remote --file=migration_g3.sql
CREATE TABLE IF NOT EXISTS reinitialisations (
  compte_id TEXT PRIMARY KEY,      -- un seul code actif par compte
  code_hash TEXT NOT NULL,         -- HMAC du code avec le poivre : le code lui-même n'est jamais stocké
  expire_le INTEGER NOT NULL,
  essais    INTEGER NOT NULL DEFAULT 0
);
