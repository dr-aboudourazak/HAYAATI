/// Verrou de l'espace privé (lot H1) : un code PIN à 4 chiffres ou un schéma de 4 à 9 points, jamais conservé en clair.
///
/// Ce que le verrou fait : garder une empreinte lente du code (PBKDF2-HMAC-SHA256, sel aléatoire) dans le stockage sécurisé du
/// téléphone, compter les erreurs même si l'application est fermée, et imposer des délais croissants après cinq erreurs.
/// Ce qu'il ne fait pas : à lui seul, un code de 4 chiffres ne résiste pas à quelqu'un qui aurait lu le stockage de l'appareil et
/// essaierait les 10 000 combinaisons hors de l'application. La protection des données elles-mêmes (chiffrement par une clé du
/// Keystore) vient avec le lot H2 ; le verrou en est la porte d'entrée.
///
/// Les données de l'espace privé restent sur le téléphone. Si le code est oublié, [VerrouEspacePrive.reinitialiser] supprime le verrou
/// et demande l'effacement des données locales : la personne repart avec un espace privé vierge.
/// Dart pur : le stockage, l'horloge et le hasard sont injectés.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'biometrie.dart';
import 'pbkdf2.dart';

enum TypeSecret { pin, schema }

/// Un code de déverrouillage, validé à la construction.
class SecretVerrou {
  /// [chiffres] : exactement 4 chiffres.
  SecretVerrou.pin(String chiffres)
      : type = TypeSecret.pin,
        _valeur = _validerPin(chiffres);

  /// [points] : de 4 à 9 points distincts, numérotés de 0 (haut gauche) à 8 (bas droite), ligne par ligne.
  SecretVerrou.schema(List<int> points)
      : type = TypeSecret.schema,
        _valeur = _validerSchema(points);

  final TypeSecret type;
  final String _valeur;

  /// Vrai si les deux codes sont identiques (même type, même contenu) : sert à la confirmation à la création.
  bool egal(SecretVerrou autre) => type == autre.type && _valeur == autre._valeur;

  /// Vrai pour un PIN trop facile à deviner : quatre fois le même chiffre, ou une suite (1234, 4321).
  bool get tropSimple {
    if (type != TypeSecret.pin) return false;
    final c = _valeur.codeUnits;
    final memes = c.every((x) => x == c.first);
    final montant = List<int>.generate(3, (i) => c[i + 1] - c[i]).every((d) => d == 1);
    final descendant = List<int>.generate(3, (i) => c[i + 1] - c[i]).every((d) => d == -1);
    return memes || montant || descendant;
  }

  static String _validerPin(String s) {
    if (!RegExp(r'^[0-9]{4}$').hasMatch(s)) throw ArgumentError.value('***', 'pin', 'doit contenir exactement 4 chiffres');
    return s;
  }

  static String _validerSchema(List<int> p) {
    if (p.length < 4 || p.length > 9) throw ArgumentError.value(p.length, 'schema', 'de 4 à 9 points');
    if (p.any((x) => x < 0 || x > 8)) throw ArgumentError.value('***', 'schema', 'points de 0 à 8');
    if (p.toSet().length != p.length) throw ArgumentError.value('***', 'schema', 'points distincts');
    return p.join('-');
  }
}

/// Où l'état du verrou est gardé. En production : le stockage sécurisé du système (voir StockageVerrouSecurise).
abstract class StockageSecretVerrou {
  Future<String?> lire();
  Future<void> ecrire(String valeur);
  Future<void> effacer();
}

class MemoireSecretVerrou implements StockageSecretVerrou {
  String? valeur;
  @override
  Future<String?> lire() async => valeur;
  @override
  Future<void> ecrire(String v) async => valeur = v;
  @override
  Future<void> effacer() async => valeur = null;
}

enum IssueVerification { reussie, incorrect, bloque, nonConfigure }

class ResultatVerification {
  const ResultatVerification(this.issue, {this.attente, this.tentativesAvantDelai = 0});

  final IssueVerification issue;

  /// Pour [IssueVerification.bloque] et pour l'erreur qui déclenche un blocage : le temps à attendre.
  final Duration? attente;

  /// Pour [IssueVerification.incorrect] : combien d'erreurs avant le premier délai.
  final int tentativesAvantDelai;

  bool get reussie => issue == IssueVerification.reussie;
}

/// Délai imposé après [echecs] erreurs de suite : aucun avant 5, puis 30 s, 1 min, 5 min, 15 min et 1 h.
Duration? delaiApresEchecs(int echecs) {
  if (echecs < 5) return null;
  switch (echecs) {
    case 5:
      return const Duration(seconds: 30);
    case 6:
      return const Duration(minutes: 1);
    case 7:
      return const Duration(minutes: 5);
    case 8:
      return const Duration(minutes: 15);
    default:
      return const Duration(hours: 1);
  }
}

