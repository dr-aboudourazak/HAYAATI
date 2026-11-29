import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/modeles.dart';
import '../core/stockage_session.dart';

/// La session dans le stockage sécurisé du système (Keystore d'Android) : le jeton n'est jamais écrit en clair dans les préférences
/// ni dans un fichier de l'application. Une lecture qui échoue (clé perdue après une restauration, données abîmées) efface
/// l'entrée et rend « pas de session » : la personne repasse simplement en visiteur.
class StockageSessionSecurise implements StockageSession {
  StockageSessionSecurise({FlutterSecureStorage? stockage}) : _stockage = stockage ?? const FlutterSecureStorage();

  static const String _cle = 'hayaati_session_v1';
  final FlutterSecureStorage _stockage;

  @override
  Future<SessionCompte?> lire() async {
    try {
      final brut = await _stockage.read(key: _cle);
      if (brut == null) return null;
      return SessionCompte.depuisJson(jsonDecode(brut) as Map<String, dynamic>);
    } catch (_) {
      await effacer();
      return null;
    }
  }

  @override
  Future<void> ecrire(SessionCompte session) => _stockage.write(key: _cle, value: jsonEncode(session.toJson()));

  @override
  Future<void> effacer() async {
    try {
      await _stockage.delete(key: _cle);
    } catch (_) {
      // Rien à effacer ou stockage indisponible : sans conséquence.
    }
  }
}
