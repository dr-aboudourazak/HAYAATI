-- Base D1 des comptes HAYAATI. À appliquer une fois : wrangler d1 execute hayaati-comptes --remote --file=schema.sql
CREATE TABLE IF NOT EXISTS comptes (
  id       TEXT PRIMARY KEY,
  email    TEXT NOT NULL UNIQUE,
  nom      TEXT NOT NULL,
  mdp      TEXT NOT NULL,          -- pbkdf2-sha256$itérations$sel$empreinte (jamais le mot de passe)
  cree_le  INTEGER NOT NULL        -- secondes Unix
);

CREATE TABLE IF NOT EXISTS sessions (
  jeton_hash TEXT PRIMARY KEY,     -- SHA-256 du jeton : le jeton lui-même n'est jamais stocké
  compte_id  TEXT NOT NULL,
  cree_le    INTEGER NOT NULL,
  expire_le  INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_sessions_compte ON sessions(compte_id);

CREATE TABLE IF NOT EXISTS tentatives (
  cle     TEXT NOT NULL,           -- email:<hash> ou ip:<adresse> ou inscription:<adresse>
  instant INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_tentatives ON tentatives(cle, instant);

CREATE TABLE IF NOT EXISTS reinitialisations (
  compte_id TEXT PRIMARY KEY,      -- un seul code actif par compte
  code_hash TEXT NOT NULL,         -- HMAC du code avec le poivre : le code lui-même n'est jamais stocké
  expire_le INTEGER NOT NULL,
  essais    INTEGER NOT NULL DEFAULT 0
);