class _Etat {
  _Etat({required this.type, required this.iterations, required this.sel, required this.empreinte, this.echecs = 0, this.bloqueJusqua = 0, this.biometrie = false});

  final TypeSecret type;
  final int iterations;
  final Uint8List sel;
  final Uint8List empreinte;
  final int echecs;
  final int bloqueJusqua; // millisecondes depuis 1970, 0 = pas de blocage
  final bool biometrie; // la personne a choisi d'ouvrir aussi par empreinte ou visage

  _Etat avec({int? echecs, int? bloqueJusqua, bool? biometrie}) => _Etat(
        type: type,
        iterations: iterations,
        sel: sel,
        empreinte: empreinte,
        echecs: echecs ?? this.echecs,
        bloqueJusqua: bloqueJusqua ?? this.bloqueJusqua,
        biometrie: biometrie ?? this.biometrie,
      );

  String toJson() => jsonEncode(<String, Object>{
        'v': 1,
        'type': type.name,
        'iter': iterations,
        'sel': base64Encode(sel),
        'empreinte': base64Encode(empreinte),
        'echecs': echecs,
        'bloque_jusqua': bloqueJusqua,
        'bio': biometrie,
      });

  static _Etat? depuis(String? brut) {
    if (brut == null) return null;
    try {
      final j = jsonDecode(brut) as Map<String, dynamic>;
      if (j['v'] != 1) return null;
      final type = TypeSecret.values.firstWhere((t) => t.name == j['type']);
      return _Etat(
        type: type,
        iterations: (j['iter'] as num).toInt(),
        sel: base64Decode(j['sel'] as String),
        empreinte: base64Decode(j['empreinte'] as String),
        echecs: (j['echecs'] as num).toInt(),
        bloqueJusqua: (j['bloque_jusqua'] as num).toInt(),
        biometrie: j['bio'] == true,
      );
    } catch (_) {
      return null; // état abîmé : comme s'il n'y avait pas de verrou ; la personne en crée un nouveau
    }
  }
}

Uint8List _deriverEmpreinte(String valeur, Uint8List sel, int iterations) => pbkdf2HmacSha256(utf8.encode(valeur), sel, iterations, 32);

bool _egauxEnTempsConstant(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var d = 0;
  for (var i = 0; i < a.length; i++) {
    d |= a[i] ^ b[i];
  }
  return d == 0;
}

class VerrouEspacePrive {
  VerrouEspacePrive({
    required StockageSecretVerrou stockage,
    DateTime Function()? maintenant,
    Random? alea,
    this.iterations = 60000,
    this.delaiInactivite = const Duration(minutes: 2),
    this.utiliserIsolat = true,
    this.effacerDonnees,
  })  : _stockage = stockage,
        _maintenant = maintenant ?? DateTime.now,
        _alea = alea ?? Random.secure();

  final StockageSecretVerrou _stockage;
  final DateTime Function() _maintenant;
  final Random _alea;

  /// Tours de PBKDF2 pour un nouveau code. Un code déjà enregistré garde le nombre de tours avec lequel il a été créé.
  final int iterations;

  /// Au bout de ce temps sans activité, l'espace se reverrouille.
  final Duration delaiInactivite;

  /// Calculer l'empreinte dans un isolat pour ne pas figer l'écran (sur téléphone). Mettre false dans les tests.
  final bool utiliserIsolat;

  /// Appelé par [reinitialiser] : efface les données locales de l'espace privé.
  final Future<void> Function()? effacerDonnees;

  DateTime? _derniereActivite;
  bool _ouvert = false;

  Future<Uint8List> _deriver(String valeur, Uint8List sel, int tours) async {
    if (!utiliserIsolat) return _deriverEmpreinte(valeur, sel, tours);
    return Isolate.run(() => _deriverEmpreinte(valeur, sel, tours));
  }

  Future<_Etat?> _etat() async => _Etat.depuis(await _stockage.lire());

  Future<bool> estConfigure() async => (await _etat()) != null;
  Future<TypeSecret?> typeConfigure() async => (await _etat())?.type;

  /// Le temps qu'il reste à attendre avant de pouvoir réessayer, ou null.
  Future<Duration?> attenteRestante() async {
    final e = await _etat();
    if (e == null) return null;
    final reste = e.bloqueJusqua - _maintenant().millisecondsSinceEpoch;
    return reste > 0 ? Duration(milliseconds: reste) : null;
  }

  /// Vrai tant que l'espace est ouvert et que la personne a été active il y a moins de [delaiInactivite].
  bool get deverrouille {
    if (!_ouvert) return false;
    final der = _derniereActivite;
    if (der == null || _maintenant().difference(der) > delaiInactivite) {
      _ouvert = false;
      return false;
    }
    return true;
  }

  /// À appeler à chaque geste dans l'espace privé : repousse le reverrouillage automatique.
  void activite() {
    if (_ouvert) _derniereActivite = _maintenant();
  }

