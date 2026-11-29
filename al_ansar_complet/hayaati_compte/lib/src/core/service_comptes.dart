import 'modeles.dart';

enum CodeErreurCompte {
  emailInvalide,
  nomInvalide,
  motDePasseFaible,
  emailDejaUtilise,
  identifiantsInvalides,
  nonConnecte,
  tropDeTentatives,
  codeInvalide,
  reseau,
  serveur,
  serviceIndisponible,
}

/// Une erreur que l'écran sait afficher dans la langue de la personne (voir textes_compte.dart).
class ErreurCompte implements Exception {
  const ErreurCompte(this.code);

  final CodeErreurCompte code;

  @override
  String toString() => 'ErreurCompte($code)';
}

/// Ce que le serveur de comptes sait faire. L'implémentation réelle (HTTP) est dans services/ ; les tests utilisent une fausse.
abstract class ServiceComptes {
  Future<SessionCompte> inscrire({required String email, required String motDePasse, required String nom});

  Future<SessionCompte> connecter({required String email, required String motDePasse});

  /// Le compte de la session [jeton] ; [ErreurCompte] avec [CodeErreurCompte.nonConnecte] si le serveur ne la reconnaît plus.
  Future<Compte> moi(String jeton);

  Future<void> deconnecter(String jeton);

  Future<void> changerMotDePasse({required String jeton, required String ancien, required String nouveau});

  Future<void> supprimer({required String jeton, required String motDePasse});

  /// Demande l'envoi d'un code à 6 chiffres par e-mail. Le serveur répond de la même façon que l'adresse ait un compte ou non :
  /// l'application ne peut donc pas le savoir, et ne doit pas le laisser croire.
  Future<void> demanderReinitialisation({required String email, required String langue});

  /// Change le mot de passe avec le code reçu. Tous les appareils sont déconnectés. [CodeErreurCompte.codeInvalide] si le code est
  /// faux, expiré ou épuisé (5 essais).
  Future<void> reinitialiserMotDePasse({required String email, required String code, required String nouveau});
}

/// Service des comptes quand aucune adresse de serveur n'est configurée : l'application reste pleinement utilisable en visiteur, et
/// toute tentative de connexion répond proprement [CodeErreurCompte.serviceIndisponible].
class ServiceComptesIndisponible implements ServiceComptes {
  const ServiceComptesIndisponible();

  static const ErreurCompte _erreur = ErreurCompte(CodeErreurCompte.serviceIndisponible);

  @override
  Future<SessionCompte> inscrire({required String email, required String motDePasse, required String nom}) async => throw _erreur;

  @override
  Future<SessionCompte> connecter({required String email, required String motDePasse}) async => throw _erreur;

  @override
  Future<Compte> moi(String jeton) async => throw _erreur;

  @override
  Future<void> deconnecter(String jeton) async => throw _erreur;

  @override
  Future<void> changerMotDePasse({required String jeton, required String ancien, required String nouveau}) async => throw _erreur;

  @override
  Future<void> supprimer({required String jeton, required String motDePasse}) async => throw _erreur;

  @override
  Future<void> demanderReinitialisation({required String email, required String langue}) async => throw _erreur;

  @override
  Future<void> reinitialiserMotDePasse({required String email, required String code, required String nouveau}) async => throw _erreur;
}
