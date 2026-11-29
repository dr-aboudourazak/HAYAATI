import 'package:al_ansar/al_ansar.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lot F6 : le gestionnaire d'alarmes, avec un faux moteur système qui enregistre ce qu'on lui demande.
class _FauxMoteur implements MoteurAlarme {
  final List<int> annulees = <int>[];
  final List<AlarmePrevue> programmees = <AlarmePrevue>[];
  int demandesPermissions = 0;
  bool permissionsAccordees = true;
  Set<int> idsEnEchecProgrammation = <int>{};
  Set<int> idsEnEchecAnnulation = <int>{};
  final List<String> journal = <String>[];

  @override
  Future<bool> demanderPermissions() async {
    demandesPermissions++;
    journal.add('permissions');
    return permissionsAccordees;
  }

  @override
  Future<void> programmer(AlarmePrevue a) async {
    if (idsEnEchecProgrammation.contains(a.id)) throw StateError('échec ${a.id}');
    programmees.add(a);
    journal.add('programmer');
  }

  @override
  Future<void> annuler(int id) async {
    if (idsEnEchecAnnulation.contains(id)) throw StateError('échec annulation $id');
    annulees.add(id);
    journal.add('annuler');
  }
}

String _t(String cle) => 'T-$cle';

void main() {
  const lieu = LieuPriere(latitude: 10.86, longitude: 0.20, nom: 'Dapaong', decalageUtc: 0);
  final maintenant = DateTime.utc(2026, 11, 21, 3);

  Future<ResultatPlanification> lancer(GestionnaireAlarmes g, {ReglagesAlarmes? alarmes, DateTime? a}) => g.replanifier(
        lieu: lieu,
        reglages: const ReglagesPriere(),
        alarmes: alarmes ?? ReglagesAlarmes(),
        maintenant: a ?? maintenant,
        t: _t,
      );

  group('replanifier', () {
    test('annule tout le balayage (5 jours x 6 rangs) avant de programmer, et programme les dix alarmes du plan', () async {
      final m = _FauxMoteur();
      final g = GestionnaireAlarmes(m);
      final r = await lancer(g);
      expect(r.annulees, 30);
      expect(m.annulees.toSet().length, 30);
      expect(r.programmees, 10);
      expect(r.echecs, 0);
      expect(m.programmees.length, 10);
      expect(m.demandesPermissions, 1);
      // l'ordre : toutes les annulations d'abord, puis les permissions, puis les programmations
      final dernierAnnuler = m.journal.lastIndexOf('annuler');
      final premierProgrammer = m.journal.indexOf('programmer');
      expect(dernierAnnuler, lessThan(premierProgrammer));
      expect(m.journal.indexOf('permissions'), lessThan(premierProgrammer));
    });

    test('est idempotent : relancer annule les mêmes identifiants et reprogramme les mêmes alarmes', () async {
      final m = _FauxMoteur();
      final g = GestionnaireAlarmes(m);
      await lancer(g);
      final premiers = m.programmees.map((a) => a.id).toList();
      m.programmees.clear();
      m.annulees.clear();
      await lancer(g);
      expect(m.programmees.map((a) => a.id).toList(), premiers);
      expect(m.annulees.toSet().length, 30);
    });

    test('changer une préférence : la prière désactivée n\'est plus programmée, mais son identifiant reste annulé', () async {
      final m = _FauxMoteur();
      final g = GestionnaireAlarmes(m);
      final sansAsr = ReglagesAlarmes().basculer('asr');
      await lancer(g, alarmes: sansAsr);
      expect(m.programmees.any((a) => a.cle == 'asr'), isFalse);
      expect(m.programmees.length, 8);
      final idAsr = identifiantAlarmePriere(DateTime(2026, 11, 21), 3);
      expect(m.annulees, contains(idAsr), reason: 'une alarme programmée avant la désactivation doit être retirée');
    });

    test('une alarme qui échoue n\'empêche pas les suivantes : comptée dans les échecs', () async {
      final m = _FauxMoteur();
      final g = GestionnaireAlarmes(m);
      final plan = planifierAlarmesPrieres(lieu: lieu, reglages: const ReglagesPriere(), alarmes: ReglagesAlarmes(), maintenant: maintenant, t: _t);
      m.idsEnEchecProgrammation = <int>{plan[2].id};
      final r = await lancer(g);
      expect(r.echecs, 1);
      expect(r.programmees, 9);
      expect(m.programmees.any((a) => a.id == plan[2].id), isFalse);
    });

    test('une annulation qui échoue ne bloque pas le reste', () async {
      final m = _FauxMoteur()..idsEnEchecAnnulation = <int>{identifiantAlarmePriere(DateTime(2026, 11, 21), 0)};
      final r = await lancer(GestionnaireAlarmes(m));
      expect(r.annulees, 29);
      expect(r.programmees, 10);
    });

    test('permissions refusées : on programme quand même (le système tranchera), et rien ne plante', () async {
      final m = _FauxMoteur()..permissionsAccordees = false;
      final r = await lancer(GestionnaireAlarmes(m));
      expect(r.programmees, 10);
      expect(r.permissionsAccordees, isFalse, reason: 'l\'écran doit le dire');
    });

    test('permissions accordées : le résultat le dit', () async {
      final r = await lancer(GestionnaireAlarmes(_FauxMoteur()));
      expect(r.permissionsAccordees, isTrue);
    });

    test('aucune alarme à programmer : pas de demande de permissions, couverture vide', () async {
      var tout = ReglagesAlarmes();
      for (final c in clesAlarmes) {
        if (tout[c].actif) tout = tout.basculer(c);
      }
      final m = _FauxMoteur();
      final g = GestionnaireAlarmes(m);
      final r = await lancer(g, alarmes: tout);
      expect(r.programmees, 0);
      expect(r.couvertureJusqua, isNull);
      expect(m.demandesPermissions, 0);
      expect(r.permissionsAccordees, isTrue);
      expect(m.annulees.length, 30, reason: 'on retire quand même ce qui aurait été programmé avant');
      expect(g.verifierCouverture(maintenant), isFalse, reason: 'rien à programmer : rien ne manque');
    });
  });

  group('couverture', () {
    test('la couverture va jusqu\'à la dernière alarme programmée ; sous 12 h, il faut reprogrammer', () async {
      final m = _FauxMoteur();
      final g = GestionnaireAlarmes(m);
      expect(g.couvertureJusqua, isNull);
      expect(g.heuresDeCouverture(maintenant), 0);
      expect(g.verifierCouverture(maintenant), isFalse, reason: 'avant toute programmation, c\'est au lancement de programmer');
      final r = await lancer(g);
      expect(g.couvertureJusqua, r.couvertureJusqua);
      final fin = r.couvertureJusqua!;
      expect(fin.isAfter(maintenant.add(const Duration(hours: 24))), isTrue);
      expect(g.verifierCouverture(maintenant), isFalse);
      expect(g.verifierCouverture(fin.subtract(const Duration(hours: 13))), isFalse);
      expect(g.verifierCouverture(fin.subtract(const Duration(hours: 11))), isTrue);
      expect(g.verifierCouverture(fin.subtract(const Duration(hours: 11)), seuilHeures: 6), isFalse);
      expect(g.heuresDeCouverture(fin.add(const Duration(hours: 1))), 0);
    });

    test('toutAnnuler retire tout et efface la couverture', () async {
      final m = _FauxMoteur();
      final g = GestionnaireAlarmes(m);
      await lancer(g);
      m.annulees.clear();
      await g.toutAnnuler(maintenant);
      expect(m.annulees.length, 30);
      expect(g.couvertureJusqua, isNull);
    });
  });

  group('alarme d\'essai', () {
    test('programme une alarme dans 10 s avec l\'adhan, une seule sonnerie, sur un identifiant hors de la plage des prières', () async {
      final m = _FauxMoteur();
      final g = GestionnaireAlarmes(m);
      final ok = await g.tester(maintenant, _t);
      expect(ok, isTrue);
      expect(m.programmees.length, 1);
      final a = m.programmees.single;
      expect(a.instant, maintenant.add(const Duration(seconds: 10)));
      expect(a.son, sonAdhan);
      expect(a.sonneries, 1);
      expect(a.id, identifiantAlarmeEssai);
      expect(a.id, greaterThan(identifiantPrieresMax));
      expect(a.titre, 'T-alarme_test_titre');
      expect(a.corps, 'T-alarme_test_corps');
      expect(m.demandesPermissions, 1);
    });

    test('un échec du système est rapporté, pas lancé', () async {
      final m = _FauxMoteur()..idsEnEchecProgrammation = <int>{identifiantAlarmeEssai};
      expect(await GestionnaireAlarmes(m).tester(maintenant, _t), isFalse);
    });
  });
}
