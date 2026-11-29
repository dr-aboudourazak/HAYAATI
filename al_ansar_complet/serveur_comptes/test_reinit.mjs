// Essais du mot de passe oublié : le vrai code du Worker, une vraie base D1 locale (Miniflare) et un faux service d'e-mails qui
// capture les messages. Lancer : node test_reinit.mjs
import { getPlatformProxy } from 'wrangler';
import { rmSync } from 'node:fs';
import { readFileSync } from 'node:fs';
import worker from './src/index.js';

let ok = 0, ko = 0;
const verif = (nom, cond, detail = '') => { if (cond) { ok++; console.log('  ok   ', nom); } else { ko++; console.log('  ECHEC', nom, detail); } };

rmSync('.wrangler/test-state', { recursive: true, force: true });
const proxy = await getPlatformProxy({ configPath: './wrangler.toml', persist: { path: '.wrangler/test-state' } });
const DB = proxy.env.DB;
const schema = readFileSync(new URL('./schema.sql', import.meta.url), 'utf8').split('\n').filter((l) => !l.trim().startsWith('--')).join('\n');
for (const instruction of schema.split(';').map((x) => x.trim()).filter(Boolean)) await DB.prepare(instruction).run();

const envoyes = [];
let panneEnvoi = false;
const env = { DB, PEPPER: 'poivre-essai-0123456789', EMAIL_FROM: 'no-reply@exemple.tg', EMAIL_NOM: 'HAYAATI',
  EMAIL: { send: async (m) => { if (panneEnvoi) throw Object.assign(new Error('E_SENDER_DOMAIN_NOT_AVAILABLE'), { code: 'E_SENDER_DOMAIN_NOT_AVAILABLE' }); envoyes.push(m); return { messageId: 'x' }; } } };
const attendus = [];
const ctx = { waitUntil: (p) => attendus.push(p) };
const appel = async (methode, chemin, corps, jeton, ip = '10.0.0.1') => {
  const h = { 'content-type': 'application/json', 'cf-connecting-ip': ip };
  if (jeton) h.authorization = `Bearer ${jeton}`;
  const r = await worker.fetch(new Request('http://x' + chemin, { method: methode, headers: h, body: corps === undefined ? undefined : JSON.stringify(corps) }), env, ctx);
  await Promise.all(attendus.splice(0));
  const t = await r.text();
  return { s: r.status, j: t ? JSON.parse(t) : null };
};
const dernierCode = () => /(\d{6})/.exec(envoyes[envoyes.length - 1].text)[1];

const sfx = Date.now();
const email = `fatou.${sfx}@exemple.tg`;
const mdp = 'Zakat-et-Salat-2026';
let r = await appel('POST', '/v1/inscription', { email, mot_de_passe: mdp, nom: 'Fatou' });
verif('inscription préalable', r.s === 201);
const jetonAncien = r.j.session.jeton;

console.log('Demande de code');
verif('e-mail invalide : 400', (await appel('POST', '/v1/mot-de-passe-oublie', { email: 'nimporte' })).s === 400);
const inconnu = await appel('POST', '/v1/mot-de-passe-oublie', { email: `inconnu.${sfx}@exemple.tg` }, undefined, '10.0.1.1');
verif('adresse inconnue : 202 et aucun e-mail envoyé', inconnu.s === 202 && envoyes.length === 0);
const connu = await appel('POST', '/v1/mot-de-passe-oublie', { email: email.toUpperCase(), langue: 'ar' }, undefined, '10.0.1.2');
verif('adresse connue : 202, réponse identique à l\'inconnue', connu.s === 202 && JSON.stringify(connu.j) === JSON.stringify(inconnu.j));
verif('un seul e-mail, à la bonne adresse', envoyes.length === 1 && envoyes[0].to === email);
verif('expéditeur configuré', envoyes[0].from.email === 'no-reply@exemple.tg' && envoyes[0].from.name === 'HAYAATI');
verif('texte en arabe avec le code à 6 chiffres', /[\u0600-\u06FF]/.test(envoyes[0].text) && /^\d{6}$/.test(dernierCode()));
const ligne = await DB.prepare('SELECT code_hash, essais FROM reinitialisations').first();
verif('le code n\'est pas stocké en clair (empreinte de 64 caractères)', ligne.code_hash.length === 64 && !ligne.code_hash.includes(dernierCode()) && ligne.essais === 0);

