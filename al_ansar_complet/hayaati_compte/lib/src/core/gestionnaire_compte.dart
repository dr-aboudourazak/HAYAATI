import 'dart:async';

import 'package:flutter/foundation.dart';

import 'modeles.dart';
import 'service_comptes.dart';
import 'stockage_session.dart';
import 'validation.dart';

/// L'état de la personne : visiteur (par défaut, tout reste sur le téléphone) ou connecté.
enum EtatCompte { initialisation, visiteur, connecte }

/// Garde l'état du compte pour toute l'application. Hors ligne d'abord : une session enregistrée garde la personne connectée même
/// sans réseau ; le serveur n'est interrogé qu'en arrière-plan, et seule une réponse « session inconnue » la ramène en visiteur.
class GestionnaireCompte extends ChangeNotifier {
  GestionnaireCompte({required this.service, required this.stockage, DateTime Function()? horloge}) : _horloge = horloge ?? DateTime.now;

  final ServiceComptes service;
  final StockageSession stockage;
  final DateTime Function() _horloge;

  EtatCompte _etat = EtatCompte.initialisation;
  SessionCompte? _session;
  bool _occupe = false;

  EtatCompte get etat => _etat;

  /// Le compte connecté, ou null en visiteur.
  Compte? get compte => _session?.compte;

  /// Vrai pendant une inscription ou une connexion : les écrans bloquent alors un second envoi.
  bool get occupe => _occupe;

  /// Faux quand aucune adresse de serveur n'est configurée : les écrans l'annoncent au lieu d'échouer.
  bool get serviceDisponible => service is! ServiceComptesIndisponible;

  void _passer(EtatCompte etat, SessionCompte? session) {
    _etat = etat;
    _session = session;
    notifyListeners();
  }

  /// À appeler une fois au démarrage de l'application.
  Future<void> demarrer() async {
    SessionCompte? stockee;
    try {
      stockee = await stockage.lire();
    } catch (_) {
      stockee = null; // stockage illisible (clé perdue après une restauration, par exemple) : on repart en visiteur
    }
    if (stockee == null || !stockee.session.expireLe.isAfter(_horloge().toUtc())) {
      if (stockee != null) await _effacerSansErreur();
      _passer(EtatCompte.visiteur, null);
      return;
    }
    _passer(EtatCompte.connecte, stockee);
    unawaited(_verifier(stockee));
  }

  Future<void> _verifier(SessionCompte s) async {
    try {
      final compte = await service.moi(s.session.jeton);
      if (_session?.session.jeton != s.session.jeton) return; // déconnecté entre-temps
      if (compte != s.compte) {
        final maj = SessionCompte(session: s.session, compte: compte);
        await _ecrireSansErreur(maj);
        _passer(EtatCompte.connecte, maj);
      }
    } on ErreurCompte catch (e) {
      if (e.code == CodeErreurCompte.nonConnecte && _session?.session.jeton == s.session.jeton) {
        await _effacerSansErreur();
        _passer(EtatCompte.visiteur, null);
      }
      // Réseau coupé ou serveur en panne : on reste connecté, on revérifiera au prochain démarrage.
    }
  }

  Future<void> _ecrireSansErreur(SessionCompte s) async {
    try {
      await stockage.ecrire(s);
    } catch (_) {
      // Stockage en panne : la personne reste connectée pour cette séance, elle devra se reconnecter au prochain lancement.
    }
  }

  Future<void> _effacerSansErreur() async {
    try {
      await stockage.effacer();
    } catch (_) {
      // Rien d'autre à faire : l'état en mémoire est déjà remis à zéro.
    }
  }

  Future<void> _ouvrir(Future<SessionCompte> Function() action) async {
    if (_occupe) return;
    _occupe = true;
    notifyListeners();
    try {
      final s = await action();
      await _ecrireSansErreur(s);
      _passer(EtatCompte.connecte, s);
    } finally {
      _occupe = false;
      notifyListeners();
    }
  }

