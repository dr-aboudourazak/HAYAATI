import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hayaati_compte/hayaati_compte.dart';

const Compte _amina = Compte(id: 'c1', email: 'amina@exemple.tg', nom: 'Amina');

SessionCompte _session({int jours = 30, DateTime? maintenant}) => SessionCompte(
      session: Session(jeton: 'jeton-$jours', expireLe: (maintenant ?? DateTime.now()).toUtc().add(Duration(days: jours))),
      compte: _amina,
    );

/// Un faux serveur : comportement réglable, appels enregistrés.
class _FauxService implements ServiceComptes {
  ErreurCompte? panne;
  ErreurCompte? panneMoi;
  Compte compteRendu = _amina;
  final List<String> appels = <String>[];
  Future<void>? attente;

  @override
  Future<SessionCompte> inscrire({required String email, required String motDePasse, required String nom}) async {
    appels.add('inscrire:$email:$nom');
    await attente;
    if (panne != null) throw panne!;
    return _session();
  }

  @override
  Future<SessionCompte> connecter({required String email, required String motDePasse}) async {
    appels.add('connecter:$email');
    await attente;
    if (panne != null) throw panne!;
    return _session();
  }

  @override
  Future<Compte> moi(String jeton) async {
    appels.add('moi');
    if (panneMoi != null) throw panneMoi!;
    return compteRendu;
  }

  @override
  Future<void> deconnecter(String jeton) async {
    appels.add('deconnecter');
    if (panne != null) throw panne!;
  }

  @override
  Future<void> changerMotDePasse({required String jeton, required String ancien, required String nouveau}) async {
    appels.add('changer');
    if (panne != null) throw panne!;
  }

  @override
  Future<void> supprimer({required String jeton, required String motDePasse}) async {
    appels.add('supprimer');
    if (panne != null) throw panne!;
  }

  @override
  Future<void> demanderReinitialisation({required String email, required String langue}) async {
    appels.add('oubli:$email:$langue');
    if (panne != null) throw panne!;
  }

  @override
  Future<void> reinitialiserMotDePasse({required String email, required String code, required String nouveau}) async {
    appels.add('reinit:$email:$code');
    if (panne != null) throw panne!;
  }
}

/// Un stockage qui tombe en panne à la demande.
class _StockageCasse implements StockageSession {
  @override
  Future<SessionCompte?> lire() async => throw StateError('clé perdue');

  @override
  Future<void> ecrire(SessionCompte session) async => throw StateError('stockage plein');

  @override
  Future<void> effacer() async => throw StateError('stockage indisponible');
}

