-- Base D1 de HAYAATI (après le passage à Firebase Auth). À appliquer sur une base neuve :
--   npx wrangler d1 execute hayaati-comptes --remote --file=schema.sql
-- Sur la base existante, appliquer plutôt migration_g4.sql (elle supprime les anciennes tables de comptes).
CREATE TABLE IF NOT EXISTS utilisateurs (
  uid          TEXT PRIMARY KEY,     -- identifiant d'utilisateur Firebase (rien d'autre n'identifie la personne ici)
  cree_le      INTEGER NOT NULL,     -- secondes Unix
  derniere_vue INTEGER NOT NULL
);
