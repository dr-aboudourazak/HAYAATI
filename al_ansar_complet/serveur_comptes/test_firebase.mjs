// Essais du serveur avec Firebase Auth : le vrai code du Worker, une vraie base D1 locale (via Wrangler), et de fausses clés Google
// (une paire RSA générée ici) pour signer des jetons au format Firebase. Lancer : node test_firebase.mjs
import { getPlatformProxy } from 'wrangler';
import { readFileSync, rmSync } from 'node:fs';
import worker, { verifierJeton, reinitialiserCacheCles } from './src/index.js';

let ok = 0, ko = 0;
const verif = (nom, cond, detail = '') => { if (cond) { ok++; console.log('  ok   ', nom); } else { ko++; console.log('  ECHEC', nom, detail); } };

rmSync('.wrangler/test-state', { recursive: true, force: true });
const proxy = await getPlatformProxy({ configPath: './wrangler.toml', persist: { path: '.wrangler/test-state' } });
const DB = proxy.env.DB;
const schema = readFileSync(new URL('./schema.sql', import.meta.url), 'utf8').split('\n').filter((l) => !l.trim().startsWith('--')).join('\n');
for (const instruction of schema.split(';').map((x) => x.trim()).filter(Boolean)) await DB.prepare(instruction).run();

const PROJET = 'hayaati-test';
const env = { DB, FIREBASE_PROJECT_ID: PROJET };

