// Essais du serveur de comptes contre un Worker local : node test.mjs http://127.0.0.1:8799
const BASE = process.argv[2] || 'http://127.0.0.1:8799';
let ok = 0, ko = 0;
const verif = (nom, cond, detail = '') => { if (cond) { ok++; console.log('  ok   ', nom); } else { ko++; console.log('  ECHEC', nom, detail); } };
const appel = async (methode, chemin, corps, jeton, ip) => {
  const h = { 'content-type': 'application/json' };
  if (jeton) h.authorization = `Bearer ${jeton}`;
  if (ip) h['cf-connecting-ip'] = ip;
  const r = await fetch(BASE + chemin, { method: methode, headers: h, body: corps === undefined ? undefined : (typeof corps === 'string' ? corps : JSON.stringify(corps)) });
  const t = await r.text();
  let j = null; try { j = t ? JSON.parse(t) : null; } catch {}
  return { s: r.status, j, h: r.headers };
};
const suffixe = Date.now();
const email = `Amina.${suffixe}@Exemple.TG`;
const mdp = 'Zakat-et-Salat-2026';

console.log('Santé et routage');
verif('santé', (await appel('GET', '/v1/sante')).s === 200);
verif('route inconnue 404', (await appel('GET', '/v1/nimporte')).s === 404);
verif('mauvaise méthode 405', (await appel('GET', '/v1/connexion')).s === 405);

console.log('Inscription');
let r = await appel('POST', '/v1/inscription', { email: 'pas-un-email', mot_de_passe: mdp, nom: 'Amina' }, null, '10.0.0.1');
verif('e-mail invalide 400', r.s === 400 && r.j.code === 'email_invalide');
r = await appel('POST', '/v1/inscription', { email, mot_de_passe: 'court1', nom: 'Amina' }, null, '10.0.0.1');
verif('mot de passe trop court 400', r.s === 400 && r.j.code === 'mot_de_passe_faible');
r = await appel('POST', '/v1/inscription', { email, mot_de_passe: '1234567890', nom: 'Amina' }, null, '10.0.0.1');
verif('mot de passe courant refusé', r.s === 400 && r.j.code === 'mot_de_passe_faible');
r = await appel('POST', '/v1/inscription', { email, mot_de_passe: `${email.split('@')[0]}-9999`, nom: 'Amina' }, null, '10.0.0.1');
verif('mot de passe contenant l\'e-mail refusé', r.s === 400 && r.j.code === 'mot_de_passe_faible');
r = await appel('POST', '/v1/inscription', { email, mot_de_passe: mdp, nom: 'A' }, null, '10.0.0.1');
verif('nom trop court 400', r.s === 400 && r.j.code === 'nom_invalide');
r = await appel('POST', '/v1/inscription', '{pas du json', null, '10.0.0.1');
verif('JSON invalide 400', r.s === 400 && r.j.code === 'requete_invalide');
r = await appel('POST', '/v1/inscription', { email, mot_de_passe: mdp, nom: 'x'.repeat(5000) }, null, '10.0.0.1');
verif('corps trop grand 413', r.s === 413);
r = await appel('POST', '/v1/inscription', { email, mot_de_passe: mdp, nom: ' Amina Traoré ' }, null, '10.0.0.1');
verif('inscription 201', r.s === 201 && r.j.session.jeton.length >= 40 && r.j.compte.email === email.toLowerCase() && r.j.compte.nom === 'Amina Traoré', JSON.stringify(r.j));
verif('réponse jamais mise en cache', r.h.get('cache-control') === 'no-store');
verif('le mot de passe ne revient jamais', !JSON.stringify(r.j).includes(mdp) && !('mdp' in r.j.compte));
const jeton1 = r.j.session.jeton;
r = await appel('POST', '/v1/inscription', { email: email.toUpperCase(), mot_de_passe: mdp, nom: 'Autre' }, null, '10.0.0.1');
verif('même e-mail (casse différente) 409', r.s === 409 && r.j.code === 'email_deja_utilise');

console.log('Session');
r = await appel('GET', '/v1/moi', undefined, jeton1);
verif('moi avec jeton 200', r.s === 200 && r.j.compte.email === email.toLowerCase());
verif('moi sans jeton 401', (await appel('GET', '/v1/moi')).s === 401);
verif('moi avec faux jeton 401', (await appel('GET', '/v1/moi', undefined, 'x'.repeat(43))).s === 401);
verif('moi avec jeton trafiqué 401', (await appel('GET', '/v1/moi', undefined, jeton1.slice(0, -1) + (jeton1.endsWith('A') ? 'B' : 'A'))).s === 401);