console.log('Réinitialisation : refus');
const bon = dernierCode();
const faux = bon === '000000' ? '111111' : '000000';
r = await appel('POST', '/v1/mot-de-passe-reinitialiser', { email, code: faux, nouveau: 'Nouveau-mot-de-passe-88' }, undefined, '10.0.2.1');
verif('mauvais code : 400 code_invalide', r.s === 400 && r.j.code === 'code_invalide');
r = await appel('POST', '/v1/mot-de-passe-reinitialiser', { email, code: 'abc123', nouveau: 'Nouveau-mot-de-passe-88' }, undefined, '10.0.2.1');
verif('code mal formé : 400', r.s === 400 && r.j.code === 'code_invalide');
r = await appel('POST', '/v1/mot-de-passe-reinitialiser', { email, code: bon, nouveau: 'court' }, undefined, '10.0.2.1');
verif('mot de passe faible : 400, et le code n\'est pas consommé', r.s === 400 && r.j.code === 'mot_de_passe_faible');
r = await appel('POST', '/v1/mot-de-passe-reinitialiser', { email: `inconnu.${sfx}@exemple.tg`, code: bon, nouveau: 'Nouveau-mot-de-passe-88' }, undefined, '10.0.2.1');
verif('adresse inconnue : même réponse qu\'un mauvais code', r.s === 400 && r.j.code === 'code_invalide');

console.log('Réinitialisation : succès');
r = await appel('POST', '/v1/mot-de-passe-reinitialiser', { email, code: bon, nouveau: 'Nouveau-mot-de-passe-88' }, undefined, '10.0.2.2');
verif('bon code : 204', r.s === 204);
verif('la table des codes est vidée', (await DB.prepare('SELECT COUNT(*) AS n FROM reinitialisations').first()).n === 0);
verif('le code ne sert qu\'une fois', (await appel('POST', '/v1/mot-de-passe-reinitialiser', { email, code: bon, nouveau: 'Encore-un-autre-mdp-91' }, undefined, '10.0.2.3')).s === 400);
verif('l\'ancien mot de passe ne marche plus', (await appel('POST', '/v1/connexion', { email, mot_de_passe: mdp }, undefined, '10.0.2.4')).s === 401);
r = await appel('POST', '/v1/connexion', { email, mot_de_passe: 'Nouveau-mot-de-passe-88' }, undefined, '10.0.2.5');
verif('le nouveau mot de passe marche', r.s === 200);
verif('toutes les anciennes sessions sont révoquées', (await appel('GET', '/v1/moi', undefined, jetonAncien)).s === 401);

console.log('Essais limités à 5 par code');
envoyes.length = 0;
await appel('POST', '/v1/mot-de-passe-oublie', { email, langue: 'fr' }, undefined, '10.0.3.1');
const code2 = dernierCode();
const mauvais = code2 === '123456' ? '654321' : '123456';
for (let i = 0; i < 5; i++) await appel('POST', '/v1/mot-de-passe-reinitialiser', { email, code: mauvais, nouveau: 'Nouveau-mot-de-passe-88' }, undefined, `10.0.3.${10 + i}`);
r = await appel('POST', '/v1/mot-de-passe-reinitialiser', { email, code: code2, nouveau: 'Nouveau-mot-de-passe-88' }, undefined, '10.0.3.30');
verif('après 5 erreurs, même le bon code est refusé', r.s === 400 && r.j.code === 'code_invalide');
verif('texte en français', /Assalamu alaykum Fatou/.test(envoyes[0].text) && /15 minutes/.test(envoyes[0].text));