// --- fausses clés Google
const algo = { name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' };
const pair = await crypto.subtle.generateKey(algo, true, ['sign', 'verify']);
const autre = await crypto.subtle.generateKey(algo, true, ['sign', 'verify']);
const jwkPub = await crypto.subtle.exportKey('jwk', pair.publicKey);
const jwkAutre = await crypto.subtle.exportKey('jwk', autre.publicKey);
let cles = { keys: [{ ...jwkPub, kid: 'cle-1', alg: 'RS256', use: 'sig' }] };
let lectures = 0, panneGoogle = false;
const vraiFetch = globalThis.fetch;
globalThis.fetch = async (url, opts) => {
  if (String(url).includes('securetoken@system.gserviceaccount.com')) {
    lectures++;
    if (panneGoogle) return new Response('indisponible', { status: 503 });
    return new Response(JSON.stringify(cles), { status: 200, headers: { 'content-type': 'application/json', 'cache-control': 'public, max-age=3600' } });
  }
  return vraiFetch(url, opts);
};

const b64url = (o) => btoa(String.fromCharCode(...new Uint8Array(o))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const json = (o) => b64url(new TextEncoder().encode(JSON.stringify(o)));
const maintenant = () => Math.floor(Date.now() / 1000);
async function jeton({ uid = 'uid-fatou', kid = 'cle-1', cle = pair.privateKey, alg = 'RS256', aud = PROJET, iss = `https://securetoken.google.com/${PROJET}`, exp, iat, auth_time, extra = {}, sansSub = false } = {}) {
  const t = maintenant();
  const entete = { alg, kid, typ: 'JWT' };
  const corps = { iss, aud, auth_time: auth_time ?? t - 30, iat: iat ?? t - 30, exp: exp ?? t + 3600, email: 'fatou@exemple.tg', email_verified: true, firebase: { sign_in_provider: 'password' }, ...extra };
  if (!sansSub) corps.sub = uid;
  const base = `${json(entete)}.${json(corps)}`;
  if (alg === 'none') return `${base}.`;
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', cle, new TextEncoder().encode(base));
  return `${base}.${b64url(sig)}`;
}
const appel = async (methode, chemin, j) => {
  const h = { 'content-type': 'application/json' };
  if (j) h.authorization = `Bearer ${j}`;
  const r = await worker.fetch(new Request('http://x' + chemin, { method: methode, headers: h }), env);
  const t = await r.text();
  return { s: r.status, j: t ? JSON.parse(t) : null, h: r.headers };
};

console.log('Santé et routage');
verif('santé', (await appel('GET', '/v1/sante')).s === 200);
verif('route inconnue 404', (await appel('GET', '/v1/nimporte')).s === 404);
verif('mauvaise méthode 405', (await appel('POST', '/v1/moi')).s === 405);
verif('les anciennes routes de mots de passe n\'existent plus', (await appel('POST', '/v1/connexion')).s === 404 && (await appel('POST', '/v1/inscription')).s === 404 && (await appel('POST', '/v1/mot-de-passe-oublie')).s === 404);

console.log('Jetons valides');
let r = await appel('GET', '/v1/moi', await jeton());
verif('jeton valide : 200 avec l\'uid, l\'e-mail et la vérification', r.s === 200 && r.j.uid === 'uid-fatou' && r.j.email === 'fatou@exemple.tg' && r.j.email_verifie === true, JSON.stringify(r.j));
verif('première visite : nouveau', r.j.nouveau === true);
verif('réponse jamais mise en cache', r.h.get('cache-control') === 'no-store');
r = await appel('GET', '/v1/moi', await jeton());
verif('deuxième appel : même utilisateur, une seule ligne', r.s === 200 && (await DB.prepare('SELECT COUNT(*) AS n FROM utilisateurs WHERE uid = ?').bind('uid-fatou').first()).n === 1);
r = await appel('GET', '/v1/moi', await jeton({ uid: 'uid-autre', extra: { email_verified: false } }));
verif('e-mail non vérifié signalé', r.s === 200 && r.j.email_verifie === false);
verif('les clés de Google sont lues une seule fois pour plusieurs jetons', lectures === 1, `lectures=${lectures}`);

console.log('Jetons refusés');
const refus = async (nom, j) => verif(nom, (await appel('GET', '/v1/moi', j)).s === 401);
await refus('sans jeton', undefined);
await refus('jeton vide ou absurde', 'abc');
await refus('jeton expiré', await jeton({ exp: maintenant() - 10 }));
await refus('jeton émis dans le futur', await jeton({ iat: maintenant() + 3600 }));
await refus('mauvaise audience (autre projet Firebase)', await jeton({ aud: 'autre-projet' }));
await refus('mauvais émetteur', await jeton({ iss: 'https://securetoken.google.com/autre-projet' }));
await refus('émetteur Google générique', await jeton({ iss: 'https://accounts.google.com' }));
await refus('sans identifiant d\'utilisateur', await jeton({ sansSub: true }));
await refus('signé avec une autre clé', await jeton({ cle: autre.privateKey }));
await refus('algorithme « none »', await jeton({ alg: 'none' }));
await refus('algorithme HS256 (confusion de clé)', await jeton({ alg: 'HS256' }));
await refus('identifiant de clé inconnu', await jeton({ kid: 'inconnue' }));
const bon = await jeton();
const [e, c, s] = bon.split('.');
await refus('charge utile modifiée après signature', `${e}.${json({ ...JSON.parse(atob(c.replace(/-/g, '+').replace(/_/g, '/'))), sub: 'uid-pirate' })}.${s}`);
await refus('signature tronquée', `${e}.${c}.${s.slice(0, -4)}`);
await refus('jeton démesuré', 'a.'.repeat(3000) + 'b');
verif('aucun utilisateur créé par les jetons refusés', (await DB.prepare('SELECT COUNT(*) AS n FROM utilisateurs WHERE uid = ?').bind('uid-pirate').first()).n === 0);

console.log('Clés de Google : rotation et panne');
cles = { keys: [{ ...jwkPub, kid: 'cle-1', alg: 'RS256', use: 'sig' }, { ...jwkAutre, kid: 'cle-2', alg: 'RS256', use: 'sig' }] };
const avant = lectures;
r = await appel('GET', '/v1/moi', await jeton({ kid: 'cle-2', cle: autre.privateKey, uid: 'uid-rotation' }));
verif('clé inconnue dans les 5 minutes suivant une lecture : refusée sans relecture (protection contre les jetons forgés)', r.s === 401 && lectures === avant, `s=${r.s} lectures=${lectures - avant}`);
reinitialiserCacheCles();
r = await appel('GET', '/v1/moi', await jeton({ kid: 'cle-2', cle: autre.privateKey, uid: 'uid-rotation' }));
verif('cache périmé ou vidé : les clés sont relues et la nouvelle clé est acceptée', r.s === 200 && r.j.uid === 'uid-rotation' && lectures === avant + 1);
const l1 = lectures;
for (let i = 0; i < 5; i++) await appel('GET', '/v1/moi', await jeton({ kid: 'kid-forge-' + i }));
verif('des jetons forgés ne font pas interroger Google en boucle', lectures - l1 <= 1, `lectures=${lectures - l1}`);
panneGoogle = true;
r = await appel('GET', '/v1/moi', await jeton());
verif('Google injoignable : les clés déjà connues servent encore', r.s === 200);
reinitialiserCacheCles();
r = await appel('GET', '/v1/moi', await jeton());
verif('Google injoignable et aucune clé connue : refus propre (401), pas de plantage', r.s === 401);
panneGoogle = false; reinitialiserCacheCles();

console.log('Configuration');
const sansProjet = await worker.fetch(new Request('http://x/v1/moi', { headers: { authorization: `Bearer ${await jeton()}` } }), { DB });
verif('FIREBASE_PROJECT_ID absent : erreur 500 explicite plutôt qu\'un accès ouvert', sansProjet.status === 500);

console.log('Suppression du compte');
await appel('GET', '/v1/moi', await jeton({ uid: 'uid-supprime2' }));
verif('l\'utilisateur existe', (await DB.prepare('SELECT COUNT(*) AS n FROM utilisateurs WHERE uid = ?').bind('uid-supprime2').first()).n === 1);
verif('suppression sans jeton : 401', (await appel('DELETE', '/v1/compte')).s === 401);
const ancienne = await jeton({ uid: 'uid-supprime2', auth_time: maintenant() - 3600 });
r = await appel('DELETE', '/v1/compte', ancienne);
verif('connexion vieille d\'une heure : refusée avec le code reconnexion_requise', r.s === 401 && r.j.code === 'reconnexion_requise');
verif('et l\'utilisateur est toujours là', (await DB.prepare('SELECT COUNT(*) AS n FROM utilisateurs WHERE uid = ?').bind('uid-supprime2').first()).n === 1);
r = await appel('DELETE', '/v1/compte', await jeton({ uid: 'uid-supprime2', auth_time: maintenant() - 20 }));
verif('connexion récente : 204 et données supprimées', r.s === 204 && (await DB.prepare('SELECT COUNT(*) AS n FROM utilisateurs WHERE uid = ?').bind('uid-supprime2').first()).n === 0);
r = await appel('DELETE', '/v1/compte', await jeton({ uid: 'uid-supprime2', auth_time: maintenant() - 20 }));
verif('suppression répétée : sans erreur (idempotente)', r.s === 204);
verif('les autres utilisateurs ne sont pas touchés', (await DB.prepare('SELECT COUNT(*) AS n FROM utilisateurs WHERE uid = ?').bind('uid-fatou').first()).n === 1);

globalThis.fetch = vraiFetch;
await proxy.dispose();
console.log(`\n${ok} réussis, ${ko} échec(s)`);
process.exit(ko ? 1 : 0);
