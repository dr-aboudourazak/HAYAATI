# Serveur de comptes HAYAATI : déploiement (Cloudflare Worker + base D1)

Ce serveur ne garde que : l'adresse e-mail, le nom choisi, l'empreinte du mot de passe (jamais le mot de passe) et les sessions
(empreinte du jeton). Il a été essayé en local avec un vrai moteur Workers et une vraie base D1 : 40 essais passent (inscription,
connexion, mauvais mot de passe, e-mail inconnu, changement de mot de passe, déconnexion, suppression, limitation des essais).

## 1. Une fois, sur votre PC (PowerShell)
    node -v            # si la commande échoue : installer Node.js LTS depuis https://nodejs.org puis rouvrir PowerShell
    cd F:\al_ansar_complet\serveur_comptes
    npm install
    npx wrangler login                           # ouvre le navigateur : se connecter au compte Cloudflare
    npx wrangler d1 create hayaati-comptes       # affiche un database_id : le copier dans wrangler.toml (ligne database_id)
    # Dans wrangler.toml, remplacer SEULEMENT la valeur de database_id. Garder  binding = "DB"  (c'est le nom que le code utilise),
    # même si Wrangler propose un autre nom dans son message.
    npx wrangler d1 execute hayaati-comptes --remote --file=schema.sql

Si `wrangler login` répond « Timed out waiting for authorization code » : le navigateur ne s'est pas ouvert à temps ; relancer la commande
et valider tout de suite dans la page Cloudflare.

## 2. Le poivre (secret du serveur)
Le mot de passe est mélangé à un poivre secret avant d'être haché : une fuite de la base seule ne suffit pas à tenter des mots de passe.

    $b = New-Object byte[] 32; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b); [Convert]::ToBase64String($b)

Copier la valeur affichée dans un gestionnaire de mots de passe, puis :

    npx wrangler secret put PEPPER               # coller la valeur

**Sauvegardez ce poivre.** S'il est perdu ou changé, plus personne ne peut se connecter (les empreintes ne correspondent plus).

## 3. Déployer
    npx wrangler deploy

(Les lignes `workers_dev = true` et `preview_urls = false` de wrangler.toml suppriment les deux avertissements de Wrangler et coupent les adresses
de test par version, inutiles ici.) Wrangler affiche l'adresse (https://hayaati-comptes.<votre-sous-domaine>.workers.dev). Vérification :

    Invoke-RestMethod https://hayaati-comptes.<votre-sous-domaine>.workers.dev/v1/sante        # doit afficher ok = True

Puis mettre cette adresse (sans « / » final) dans `hayaati_exemple/lib/config_comptes.dart` : `urlComptesParDefaut`.

## 4. Point à vérifier : le temps de calcul sur Cloudflare
Le hachage PBKDF2 (100 000 itérations, le maximum que Cloudflare autorise) prend environ 25 ms en local. L'offre gratuite de Workers
limite le temps de calcul à 10 ms par requête (valeur de la documentation Cloudflare à la date où j'écris, à revérifier) : si l'inscription ou la
connexion échoue avec l'erreur « Worker exceeded CPU time limit » (code 1102), il faut passer à l'offre Workers Paid (environ 5 $ par mois).
Je ne peux pas le tester d'ici : à vérifier au premier déploiement.

## 5. Essais
En local (le test complet simule plusieurs adresses IP, donc il ne marche qu'en local) :

    copy .dev.vars.example .dev.vars
    npm run base-locale
    npm run dev                                  # dans un premier terminal
    node test.mjs http://127.0.0.1:8799          # dans un second : 40 réussis, 0 échec

Sur le serveur réel, ne lancer que la vérification `/v1/sante` et une inscription à la main.

## 6. Mot de passe oublié par e-mail (lot G3)
Le serveur envoie un code à 6 chiffres (valable 15 minutes, 5 essais, un seul code actif par compte, stocké sous forme d'empreinte).
La réponse est la même que l'adresse ait un compte ou non, et l'envoi se fait après la réponse.

**Mise à jour d'un serveur déjà déployé** (dans `F:\al_ansar_complet\serveur_comptes`) :
1. Remplacer `src\index.js` par celui de l'archive.
2. Appliquer la nouvelle table : `npx wrangler d1 execute hayaati-comptes --remote --file=migration_g3.sql`
3. Dans VOTRE `wrangler.toml` (celui qui contient votre `database_id`), ajouter à la fin ces lignes, sans toucher au reste :

        [[send_email]]
        name = "EMAIL"

        [vars]
        EMAIL_FROM = "no-reply@votre-domaine.tld"
        EMAIL_NOM = "HAYAATI"

4. `npx wrangler deploy`

Tant que l'envoi n'est pas configuré (étape suivante), tout fonctionne mais aucun e-mail ne part : le serveur répond 202 quand même et note
l'échec dans ses journaux (`npx wrangler tail`).

**Ce qu'il faut pour que les e-mails partent vraiment** (Cloudflare Email Service, d'après la documentation lue au moment de ce lot,
à confirmer dans le tableau de bord de Cloudflare, section Email Service) :
- un **nom de domaine à vous**, géré dans Cloudflare, configuré pour l'envoi (enregistrements SPF et DKIM) : `amadoufitter.pages.dev` et
  `workers.dev` ne conviennent pas, ils ne vous appartiennent pas en tant que domaine d'envoi ;
- l'adresse `EMAIL_FROM` doit appartenir à ce domaine ;
- l'envoi à **n'importe quel destinataire** demande, selon la documentation, l'offre Workers Paid (environ 5 $ par mois, la même que celle
  que le hachage des mots de passe pourrait exiger) ; l'offre gratuite ne permet que des adresses vérifiées de votre compte.

## 7. Essais
    npm run base-locale
    node test_reinit.mjs      # 27 essais : codes, essais limités, expiration, limitation des demandes, panne d'envoi, etc.
    npm run dev               # puis, dans un autre terminal : node test.mjs http://127.0.0.1:8799   (40 essais)

Avec `npm run dev`, le service d'e-mails est simulé : le message (avec son code) est écrit dans le terminal du serveur, rien n'est envoyé.

## Ce qui n'est PAS encore fait
- **Page web de suppression de compte** : Google Play l'exige en plus de la suppression dans l'application.
- **Synchronisation des données** entre téléphones : prévue après les comptes.
