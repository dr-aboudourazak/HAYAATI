/// Ce que le verrou demande à l'empreinte ou au visage de l'appareil. Dart pur : la vraie implémentation (local_auth) est dans
/// services/biometrie_locale.dart, les essais utilisent un faux.
library;

abstract class Biometrie {
  /// Vrai si l'appareil a un capteur et au moins une empreinte ou un visage enregistré.
  Future<bool> disponible();

  /// Affiche la boîte du système. Vrai seulement si la personne est reconnue ; faux si elle annule, échoue, ou si l'appareil refuse.
  Future<bool> authentifier(String raison);
}

/// Pas de biométrie (Windows sans Hello, tests, appareil sans capteur).
class BiometrieAbsente implements Biometrie {
  const BiometrieAbsente();

  @override
  Future<bool> disponible() async => false;

  @override
  Future<bool> authentifier(String raison) async => false;
}
