import 'package:al_ansar/al_ansar.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lot F3 : états des prières, prochaine prière et compte à rebours, contrat de l'hôte. Les horaires eux-mêmes sont déjà prouvés par
/// priere_parite_test.dart et priere_mesures_test.dart ; ici on teste ce qu'on en fait.
void main() {
  // Dapaong, Togo : UTC+0 toute l'année.
  final calcul = CalculateurHoraires(latitude: 10.86, longitude: 0.20, fuseau: 0);
  const dapaong = LieuPriere(latitude: 10.86, longitude: 0.20, nom: 'Dapaong', decalageUtc: 0);
  final jour = DateTime(2026, 11, 19);
  final horaires = calcul.calculer(jour);
  final instants = instantsPrieres(horaires);
  DateTime t(String cle) => instants[cle]!;

  group('états des prières', () {
    test('avant l\'aube, tout est à venir ; à l\'aube, le Fajr est manqué tant qu\'il n\'est pas coché', () {
      final avant = evaluerEtatPrieres(horaires, t('fajr').subtract(const Duration(minutes: 30)));
      expect(avant.values.every((e) => e == EtatPriere.aVenir), isTrue);
      expect(avant.keys.toList(), prieresObligatoires);
      expect(evaluerEtatPrieres(horaires, t('fajr'))['fajr'], EtatPriere.manquee);
    });

    test('imminente dans les 5 minutes qui précèdent l\'heure (bornes comprises), à venir avant', () {
      final dhuhr = t('dhuhr');
      expect(evaluerEtatPrieres(horaires, dhuhr.subtract(const Duration(minutes: 6)))['dhuhr'], EtatPriere.aVenir);
      expect(evaluerEtatPrieres(horaires, dhuhr.subtract(const Duration(minutes: 5)))['dhuhr'], EtatPriere.imminente);
      expect(evaluerEtatPrieres(horaires, dhuhr.subtract(const Duration(seconds: 1)))['dhuhr'], EtatPriere.imminente);
      expect(evaluerEtatPrieres(horaires, dhuhr)['dhuhr'], EtatPriere.manquee);
    });

    test('la fenêtre de rappel se règle', () {
      final asr = t('asr');
      expect(evaluerEtatPrieres(horaires, asr.subtract(const Duration(minutes: 10)), fenetreMinutes: 15)['asr'], EtatPriere.imminente);
      expect(evaluerEtatPrieres(horaires, asr.subtract(const Duration(minutes: 10)), fenetreMinutes: 5)['asr'], EtatPriere.aVenir);
    });

    test('une prière cochée est « faite », avant comme après son heure ; les autres ne changent pas', () {
      final apres = t('maghrib').add(const Duration(minutes: 10));
      final etats = evaluerEtatPrieres(horaires, apres, faites: <String>{'fajr', 'maghrib'});
      expect(etats['fajr'], EtatPriere.faite);
      expect(etats['maghrib'], EtatPriere.faite);
      expect(etats['dhuhr'], EtatPriere.manquee);
      expect(etats['asr'], EtatPriere.manquee);
      expect(etats['isha'], EtatPriere.aVenir);
      expect(evaluerEtatPrieres(horaires, t('fajr').subtract(const Duration(hours: 1)), faites: <String>{'isha'})['isha'], EtatPriere.faite);
    });

    test('un horaire qui n\'existe pas (soleil de minuit) n\'est jamais déclaré manqué', () {
      final tromso = CalculateurHoraires(latitude: 69.65, longitude: 18.96, fuseau: 2);
      final h = tromso.calculer(DateTime(2026, 6, 21));
      expect(h.situation, SituationSolaire.soleilDeMinuit);
      final etats = evaluerEtatPrieres(h, DateTime(2026, 6, 21, 23, 59));
      expect(etats['fajr'], EtatPriere.aVenir);
      expect(etats['maghrib'], EtatPriere.aVenir);
      expect(etats['isha'], EtatPriere.aVenir);
      expect(etats['dhuhr'], EtatPriere.manquee);
      expect(instantsPrieres(h)['fajr'], isNull);
    });

    test('un Isha affiché après minuit appartient au lendemain', () {
      final h = HorairesJour(
        date: DateTime(2026, 6, 21),
        fajr: '03:00',
        lever: '04:30',
        dhuhr: '13:00',
        asr: '17:00',
        maghrib: '22:30',
        isha: '00:40',
        methode: MethodeCalcul.mwl,
      );
      expect(instantsPrieres(h)['isha'], DateTime(2026, 6, 22, 0, 40));
      expect(evaluerEtatPrieres(h, DateTime(2026, 6, 21, 23, 0))['isha'], EtatPriere.aVenir);
      expect(evaluerEtatPrieres(h, DateTime(2026, 6, 21, 21, 0))['isha'], EtatPriere.aVenir);
      expect(evaluerEtatPrieres(h, DateTime(2026, 6, 21, 22, 20))['maghrib'], EtatPriere.aVenir);
      expect(evaluerEtatPrieres(h, DateTime(2026, 6, 21, 22, 26))['maghrib'], EtatPriere.imminente);
    });
  });

  group('prochaine prière', () {
    ProchainePriere? prochaine(DateTime maintenant) => trouverProchainePriere(calcul, maintenant);

    test('avant l\'aube : le Fajr ; entre deux prières : la suivante ; l\'instant exact d\'une prière : la suivante', () {
      expect(prochaine(t('fajr').subtract(const Duration(hours: 1)))!.cle, 'fajr');
      expect(prochaine(t('fajr').add(const Duration(minutes: 1)))!.cle, 'dhuhr');
      expect(prochaine(t('dhuhr').subtract(const Duration(seconds: 1)))!.cle, 'dhuhr');
      expect(prochaine(t('dhuhr'))!.cle, 'asr');
      expect(prochaine(t('asr').add(const Duration(minutes: 1)))!.cle, 'maghrib');
      expect(prochaine(t('maghrib').add(const Duration(minutes: 1)))!.cle, 'isha');
    });

    test('après l\'Isha : le Fajr du lendemain, avec le bon temps restant', () {
      final maintenant = t('isha').add(const Duration(minutes: 30));
      final p = prochaine(maintenant)!;
      expect(p.cle, 'fajr');
      expect(p.instant.day, 20);
      expect(p.instant.month, 11);
      expect(p.restant, p.instant.difference(maintenant));
      expect(p.restant.inHours, lessThan(12));
    });

    test('compte à rebours : minute supérieure, jamais négatif, décomposé en heures et minutes', () {
      ProchainePriere avec(Duration d) => ProchainePriere(cle: 'asr', instant: jour, restant: d);
      expect(avec(const Duration(minutes: 4, seconds: 30)).minutesRestantes, 5);
      expect(avec(const Duration(minutes: 5)).minutesRestantes, 5);
      expect(avec(const Duration(seconds: 1)).minutesRestantes, 1);
      expect(avec(Duration.zero).minutesRestantes, 0);
      expect(avec(const Duration(seconds: -30)).minutesRestantes, 0);
      expect(avec(const Duration(minutes: 135)).decompte, (heures: 2, minutes: 15));
      expect(avec(const Duration(minutes: 59, seconds: 1)).decompte, (heures: 1, minutes: 0));
    });

    test('mêmes noms que le calcul historique prochainePriere, toute la journée, à la minute près', () {
      for (var minute = 0; minute < 24 * 60; minute += 7) {
        final maintenant = DateTime(2026, 11, 19, minute ~/ 60, minute % 60);
        final ancien = calcul.prochainePriere(jour, minute / 60.0);
        expect(prochaine(maintenant)!.cle, ancien.nom, reason: '$maintenant');
      }
    });

    test('propriété : jamais dans le passé, jamais à plus de 30 h, et bien la plus proche, de l\'équateur au cercle polaire', () {
      final lieux = <(double, double, double)>[
        (10.86, 0.20, 0),
        (48.86, 2.35, 2),
        (51.5, -0.12, 1),
        (60.0, 10.0, 2),
        (69.65, 18.96, 2),
        (-33.9, 151.2, 11),
        (21.42, 39.83, 3),
      ];
      final dates = <DateTime>[DateTime(2026, 3, 20), DateTime(2026, 6, 21), DateTime(2026, 12, 21)];
      for (final (lat, lon, tz) in lieux) {
        final c = CalculateurHoraires(latitude: lat, longitude: lon, fuseau: tz);
        for (final d in dates) {
          for (var minute = 0; minute < 24 * 60; minute += 97) {
            final maintenant = DateTime(d.year, d.month, d.day, minute ~/ 60, minute % 60);
            final p = trouverProchainePriere(c, maintenant);
            final qui = '$lat,$lon $maintenant';
            expect(p, isNotNull, reason: qui);
            expect(p!.instant.isAfter(maintenant), isTrue, reason: qui);
            expect(p.restant.inHours, lessThan(30), reason: qui);
            // aucune prière n'existe entre maintenant et l'instant trouvé
            for (var decalage = -1; decalage <= 1; decalage++) {
              final h = c.calculer(DateTime(d.year, d.month, d.day + decalage));
              for (final autre in instantsPrieres(h).values) {
                if (autre != null && autre.isAfter(maintenant)) {
                  expect(autre.isBefore(p.instant), isFalse, reason: 'plus proche manquée : $qui, $autre');
                }
              }
            }
          }
        }
      }
    });
  });

  group('hôte de Prière', () {
    test('un lieu est valide dans les bornes de la planète, pas hors bornes ni non fini', () {
      expect(const LieuPriere(latitude: 10.86, longitude: 0.20).estValide, isTrue);
      expect(const LieuPriere(latitude: 90, longitude: 180).estValide, isTrue);
      expect(const LieuPriere(latitude: 90.1, longitude: 0).estValide, isFalse);
      expect(const LieuPriere(latitude: 0, longitude: -180.5).estValide, isFalse);
      expect(const LieuPriere(latitude: double.nan, longitude: 0).estValide, isFalse);
      expect(const LieuPriere(latitude: 0, longitude: double.infinity).estValide, isFalse);
    });

    test('seule l\'école hanafite change l\'Asr ; toute autre valeur donne l\'ombre simple', () {
      expect(EcoleAsr.depuisDoctrine('Hanafite'), EcoleAsr.hanafite);
      expect(EcoleAsr.depuisDoctrine('  hanafite '), EcoleAsr.hanafite);
      expect(EcoleAsr.depuisDoctrine('Malikite'), EcoleAsr.standard);
      expect(EcoleAsr.depuisDoctrine('Chafiite'), EcoleAsr.standard);
      expect(EcoleAsr.depuisDoctrine(null), EcoleAsr.standard);
      expect(EcoleAsr.depuisDoctrine(''), EcoleAsr.standard);
    });

    test('un lieu invalide est refusé, pas calculé', () {
      expect(
        () => calculerSituationPriere(const PriereHote(lieu: LieuPriere(latitude: 95, longitude: 0)), jour),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('Dapaong, jeudi 19 novembre 2026 à midi : états, prochaine prière, date hégirienne', () {
      final s = calculerSituationPriere(const PriereHote(lieu: dapaong, faites: <String>{'fajr'}), DateTime(2026, 11, 19, 12, 30));
      expect(s.etats['fajr'], EtatPriere.faite);
      expect(s.etats['dhuhr'], EtatPriere.manquee);
      expect(s.etats['asr'], EtatPriere.aVenir);
      expect(s.nombreFaites, 1);
      expect(s.prochaine!.cle, 'asr');
      expect(s.horaires.date, jour);
      expect((s.dateHegirienne.annee, s.dateHegirienne.moisNum, s.dateHegirienne.jour), (1448, 6, 9));
      expect(s.evenementDuJour, isNull);
      expect(s.evenementsDuMois.any((e) => e.cle == 'evt_jours_blancs'), isTrue);
    });

    test('l\'école hanafite retarde l\'Asr ; l\'ajustement lunaire décale la date hégirienne', () {
      final standard = calculerSituationPriere(const PriereHote(lieu: dapaong), jour);
      final hanafite = calculerSituationPriere(
        const PriereHote(lieu: dapaong, reglages: ReglagesPriere(ecoleAsr: EcoleAsr.hanafite)),
        jour,
      );
      expect(hanafite.horaires.asr.compareTo(standard.horaires.asr), greaterThan(0));
      expect(hanafite.horaires.dhuhr, standard.horaires.dhuhr);
      final decale = calculerSituationPriere(const PriereHote(lieu: dapaong, reglages: ReglagesPriere(ajustementLunaireJours: 1)), jour);
      expect(decale.dateHegirienne.jour, standard.dateHegirienne.jour + 1);
    });

    test('le jour de l\'Aïd al-Fitr, la situation le signale', () {
      var d = DateTime(2027, 3, 1);
      while (hegirienDe(d).moisNum != 10 || hegirienDe(d).jour != 1) {
        d = DateTime(d.year, d.month, d.day + 1);
      }
      final s = calculerSituationPriere(const PriereHote(lieu: dapaong), DateTime(d.year, d.month, d.day, 8));
      expect(s.evenementDuJour, 'evt_aid_fitr');
      expect(s.evenementsDuMois.first.cle, 'evt_aid_fitr');
    });
  });
}
