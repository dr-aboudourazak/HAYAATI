import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/verrou_prive.dart';

/// L'état du verrou dans le stockage sécurisé du système (Keystore d'Android) : un verrou par compte, jamais de code en clair. Si le
/// stockage ne répond pas (clé perdue après une restauration, par exemple), la lecture rend « pas de verrou » : la personne en crée un
/// nouveau, ce qui correspond à un espace privé vierge.
class StockageVerrouSecurise implements StockageSecretVerrou {
  StockageVerrouSecurise({required String uid, FlutterSecureStorage? stockage})
      : _cle = 'hayaati_verrou_v1_$uid',
        _stockage = stockage ?? const FlutterSecureStorage() {
    if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(uid)) throw ArgumentError.value(uid, 'uid', 'identifiant de compte invalide');
  }

  final String _cle;
  final FlutterSecureStorage _stockage;

  @override
  Future<String?> lire() async {
    try {
      return await _stockage.read(key: _cle);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> ecrire(String valeur) => _stockage.write(key: _cle, value: valeur);

  @override
  Future<void> effacer() async {
    try {
      await _stockage.delete(key: _cle);
    } catch (_) {
      // Rien à effacer ou stockage indisponible : sans conséquence.
    }
  }
}
