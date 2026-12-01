// Serveur de données HAYAATI (Cloudflare Worker + D1). Aucune dépendance.
//
// L'identité (inscription, connexion, mots de passe, mot de passe oublié, vérification de l'e-mail) est gérée par Firebase Auth : ce serveur
// ne voit JAMAIS un mot de passe. Il reçoit, dans l'en-tête Authorization, le jeton d'identité que Firebase délivre à l'application, et il
// le vérifie lui-même :
//  - signature RS256 contre les clés publiques de Google (securetoken@system.gserviceaccount.com), gardées en cache ;
//  - audience = identifiant du projet Firebase (FIREBASE_PROJECT_ID), émetteur = https://securetoken.google.com/<projet> ;
//  - expiration, date d'émission, identifiant d'utilisateur présent ;
//  - tout algorithme autre que RS256 (dont « none ») est refusé.
// Les données de la personne sont rangées sous son identifiant d'utilisateur Firebase (uid).

const URL_CLES = 'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';
const ECART_HORLOGE = 60;                 // secondes tolérées entre l'horloge de Google et la nôtre
const FRAICHEUR_SUPPRESSION = 10 * 60;    // supprimer le compte demande une connexion de moins de 10 minutes
const CACHE_CLES_DEFAUT = 3600;
const RELECTURE_MINI = 300;               // jamais plus d'une relecture des clés toutes les 5 minutes
const TAILLE_JETON_MAX = 4096;

const enc = new TextEncoder();
const dec = new TextDecoder();

// ---------------------------------------------------------------- outils
const maintenant = () => Math.floor(Date.now() / 1000);

function reponse(statut, corps) {
  return new Response(corps === undefined ? null : JSON.stringify(corps), {
    status: statut,
    headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', 'x-content-type-options': 'nosniff' },
  });
}
const erreur = (statut, code) => reponse(statut, { code });

function depuisB64url(s) {
  const b = s.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - (s.length % 4)) % 4);
  return Uint8Array.from(atob(b), (c) => c.charCodeAt(0));
}

// ---------------------------------------------------------------- clés publiques de Google
let cles = new Map();       // kid -> CryptoKey
let clesExpirent = 0;
let derniereLecture = 0;

export function reinitialiserCacheCles() {
  cles = new Map();
  clesExpirent = 0;
  derniereLecture = 0;
}

