/// Adresse du serveur de comptes (voir serveur_comptes/ : Cloudflare Worker + D1), sans « / » final, par exemple
/// https://hayaati-comptes.votre-compte.workers.dev
///
/// Deux façons de la donner, la seconde l'emporte : écrire l'adresse dans [urlComptesParDefaut] une fois le serveur déployé, ou lancer
/// avec --dart-define=COMPTES_URL=https://... Laissée vide, l'application fonctionne entièrement en visiteur et les écrans de
/// connexion annoncent que le service n'est pas configuré.
const String urlComptesParDefaut = 'https://hayaati-comptes.aboudourazak.workers.dev';

const String urlComptes = String.fromEnvironment('COMPTES_URL', defaultValue: urlComptesParDefaut);
