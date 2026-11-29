import 'modeles.dart';

/// Où le téléphone garde la session entre deux lancements. L'implémentation réelle utilise le stockage sécurisé du système
/// (Keystore d'Android) ; la mémoire sert aux tests.
abstract class StockageSession {
  Future<SessionCompte?> lire();

  Future<void> ecrire(SessionCompte session);

  Future<void> effacer();
}

class StockageSessionMemoire implements StockageSession {
  StockageSessionMemoire([this._session]);

  SessionCompte? _session;

  @override
  Future<SessionCompte?> lire() async => _session;

  @override
  Future<void> ecrire(SessionCompte session) async => _session = session;

  @override
  Future<void> effacer() async => _session = null;
}