async function lireCles() {
  derniereLecture = maintenant();
  const r = await fetch(URL_CLES, { cf: { cacheTtl: CACHE_CLES_DEFAUT, cacheEverything: true } });
  if (!r.ok) throw new Error(`clés indisponibles (${r.status})`);
  const jwks = await r.json();
  const duree = /max-age=(\d+)/.exec(r.headers.get('cache-control') || '');
  const neuves = new Map();
  for (const jwk of jwks.keys || []) {
    if (jwk.kty !== 'RSA' || !jwk.kid) continue;
    neuves.set(jwk.kid, await crypto.subtle.importKey('jwk', { kty: jwk.kty, n: jwk.n, e: jwk.e, alg: 'RS256', ext: true }, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify']));
  }
  if (neuves.size === 0) throw new Error('aucune clé exploitable');
  cles = neuves;
  clesExpirent = maintenant() + (duree ? Number(duree[1]) : CACHE_CLES_DEFAUT);
}

async function cle(kid) {
  const t = maintenant();
  if (!cles.has(kid) || t >= clesExpirent) {
    // Clé inconnue ou cache périmé : une relecture, mais pas plus d'une toutes les 5 minutes (un jeton forgé ne doit pas nous faire
    // interroger Google en boucle). Si Google est injoignable, on garde les clés déjà connues.
    if (t - derniereLecture >= RELECTURE_MINI || cles.size === 0) {
      try {
        await lireCles();
      } catch (e) {
        console.error('lecture des clés de Google impossible', e && e.message);
      }
    }
  }
  return cles.get(kid) || null;
}

// ---------------------------------------------------------------- vérification du jeton
/** Rend { uid, email, emailVerifie, authTime } ou null si le jeton n'est pas valide. */
export async function verifierJeton(jeton, env) {
  try {
    if (typeof jeton !== 'string' || jeton.length > TAILLE_JETON_MAX) return null;
    const morceaux = jeton.split('.');
    if (morceaux.length !== 3) return null;
    const entete = JSON.parse(dec.decode(depuisB64url(morceaux[0])));
    if (entete.alg !== 'RS256' || typeof entete.kid !== 'string') return null;
    const projet = env.FIREBASE_PROJECT_ID;
    if (!projet) throw new Error('FIREBASE_PROJECT_ID non configuré');
    const k = await cle(entete.kid);
    if (!k) return null;
    const valide = await crypto.subtle.verify('RSASSA-PKCS1-v1_5', k, depuisB64url(morceaux[2]), enc.encode(`${morceaux[0]}.${morceaux[1]}`));
    if (!valide) return null;
    const p = JSON.parse(dec.decode(depuisB64url(morceaux[1])));
    const t = maintenant();
    if (typeof p.exp !== 'number' || p.exp <= t) return null;
    if (typeof p.iat !== 'number' || p.iat > t + ECART_HORLOGE) return null;
    if (typeof p.auth_time !== 'number' || p.auth_time > t + ECART_HORLOGE) return null;
    if (p.aud !== projet || p.iss !== `https://securetoken.google.com/${projet}`) return null;
    if (typeof p.sub !== 'string' || p.sub.length < 1 || p.sub.length > 128) return null;
    return { uid: p.sub, email: typeof p.email === 'string' ? p.email : null, emailVerifie: p.email_verified === true, authTime: p.auth_time };
  } catch (e) {
    if (e && /non configuré/.test(e.message)) throw e;
    return null;
  }
}

async function utilisateur(request, env) {
  const entete = request.headers.get('Authorization') || '';
  if (!entete.startsWith('Bearer ')) return null;
  return verifierJeton(entete.slice(7).trim(), env);
}

// ---------------------------------------------------------------- routes
async function moi(request, env) {
  const u = await utilisateur(request, env);
  if (!u) return erreur(401, 'non_connecte');
  const t = maintenant();
  const r = await env.DB.prepare('INSERT INTO utilisateurs (uid, cree_le, derniere_vue) VALUES (?, ?, ?) ON CONFLICT(uid) DO UPDATE SET derniere_vue = excluded.derniere_vue RETURNING cree_le')
    .bind(u.uid, t, t).first();
  return reponse(200, { uid: u.uid, email: u.email, email_verifie: u.emailVerifie, nouveau: r.cree_le === t });
}

async function supprimerCompte(request, env) {
  const u = await utilisateur(request, env);
  if (!u) return erreur(401, 'non_connecte');
  if (maintenant() - u.authTime > FRAICHEUR_SUPPRESSION) return erreur(401, 'reconnexion_requise');
  // Toutes les données de la personne se suppriment ici ; les futures tables de données (profil, synchronisation) s'ajouteront à ce lot.
  await env.DB.batch([env.DB.prepare('DELETE FROM utilisateurs WHERE uid = ?').bind(u.uid)]);
  return reponse(204);
}

const ROUTES = {
  'GET /v1/moi': moi,
  'DELETE /v1/compte': supprimerCompte,
};

export default {
  async fetch(request, env) {
    try {
      const chemin = new URL(request.url).pathname;
      if (chemin === '/v1/sante') return reponse(200, { ok: true });
      const route = ROUTES[`${request.method} ${chemin}`];
      if (route) return await route(request, env);
      const existe = Object.keys(ROUTES).some((r) => r.endsWith(` ${chemin}`));
      return existe ? erreur(405, 'methode_non_permise') : erreur(404, 'introuvable');
    } catch (e) {
      console.error('erreur interne', e && e.message);
      return erreur(500, 'erreur_interne');
    }
  },
};
