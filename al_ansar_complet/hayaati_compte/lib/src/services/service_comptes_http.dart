import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/modeles.dart';
import '../core/service_comptes.dart';

/// Parle au serveur de comptes (serveur_comptes/, Cloudflare Worker). Toujours en HTTPS, sauf vers la machine locale pendant le
/// développement. Aucune erreur technique n'est montrée à la personne : tout est ramené à un [CodeErreurCompte].
class ServiceComptesHttp implements ServiceComptes {
  ServiceComptesHttp({required Uri base, http.Client? client, Duration delai = const Duration(seconds: 15)})
      : _base = base,
        _client = client ?? http.Client(),
        _delai = delai {
    final local = <String>{'localhost', '127.0.0.1', '10.0.2.2'}.contains(base.host);
    if (base.scheme != 'https' && !local) {
      throw ArgumentError.value(base.toString(), 'base', "l'adresse du serveur de comptes doit être en https");
    }
  }

  final Uri _base;
  final http.Client _client;
  final Duration _delai;

  Uri _url(String chemin) => Uri.parse('${_base.toString().replaceAll(RegExp(r'/+$'), '')}$chemin');

  static CodeErreurCompte _codeDepuis(int statut, String? code) {
    switch (code) {
      case 'email_invalide':
        return CodeErreurCompte.emailInvalide;
      case 'nom_invalide':
        return CodeErreurCompte.nomInvalide;
      case 'mot_de_passe_faible':
        return CodeErreurCompte.motDePasseFaible;
      case 'email_deja_utilise':
        return CodeErreurCompte.emailDejaUtilise;
      case 'identifiants_invalides':
        return CodeErreurCompte.identifiantsInvalides;
      case 'non_connecte':
        return CodeErreurCompte.nonConnecte;
      case 'trop_de_tentatives':
        return CodeErreurCompte.tropDeTentatives;
      case 'code_invalide':
        return CodeErreurCompte.codeInvalide;
    }
    if (statut == 429) return CodeErreurCompte.tropDeTentatives;
    if (statut == 401) return CodeErreurCompte.nonConnecte;
    return CodeErreurCompte.serveur;
  }

  Future<Map<String, dynamic>?> _appel(String methode, String chemin, {Map<String, Object?>? corps, String? jeton}) async {
    final requete = http.Request(methode, _url(chemin))..headers['accept'] = 'application/json';
    if (corps != null) {
      requete.headers['content-type'] = 'application/json';
      requete.body = jsonEncode(corps);
    }
    if (jeton != null) requete.headers['authorization'] = 'Bearer $jeton';
    final http.Response r;
    try {
      r = await (() async => http.Response.fromStream(await _client.send(requete)))().timeout(_delai);
    } catch (_) {
      throw const ErreurCompte(CodeErreurCompte.reseau);
    }
    if (r.statusCode >= 200 && r.statusCode < 300) {
      if (r.statusCode == 204 || r.body.isEmpty) return null;
      try {
        return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      } catch (_) {
        throw const ErreurCompte(CodeErreurCompte.serveur);
      }
    }
    String? code;
    try {
      code = (jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>)['code'] as String?;
    } catch (_) {
      code = null;
    }
    throw ErreurCompte(_codeDepuis(r.statusCode, code));
  }

  SessionCompte _sessionCompte(Map<String, dynamic>? j) {
    try {
      return SessionCompte.depuisJson(j!);
    } catch (_) {
      throw const ErreurCompte(CodeErreurCompte.serveur);
    }
  }

  @override
  Future<SessionCompte> inscrire({required String email, required String motDePasse, required String nom}) async =>
      _sessionCompte(await _appel('POST', '/v1/inscription', corps: <String, Object?>{'email': email, 'mot_de_passe': motDePasse, 'nom': nom}));

  @override
  Future<SessionCompte> connecter({required String email, required String motDePasse}) async =>
      _sessionCompte(await _appel('POST', '/v1/connexion', corps: <String, Object?>{'email': email, 'mot_de_passe': motDePasse}));

  @override
  Future<Compte> moi(String jeton) async {
    final j = await _appel('GET', '/v1/moi', jeton: jeton);
    try {
      return Compte.depuisJson(j!['compte'] as Map<String, dynamic>);
    } catch (_) {
      throw const ErreurCompte(CodeErreurCompte.serveur);
    }
  }

  @override
  Future<void> deconnecter(String jeton) async {
    await _appel('POST', '/v1/deconnexion', jeton: jeton);
  }

  @override
  Future<void> changerMotDePasse({required String jeton, required String ancien, required String nouveau}) async {
    await _appel('POST', '/v1/mot-de-passe', corps: <String, Object?>{'ancien': ancien, 'nouveau': nouveau}, jeton: jeton);
  }

  @override
  Future<void> supprimer({required String jeton, required String motDePasse}) async {
    await _appel('DELETE', '/v1/compte', corps: <String, Object?>{'mot_de_passe': motDePasse}, jeton: jeton);
  }

  @override
  Future<void> demanderReinitialisation({required String email, required String langue}) async {
    await _appel('POST', '/v1/mot-de-passe-oublie', corps: <String, Object?>{'email': email, 'langue': langue});
  }

  @override
  Future<void> reinitialiserMotDePasse({required String email, required String code, required String nouveau}) async {
    await _appel('POST', '/v1/mot-de-passe-reinitialiser', corps: <String, Object?>{'email': email, 'code': code, 'nouveau': nouveau});
  }
}