void main() {
  late _FauxService service;
  late StockageSessionMemoire stockage;

  GestionnaireCompte creer({DateTime Function()? horloge}) => GestionnaireCompte(service: service, stockage: stockage, horloge: horloge);

  setUp(() {
    service = _FauxService();
    stockage = StockageSessionMemoire();
  });

  group('Démarrage', () {
    test('sans session : visiteur', () async {
      final g = creer();
      expect(g.etat, EtatCompte.initialisation);
      await g.demarrer();
      expect(g.etat, EtatCompte.visiteur);
      expect(g.compte, isNull);
      expect(service.appels, isEmpty);
    });

    test('avec une session valide : connecté tout de suite, hors ligne d\'abord, puis vérifié', () async {
      await stockage.ecrire(_session());
      service.panneMoi = const ErreurCompte(CodeErreurCompte.reseau);
      final g = creer();
      await g.demarrer();
      expect(g.etat, EtatCompte.connecte);
      expect(g.compte, _amina);
      await Future<void>.delayed(Duration.zero);
      expect(g.etat, EtatCompte.connecte, reason: 'le réseau coupé ne déconnecte pas');
    });

    test('session expirée : effacée, visiteur', () async {
      await stockage.ecrire(_session(jours: -1));
      final g = creer();
      await g.demarrer();
      expect(g.etat, EtatCompte.visiteur);
      expect(await stockage.lire(), isNull);
    });

    test('le serveur ne reconnaît plus la session : visiteur et jeton effacé', () async {
      await stockage.ecrire(_session());
      service.panneMoi = const ErreurCompte(CodeErreurCompte.nonConnecte);
      final g = creer();
      await g.demarrer();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(g.etat, EtatCompte.visiteur);
      expect(await stockage.lire(), isNull);
    });

    test('le serveur renvoie un nom modifié : il est repris et enregistré', () async {
      await stockage.ecrire(_session());
      service.compteRendu = const Compte(id: 'c1', email: 'amina@exemple.tg', nom: 'Amina T.');
      final g = creer();
      await g.demarrer();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(g.compte!.nom, 'Amina T.');
      expect((await stockage.lire())!.compte.nom, 'Amina T.');
    });

    test('stockage illisible : visiteur, sans exception', () async {
      final g = GestionnaireCompte(service: service, stockage: _StockageCasse());
      await g.demarrer();
      expect(g.etat, EtatCompte.visiteur);
    });
  });

  group('Inscription et connexion', () {
    test('inscription : validée côté client, e-mail normalisé, session enregistrée', () async {
      final g = creer();
      await g.demarrer();
      await g.inscrire(email: '  Amina@Exemple.TG ', motDePasse: 'Zakat-et-Salat-2026', nom: ' Amina ');
      expect(g.etat, EtatCompte.connecte);
      expect(service.appels, <String>['inscrire:amina@exemple.tg:Amina']);
      expect(await stockage.lire(), isNotNull);
    });

    test('inscription : une règle non respectée est refusée sans appeler le serveur', () async {
      final g = creer();
      await g.demarrer();
      await expectLater(g.inscrire(email: 'amina@exemple.tg', motDePasse: 'court1', nom: 'Amina'),
          throwsA(isA<ErreurCompte>().having((e) => e.code, 'code', CodeErreurCompte.motDePasseFaible)));
      await expectLater(g.inscrire(email: 'pas-un-email', motDePasse: 'Zakat-et-Salat-2026', nom: 'Amina'),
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
      final libere = _Verrou();
      service.attente = libere.futur;
      final g = creer();
      await g.demarrer();
      final premier = g.connecter(email: 'amina@exemple.tg', motDePasse: 'Zakat-et-Salat-2026');
      await Future<void>.delayed(Duration.zero);
      expect(g.occupe, isTrue);
      await g.connecter(email: 'amina@exemple.tg', motDePasse: 'Zakat-et-Salat-2026');
      libere.ouvrir();
      await premier;
      expect(service.appels.where((a) => a.startsWith('connecter')).length, 1);
    });

    test('stockage en panne après une connexion réussie : la personne reste connectée pour la séance', () async {
      final g = GestionnaireCompte(service: service, stockage: _StockageCasse());
      await g.demarrer();
      await g.connecter(email: 'amina@exemple.tg', motDePasse: 'Zakat-et-Salat-2026');
      expect(g.etat, EtatCompte.connecte);
    });
  });

  group('Déconnexion, mot de passe, suppression', () {
    test('déconnexion : visiteur tout de suite, jeton effacé, même si le serveur est injoignable', () async {
      await stockage.ecrire(_session());
      final g = creer();
      await g.demarrer();
      service.panne = const ErreurCompte(CodeErreurCompte.reseau);
      await g.deconnecter();
      expect(g.etat, EtatCompte.visiteur);
      expect(await stockage.lire(), isNull);
    });

    test('changer le mot de passe : un mot de passe faible est refusé sans appeler le serveur', () async {
      await stockage.ecrire(_session());
      final g = creer();
      await g.demarrer();
      service.appels.clear();
      await expectLater(g.changerMotDePasse(ancien: 'Zakat-et-Salat-2026', nouveau: 'court'), throwsA(isA<ErreurCompte>()));
      expect(service.appels, isEmpty);
      await g.changerMotDePasse(ancien: 'Zakat-et-Salat-2026', nouveau: 'Un-autre-mot-de-passe-7');
      expect(service.appels, <String>['changer']);
    });

    test('suppression : repasse en visiteur et efface la session ; un refus du serveur laisse tout en place', () async {
      await stockage.ecrire(_session());
      final g = creer();
      await g.demarrer();
      service.panne = const ErreurCompte(CodeErreurCompte.identifiantsInvalides);
      await expectLater(g.supprimerCompte(motDePasse: 'faux-faux-faux'), throwsA(isA<ErreurCompte>()));
      expect(g.etat, EtatCompte.connecte);
      service.panne = null;
      await g.supprimerCompte(motDePasse: 'Zakat-et-Salat-2026');
      expect(g.etat, EtatCompte.visiteur);
      expect(await stockage.lire(), isNull);
    });

    test('sans session : changer le mot de passe ou supprimer lève nonConnecte', () async {
      final g = creer();
      await g.demarrer();
      await expectLater(g.supprimerCompte(motDePasse: 'x'), throwsA(isA<ErreurCompte>().having((e) => e.code, 'code', CodeErreurCompte.nonConnecte)));
    });
  });

  group('Mot de passe oublié', () {
    test('la demande normalise l\'adresse et transmet la langue', () async {
      final g = creer();
      await g.demarrer();
      await g.demanderReinitialisation(email: '  Fatou@Exemple.TG ', langue: 'ar');
      expect(service.appels, <String>['oubli:fatou@exemple.tg:ar']);
    });

    test('une adresse mal formée est refusée sans appeler le serveur', () async {
      final g = creer();
      await g.demarrer();
      await expectLater(g.demanderReinitialisation(email: 'pas-un-email', langue: 'fr'),
          throwsA(isA<ErreurCompte>().having((e) => e.code, 'code', CodeErreurCompte.emailInvalide)));
      expect(service.appels, isEmpty);
    });

    test('la réinitialisation refuse un code mal formé ou un mot de passe faible avant tout appel', () async {
      final g = creer();
      await g.demarrer();
      await expectLater(g.reinitialiserMotDePasse(email: 'fatou@exemple.tg', code: '12ab56', nouveau: 'Un-autre-mot-de-passe-7'),
          throwsA(isA<ErreurCompte>().having((e) => e.code, 'code', CodeErreurCompte.codeInvalide)));
      await expectLater(g.reinitialiserMotDePasse(email: 'fatou@exemple.tg', code: '123456', nouveau: 'court'),
          throwsA(isA<ErreurCompte>().having((e) => e.code, 'code', CodeErreurCompte.motDePasseFaible)));
      expect(service.appels, isEmpty);
    });

    test('code correct : un seul appel, avec le code sans espaces ; la personne n\'est pas connectée pour autant', () async {
      final g = creer();
      await g.demarrer();
      await g.reinitialiserMotDePasse(email: 'Fatou@Exemple.TG', code: ' 123456 ', nouveau: 'Un-autre-mot-de-passe-7');
      expect(service.appels, <String>['reinit:fatou@exemple.tg:123456']);
      expect(g.etat, EtatCompte.visiteur);
    });

    test('un refus du serveur (code faux ou expiré) remonte tel quel', () async {
      service.panne = const ErreurCompte(CodeErreurCompte.codeInvalide);
      final g = creer();
      await g.demarrer();
      await expectLater(g.reinitialiserMotDePasse(email: 'fatou@exemple.tg', code: '123456', nouveau: 'Un-autre-mot-de-passe-7'),
          throwsA(isA<ErreurCompte>().having((e) => e.code, 'code', CodeErreurCompte.codeInvalide)));
    });
  });

  test('service indisponible : visiteur pleinement utilisable, connexion refusée proprement', () async {
    final g = GestionnaireCompte(service: const ServiceComptesIndisponible(), stockage: stockage);
    await g.demarrer();
    expect(g.serviceDisponible, isFalse);
    expect(g.etat, EtatCompte.visiteur);
    await expectLater(g.connecter(email: 'amina@exemple.tg', motDePasse: 'Zakat-et-Salat-2026'),
        throwsA(isA<ErreurCompte>().having((e) => e.code, 'code', CodeErreurCompte.serviceIndisponible)));
  });
}

class _Verrou {
  final Completer<void> _c = Completer<void>();

  Future<void> get futur => _c.future;

  void ouvrir() => _c.complete();
}
