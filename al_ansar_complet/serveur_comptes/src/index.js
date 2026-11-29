// Serveur de comptes HAYAATI (Cloudflare Worker + D1). Aucune dépendance.
//
// Sécurité, en bref :
//  - mot de passe : HMAC-SHA256 avec un poivre secret (PEPPER, jamais dans la base), puis PBKDF2-SHA256 avec un sel propre à chaque
//    compte. Les Workers plafonnent PBKDF2 à 100 000 itérations : c'est inférieur à la recommandation OWASP (600 000), compensé par le
//    poivre, la limitation des essais et la longueur minimale de 10 caractères. Le format stocké porte le nombre d'itérations et un
//    nom d'algorithme : passer à Argon2id plus tard ne demande qu'un changement de version au moment de la connexion.
//  - session : jeton aléatoire de 256 bits ; seule son empreinte SHA-256 est stockée ; validité 30 jours, renouvelée à l'usage.
//  - connexion : même réponse pour un e-mail inconnu et un mauvais mot de passe, et même durée de calcul (hachage factice).
//  - limitation : 8 échecs / 15 min par e-mail, 30 par adresse IP ; 10 inscriptions / heure par adresse IP.
//  - rien d'autre que l'e-mail, le nom et l'empreinte du mot de passe n'est conservé.
//  - mot de passe oublié : code à 6 chiffres, valable 15 minutes, 5 essais, un seul code actif par compte, stocké sous forme d'empreinte
//    (HMAC avec le poivre). La réponse est la même que le compte existe ou non ; l'envoi de l'e-mail se fait après la réponse.
//    Un changement de mot de passe par ce chemin déconnecte tous les appareils.

const ITERATIONS = 100000;
const SESSION_SECONDES = 30 * 24 * 3600;
const RENOUVELLEMENT_SECONDES = 15 * 24 * 3600;
const SESSIONS_MAX = 10;
const FENETRE_ECHECS = 15 * 60;
const MAX_ECHECS_EMAIL = 8;
const MAX_ECHECS_IP = 30;
const FENETRE_INSCRIPTIONS = 3600;
const MAX_INSCRIPTIONS_IP = 10;
const TAILLE_CORPS_MAX = 4096;
const SEL_FACTICE = new Uint8Array(16);
const CODE_VALIDITE = 15 * 60;
const CODE_ESSAIS_MAX = 5;
const OUBLI_FENETRE = 3600;
const OUBLI_MAX_EMAIL = 3;
const OUBLI_MAX_IP = 10;
const LANGUES = ['fr', 'en', 'ar', 'ha'];
const ID_FACTICE = '00000000-0000-0000-0000-000000000000';

const enc = new TextEncoder();

// ---------------------------------------------------------------- validation (mêmes règles que le client Flutter)
const COURANTS = new Set(['1234567890', 'password12', 'password123', 'motdepasse', 'motdepasse1', 'azertyuiop', 'qwertyuiop', '0123456789', '1234567891', 'azerty1234', 'iloveyou12', 'bismillah1', 'bismillah12']);

export function erreurEmail(email) {
  if (typeof email !== 'string') return 'email_invalide';
  if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email)) return 'email_invalide';
  return null;
}
export function erreurNom(nom) {
  if (typeof nom !== 'string') return 'nom_invalide';
  const n = nom.trim();
  return n.length < 2 || n.length > 60 ? 'nom_invalide' : null;
}
export function erreurMotDePasse(mdp, email) {
  if (typeof mdp !== 'string' || mdp.length < 10 || mdp.length > 128) return 'mot_de_passe_faible';
  if (new Set(mdp).size < 4) return 'mot_de_passe_faible';
  if (COURANTS.has(mdp.toLowerCase())) return 'mot_de_passe_faible';
  if (email) {
    const local = email.split('@')[0].toLowerCase();
    if (mdp.toLowerCase() === email.toLowerCase() || (local.length >= 4 && mdp.toLowerCase().includes(local))) return 'mot_de_passe_faible';
  }
  return null;
}