  void verrouiller() {
    _ouvert = false;
    _derniereActivite = null;
  }

  /// Crée ou remplace le verrou et ouvre l'espace. Refuse les PIN trop simples.
  Future<void> definir(SecretVerrou secret) async {
    if (secret.tropSimple) throw ArgumentError.value('***', 'pin', 'trop simple');
    final sel = Uint8List.fromList(List<int>.generate(16, (_) => _alea.nextInt(256)));
    final empreinte = await _deriver(secret._valeur, sel, iterations);
    await _stockage.ecrire(_Etat(type: secret.type, iterations: iterations, sel: sel, empreinte: empreinte).toJson());
    _ouvert = true;
    _derniereActivite = _maintenant();
  }

  /// Vérifie le code et ouvre l'espace s'il est bon. Les erreurs sont comptées et gardées même si l'application se ferme.
  Future<ResultatVerification> deverrouiller(SecretVerrou secret) async {
    final etat = await _etat();
    if (etat == null) return const ResultatVerification(IssueVerification.nonConfigure);
    final now = _maintenant();
    final reste = etat.bloqueJusqua - now.millisecondsSinceEpoch;
    if (reste > 0) return ResultatVerification(IssueVerification.bloque, attente: Duration(milliseconds: reste));

    var bon = false;
    if (secret.type == etat.type) {
      bon = _egauxEnTempsConstant(await _deriver(secret._valeur, etat.sel, etat.iterations), etat.empreinte);
    }
    if (bon) {
      if (etat.echecs != 0 || etat.bloqueJusqua != 0) await _stockage.ecrire(etat.avec(echecs: 0, bloqueJusqua: 0).toJson());
      _ouvert = true;
      _derniereActivite = now;
      return const ResultatVerification(IssueVerification.reussie);
    }
    final echecs = etat.echecs + 1;
    final delai = delaiApresEchecs(echecs);
    await _stockage.ecrire(etat.avec(echecs: echecs, bloqueJusqua: delai == null ? 0 : now.add(delai).millisecondsSinceEpoch).toJson());
    _ouvert = false;
    return ResultatVerification(IssueVerification.incorrect, attente: delai, tentativesAvantDelai: max(0, 5 - echecs));
  }

  /// Vrai si la personne a choisi d'ouvrir aussi son espace par empreinte ou visage.
  Future<bool> biometrieActivee() async => (await _etat())?.biometrie ?? false;

  /// Active ou coupe l'ouverture par empreinte ou visage. À n'appeler qu'après une reconnaissance réussie (voir [activerBiometrie]).
  Future<void> _ecrireBiometrie(bool actif) async {
    final e = await _etat();
    if (e == null) return;
    await _stockage.ecrire(e.avec(biometrie: actif).toJson());
  }

  /// Active l'ouverture par empreinte ou visage : l'appareil doit en disposer, et la personne doit être reconnue une première fois.
  /// Sans verrou déjà créé, ne fait rien. Rend vrai si c'est activé.
  Future<bool> activerBiometrie(Biometrie biometrie, String raison) async {
    if (!await estConfigure() || !await biometrie.disponible()) return false;
    if (!await biometrie.authentifier(raison)) return false;
    await _ecrireBiometrie(true);
    return true;
  }

  Future<void> desactiverBiometrie() => _ecrireBiometrie(false);

  /// Ouvre l'espace après une reconnaissance par empreinte ou visage, si la personne l'a activée. Une annulation ou un échec ne compte
  /// pas comme une erreur de code. Fonctionne aussi pendant un délai d'attente après des erreurs de code : seul le propriétaire de
  /// l'appareil, ou quelqu'un dont l'empreinte y est enregistrée, peut passer.
  Future<bool> deverrouillerParBiometrie(Biometrie biometrie, String raison) async {
    final e = await _etat();
    if (e == null || !e.biometrie) return false;
    if (!await biometrie.disponible() || !await biometrie.authentifier(raison)) return false;
    if (e.echecs != 0 || e.bloqueJusqua != 0) await _stockage.ecrire(e.avec(echecs: 0, bloqueJusqua: 0).toJson());
    _ouvert = true;
    _derniereActivite = _maintenant();
    return true;
  }

  /// Remplace le code après avoir vérifié l'ancien.
  Future<ResultatVerification> changer(SecretVerrou ancien, SecretVerrou nouveau) async {
    final r = await deverrouiller(ancien);
    if (r.reussie) await definir(nouveau);
    return r;
  }

  /// Code oublié : supprime le verrou et efface les données locales de l'espace privé. La personne crée ensuite un nouveau code et
  /// repart avec un espace vierge. Rien n'est récupérable : les données n'ont jamais quitté le téléphone.
  Future<void> reinitialiser() async {
    verrouiller();
    await effacerDonnees?.call();
    await _stockage.effacer();
  }
}
