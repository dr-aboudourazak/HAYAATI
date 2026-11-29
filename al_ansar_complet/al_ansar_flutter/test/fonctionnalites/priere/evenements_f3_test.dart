import 'package:al_ansar/al_ansar.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lot F3 : les grandes dates ajoutées au calendrier (Aïd al-Fitr, 1er Ramadan, nouvel an hégirien, six jours de Shawwal, nuits
/// impaires de la fin de Ramadan, 9 Muharram). La parité avec le moteur Python corrigé est dans calendrier_hegirien_test.dart.
void main() {
  group('grandes dates ajoutées', () {
    test('les six manques signalés sont comblés', () {
      expect(evenementHegirien(10, 1), 'evt_aid_fitr');
      expect(evenementHegirien(9, 1), 'evt_ramadan');
      expect(evenementHegirien(1, 1), 'evt_nouvel_an_hegirien');
      expect(evenementHegirien(1, 9), 'evt_tasua');
      for (var j = 2; j <= 7; j++) {
        expect(evenementHegirien(10, j), 'evt_six_shawwal', reason: '$j Shawwal');
      }
      expect(evenementHegirien(10, 8), isNull);
      expect(evenementHegirien(10, 12), isNull);
    });

    test('la nuit impaire est annoncée le jour d\'avant : le soir du 20 commence la nuit du 21', () {
      for (final nuit in <int>[21, 23, 25, 27, 29]) {
        expect(evenementHegirien(9, nuit - 1), 'evt_nuit_impaire_$nuit', reason: 'nuit du $nuit');
      }
    });

    test('précédence en fin de Ramadan : la nuit impaire prime sur « fin de Ramadan », le reste est inchangé', () {
      final attendu = <int, String?>{
        2: null,
        20: 'evt_nuit_impaire_21',
        21: null,
        22: 'evt_nuit_impaire_23',
        23: null,
        24: 'evt_nuit_impaire_25',
        25: 'evt_fin_ramadan',
        26: 'evt_nuit_impaire_27',
        27: 'evt_fin_ramadan',
        28: 'evt_nuit_impaire_29',
        29: 'evt_fin_ramadan',
        30: 'evt_fin_ramadan',
      };
      attendu.forEach((jour, cle) => expect(evenementHegirien(9, jour), cle, reason: '$jour Ramadan'));
    });

    test('les anciennes dates sont inchangées', () {
      expect(evenementHegirien(1, 10), 'evt_achoura');
      expect(evenementHegirien(12, 9), 'evt_arafa');
      expect(evenementHegirien(12, 10), 'evt_aid_adha');
      expect(evenementHegirien(12, 3), 'evt_dhu_hijjah_3');
      expect(evenementHegirien(2, 14), 'evt_jours_blancs');
      expect(evenementHegirien(10, 14), 'evt_jours_blancs');
      expect(evenementHegirien(9, 14), isNull, reason: 'pas de jours blancs en Ramadan');
      expect(evenementHegirien(12, 13), 'evt_tachriq', reason: 'le 13 Dhu al-Hijjah est un jour de Tachriq, pas un jour blanc');
      expect(evenementHegirien(5, 5), isNull);
    });

    test('jours de Tachriq : 11, 12 et 13 Dhu al-Hijjah, et eux seuls', () {
      for (final jour in <int>[11, 12, 13]) {
        expect(evenementHegirien(12, jour), 'evt_tachriq', reason: '$jour Dhu al-Hijjah');
      }
      expect(evenementHegirien(12, 10), 'evt_aid_adha');
      expect(evenementHegirien(12, 14), 'evt_jours_blancs', reason: 'les jours blancs reprennent le 14, après Tachriq');
      expect(evenementHegirien(11, 12), isNull, reason: 'seulement en Dhu al-Hijjah');
      expect(evenementHegirien(1, 12), isNull);
    });

    test('un mois de Dhu al-Hijjah : Arafa, Aïd al-Adha puis les trois jours de Tachriq', () {
      var d = DateTime(2027, 4, 1);
      while (hegirienDe(d).moisNum != 12 || hegirienDe(d).jour != 5) {
        d = DateTime(d.year, d.month, d.day + 1);
      }
      final cles = evenementsDuMois(d).map((e) => e.cle).toList();
      expect(cles.where((c) => c == 'evt_tachriq').length, 3);
      expect(cles.indexOf('evt_aid_adha'), lessThan(cles.indexOf('evt_tachriq')));
      expect(cles, contains('evt_arafa'));
    });

    test('un mois de Ramadan complet : première nuit, cinq nuits impaires, fin de Ramadan', () {
      final liste = evenementsDuMois(DateTime(2027, 2, 25));
      final cles = liste.map((e) => e.cle).toList();
      expect(cles.first, 'evt_ramadan');
      for (final nuit in <int>[21, 23, 25, 27, 29]) {
        expect(cles, contains('evt_nuit_impaire_$nuit'));
      }
      expect(cles.where((c) => c == 'evt_fin_ramadan').length, greaterThanOrEqualTo(3));
      // chaque nuit est annoncée la veille de son numéro
      for (final e in liste.where((e) => e.cle.startsWith('evt_nuit_impaire_'))) {
        final nuit = int.parse(e.cle.split('_').last);
        expect(e.dateHegirienne.jour, nuit - 1);
        expect(e.dateHegirienne.moisNum, 9);
      }
    });

    test('un mois de Shawwal : Aïd le 1er, puis la fenêtre des six jours', () {
      final liste = evenementsDuMois(DateTime(2027, 3, 12));
      expect(liste.first.cle, 'evt_aid_fitr');
      expect(liste.first.dateHegirienne.jour, 1);
      expect(liste.where((e) => e.cle == 'evt_six_shawwal').length, 6);
    });
  });

  group('textes des événements', () {
    /// Toutes les clés de texte que `evenementHegirien` peut produire sur une année complète.
    Set<String> clesProduites() {
      final cles = <String>{};
      for (var m = 1; m <= 12; m++) {
        for (var j = 1; j <= 30; j++) {
          final c = evenementHegirien(m, j);
          if (c != null) cles.add(c);
        }
      }
      return cles;
    }

    test('chaque grande date a un texte dans les quatre langues, sans marqueur restant', () {
      final cles = clesProduites();
      expect(cles.length, 24, reason: '24 clés : 11 nouvellement produites (dont 5 nuits et Tachriq), 5 anciennes, 8 jours de Dhu al-Hijjah (1 à 8)');
      for (final lg in <String>['fr', 'en', 'ar', 'ha']) {
        final t = Textes(lg);
        for (final cle in cles) {
          final texte = texteEvenement(cle, t.call);
          expect(texte.trim(), isNotEmpty, reason: '$lg $cle');
          expect(texte, isNot(equals(cle)), reason: 'texte manquant : $lg $cle');
          expect(texte.contains('{'), isFalse, reason: 'marqueur non remplacé : $lg $cle');
        }
      }
    });

    test('le jour de Dhu al-Hijjah est inséré dans le texte', () {
      for (final lg in <String>['fr', 'en', 'ar', 'ha']) {
        expect(texteEvenement('evt_dhu_hijjah_4', Textes(lg).call).contains('4'), isTrue, reason: lg);
      }
    });

    test('la nuit annoncée correspond à la clé : le texte de evt_nuit_impaire_27 parle de la nuit du 27', () {
      for (final lg in <String>['fr', 'en', 'ar', 'ha']) {
        expect(texteEvenement('evt_nuit_impaire_27', Textes(lg).call).contains('27'), isTrue, reason: lg);
        expect(texteEvenement('evt_nuit_impaire_27', Textes(lg).call).contains('21'), isFalse, reason: lg);
      }
    });

    test('le texte arabe contient bien de l\'arabe', () {
      final arabe = RegExp(r'[\u0600-\u06FF]');
      for (final cle in clesProduites()) {
        expect(arabe.hasMatch(texteEvenement(cle, Textes('ar').call)), isTrue, reason: cle);
      }
    });
  });
}
