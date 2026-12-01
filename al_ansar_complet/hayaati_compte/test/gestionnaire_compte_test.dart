import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hayaati_compte/hayaati_compte.dart';

const Compte _amina = Compte(id: 'u1', email: 'amina@exemple.tg', nom: 'Amina', emailVerifie: true);
const Compte _google = Compte(id: 'u2', email: 'fatou@exemple.tg', nom: 'Fatou', emailVerifie: true, aMotDePasse: false, aGoogle: true);

/// Un faux service d'identité : la session est un simple champ, les changements passent par un flux synchrone, les appels sont enregistrés.
class _FauxService implements ServiceComptes {
  _FauxService([Compte? depart]) : _courant = depart;

  late final StreamController<Compte?> _flux =
      StreamController<Compte?>.broadcast(sync: true, onListen: () => scheduleMicrotask(() => _flux.add(_courant)));
  Compte? _courant;
  ErreurCompte? panne;
  bool googleOk = true;
  bool googleAnnule = false;
  final List<String> appels = <String>[];
  int verificationsServeur = 0;
  Future<void>? attente;

  void publier(Compte? c) {
    _courant = c;
    _flux.add(c);
  }

  /// Comme Firebase : l'état restauré est annoncé dès qu'on écoute, puis chaque changement.
  @override
  Stream<Compte?> get changements => _flux.stream;

  @override
  Compte? get courant => _courant;

  @override
  Future<void> inscrire({required String email, required String motDePasse, required String nom, required String langue}) async {
    appels.add('inscrire:$email:$nom:$langue');
    await attente;
    if (panne != null) throw panne!;
    publier(Compte(id: 'u-nouveau', email: email, nom: nom));
  }

  @override
  Future<void> connecter({required String email, required String motDePasse}) async {
    appels.add('connecter:$email');
    await attente;
    if (panne != null) throw panne!;
    publier(_amina);
  }

  @override
  bool get googleDisponible => googleOk;

  @override
  Future<bool> connecterAvecGoogle() async {
    appels.add('google');
    if (panne != null) throw panne!;
    if (googleAnnule) return false;
    publier(_google);
    return true;
  }

  @override
  Future<void> deconnecter() async {
    appels.add('deconnecter');
    publier(null);
  }

  @override
  Future<void> demanderReinitialisation({required String email, required String langue}) async {
    appels.add('oubli:$email:$langue');
    if (panne != null) throw panne!;
  }

  @override
  Future<void> changerMotDePasse({required String ancien, required String nouveau}) async {
    appels.add('changer');
    if (panne != null) throw panne!;
  }

  @override
  Future<void> supprimer({String? motDePasse}) async {
    appels.add('supprimer:${motDePasse ?? 'sans-mot-de-passe'}');
    if (panne != null) throw panne!;
    if (googleAnnule) return;
    publier(null);
  }

  @override
  Future<void> renvoyerVerification({required String langue}) async => appels.add('verif:$langue');

  @override
  Future<void> actualiser() async {
    appels.add('actualiser');
    if (_courant != null) publier(Compte(id: _courant!.id, email: _courant!.email, nom: _courant!.nom, emailVerifie: true));
  }

  @override
  Future<String?> jeton() async => _courant == null ? null : 'jeton-de-${_courant!.id}';

  @override
  Future<bool> verifierServeur() async {
    verificationsServeur++;
    return true;
  }
}

