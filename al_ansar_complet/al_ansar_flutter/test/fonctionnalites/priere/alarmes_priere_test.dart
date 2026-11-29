import 'package:al_ansar/al_ansar.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lot F6 : préférences d'alarme et planificateur (règles de core/notification_scheduler.py).
String _t(String cle) => switch (cle) {
      'alarme_priere_titre' => '🕌 {priere}',
      'alarme_priere_corps' => 'Heure : {priere}.',
      'alarme_lever_corps' => 'LEVER',
      _ => 'N-$cle',
    };

void main() {
  const dapaong = LieuPriere(latitude: 10.86, longitude: 0.20, nom: 'Dapaong', decalageUtc: 0);
  final calcul = CalculateurHoraires(latitude: 10.86, longitude: 0.20, fuseau: 0);
  // Instants en UTC : dapaong a un décalage fixe de 0, donc le résultat ne dépend pas du fuseau de la machine de test.
  final minuit = DateTime.utc(2026, 11, 21);
  DateTime mural(String cle, DateTime jour) => instantsPrieres(calcul.calculer(jour))[cle]!;
  DateTime enUtc(DateTime w) => DateTime.utc(w.year, w.month, w.day, w.hour, w.minute);

  List<AlarmePrevue> plan({DateTime? maintenant, ReglagesAlarmes? alarmes, int jours = 2, LieuPriere lieu = dapaong}) =>
      planifierAlarmesPrieres(
        lieu: lieu,
        reglages: const ReglagesPriere(),
        alarmes: alarmes ?? ReglagesAlarmes(),
        maintenant: maintenant ?? minuit,
        t: _t,
        jours: jours,
      );

  group('identifiants stables', () {
    test('formule de core/notification_scheduler.py : 100000 + 10 x jours depuis le 1er janvier 2026 + rang', () {
      expect(identifiantAlarmePriere(DateTime(2026, 1, 1), 0), 100000);
      expect(identifiantAlarmePriere(DateTime(2026, 1, 1), 5), 100005);
      expect(identifiantAlarmePriere(DateTime(2026, 11, 21), 2), 103242);
      expect(identifiantAlarmePriere(DateTime(2027, 1, 1), 0), 100000 + 3650);
    });

    test('deux jours consécutifs sont toujours séparés de 10, changement d\'heure compris', () {
      for (final d in <DateTime>[DateTime(2026, 3, 28), DateTime(2026, 10, 24), DateTime(2026, 12, 31), DateTime(2028, 2, 28)]) {
        final suivant = DateTime(d.year, d.month, d.day + 1);
        expect(identifiantAlarmePriere(suivant, 0) - identifiantAlarmePriere(d, 0), 10, reason: '$d');
      }
    });

    test('les identifiants restent dans la plage des alarmes de prière, séparée des notifications lunaires (500000 et plus)', () {
      expect(identifiantAlarmePriere(DateTime(2026, 1, 1), 0), greaterThanOrEqualTo(identifiantPrieresMin));
      expect(identifiantAlarmePriere(DateTime(2100, 12, 31), 5), lessThanOrEqualTo(identifiantPrieresMax));
    });
  });

  group('préférences', () {
    test('défauts du code Python : cinq alarmes actives, lever du soleil désactivé à demi-volume sans vibration, fajr avec son adhan', () {
      final r = ReglagesAlarmes();
      for (final c in <String>['fajr', 'dhuhr', 'asr', 'maghrib', 'isha']) {
        expect(r[c].actif, isTrue, reason: c);
        expect(r[c].volume, 1.0);
        expect(r[c].vibrer, isTrue);
      }
      expect(r['sunrise'].actif, isFalse);
      expect(r['sunrise'].volume, 0.5);
      expect(r['sunrise'].vibrer, isFalse);
      expect(r['fajr'].son, sonAdhanFajr);
      expect(r['dhuhr'].son, sonAdhan);
      expect(r.nombreActives, 5);
    });

    test('basculer active ou désactive une seule prière et ne modifie pas l\'original', () {
      final r = ReglagesAlarmes();
      final b = r.basculer('asr').basculer('sunrise');
      expect(b['asr'].actif, isFalse);
      expect(b['sunrise'].actif, isTrue);
      expect(b['fajr'].actif, isTrue);
      expect(r['asr'].actif, isTrue, reason: 'immuable');
      expect(b.nombreActives, 5);
      expect(() => r.basculer('tahajjud'), throwsArgumentError);
      expect(() => r['tahajjud'], throwsArgumentError);
    });

    test('aller-retour JSON sans perte', () {
      final r = ReglagesAlarmes().avec('maghrib', const PreferenceAlarme(actif: false, son: sonAdhan, volume: 0.25, vibrer: false)).basculer('sunrise');
      expect(ReglagesAlarmes.depuisJson(r.toJson()), r);
      expect(ReglagesAlarmes.depuisJson(r.toJson()).toJson(), r.toJson());
    });

    test('un fichier abîmé ne doit jamais empêcher l\'adhan de sonner : retombée sur les défauts', () {
      expect(ReglagesAlarmes.depuisJson(null), ReglagesAlarmes());
      expect(ReglagesAlarmes.depuisJson('n\'importe quoi'), ReglagesAlarmes());
      expect(ReglagesAlarmes.depuisJson(<String, Object?>{'fajr': 42, 'asr': <String, Object?>{'actif': 'oui', 'volume': 'fort', 'son': 7}}), ReglagesAlarmes());
      final partiel = ReglagesAlarmes.depuisJson(<String, Object?>{
        'asr': <String, Object?>{'actif': false},
        'inconnue': <String, Object?>{'actif': true},
      });
      expect(partiel['asr'].actif, isFalse);
      expect(partiel['asr'].volume, 1.0);
      expect(partiel['dhuhr'].actif, isTrue);
    });

    test('le volume est borné entre 0 et 1', () {
      final r = ReglagesAlarmes.depuisJson(<String, Object?>{
        'fajr': <String, Object?>{'volume': 7},
        'asr': <String, Object?>{'volume': -3},
        'isha': <String, Object?>{'volume': double.nan},
      });
      expect(r['fajr'].volume, 1.0);
      expect(r['asr'].volume, 0.0);
      expect(r['isha'].volume, 1.0, reason: 'valeur non finie : défaut');
    });
  });

  group('planificateur', () {
    test('deux jours, cinq alarmes par jour par défaut : dix, dans l\'ordre chronologique, identifiants distincts', () {
      final p = plan();
      expect(p.length, 10);
      for (var i = 1; i < p.length; i++) {
        expect(p[i].instant.isAfter(p[i - 1].instant), isTrue);
      }
      expect(p.map((a) => a.id).toSet().length, 10);
      expect(p.map((a) => a.cle).toList(), <String>['fajr', 'dhuhr', 'asr', 'maghrib', 'isha', 'fajr', 'dhuhr', 'asr', 'maghrib', 'isha']);
    });

    test('chaque instant est l\'heure calculée du jour, et l\'identifiant celui du jour et du rang', () {
      final p = plan();
      final jour0 = DateTime(2026, 11, 21);
      final jour1 = DateTime(2026, 11, 22);
      expect(p[1].cle, 'dhuhr');
      expect(p[1].instant.toUtc(), enUtc(mural('dhuhr', jour0)));
      expect(p[1].id, identifiantAlarmePriere(jour0, 2));
      expect(p[6].instant.toUtc(), enUtc(mural('dhuhr', jour1)));
      expect(p[6].id, identifiantAlarmePriere(jour1, 2));
    });

    test('le son : adhan_fajr pour fajr, adhan pour les autres ; volume et vibration viennent des préférences', () {
      final r = ReglagesAlarmes().avec('isha', const PreferenceAlarme(actif: true, son: sonAdhan, volume: 0.4, vibrer: false));
      final p = plan(alarmes: r);
      expect(p.firstWhere((a) => a.cle == 'fajr').son, sonAdhanFajr);
      expect(p.firstWhere((a) => a.cle == 'asr').son, sonAdhan);
      final isha = p.firstWhere((a) => a.cle == 'isha');
      expect(isha.volume, 0.4);
      expect(isha.vibrer, isFalse);
      expect(isha.sonneries, nombreSonneries);
    });

    test('jamais une heure déjà passée : après le Dhuhr, ni fajr, ni lever, ni dhuhr aujourd\'hui ; à l\'instant exact, exclu', () {
      final dhuhr = enUtc(mural('dhuhr', DateTime(2026, 11, 21)));
      final p = plan(maintenant: dhuhr.add(const Duration(minutes: 1)));
      expect(p.first.cle, 'asr');
      expect(p.length, 8);
      final exact = plan(maintenant: dhuhr);
      expect(exact.first.cle, 'asr', reason: 'à l\'instant exact, l\'alarme est déjà due : isAfter strict, comme `heure > now` du Python');
    });

    test('toutes les alarmes désactivées : rien à programmer', () {
      var r = ReglagesAlarmes();
      for (final c in clesAlarmes) {
        if (r[c].actif) r = r.basculer(c);
      }
      expect(plan(alarmes: r), isEmpty);
    });

    test('le lever du soleil, quand on l\'active, a son propre texte (ce n\'est pas une prière) et un demi-volume', () {
      final p = plan(alarmes: ReglagesAlarmes().basculer('sunrise'));
      expect(p.length, 12);
      final lever = p.firstWhere((a) => a.cle == 'sunrise');
      expect(lever.corps, 'LEVER');
      expect(lever.volume, 0.5);
      expect(lever.vibrer, isFalse);
      expect(lever.id, identifiantAlarmePriere(DateTime(2026, 11, 21), 1));
      final fajr = p.firstWhere((a) => a.cle == 'fajr');
      expect(fajr.titre, '🕌 N-priere_fajr');
      expect(fajr.corps, 'Heure : N-priere_fajr.');
    });

    test('lieu à décalage fixe différent de celui de l\'appareil : l\'instant est ramené à l\'heure réelle', () {
      const lagos = LieuPriere(latitude: 6.52, longitude: 3.38, nom: 'Lagos', decalageUtc: 1);
      final c = CalculateurHoraires(latitude: 6.52, longitude: 3.38, fuseau: 1);
      final w = instantsPrieres(c.calculer(DateTime(2026, 11, 21)))['dhuhr']!;
      final p = plan(lieu: lagos);
      final dhuhr = p.firstWhere((a) => a.cle == 'dhuhr');
      expect(dhuhr.instant.toUtc(), enUtc(w).subtract(const Duration(hours: 1)));
    });

    test('un horaire qui n\'existe pas (soleil de minuit) est sauté sans erreur, les autres sont programmés', () {
      const tromso = LieuPriere(latitude: 69.65, longitude: 18.96, nom: 'Tromsø', decalageUtc: 2);
      final p = plan(lieu: tromso, maintenant: DateTime.utc(2026, 6, 20, 12));
      expect(p, isNotEmpty);
      expect(p.any((a) => a.cle == 'fajr'), isFalse);
      expect(p.any((a) => a.cle == 'dhuhr'), isTrue);
    });

    test('le balayage d\'annulation contient toujours toutes les alarmes planifiées, à toute heure, y compris autour de minuit', () {
      for (var h = 0; h < 24; h += 3) {
        final maintenant = DateTime.utc(2026, 11, 21, h, 30);
        final planifies = plan(maintenant: maintenant, alarmes: ReglagesAlarmes().basculer('sunrise')).map((a) => a.id).toSet();
        final balayage = GestionnaireAlarmes.identifiantsAAnnuler(DateTime(2026, 11, 21, h, 30), 2).toSet();
        expect(balayage.containsAll(planifies), isTrue, reason: 'à $h h 30');
      }
    });

    test('textes réels : titre, corps et lever existent dans les quatre langues, sans marqueur resté', () {
      for (final lg in <String>['fr', 'en', 'ar', 'ha']) {
        final t = Textes(lg).call;
        final p = planifierAlarmesPrieres(
          lieu: dapaong,
          reglages: const ReglagesPriere(),
          alarmes: ReglagesAlarmes().basculer('sunrise'),
          maintenant: minuit,
          t: t,
        );
        for (final a in p) {
          expect(a.titre.contains('{'), isFalse, reason: '$lg ${a.cle}');
          expect(a.corps.contains('{'), isFalse, reason: '$lg ${a.cle}');
          expect(a.titre, isNot(contains('priere_')), reason: '$lg ${a.cle}');
          expect(a.corps, isNot(contains('alarme_')), reason: '$lg ${a.cle}');
        }
        expect(t('alarme_stop_bouton'), isNot('alarme_stop_bouton'), reason: lg);
      }
    });
  });
}
