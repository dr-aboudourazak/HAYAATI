import 'modeles.dart';

enum CodeErreurCompte {
  emailInvalide,
  nomInvalide,
  motDePasseFaible,
  emailDejaUtilise,
  identifiantsInvalides,
  nonConnecte,
  tropDeTentatives,
  compteDesactive,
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

/// Ce que le service d'identité sait faire. L'implémentation réelle (Firebase Auth) est dans services/ ; les tests utilisent une fausse.
/// La session est entièrement gérée par le service : il la garde sur le téléphone, la restaure hors ligne et la renouvelle.
abstract class ServiceComptes {
  /// Le compte connecté, ou null en visiteur : d'abord celui qui a été restauré au démarrage, puis à chaque changement (connexion,
  /// déconnexion, mise à jour du profil ou de la vérification de l'e-mail).
  Stream<Compte?> get changements;

  /// Le compte connecté à cet instant, ou null.
  Compte? get courant;

  /// Crée le compte, enregistre le nom et envoie l'e-mail de vérification dans [langue].
  Future<void> inscrire({required String email, required String motDePasse, required String nom, required String langue});

  Future<void> connecter({required String email, required String motDePasse});

  /// Vrai si le bouton « Continuer avec Google » peut être proposé (Android, avec l'identifiant de client Google configuré).
  bool get googleDisponible;

  /// Connexion ou inscription avec un compte Google. Rend `false` si la personne a fermé la fenêtre de Google sans choisir de compte (ce
  /// n'est pas une erreur) ; lève [ErreurCompte] pour tout autre problème.
  Future<bool> connecterAvecGoogle();

  Future<void> deconnecter();

  /// Envoie un e-mail avec un lien pour choisir un nouveau mot de passe. Ne révèle jamais si l'adresse a un compte.
  Future<void> demanderReinitialisation({required String email, required String langue});

  /// Change le mot de passe après avoir reconfirmé l'ancien.
  Future<void> changerMotDePasse({required String ancien, required String nouveau});

  /// Reconfirme l'identité (le mot de passe, ou Google pour un compte sans mot de passe : [motDePasse] est alors ignoré), supprime les
  /// données sur le serveur, puis le compte.
  Future<void> supprimer({String? motDePasse});

  Future<void> renvoyerVerification({required String langue});

  /// Relit le compte (pour voir passer la vérification de l'e-mail à vrai).
  Future<void> actualiser();

  /// Le jeton d'identité à présenter au serveur de données, ou null en visiteur.
  Future<String?> jeton();

  /// Présente le jeton d'identité au serveur de données, qui le vérifie et enregistre la personne. Vrai si le serveur l'a accepté. Ne lève jamais
  /// d'erreur : l'application reste utilisable sans le serveur (hors ligne, ou serveur non configuré).
  Future<bool> verifierServeur();
}

/// Service des comptes quand Firebase n'est pas configuré : l'application reste pleinement utilisable en visiteur, et toute tentative de
/// connexion répond proprement [CodeErreurCompte.serviceIndisponible].
class ServiceComptesIndisponible implements ServiceComptes {
  const ServiceComptesIndisponible();

  static const ErreurCompte _erreur = ErreurCompte(CodeErreurCompte.serviceIndisponible);

  @override
  Stream<Compte?> get changements => Stream<Compte?>.value(null);

  @override
  Compte? get courant => null;

  @override
  Future<void> inscrire({required String email, required String motDePasse, required String nom, required String langue}) async => throw _erreur;

  @override
  Future<void> connecter({required String email, required String motDePasse}) async => throw _erreur;

  @override
  bool get googleDisponible => false;

  @override
  Future<bool> connecterAvecGoogle() async => throw _erreur;

  @override
  Future<void> deconnecter() async {}

  @override
  Future<void> demanderReinitialisation({required String email, required String langue}) async => throw _erreur;

  @override
  Future<void> changerMotDePasse({required String ancien, required String nouveau}) async => throw _erreur;

  @override
  Future<void> supprimer({String? motDePasse}) async => throw _erreur;

  @override
  Future<void> renvoyerVerification({required String langue}) async => throw _erreur;

  @override
  Future<void> actualiser() async {}

  @override
  Future<String?> jeton() async => null;

  @override
  Future<bool> verifierServeur() async => false;
}
