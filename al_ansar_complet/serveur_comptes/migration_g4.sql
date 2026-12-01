-- À appliquer une fois sur la base existante :
--   npx wrangler d1 execute hayaati-comptes --remote --file=migration_g4.sql
-- ATTENTION : supprime les anciens comptes (e-mails, empreintes de mots de passe, sessions). Seuls des comptes d'essai existaient.
-- L'identité est désormais entièrement chez Firebase Auth.
DROP TABLE IF EXISTS reinitialisations;
DROP TABLE IF EXISTS sessions;
DROP TABLE IF EXISTS tentatives;
DROP TABLE IF EXISTS comptes;
CREATE TABLE IF NOT EXISTS utilisateurs (
  uid          TEXT PRIMARY KEY,
  cree_le      INTEGER NOT NULL,
  derniere_vue INTEGER NOT NULL
);