console.log('Connexion');
r = await appel('POST', '/v1/connexion', { email: email.toUpperCase(), mot_de_passe: mdp }, null, '10.0.0.2');
verif('connexion 200 (casse de l\'e-mail ignorée)', r.s === 200);
const jeton2 = r.j.session.jeton;
verif('chaque connexion a son jeton', jeton2 !== jeton1);
const mauvais = await appel('POST', '/v1/connexion', { email, mot_de_passe: 'Mauvais-mot-de-passe-1' }, null, '10.0.0.3');
const inconnu = await appel('POST', '/v1/connexion', { email: `inconnu.${suffixe}@exemple.tg`, mot_de_passe: 'Mauvais-mot-de-passe-1' }, null, '10.0.0.4');
verif('mauvais mot de passe 401', mauvais.s === 401 && mauvais.j.code === 'identifiants_invalides');
verif('e-mail inconnu : exactement la même réponse', inconnu.s === 401 && JSON.stringify(inconnu.j) === JSON.stringify(mauvais.j));

console.log('Changement de mot de passe');
r = await appel('POST', '/v1/mot-de-passe', { ancien: 'faux-ancien-mdp-123', nouveau: 'Nouveau-mot-de-passe-77' }, jeton1);
verif('ancien mot de passe faux 401', r.s === 401);
r = await appel('POST', '/v1/mot-de-passe', { ancien: mdp, nouveau: 'court' }, jeton1);
verif('nouveau mot de passe faible 400', r.s === 400 && r.j.code === 'mot_de_passe_faible');
r = await appel('POST', '/v1/mot-de-passe', { ancien: mdp, nouveau: 'Nouveau-mot-de-passe-77' }, jeton1);
verif('changement 204', r.s === 204);
verif('la session qui change reste valide', (await appel('GET', '/v1/moi', undefined, jeton1)).s === 200);
verif('les autres sessions sont révoquées', (await appel('GET', '/v1/moi', undefined, jeton2)).s === 401);
verif('l\'ancien mot de passe ne marche plus', (await appel('POST', '/v1/connexion', { email, mot_de_passe: mdp }, null, '10.0.0.5')).s === 401);
r = await appel('POST', '/v1/connexion', { email, mot_de_passe: 'Nouveau-mot-de-passe-77' }, null, '10.0.0.5');
verif('le nouveau mot de passe marche', r.s === 200);
const jeton3 = r.j.session.jeton;

console.log('Déconnexion');
verif('déconnexion 204', (await appel('POST', '/v1/deconnexion', undefined, jeton3)).s === 204);
verif('jeton inutilisable après déconnexion', (await appel('GET', '/v1/moi', undefined, jeton3)).s === 401);

console.log('Limitation des essais');
const cible = `limite.${suffixe}@exemple.tg`;
await appel('POST', '/v1/inscription', { email: cible, mot_de_passe: 'Mot-de-passe-solide-42', nom: 'Limite' }, null, '10.0.0.6');
let dernier;
for (let i = 0; i < 8; i++) dernier = await appel('POST', '/v1/connexion', { email: cible, mot_de_passe: `faux-${i}-xxxxxxxx` }, null, `10.1.0.${i}`);
verif('8 échecs : toujours 401', dernier.s === 401);
r = await appel('POST', '/v1/connexion', { email: cible, mot_de_passe: 'Mot-de-passe-solide-42' }, null, '10.1.0.99');
verif('9e essai, même avec le bon mot de passe : 429', r.s === 429 && r.j.code === 'trop_de_tentatives');

console.log('Suppression du compte');
r = await appel('POST', '/v1/connexion', { email, mot_de_passe: 'Nouveau-mot-de-passe-77' }, null, '10.0.0.7');
const jeton4 = r.j.session.jeton;
verif('suppression avec un faux mot de passe 401', (await appel('DELETE', '/v1/compte', { mot_de_passe: 'faux-faux-faux-1' }, jeton4)).s === 401);
verif('suppression sans jeton 401', (await appel('DELETE', '/v1/compte', { mot_de_passe: 'Nouveau-mot-de-passe-77' })).s === 401);
verif('suppression 204', (await appel('DELETE', '/v1/compte', { mot_de_passe: 'Nouveau-mot-de-passe-77' }, jeton4)).s === 204);
verif('le jeton ne marche plus', (await appel('GET', '/v1/moi', undefined, jeton4)).s === 401);
verif('le compte n\'existe plus', (await appel('POST', '/v1/connexion', { email, mot_de_passe: 'Nouveau-mot-de-passe-77' }, null, '10.0.0.8')).s === 401);
r = await appel('POST', '/v1/inscription', { email, mot_de_passe: mdp, nom: 'Amina' }, null, '10.0.0.9');
verif('l\'e-mail redevient disponible', r.s === 201);

console.log('Limitation des inscriptions par adresse IP');
let codes = [];
for (let i = 0; i < 12; i++) codes.push((await appel('POST', '/v1/inscription', { email: `ins${i}.${suffixe}@exemple.tg`, mot_de_passe: 'Mot-de-passe-solide-42', nom: 'Test' }, null, '10.9.9.9')).s);
verif('au-delà de 10 inscriptions / heure : 429', codes.slice(0, 10).every((c) => c === 201) && codes[10] === 429, codes.join(','));

console.log(`\n${ok} réussis, ${ko} échec(s)`);
process.exit(ko ? 1 : 0);