console.log('Un nouveau code remplace l\'ancien');
const remp = `remplace.${sfx}@exemple.tg`;
await appel('POST', '/v1/inscription', { email: remp, mot_de_passe: 'Mot-de-passe-solide-42', nom: 'Remplace' }, undefined, '10.0.4.9');
envoyes.length = 0;
await appel('POST', '/v1/mot-de-passe-oublie', { email: remp }, undefined, '10.0.4.1');
const c1 = dernierCode();
let c2 = c1;
while (c2 === c1) { await DB.prepare('DELETE FROM tentatives WHERE cle LIKE ?').bind('oubli:%').run(); await appel('POST', '/v1/mot-de-passe-oublie', { email: remp }, undefined, '10.0.4.2'); c2 = dernierCode(); }
verif('un seul code actif par compte', (await DB.prepare('SELECT COUNT(*) AS n FROM reinitialisations WHERE compte_id = (SELECT id FROM comptes WHERE email = ?)').bind(remp).first()).n === 1);
verif('l\'ancien code ne marche plus', (await appel('POST', '/v1/mot-de-passe-reinitialiser', { email: remp, code: c1, nouveau: 'Nouveau-mot-de-passe-77' }, undefined, '10.0.4.3')).s === 400);

console.log('Expiration');
await DB.prepare('UPDATE reinitialisations SET expire_le = ?').bind(Math.floor(Date.now() / 1000) - 5).run();
verif('un code expiré est refusé', (await appel('POST', '/v1/mot-de-passe-reinitialiser', { email: remp, code: c2, nouveau: 'Nouveau-mot-de-passe-77' }, undefined, '10.0.4.4')).s === 400);

console.log('Limitation des demandes');
const autre = `limite.${sfx}@exemple.tg`;
await appel('POST', '/v1/inscription', { email: autre, mot_de_passe: 'Mot-de-passe-solide-42', nom: 'Limite' }, undefined, '10.0.5.1');
const codes = [];
for (let i = 0; i < 5; i++) codes.push((await appel('POST', '/v1/mot-de-passe-oublie', { email: autre }, undefined, `10.0.5.${10 + i}`)).s);
verif('au-delà de 3 demandes par heure pour une adresse : 429', codes.slice(0, 3).every((c) => c === 202) && codes[3] === 429 && codes[4] === 429, codes.join(','));
const codes2 = [];
for (let i = 0; i < 12; i++) codes2.push((await appel('POST', '/v1/mot-de-passe-oublie', { email: `a${i}.${sfx}@exemple.tg` }, undefined, '10.0.6.1')).s);
verif('au-delà de 10 demandes par heure depuis une même adresse IP : 429', codes2.slice(0, 10).every((c) => c === 202) && codes2[10] === 429, codes2.join(','));

console.log('Panne du service d\'e-mails');
panneEnvoi = true;
r = await appel('POST', '/v1/mot-de-passe-oublie', { email: `panne.${sfx}@exemple.tg` }, undefined, '10.0.7.1');
await appel('POST', '/v1/inscription', { email: `panne2.${sfx}@exemple.tg`, mot_de_passe: 'Mot-de-passe-solide-42', nom: 'Panne' }, undefined, '10.0.7.2');
r = await appel('POST', '/v1/mot-de-passe-oublie', { email: `panne2.${sfx}@exemple.tg` }, undefined, '10.0.7.3');
verif('envoi en panne : la réponse reste 202 (rien ne révèle le compte), sans exception', r.s === 202);
panneEnvoi = false;
const sansConfig = { ...env, EMAIL: undefined };
const r2 = await worker.fetch(new Request('http://x/v1/mot-de-passe-oublie', { method: 'POST', headers: { 'content-type': 'application/json', 'cf-connecting-ip': '10.0.8.1' }, body: JSON.stringify({ email: `panne2.${sfx}@exemple.tg` }) }), sansConfig, ctx);
await Promise.all(attendus.splice(0));
verif('binding EMAIL absent : 202 aussi', r2.status === 202);

await proxy.dispose();
console.log(`\n${ok} réussis, ${ko} échec(s)`);
process.exit(ko ? 1 : 0);