void main() {
  late _FauxService service;
  GestionnaireCompte creer() => GestionnaireCompte(service: service);
  setUp(() => service = _FauxService());

  group('Démarrage', () {
    test('sans session : visiteur après le premier événement', () async {
      final g = creer();
      expect(g.etat, EtatCompte.initialisation);
      await g.demarrer();
      expect(g.etat, EtatCompte.visiteur);
      expect(g.compte, isNull);
    });

    test('session restaurée par le service (même hors ligne) : connecté tout de suite', () async {
      service = _FauxService(_amina);
      final g = creer();
      await g.demarrer();
      expect(g.etat, EtatCompte.connecte);
      expect(g.compte, _amina);
    });

    test('le service annonce une déconnexion venue d\'ailleurs (session révoquée) : visiteur', () async {
      service = _FauxService(_amina);
      final g = creer();
      await g.demarrer();
      service.publier(null);
      expect(g.etat, EtatCompte.visiteur);
    });

    test('mise à jour du compte (e-mail vérifié) : suivie et signalée aux écrans', () async {
      service = _FauxService(const Compte(id: 'u1', email: 'amina@exemple.tg', nom: 'Amina'));
      final g = creer();
      await g.demarrer();
      var prevenu = 0;
      g.addListener(() => prevenu++);
      expect(g.compte!.emailVerifie, isFalse);
      await g.actualiser();
      expect(g.compte!.emailVerifie, isTrue);
      expect(prevenu, greaterThan(0));
    });

    test('un flux en erreur ne bloque pas le démarrage : visiteur', () async {
      final g = GestionnaireCompte(service: _ServiceEnErreur());
      await g.demarrer();
      await Future<void>.delayed(Duration.zero);
      expect(g.etat, EtatCompte.visiteur);
    });
  });

  group('Inscription et connexion', () {
    test('inscription : validée côté application, e-mail normalisé, langue transmise', () async {
      final g = creer();
      await g.demarrer();
      await g.inscrire(email: '  Amina@Exemple.TG ', motDePasse: 'Zakat-et-Salat-2026', nom: ' Amina ', langue: 'ar');
      expect(g.etat, EtatCompte.connecte);
      expect(service.appels, <String>['inscrire:amina@exemple.tg:Amina:ar']);
    });

    test('une règle non respectée est refusée sans appeler le service', () async {
      final g = creer();
      await g.demarrer();
      await expectLater(g.inscrire(email: 'amina@exemple.tg', motDePasse: 'court1', nom: 'Amina', langue: 'fr'),
          throwsA(isA<ErreurCompte>().having((e) => e.code, 'code', CodeErreurCompte.motDePasseFaible)));
      await expectLater(g.inscrire(email: 'pas-un-email', motDePasse: 'Zakat-et-Salat-2026', nom: 'Amina', langue: 'fr'),
          throwsA(isA<ErreurCompte>().having((e) => e.code, 'code', CodeErreurCompte.emailInvalide)));
      expect(service.appels, isEmpty);
      expect(g.etat, EtatCompte.visiteur);
    });

    test('connexion refusée : reste visiteur, l\'erreur remonte, plus occupé', () async {
      service.panne = const ErreurCompte(CodeErreurCompte.identifiantsInvalides);
      final g = creer();
      await g.demarrer();
      await expectLater(g.connecter(email: 'amina@exemple.tg', motDePasse: 'faux-faux-faux'),
          throwsA(isA<ErreurCompte>().having((e) => e.code, 'code', CodeErreurCompte.identifiantsInvalides)));
      expect(g.etat, EtatCompte.visiteur);
      expect(g.occupe, isFalse);
    });

    test('un second envoi pendant le premier est ignoré', () async {
      final libere = Completer<void>();
      service.attente = libere.future;
      final g = creer();
      await g.demarrer();
      final premier = g.connecter(email: 'amina@exemple.tg', motDePasse: 'Zakat-et-Salat-2026');
      await Future<void>.delayed(Duration.zero);
      expect(g.occupe, isTrue);
      await g.connecter(email: 'amina@exemple.tg', motDePasse: 'Zakat-et-Salat-2026');
      libere.complete();
      await premier;
      expect(service.appels.where((a) => a.startsWith('connecter')).length, 1);
      expect(g.etat, EtatCompte.connecte);
    });
  });

  group('Google', () {
    test('disponibilité transmise par le service', () {
      service.googleOk = false;
      expect(creer().googleDisponible, isFalse);
      service.googleOk = true;
      expect(creer().googleDisponible, isTrue);
    });

    test('connexion réussie : connecté, sans mot de passe', () async {
      final g = creer();
      await g.demarrer();
      expect(await g.connecterAvecGoogle(), isTrue);
      expect(g.etat, EtatCompte.connecte);
      expect(g.compte!.aMotDePasse, isFalse);
      expect(g.compte!.aGoogle, isTrue);
    });

    test('fenêtre Google fermée : pas d\'erreur, toujours visiteur', () async {
      service.googleAnnule = true;
      final g = creer();
      await g.demarrer();
      expect(await g.connecterAvecGoogle(), isFalse);
      expect(g.etat, EtatCompte.visiteur);
      expect(g.occupe, isFalse);
    });

    test('un problème de configuration remonte comme erreur', () async {
      service.panne = const ErreurCompte(CodeErreurCompte.serviceIndisponible);
      final g = creer();
      await g.demarrer();
      await expectLater(g.connecterAvecGoogle(), throwsA(isA<ErreurCompte>()));
    });
  });

  group('Mot de passe oublié', () {
    test('la demande normalise l\'adresse et transmet la langue', () async {
      final g = creer();
      await g.demarrer();
      await g.demanderReinitialisation(email: '  Fatou@Exemple.TG ', langue: 'ar');
      expect(service.appels, <String>['oubli:fatou@exemple.tg:ar']);
    });

    test('une adresse mal formée est refusée sans appeler le service', () async {
      final g = creer();
      await g.demarrer();
      await expectLater(g.demanderReinitialisation(email: 'pas-un-email', langue: 'fr'),
          throwsA(isA<ErreurCompte>().having((e) => e.code, 'code', CodeErreurCompte.emailInvalide)));
      expect(service.appels, isEmpty);
    });
  });

  group('Compte connecté', () {
    test('déconnexion : visiteur tout de suite', () async {
      service = _FauxService(_amina);
      final g = creer();
      await g.demarrer();
      await g.deconnecter();
      expect(g.etat, EtatCompte.visiteur);
    });

    test('changer le mot de passe : un mot de passe faible est refusé sans appeler le service', () async {
      service = _FauxService(_amina);
      final g = creer();
      await g.demarrer();
      await expectLater(g.changerMotDePasse(ancien: 'Zakat-et-Salat-2026', nouveau: 'court'), throwsA(isA<ErreurCompte>()));
      expect(service.appels, isEmpty);
      await g.changerMotDePasse(ancien: 'Zakat-et-Salat-2026', nouveau: 'Un-autre-mot-de-passe-7');
      expect(service.appels, <String>['changer']);
    });

    test('suppression : repasse en visiteur ; un refus du service laisse tout en place', () async {
      service = _FauxService(_amina);
      final g = creer();
      await g.demarrer();
      service.panne = const ErreurCompte(CodeErreurCompte.identifiantsInvalides);
      await expectLater(g.supprimerCompte(motDePasse: 'faux-faux-faux'), throwsA(isA<ErreurCompte>()));
      expect(g.etat, EtatCompte.connecte);
      service.panne = null;
      await g.supprimerCompte(motDePasse: 'Zakat-et-Salat-2026');
      expect(g.etat, EtatCompte.visiteur);
    });

    test('compte Google : suppression sans mot de passe ; fenêtre Google fermée, le compte reste', () async {
      service = _FauxService(_google);
      final g = creer();
      await g.demarrer();
      service.googleAnnule = true;
      await g.supprimerCompte();
      expect(g.etat, EtatCompte.connecte, reason: 'rien n\'a été supprimé');
      service.googleAnnule = false;
      await g.supprimerCompte();
      expect(g.etat, EtatCompte.visiteur);
      expect(service.appels.last, 'supprimer:sans-mot-de-passe');
    });

    test('sans session : changer le mot de passe ou supprimer lève nonConnecte', () async {
      final g = creer();
      await g.demarrer();
      await expectLater(g.supprimerCompte(motDePasse: 'x'), throwsA(isA<ErreurCompte>().having((e) => e.code, 'code', CodeErreurCompte.nonConnecte)));
      await expectLater(g.renvoyerVerification(langue: 'fr'), throwsA(isA<ErreurCompte>()));
    });

    test('le jeton d\'identité n\'existe qu\'une fois connecté', () async {
      final g = creer();
      await g.demarrer();
      expect(await g.jeton(), isNull);
      await g.connecter(email: 'amina@exemple.tg', motDePasse: 'Zakat-et-Salat-2026');
      expect(await g.jeton(), 'jeton-de-u1');
    });
  });

  group('Serveur de données', () {
    test('le serveur est prévenu une fois par nouvelle session, pas à chaque mise à jour du compte', () async {
      final g = creer();
      await g.demarrer();
      expect(service.verificationsServeur, 0, reason: 'visiteur : rien à vérifier');
      await g.connecter(email: 'amina@exemple.tg', motDePasse: 'Zakat-et-Salat-2026');
      expect(service.verificationsServeur, 1);
      await g.actualiser();
      expect(service.verificationsServeur, 1, reason: 'même personne, même session');
      await g.deconnecter();
      await g.connecter(email: 'amina@exemple.tg', motDePasse: 'Zakat-et-Salat-2026');
      expect(service.verificationsServeur, 2);
    });

    test('session restaurée au démarrage : le serveur est prévenu aussi', () async {
      service = _FauxService(_amina);
      final g = creer();
      await g.demarrer();
      expect(service.verificationsServeur, 1);
    });
  });

  test('service indisponible (Firebase non configuré) : visiteur pleinement utilisable, connexion refusée proprement', () async {
    final g = GestionnaireCompte(service: const ServiceComptesIndisponible());
    await g.demarrer();
    expect(g.serviceDisponible, isFalse);
    expect(g.googleDisponible, isFalse);
    expect(g.etat, EtatCompte.visiteur);
    await expectLater(g.connecter(email: 'amina@exemple.tg', motDePasse: 'Zakat-et-Salat-2026'),
        throwsA(isA<ErreurCompte>().having((e) => e.code, 'code', CodeErreurCompte.serviceIndisponible)));
  });
}

class _ServiceEnErreur extends _FauxService {
  @override
  Stream<Compte?> get changements => Stream<Compte?>.error(StateError('Firebase injoignable'));
}