// ---------------------------------------------------------------- outils
const b64 = (octets) => btoa(String.fromCharCode(...new Uint8Array(octets)));
const depuisB64 = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
const b64url = (octets) => b64(octets).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const maintenant = () => Math.floor(Date.now() / 1000);

async function sha256Hex(texte) {
  const h = await crypto.subtle.digest('SHA-256', enc.encode(texte));
  return [...new Uint8Array(h)].map((o) => o.toString(16).padStart(2, '0')).join('');
}

async function hmacHex(env, texte) {
  const cle = await crypto.subtle.importKey('raw', enc.encode(env.PEPPER), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const sig = await crypto.subtle.sign('HMAC', cle, enc.encode(texte));
  return [...new Uint8Array(sig)].map((o) => o.toString(16).padStart(2, '0')).join('');
}

// Six chiffres tirés de façon uniforme (rejet des valeurs qui fausseraient le modulo).
function codeAleatoire() {
  const tirage = new Uint32Array(1);
  do {
    crypto.getRandomValues(tirage);
  } while (tirage[0] >= 4294000000);
  return String(tirage[0] % 1000000).padStart(6, '0');
}

const MESSAGES = {
  fr: {
    sujet: (c) => `Votre code HAYAATI : ${c}`,
    corps: (nom, c) => `Assalamu alaykum ${nom},\n\nVotre code pour changer votre mot de passe HAYAATI : ${c}\nIl est valable 15 minutes.\n\nSi vous n'avez rien demandé, ignorez ce message : votre mot de passe ne change pas.\n`,
  },
  en: {
    sujet: (c) => `Your HAYAATI code: ${c}`,
    corps: (nom, c) => `Assalamu alaykum ${nom},\n\nYour code to change your HAYAATI password: ${c}\nIt is valid for 15 minutes.\n\nIf you did not ask for this, ignore this message: your password does not change.\n`,
  },
  ar: {
    sujet: (c) => `رمز حياتي الخاص بك: ${c}`,
    corps: (nom, c) => `السلام عليكم ${nom}،\n\nرمز تغيير كلمة مرور حياتي: ${c}\nصالح لمدة 15 دقيقة.\n\nإذا لم تطلب ذلك فتجاهل هذه الرسالة: لن تتغير كلمة مرورك.\n`,
  },
  ha: {
    sujet: (c) => `Lambar HAYAATI ɗinka: ${c}`,
    corps: (nom, c) => `Assalamu alaikum ${nom},\n\nLambar canza kalmar sirrin HAYAATI ɗinka: ${c}\nTana aiki na minti 15.\n\nIdan ba kai ka nema ba, ka yi watsi da wannan saƙo: kalmar sirrinka ba ta canzawa.\n`,
  },
};

async function envoyerCode(env, email, nom, code, langue) {
  if (!env.EMAIL || !env.EMAIL_FROM) throw new Error('envoi des e-mails non configuré (binding EMAIL et variable EMAIL_FROM)');
  const m = MESSAGES[langue] || MESSAGES.fr;
  await env.EMAIL.send({
    to: email,
    from: { email: env.EMAIL_FROM, name: env.EMAIL_NOM || 'HAYAATI' },
    subject: m.sujet(code),
    text: m.corps(nom, code),
  });
}

function egaliteConstante(a, b) {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a[i] ^ b[i];
  return d === 0;
}

async function empreinteMotDePasse(env, mdp, sel, iterations) {
  const cleHmac = await crypto.subtle.importKey('raw', enc.encode(env.PEPPER), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const prehash = await crypto.subtle.sign('HMAC', cleHmac, enc.encode(mdp));
  const cle = await crypto.subtle.importKey('raw', prehash, 'PBKDF2', false, ['deriveBits']);
  const bits = await crypto.subtle.deriveBits({ name: 'PBKDF2', hash: 'SHA-256', salt: sel, iterations }, cle, 256);
  return new Uint8Array(bits);
}

async function hacher(env, mdp) {
  const sel = crypto.getRandomValues(new Uint8Array(16));
  const emp = await empreinteMotDePasse(env, mdp, sel, ITERATIONS);
  return `pbkdf2-sha256$${ITERATIONS}$${b64(sel)}$${b64(emp)}`;
}

async function verifier(env, mdp, stocke) {
  const [algo, iter, sel, emp] = stocke.split('$');
  if (algo !== 'pbkdf2-sha256') return false;
  const calcule = await empreinteMotDePasse(env, mdp, depuisB64(sel), Number(iter));
  return egaliteConstante(calcule, depuisB64(emp));
}

function reponse(statut, corps) {
  return new Response(corps === undefined ? null : JSON.stringify(corps), {
    status: statut,
    headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', 'x-content-type-options': 'nosniff' },
  });
}
const erreur = (statut, code) => reponse(statut, { code });

async function lireCorps(request) {
  const texte = await request.text();
  if (texte.length > TAILLE_CORPS_MAX) return { trop_gros: true };
  try {
    const o = JSON.parse(texte);
    return o && typeof o === 'object' && !Array.isArray(o) ? { corps: o } : { invalide: true };
  } catch {
    return { invalide: true };
  }
}

// ---------------------------------------------------------------- limitation des essais
async function compter(env, cle, fenetre) {
  const r = await env.DB.prepare('SELECT COUNT(*) AS n FROM tentatives WHERE cle = ? AND instant > ?').bind(cle, maintenant() - fenetre).first();
  return r ? r.n : 0;
}
async function noter(env, cles) {
  const t = maintenant();
  await env.DB.batch([
    ...cles.map((c) => env.DB.prepare('INSERT INTO tentatives (cle, instant) VALUES (?, ?)').bind(c, t)),
    env.DB.prepare('DELETE FROM tentatives WHERE instant < ?').bind(t - 24 * 3600),
  ]);
}
const adresseIp = (request) => request.headers.get('CF-Connecting-IP') || 'inconnue';

// ---------------------------------------------------------------- sessions
async function ouvrirSession(env, compteId) {
  const jeton = b64url(crypto.getRandomValues(new Uint8Array(32)));
  const hash = await sha256Hex(jeton);
  const t = maintenant();
  await env.DB.batch([
    env.DB.prepare('INSERT INTO sessions (jeton_hash, compte_id, cree_le, expire_le) VALUES (?, ?, ?, ?)').bind(hash, compteId, t, t + SESSION_SECONDES),
    env.DB.prepare('DELETE FROM sessions WHERE compte_id = ? AND jeton_hash NOT IN (SELECT jeton_hash FROM sessions WHERE compte_id = ? ORDER BY cree_le DESC LIMIT ?)').bind(compteId, compteId, SESSIONS_MAX),
  ]);
  return { jeton, expire_le: t + SESSION_SECONDES };
}

async function sessionCourante(env, request) {
  const entete = request.headers.get('Authorization') || '';
  if (!entete.startsWith('Bearer ')) return null;
  const jeton = entete.slice(7).trim();
  if (jeton.length < 20 || jeton.length > 100) return null;
  const hash = await sha256Hex(jeton);
  const t = maintenant();
  const ligne = await env.DB.prepare(
    'SELECT s.jeton_hash, s.expire_le, c.id, c.email, c.nom, c.mdp FROM sessions s JOIN comptes c ON c.id = s.compte_id WHERE s.jeton_hash = ? AND s.expire_le > ?',
  ).bind(hash, t).first();
  if (!ligne) return null;
  let expire = ligne.expire_le;
  if (expire - t < RENOUVELLEMENT_SECONDES) {
    expire = t + SESSION_SECONDES;
    await env.DB.prepare('UPDATE sessions SET expire_le = ? WHERE jeton_hash = ?').bind(expire, hash).run();
  }
  return { hash, expire_le: expire, compte: { id: ligne.id, email: ligne.email, nom: ligne.nom }, mdp: ligne.mdp };
}

// ---------------------------------------------------------------- routes
async function inscription(request, env) {
  const ip = adresseIp(request);
  if ((await compter(env, `inscription:${ip}`, FENETRE_INSCRIPTIONS)) >= MAX_INSCRIPTIONS_IP) return erreur(429, 'trop_de_tentatives');
  const lu = await lireCorps(request);
  if (lu.trop_gros) return erreur(413, 'requete_trop_grande');
  if (lu.invalide) return erreur(400, 'requete_invalide');
  const email = String(lu.corps.email ?? '').trim().toLowerCase();
  const nom = String(lu.corps.nom ?? '').trim();
  const mdp = lu.corps.mot_de_passe;
  const e = erreurEmail(email) || erreurNom(nom) || erreurMotDePasse(mdp, email);
  if (e) return erreur(400, e);
  await noter(env, [`inscription:${ip}`]);
  const existant = await env.DB.prepare('SELECT 1 AS x FROM comptes WHERE email = ?').bind(email).first();
  if (existant) return erreur(409, 'email_deja_utilise');
  const id = crypto.randomUUID();
  try {
    await env.DB.prepare('INSERT INTO comptes (id, email, nom, mdp, cree_le) VALUES (?, ?, ?, ?, ?)').bind(id, email, nom, await hacher(env, mdp), maintenant()).run();
  } catch {
    return erreur(409, 'email_deja_utilise'); // deux inscriptions simultanées : la contrainte UNIQUE tranche
  }
  const session = await ouvrirSession(env, id);
  return reponse(201, { session, compte: { id, email, nom } });
}

async function connexion(request, env) {
  const ip = adresseIp(request);
  const lu = await lireCorps(request);
  if (lu.trop_gros) return erreur(413, 'requete_trop_grande');
  if (lu.invalide) return erreur(400, 'requete_invalide');
  const email = String(lu.corps.email ?? '').trim().toLowerCase();
  const mdp = typeof lu.corps.mot_de_passe === 'string' ? lu.corps.mot_de_passe : '';
  if (!email || email.length > 254 || mdp.length < 1 || mdp.length > 128) return erreur(401, 'identifiants_invalides');
  const cleEmail = `email:${await sha256Hex(email)}`;
  const cleIp = `ip:${ip}`;
  if ((await compter(env, cleEmail, FENETRE_ECHECS)) >= MAX_ECHECS_EMAIL || (await compter(env, cleIp, FENETRE_ECHECS)) >= MAX_ECHECS_IP) {
    return erreur(429, 'trop_de_tentatives');
  }
  const ligne = await env.DB.prepare('SELECT id, email, nom, mdp FROM comptes WHERE email = ?').bind(email).first();
  let ok = false;
  if (ligne) ok = await verifier(env, mdp, ligne.mdp);
  else await empreinteMotDePasse(env, mdp, SEL_FACTICE, ITERATIONS); // même durée de calcul qu'un vrai compte
  if (!ok) {
    await noter(env, [cleEmail, cleIp]);
    return erreur(401, 'identifiants_invalides');
  }
  await env.DB.prepare('DELETE FROM tentatives WHERE cle = ?').bind(cleEmail).run();
  const session = await ouvrirSession(env, ligne.id);
  return reponse(200, { session, compte: { id: ligne.id, email: ligne.email, nom: ligne.nom } });
}

async function moi(request, env) {
  const s = await sessionCourante(env, request);
  if (!s) return erreur(401, 'non_connecte');
  return reponse(200, { compte: s.compte, session: { expire_le: s.expire_le } });
}

async function deconnexion(request, env) {
  const s = await sessionCourante(env, request);
  if (!s) return erreur(401, 'non_connecte');
  await env.DB.prepare('DELETE FROM sessions WHERE jeton_hash = ?').bind(s.hash).run();
  return reponse(204);
}

async function changerMotDePasse(request, env) {
  const s = await sessionCourante(env, request);
  if (!s) return erreur(401, 'non_connecte');
  const cleEmail = `email:${await sha256Hex(s.compte.email)}`;
  if ((await compter(env, cleEmail, FENETRE_ECHECS)) >= MAX_ECHECS_EMAIL) return erreur(429, 'trop_de_tentatives');
  const lu = await lireCorps(request);
  if (lu.trop_gros) return erreur(413, 'requete_trop_grande');
  if (lu.invalide) return erreur(400, 'requete_invalide');
  const ancien = typeof lu.corps.ancien === 'string' ? lu.corps.ancien : '';
  if (!(await verifier(env, ancien, s.mdp))) {
    await noter(env, [cleEmail]);
    return erreur(401, 'identifiants_invalides');
  }
  const e = erreurMotDePasse(lu.corps.nouveau, s.compte.email);
  if (e) return erreur(400, e);
  await env.DB.batch([
    env.DB.prepare('UPDATE comptes SET mdp = ? WHERE id = ?').bind(await hacher(env, lu.corps.nouveau), s.compte.id),
    env.DB.prepare('DELETE FROM sessions WHERE compte_id = ? AND jeton_hash != ?').bind(s.compte.id, s.hash),
  ]);
  return reponse(204);
}

async function supprimerCompte(request, env) {
  const s = await sessionCourante(env, request);
  if (!s) return erreur(401, 'non_connecte');
  const cleEmail = `email:${await sha256Hex(s.compte.email)}`;
  if ((await compter(env, cleEmail, FENETRE_ECHECS)) >= MAX_ECHECS_EMAIL) return erreur(429, 'trop_de_tentatives');
  const lu = await lireCorps(request);
  if (lu.trop_gros) return erreur(413, 'requete_trop_grande');
  if (lu.invalide) return erreur(400, 'requete_invalide');
  const mdp = typeof lu.corps.mot_de_passe === 'string' ? lu.corps.mot_de_passe : '';
  if (!(await verifier(env, mdp, s.mdp))) {
    await noter(env, [cleEmail]);
    return erreur(401, 'identifiants_invalides');
  }
  await env.DB.batch([
    env.DB.prepare('DELETE FROM sessions WHERE compte_id = ?').bind(s.compte.id),
    env.DB.prepare('DELETE FROM comptes WHERE id = ?').bind(s.compte.id),
  ]);
  return reponse(204);
}

async function motDePasseOublie(request, env, ctx) {
  const ip = adresseIp(request);
  const lu = await lireCorps(request);
  if (lu.trop_gros) return erreur(413, 'requete_trop_grande');
  if (lu.invalide) return erreur(400, 'requete_invalide');
  const email = String(lu.corps.email ?? '').trim().toLowerCase();
  if (erreurEmail(email)) return erreur(400, 'email_invalide');
  const langue = LANGUES.includes(lu.corps.langue) ? lu.corps.langue : 'fr';
  const cleEmail = `oubli:${await sha256Hex(email)}`;
  const cleIp = `oubli-ip:${ip}`;
  if ((await compter(env, cleEmail, OUBLI_FENETRE)) >= OUBLI_MAX_EMAIL || (await compter(env, cleIp, OUBLI_FENETRE)) >= OUBLI_MAX_IP) {
    return erreur(429, 'trop_de_tentatives');
  }
  await noter(env, [cleEmail, cleIp]); // compté que le compte existe ou non : la réponse ne révèle rien
  const compte = await env.DB.prepare('SELECT id, nom FROM comptes WHERE email = ?').bind(email).first();
  const code = codeAleatoire();
  const empreinte = await hmacHex(env, `${compte ? compte.id : ID_FACTICE}:${code}`); // même travail pour un compte inconnu
  if (compte) {
    await env.DB.prepare('INSERT OR REPLACE INTO reinitialisations (compte_id, code_hash, expire_le, essais) VALUES (?, ?, ?, 0)')
      .bind(compte.id, empreinte, maintenant() + CODE_VALIDITE).run();
    const envoi = envoyerCode(env, email, compte.nom, code, langue).catch((e) => console.error('envoi du code impossible', e && e.code, e && e.message));
    if (ctx && ctx.waitUntil) ctx.waitUntil(envoi);
    else await envoi;
  }
  return reponse(202, { ok: true });
}

async function reinitialiser(request, env) {
  const ip = adresseIp(request);
  const lu = await lireCorps(request);
  if (lu.trop_gros) return erreur(413, 'requete_trop_grande');
  if (lu.invalide) return erreur(400, 'requete_invalide');
  const email = String(lu.corps.email ?? '').trim().toLowerCase();
  const code = String(lu.corps.code ?? '').trim();
  const nouveau = lu.corps.nouveau;
  // Les règles du mot de passe se vérifient avant le code : un mot de passe refusé ne consomme pas d'essai.
  const e = erreurEmail(email) || erreurMotDePasse(nouveau, email) || (/^\d{6}$/.test(code) ? null : 'code_invalide');
  if (e) return erreur(400, e);
  const cleEmail = `email:${await sha256Hex(email)}`;
  const cleIp = `ip:${ip}`;
  if ((await compter(env, cleEmail, FENETRE_ECHECS)) >= MAX_ECHECS_EMAIL || (await compter(env, cleIp, FENETRE_ECHECS)) >= MAX_ECHECS_IP) {
    return erreur(429, 'trop_de_tentatives');
  }
  const compte = await env.DB.prepare('SELECT id FROM comptes WHERE email = ?').bind(email).first();
  const ligne = compte ? await env.DB.prepare('SELECT code_hash, expire_le, essais FROM reinitialisations WHERE compte_id = ?').bind(compte.id).first() : null;
  const actif = Boolean(ligne) && ligne.expire_le > maintenant() && ligne.essais < CODE_ESSAIS_MAX;
  const calcule = await hmacHex(env, `${compte ? compte.id : ID_FACTICE}:${code}`);
  const attendu = actif ? ligne.code_hash : '0'.repeat(64);
  if (!(actif && egaliteConstante(enc.encode(calcule), enc.encode(attendu)))) {
    if (actif) {
      await env.DB.prepare('UPDATE reinitialisations SET essais = essais + 1 WHERE compte_id = ?').bind(compte.id).run();
    }
    await noter(env, [cleEmail, cleIp]);
    return erreur(400, 'code_invalide');
  }
  await env.DB.batch([
    env.DB.prepare('UPDATE comptes SET mdp = ? WHERE id = ?').bind(await hacher(env, nouveau), compte.id),
    env.DB.prepare('DELETE FROM reinitialisations WHERE compte_id = ?').bind(compte.id),
    env.DB.prepare('DELETE FROM sessions WHERE compte_id = ?').bind(compte.id),
  ]);
  return reponse(204);
}

const ROUTES = {
  'POST /v1/inscription': inscription,
  'POST /v1/connexion': connexion,
  'GET /v1/moi': moi,
  'POST /v1/deconnexion': deconnexion,
  'POST /v1/mot-de-passe': changerMotDePasse,
  'POST /v1/mot-de-passe-oublie': motDePasseOublie,
  'POST /v1/mot-de-passe-reinitialiser': reinitialiser,
  'DELETE /v1/compte': supprimerCompte,
};

export default {
  async fetch(request, env, ctx) {
    try {
      const chemin = new URL(request.url).pathname;
      if (chemin === '/v1/sante') return reponse(200, { ok: true });
      const route = ROUTES[`${request.method} ${chemin}`];
      if (route) return await route(request, env, ctx);
      const existe = Object.keys(ROUTES).some((r) => r.endsWith(` ${chemin}`));
      return existe ? erreur(405, 'methode_non_permise') : erreur(404, 'introuvable');
    } catch (e) {
      console.error('erreur interne', e && e.message);
      return erreur(500, 'erreur_interne');
    }
  },
};
