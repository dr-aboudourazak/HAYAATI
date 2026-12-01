import 'dart:async';

import 'package:flutter/foundation.dart';

import 'modeles.dart';
import 'service_comptes.dart';
import 'validation.dart';

/// L'état de la personne : visiteur (par défaut, tout reste sur le téléphone) ou connecté.
enum EtatCompte { initialisation, visiteur, connecte }

/// Garde l'état du compte pour toute l'application. Hors ligne d'abord : le service d'identité restaure la session sur le téléphone sans
/// réseau, donc une personne connectée l'est dès le démarrage, même sans connexion. L'état suit les changements annoncés par le service.
class GestionnaireCompte extends ChangeNotifier {
  GestionnaireCompte({required this.service});

  final ServiceComptes service;

  EtatCompte _etat = EtatCompte.initialisation;
  Compte? _compte;
  bool _occupe = false;
  StreamSubscription<Compte?>? _abonnement;

  EtatCompte get etat => _etat;

  /// Le compte connecté, ou null en visiteur.
  Compte? get compte => _compte;

  /// Vrai pendant une inscription ou une connexion : les écrans bloquent alors un second envoi.
  bool get occupe => _occupe;

  /// Faux quand Firebase n'est pas configuré : les écrans l'annoncent au lieu d'échouer.
  bool get serviceDisponible => service is! ServiceComptesIndisponible;

  void _passer(Compte? compte) {
    final etat = compte == null ? EtatCompte.visiteur : EtatCompte.connecte;
    if (etat == _etat && compte == _compte) return;
    final nouvelleSession = compte != null && compte.id != _compte?.id;
    _etat = etat;
    _compte = compte;
    notifyListeners();
    // À chaque nouvelle connexion (ou session restaurée au démarrage), le serveur de données vérifie le jeton et enregistre la personne.
    if (nouvelleSession) unawaited(service.verifierServeur());
  }

  /// À appeler une fois au démarrage de l'application. Rend la main quand l'état est connu (le service annonce d'abord la session restaurée
  /// sur le téléphone) ; au bout de cinq secondes sans réponse, on repart en visiteur sans bloquer, et un état annoncé plus tard sera suivi.
  Future<void> demarrer() async {
    await _abonnement?.cancel();
    final premier = Completer<void>();
    void connu() {
      if (!premier.isCompleted) premier.complete();
    }

    _abonnement = service.changements.listen(
      (c) {
        _passer(c);
        connu();
      },
      onError: (Object _) {
        if (_etat == EtatCompte.initialisation) _passer(null);
        connu();
      },
    );
    await premier.future.timeout(const Duration(seconds: 5), onTimeout: () {
      if (_etat == EtatCompte.initialisation) _passer(null);
    });
  }

  @override
  void dispose() {
    unawaited(_abonnement?.cancel());
    super.dispose();
  }

  static ErreurCompte? _erreurDeValidation(ErreurValidation? e) => switch (e) {
        null => null,
        ErreurValidation.emailInvalide => const ErreurCompte(CodeErreurCompte.emailInvalide),
        ErreurValidation.nomInvalide => const ErreurCompte(CodeErreurCompte.nomInvalide),
        ErreurValidation.motDePasseFaible => const ErreurCompte(CodeErreurCompte.motDePasseFaible),
      };

  Future<void> _ouvrir(Future<void> Function() action) async {
    if (_occupe) return;
    _occupe = true;
    notifyListeners();
    try {
      await action();
      _passer(service.courant);
    } finally {
      _occupe = false;
      notifyListeners();
    }
  }

  /// Crée le compte, envoie l'e-mail de vérification dans [langue] et connecte la personne. Lève [ErreurCompte] (règle non respectée, e-mail déjà
  /// pris, réseau...).
  Future<void> inscrire({required String email, required String motDePasse, required String nom, required String langue}) => _ouvrir(() async {
        final e = normaliserEmail(email);
        final refus = _erreurDeValidation(validerEmail(e)) ?? _erreurDeValidation(validerNom(nom)) ?? _erreurDeValidation(validerMotDePasse(motDePasse, email: e));
        if (refus != null) throw refus;
        await service.inscrire(email: e, motDePasse: motDePasse, nom: nom.trim(), langue: langue);
      });

  Future<void> connecter({required String email, required String motDePasse}) =>
      _ouvrir(() => service.connecter(email: normaliserEmail(email), motDePasse: motDePasse));

  /// Vrai si l'application peut proposer « Continuer avec Google ».
  bool get googleDisponible => service.googleDisponible;

  /// Connexion ou inscription avec Google. Rend `false` si la personne a fermé la fenêtre de Google sans choisir de compte.
  Future<bool> connecterAvecGoogle() async {
    var connecte = false;
    await _ouvrir(() async => connecte = await service.connecterAvecGoogle());
    return connecte;
  }

  Future<void> deconnecter() async {
    await service.deconnecter();
    _passer(service.courant);
  }

  /// Demande l'e-mail avec le lien pour choisir un nouveau mot de passe. Lève [ErreurCompte] seulement pour une adresse mal formée, un blocage
  /// (trop de demandes) ou un problème de réseau : jamais pour une adresse sans compte, que personne ne doit pouvoir deviner.
  Future<void> demanderReinitialisation({required String email, required String langue}) async {
    final e = normaliserEmail(email);
    final refus = _erreurDeValidation(validerEmail(e));
    if (refus != null) throw refus;
    await service.demanderReinitialisation(email: e, langue: langue);
  }

  Future<void> changerMotDePasse({required String ancien, required String nouveau}) async {
    final c = _compte;
    if (c == null) throw const ErreurCompte(CodeErreurCompte.nonConnecte);
    final refus = _erreurDeValidation(validerMotDePasse(nouveau, email: c.email));
    if (refus != null) throw refus;
    await service.changerMotDePasse(ancien: ancien, nouveau: nouveau);
  }

  /// Supprime le compte (et ses données sur le serveur) puis repasse en visiteur. Les données du téléphone ne sont pas touchées. Pour un
  /// compte sans mot de passe (Google seulement), [motDePasse] n'est pas utilisé : Google redemande l'identité.
  Future<void> supprimerCompte({String? motDePasse}) async {
    if (_compte == null) throw const ErreurCompte(CodeErreurCompte.nonConnecte);
    await service.supprimer(motDePasse: motDePasse);
    _passer(service.courant);
  }

  Future<void> renvoyerVerification({required String langue}) async {
    if (_compte == null) throw const ErreurCompte(CodeErreurCompte.nonConnecte);
    await service.renvoyerVerification(langue: langue);
  }

  /// Relit le compte : après avoir ouvert le lien de vérification reçu par e-mail, la vérification passe à vrai.
  Future<void> actualiser() async {
    await service.actualiser();
    _passer(service.courant);
  }

  /// Le jeton d'identité pour le serveur de données, ou null en visiteur.
  Future<String?> jeton() => service.jeton();
}
