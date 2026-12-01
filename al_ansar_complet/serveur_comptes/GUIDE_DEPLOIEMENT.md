# Serveur de données Hayaati Islam (Cloudflare Worker + base D1)

## Son rôle depuis le passage à Firebase Auth
**L'identité n'est plus gérée ici** : inscription, connexion, mots de passe, mot de passe oublié, vérification de l'e-mail et Google sont faits par
Firebase Auth. Ce serveur ne voit **jamais un mot de passe** et ne garde ni e-mail ni nom : seulement l'identifiant d'utilisateur Firebase (uid).

L'application lui envoie le jeton d'identité que Firebase lui a délivré (en-tête `Authorization: Bearer ...`). Le serveur **vérifie lui-même la signature
cryptographique** du jeton (RS256, clés publiques de Google, mises en cache), l'audience (votre projet), l'émetteur, l'expiration et la date d'émission ;
il refuse l'algorithme « none » et tout jeton d'un autre projet. Il n'accepte jamais une adresse e-mail ou un identifiant « en clair » envoyé par le client.

Routes : `GET /v1/sante`, `GET /v1/moi` (enregistre la personne, rend son uid, l'e-mail du jeton et sa vérification), `DELETE /v1/compte` (supprime ses données ;
exige une connexion de moins de 10 minutes : l'application reconfirme l'identité juste avant).
Plus de poivre, plus de hachage de mots de passe : le plafond de temps de calcul de l'offre gratuite de Workers n'est plus un sujet.

## Mettre à jour le serveur déjà déployé (dans `F:\al_ansar_complet\serveur_comptes`)
1. Remplacer `src\index.js` par celui de l'archive ; ajouter `test_firebase.mjs`, `schema.sql`, `migration_g4.sql` ; supprimer `test.mjs`, `test_reinit.mjs`, `migration_g3.sql`.
2. Dans VOTRE `wrangler.toml` (celui qui contient votre `database_id`) : supprimer les sections `[[send_email]]` et `[vars]` ajoutées par le lot G3 s'il y en a, puis ajouter :

        [vars]
        FIREBASE_PROJECT_ID = "identifiant-de-votre-projet-firebase"

   (l'identifiant du projet : Console Firebase > Paramètres du projet > Général). Les lignes `workers_dev = true` et `preview_urls = false` restent AVANT la première section.
3. Appliquer la migration. **Elle supprime les anciens comptes de test** (e-mails, empreintes de mots de passe, sessions) :

        npx wrangler d1 execute hayaati-comptes --remote --file=migration_g4.sql

4. Retirer le secret devenu inutile, puis déployer :

        npx wrangler secret delete PEPPER
        npx wrangler deploy

5. Vérifier : `Invoke-RestMethod https://hayaati-comptes.aboudourazak.workers.dev/v1/sante` doit afficher `ok = True`.

## Essais
    npm install
    npm test            # 39 essais, sans réseau : vraie base D1 locale (via Wrangler) et fausses clés Google qui signent des jetons au format Firebase

Ce qui est vérifié : jeton valide, expiré, émis dans le futur, mauvaise audience, mauvais émetteur, sans identifiant, signé par une autre clé, algorithme « none » ou HS256,
clé inconnue, charge utile modifiée, signature tronquée, jeton démesuré, rotation des clés de Google, panne de Google, configuration absente, suppression (récente, ancienne, répétée).
**Ce qui n'est pas encore vérifié : un vrai jeton émis par Google.** Le premier se produit dès que l'application, une fois Firebase configuré, appelle `/v1/moi`
après une connexion. Pour le voir : `npx wrangler tail` dans le dossier du serveur, puis se connecter dans l'application : une ligne `GET /v1/moi` en statut 200 confirme que tout est bon ;
un statut 401 signifie que `FIREBASE_PROJECT_ID` ne correspond pas au projet de l'application.

## Plus tard
Resend ou Brevo (avec votre domaine acheté chez Cloudflare) serviront aux e-mails envoyés par l'application elle-même (reçus, rappels...). Les e-mails d'identité (vérification,
mot de passe oublié) sont envoyés par Firebase ; ils pourront aussi partir de votre domaine (réglage dans la console Firebase, avec les enregistrements DNS demandés).
