/// Le profil local de la personne connectée : pays, devise, date de naissance. Reste sur le téléphone, n'est jamais envoyé au serveur.
/// Dart pur : le stockage est injecté (voir StockageProfilFichier pour le disque, MemoireProfil pour les essais).
library;

import 'dart:convert';

import 'pays_devises.dart';

class ProfilLocal {
  const ProfilLocal({this.codePays, this.devise, this.naissance});

  /// Code ISO du pays (« TG »).
  final String? codePays;

  /// Code ISO 4217 (« XOF »). Proposée d'après le pays, modifiable.
  final String? devise;

  /// « AAAA-MM-JJ », date grégorienne.
  final String? naissance;

  static const ProfilLocal vide = ProfilLocal();

  bool get complet => codePays != null && devise != null && naissance != null;

  /// Choisir un pays propose sa devise courante ; une devise déjà choisie à la main est remplacée seulement si [garderDevise] est faux.
  ProfilLocal avecPays(Pays p, {bool garderDevise = false}) =>
      ProfilLocal(codePays: p.code, devise: garderDevise && devise != null ? devise : (p.devise.isEmpty ? devise : p.devise), naissance: naissance);

  ProfilLocal avecDevise(String code) => ProfilLocal(codePays: codePays, devise: code, naissance: naissance);

  ProfilLocal avecNaissance(String? texte) => ProfilLocal(codePays: codePays, devise: devise, naissance: texte);

  /// Vrai pour une date réelle, de 1900 à aujourd'hui.
  static bool naissanceValide(String? texte, {DateTime? aujourdhui}) {
    if (texte == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(texte)) return false;
    final a = int.parse(texte.substring(0, 4));
    final m = int.parse(texte.substring(5, 7));
    final j = int.parse(texte.substring(8, 10));
    final d = DateTime(a, m, j);
    if (d.year != a || d.month != m || d.day != j) return false; // 30 février, 31 avril...
    final auj = aujourdhui ?? DateTime.now();
    return a >= 1900 && !d.isAfter(DateTime(auj.year, auj.month, auj.day));
  }

  /// Âge grégorien en années révolues, ou null si la date de naissance manque.
  int? ageGregorien({DateTime? aujourdhui}) {
    final n = naissance;
    if (!naissanceValide(n, aujourdhui: aujourdhui)) return null;
    final auj = aujourdhui ?? DateTime.now();
    final a = int.parse(n!.substring(0, 4)), m = int.parse(n.substring(5, 7)), j = int.parse(n.substring(8, 10));
    var age = auj.year - a;
    if (auj.month < m || (auj.month == m && auj.day < j)) age -= 1;
    return age;
  }

  Map<String, Object?> toJson() => <String, Object?>{'v': 1, 'pays': codePays, 'devise': devise, 'naissance': naissance};

  /// Lit un profil enregistré : tout ce qui est invalide est ignoré plutôt que de faire échouer la lecture.
  factory ProfilLocal.depuisJson(Object? j, {DateTime? aujourdhui}) {
    if (j is! Map) return vide;
    final pays = j['pays'];
    final devise = j['devise'];
    final naissance = j['naissance'];
    return ProfilLocal(
      codePays: pays is String && RegExp(r'^[A-Za-z]{2}$').hasMatch(pays) ? pays.toUpperCase() : null,
      devise: devise is String && RegExp(r'^[A-Za-z]{3}$').hasMatch(devise) ? devise.toUpperCase() : null,
      naissance: naissance is String && naissanceValide(naissance, aujourdhui: aujourdhui) ? naissance : null,
    );
  }
}

/// Où les profils sont gardés, un par identifiant de compte.
abstract class StockageProfil {
  Future<String?> lire(String uid);
  Future<void> ecrire(String uid, String json);
  Future<void> effacer(String uid);
}

class MemoireProfil implements StockageProfil {
  final Map<String, String> donnees = <String, String>{};
  @override
  Future<String?> lire(String uid) async => donnees[uid];
  @override
  Future<void> ecrire(String uid, String json) async => donnees[uid] = json;
  @override
  Future<void> effacer(String uid) async => donnees.remove(uid);
}

class DepotProfilLocal {
  DepotProfilLocal(this._stockage);

  final StockageProfil _stockage;

  Future<ProfilLocal> charger(String uid, {DateTime? aujourdhui}) async {
    try {
      final brut = await _stockage.lire(uid);
      if (brut == null) return ProfilLocal.vide;
      return ProfilLocal.depuisJson(jsonDecode(brut), aujourdhui: aujourdhui);
    } catch (_) {
      return ProfilLocal.vide; // fichier abîmé : la personne le ressaisit
    }
  }

  Future<void> enregistrer(String uid, ProfilLocal profil) => _stockage.ecrire(uid, jsonEncode(profil.toJson()));

  /// À appeler à la suppression du compte : le profil local part avec.
  Future<void> supprimer(String uid) => _stockage.effacer(uid);
}
