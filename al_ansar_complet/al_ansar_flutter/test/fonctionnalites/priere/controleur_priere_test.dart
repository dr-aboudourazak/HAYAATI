import 'package:al_ansar/al_ansar.dart';
import 'package:flutter_test/flutter_test.dart';

/// Le contrôleur de l'écran Prière, avec une horloge que le test fait avancer à la main (aucun minuteur réel). Il ne coche rien :
/// les prières cochées viennent de Mouhasabah, par l'hôte, en lecture seule.
void main() {
  const dapaong = LieuPriere(latitude: 10.86, longitude: 0.20, nom: 'Dapaong', decalageUtc: 0);
  final calcul = CalculateurHoraires(latitude: 10.86, longitude: 0.20, fuseau: 0);
  final instants = instantsPrieres(calcul.calculer(DateTime(2026, 11, 19)));
  DateTime t(String cle) => instants[cle]!;

  late DateTime maintenant;
  ControleurPriere creer({Set<String> faites = const <String>{}}) {
    return ControleurPriere(
      PriereHote(lieu: dapaong, faites: faites),
      horloge: () => maintenant,
    );
  }

  setUp(() => maintenant = DateTime(2026, 11, 19, 5, 0));

  group('calcul initial', () {
    test('la situation existe dès la création', () {
      final c = creer();
      expect(c.erreur, isNull);
      expect(c.situation, isNotNull);
      expect(c.situation!.prochaine!.cle, anyOf(<String>['fajr', 'dhuhr']));
      expect(c.faites, isEmpty);
      c.dispose();
    });

    test('un lieu invalide donne une erreur, pas une situation ; un lieu valide la répare', () {
      final c = ControleurPriere(
        const PriereHote(lieu: LieuPriere(latitude: 200, longitude: 0)),
        horloge: () => maintenant,
      );
      expect(c.situation, isNull);
      expect(c.erreur, contains('Position invalide'));
      c.mettreAJour(const PriereHote(lieu: dapaong));
      expect(c.erreur, isNull);
      expect(c.situation, isNotNull);
      c.dispose();
    });

    test('les prières cochées de l\'hôte sont reprises', () {
      final c = creer(faites: <String>{'fajr'});
      expect(c.faites, <String>{'fajr'});
      expect(c.situation!.etats['fajr'], EtatPriere.faite);
      c.dispose();
    });
  });

  group('minuteur', () {
    test('dans la même minute : pas de recalcul, pas de notification', () {
      maintenant = t('dhuhr').subtract(const Duration(minutes: 30));
      final c = creer();
      var notifications = 0;
      c.addListener(() => notifications++);
      maintenant = maintenant.add(const Duration(seconds: 40));
      c.tic();
      c.tic();
      expect(notifications, 0);
      c.dispose();
    });

    test('à la minute suivante : le compte à rebours baisse d\'une minute et l\'écran est notifié', () {
      maintenant = t('dhuhr').subtract(const Duration(minutes: 30));
      final c = creer();
      var notifications = 0;
      c.addListener(() => notifications++);
      final avant = c.situation!.prochaine!.minutesRestantes;
      expect(avant, 30);
      maintenant = maintenant.add(const Duration(minutes: 1));
      c.tic();
      expect(notifications, 1);
      expect(c.situation!.prochaine!.minutesRestantes, 29);
      c.dispose();
    });

    test('en passant l\'heure d\'une prière : imminente, puis heure passée, et la prochaine prière change', () {
      maintenant = t('dhuhr').subtract(const Duration(minutes: 6));
      final c = creer();
      expect(c.situation!.etats['dhuhr'], EtatPriere.aVenir);
      expect(c.situation!.prochaine!.cle, 'dhuhr');
      maintenant = t('dhuhr').subtract(const Duration(minutes: 5));
      c.tic();
      expect(c.situation!.etats['dhuhr'], EtatPriere.imminente);
      maintenant = t('dhuhr');
      c.tic();
      expect(c.situation!.etats['dhuhr'], EtatPriere.manquee);
      expect(c.situation!.prochaine!.cle, 'asr');
      c.dispose();
    });

    test('à minuit : les horaires et la date hégirienne avancent ; les prières cochées de l\'hôte ne sont pas touchées', () {
      maintenant = DateTime(2026, 11, 19, 23, 58);
      final c = creer(faites: <String>{'fajr', 'dhuhr'});
      final jourAvant = c.situation!.dateHegirienne.jour;
      maintenant = DateTime(2026, 11, 20, 0, 1);
      c.tic();
      expect(c.situation!.horaires.date, DateTime(2026, 11, 20));
      expect(c.situation!.dateHegirienne.jour, jourAvant + 1);
      expect(c.faites, <String>{'fajr', 'dhuhr'}, reason: 'Mouhasabah décide où commence la journée, pas ce contrôleur');
      c.mettreAJour(const PriereHote(lieu: dapaong));
      expect(c.faites, isEmpty);
      expect(c.situation!.nombreFaites, 0);
      c.dispose();
    });

    test('demarrer et arreter ne plantent pas, même répétés, et dispose arrête le minuteur', () {
      final c = ControleurPriere(const PriereHote(lieu: dapaong), horloge: () => maintenant, pas: const Duration(milliseconds: 5));
      c.demarrer();
      c.demarrer();
      c.arreter();
      c.arreter();
      c.demarrer();
      c.dispose();
    });
  });

  group('prières cochées (lecture seule)', () {
    test('l\'état « faite » vient de l\'hôte et se rafraîchit par mettreAJour', () {
      maintenant = t('dhuhr').add(const Duration(minutes: 3));
      final c = creer();
      var notifications = 0;
      c.addListener(() => notifications++);
      expect(c.situation!.etats['dhuhr'], EtatPriere.manquee);
      c.mettreAJour(const PriereHote(lieu: dapaong, faites: <String>{'dhuhr'}));
      expect(c.situation!.etats['dhuhr'], EtatPriere.faite);
      expect(c.situation!.nombreFaites, 1);
      expect(notifications, 1);
      c.dispose();
    });

    test('la liste exposée est une copie : la modifier ne change rien', () {
      final c = creer(faites: <String>{'asr'});
      expect(() => c.faites.add('isha'), throwsUnsupportedError);
      expect(c.faites, <String>{'asr'});
      c.dispose();
    });

    test('le contrôleur n\'a plus de méthode pour cocher : le suivi des prières est dans Mouhasabah', () {
      final c = creer();
      expect(() => (c as dynamic).cocher('asr', true), throwsA(isA<NoSuchMethodError>()));
      c.dispose();
    });
  });
}
