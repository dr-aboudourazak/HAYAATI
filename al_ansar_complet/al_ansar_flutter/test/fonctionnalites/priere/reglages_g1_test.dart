import 'package:al_ansar/al_ansar.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lot G1 : présentation par défaut, réglages de la personne (méthode, école de l'Asr, adhan) et date dans la langue choisie.
void main() {
  group('Présentation de l\'écran Prière', () {
    test('la rosace est la présentation par défaut ; la liste doit avoir été choisie', () {
      expect(StyleEcranPriere.depuisNom(null), StyleEcranPriere.rosace);
      expect(StyleEcranPriere.depuisNom('inconnu'), StyleEcranPriere.rosace);
      expect(StyleEcranPriere.depuisNom('liste'), StyleEcranPriere.liste);
      expect(StyleEcranPriere.depuisNom(StyleEcranPriere.liste.nomStocke), StyleEcranPriere.liste);
    });
  });

  group('Réglages de la personne', () {
    test('aller-retour JSON de la méthode et de l\'école de l\'Asr', () {
      final r = const ReglagesPriere().copieAvec(methode: MethodeCalcul.egypte, ecoleAsr: EcoleAsr.hanafite);
      final lu = ReglagesPriere.depuisJson(r.toJson());
      expect(lu.methode.cle, 'EGYPT');
      expect(lu.ecoleAsr, EcoleAsr.hanafite);
    });

    test('valeur absente, inconnue ou abîmée : les défauts restent', () {
      for (final j in <Object?>[null, 3, 'x', <String, Object?>{}, <String, Object?>{'methode': 'NOPE', 'ecole_asr': 7}]) {
        final r = ReglagesPriere.depuisJson(j);
        expect(r.methode.cle, 'MWL', reason: '$j');
        expect(r.ecoleAsr, EcoleAsr.standard, reason: '$j');
      }
    });

    test('copieAvec ne touche pas aux autres réglages', () {
      const base = ReglagesPriere(ajustementLunaireJours: 1, fenetreRappelMinutes: 9);
      final r = base.copieAvec(methode: MethodeCalcul.karachi);
      expect(r.methode.cle, 'KARACHI');
      expect(r.ajustementLunaireJours, 1);
      expect(r.fenetreRappelMinutes, 9);
    });

    List<AlarmePrevue> plan(ReglagesPriere r) => planifierAlarmesPrieres(
          lieu: const LieuPriere(latitude: 10.86, longitude: 0.20, nom: 'Dapaong', decalageUtc: 0),
          reglages: r,
          alarmes: ReglagesAlarmes(),
          maintenant: DateTime.utc(2026, 11, 25, 0, 1).toLocal(),
          t: (c) => c,
        );
    AlarmePrevue de(List<AlarmePrevue> l, String cle) => l.firstWhere((a) => a.cle == cle);

    test('la méthode choisie change l\'heure de l\'alarme de Fajr (Égypte, 19,5°, avant MWL, 18°)', () {
      final mwl = de(plan(const ReglagesPriere()), 'fajr');
      final egypte = de(plan(const ReglagesPriere().copieAvec(methode: MethodeCalcul.egypte)), 'fajr');
      expect(egypte.instant.isBefore(mwl.instant), isTrue);
    });

    test('l\'école hanafite retarde l\'alarme de l\'Asr', () {
      final standard = de(plan(const ReglagesPriere()), 'asr');
      final hanafite = de(plan(const ReglagesPriere().copieAvec(ecoleAsr: EcoleAsr.hanafite)), 'asr');
      expect(hanafite.instant.isAfter(standard.instant), isTrue);
    });
  });

  group('Adhan et volume', () {
    test('réglage d\'origine : automatique, volume plein', () {
      final a = ReglagesAlarmes();
      expect(a.choixSon, ChoixSon.automatique);
      expect(a.volumeAdhan, 1.0);
      expect(a['fajr'].son, sonAdhanFajr);
      expect(a['dhuhr'].son, sonAdhan);
    });

    test('avecSon change les cinq prières et jamais le lever du soleil', () {
      final a = ReglagesAlarmes().avecSon(ChoixSon.adhan, volume: 0.6);
      for (final c in ReglagesAlarmes.clesPrieres) {
        expect(a[c].son, sonAdhan, reason: c);
        expect(a[c].volume, 0.6, reason: c);
      }
      expect(a['sunrise'], ReglagesAlarmes.defauts['sunrise']);
      expect(a.choixSon, ChoixSon.adhan);
    });

    test('une alarme coupée reste coupée', () {
      final a = ReglagesAlarmes().basculer('asr').avecSon(ChoixSon.adhanFajr);
      expect(a['asr'].actif, isFalse);
      expect(a['asr'].son, sonAdhanFajr);
      expect(a.choixSon, ChoixSon.adhanFajr);
    });

    test('aller-retour JSON : le choix et le volume sont conservés', () {
      final a = ReglagesAlarmes().avecSon(ChoixSon.adhanFajr, volume: 0.4);
      final b = ReglagesAlarmes.depuisJson(a.toJson());
      expect(b.choixSon, ChoixSon.adhanFajr);
      expect(b.volumeAdhan, 0.4);
    });

    test('ChoixSon.depuisNom : nom inconnu ou absent donne automatique', () {
      expect(ChoixSon.depuisNom(null), ChoixSon.automatique);
      expect(ChoixSon.depuisNom('xyz'), ChoixSon.automatique);
      expect(ChoixSon.depuisNom(ChoixSon.adhan.nomStocke), ChoixSon.adhan);
    });
  });

  group('Date dans la langue choisie', () {
    test('date grégorienne', () {
      final d = DateTime(2026, 11, 25); // un mercredi
      expect(libelleDateGregorienne(d, Textes('fr').call), 'Mercredi 25 novembre 2026');
      expect(libelleDateGregorienne(d, Textes('en').call), 'Wednesday 25 November 2026');
      expect(libelleDateGregorienne(d, Textes('ar').call), 'الأربعاء 25 نوفمبر 2026');
      expect(libelleDateGregorienne(d, Textes('ha').call), 'Laraba 25 Nuwamba 2026');
    });

    test('date hégirienne', () {
      const d = DateHegirienne(annee: 1448, moisNum: 9, jour: 14);
      expect(libelleDateHegirienne(d, Textes('fr').call), '14 Ramadan 1448 H');
      expect(libelleDateHegirienne(d, Textes('en').call), '14 Ramadan 1448 AH');
      expect(libelleDateHegirienne(d, Textes('ar').call), '14 رمضان 1448 هـ');
      expect(libelleDateHegirienne(d, Textes('ha').call), '14 Ramadan 1448 H');
    });

    test('aucune clé brute ne remonte, ni pour un mois ni pour un jour, dans aucune langue', () {
      for (final l in <String>['fr', 'en', 'ar', 'ha']) {
        final t = Textes(l).call;
        for (var m = 1; m <= 12; m++) {
          final h = libelleDateHegirienne(DateHegirienne(annee: 1448, moisNum: m, jour: 1), t);
          final g = libelleDateGregorienne(DateTime(2026, m, 1), t);
          for (final s in <String>[h, g]) {
            expect(s, isNot(contains('mois_')), reason: '$l $m : $s');
            expect(s, isNot(contains('jour_sem_')), reason: '$l $m : $s');
            expect(s, isNot(contains('suffixe_')), reason: '$l $m : $s');
          }
        }
        for (var j = 1; j <= 7; j++) {
          expect(t('jour_sem_$j'), isNot('jour_sem_$j'), reason: '$l $j');
        }
      }
    });
  });
}