  static ErreurCompte? _erreurDeValidation(ErreurValidation? e) => switch (e) {
        null => null,
        ErreurValidation.emailInvalide => const ErreurCompte(CodeErreurCompte.emailInvalide),
        ErreurValidation.nomInvalide => const ErreurCompte(CodeErreurCompte.nomInvalide),
        ErreurValidation.motDePasseFaible => const ErreurCompte(CodeErreurCompte.motDePasseFaible),
      };

  /// Crée le compte et ouvre la session. Lève [ErreurCompte] (règles non respectées, e-mail déjà pris, réseau...).
  Future<void> inscrire({required String email, required String motDePasse, required String nom}) => _ouvrir(() async {
        final e = normaliserEmail(email);
        final refus = _erreurDeValidation(validerEmail(e)) ?? _erreurDeValidation(validerNom(nom)) ?? _erreurDeValidation(validerMotDePasse(motDePasse, email: e));
        if (refus != null) throw refus;
        return service.inscrire(email: e, motDePasse: motDePasse, nom: nom.trim());
      });

  Future<void> connecter({required String email, required String motDePasse}) =>
      _ouvrir(() => service.connecter(email: normaliserEmail(email), motDePasse: motDePasse));

  /// Repasse en visiteur tout de suite, puis prévient le serveur. Hors ligne, le jeton local est déjà effacé : il expirera côté serveur.
  Future<void> deconnecter() async {
    final s = _session;
    if (s == null) return;
    _passer(EtatCompte.visiteur, null);
    await _effacerSansErreur();
    try {
      await service.deconnecter(s.session.jeton);
    } on ErreurCompte {
      // Hors ligne ou serveur indisponible : rien à faire de plus.
    }
  }

  Future<void> changerMotDePasse({required String ancien, required String nouveau}) async {
    final s = _session;
    if (s == null) throw const ErreurCompte(CodeErreurCompte.nonConnecte);
    final refus = _erreurDeValidation(validerMotDePasse(nouveau, email: s.compte.email));
    if (refus != null) throw refus;
    await service.changerMotDePasse(jeton: s.session.jeton, ancien: ancien, nouveau: nouveau);
  }

  /// Demande l'envoi du code par e-mail. Lève [ErreurCompte] seulement pour une adresse mal formée, un blocage (trop de demandes) ou un
  /// problème de réseau : jamais pour une adresse sans compte, que le serveur ne révèle pas.
  Future<void> demanderReinitialisation({required String email, required String langue}) async {
    final e = normaliserEmail(email);
    final refus = _erreurDeValidation(validerEmail(e));
    if (refus != null) throw refus;
    await service.demanderReinitialisation(email: e, langue: langue);
  }

  /// Change le mot de passe avec le code reçu. La personne n'est pas connectée par ce chemin : elle se connecte ensuite avec le nouveau.
  Future<void> reinitialiserMotDePasse({required String email, required String code, required String nouveau}) async {
    final e = normaliserEmail(email);
    final refus = _erreurDeValidation(validerEmail(e)) ?? _erreurDeValidation(validerMotDePasse(nouveau, email: e));
    if (refus != null) throw refus;
    if (!codeReinitialisationValide(code)) throw const ErreurCompte(CodeErreurCompte.codeInvalide);
    await service.reinitialiserMotDePasse(email: e, code: code.trim(), nouveau: nouveau);
  }

  /// Supprime le compte sur le serveur puis repasse en visiteur. Les données du téléphone ne sont pas touchées.
  Future<void> supprimerCompte({required String motDePasse}) async {
    final s = _session;
    if (s == null) throw const ErreurCompte(CodeErreurCompte.nonConnecte);
    await service.supprimer(jeton: s.session.jeton, motDePasse: motDePasse);
    await _effacerSansErreur();
    _passer(EtatCompte.visiteur, null);
  }
}
