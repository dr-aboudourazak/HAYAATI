import 'package:al_ansar/src/fonctionnalites/priere/core/calendrier_grille.dart';
import 'package:al_ansar/src/fonctionnalites/priere/core/calendrier_hegirien.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lot H1 : grille de mois navigable, hégirienne et grégorienne.
void main() {
  final auj = DateTime(2026, 12, 2);

  test('mois grégorien : décembre 2026 (31 jours, le 1er est un mardi)', () {
    final g = construireGrille(systeme: SystemeCalendrier.gregorien, annee: 2026, mois: 12, aujourdhui: auj);
    expect(g.jours.length, 31);
    expect(g.jours.first.date, DateTime(2026, 12, 1));
    expect(g.decalage, 1); // semaine commençant le lundi
    expect(g.semaines, 5);
    expect(g.cellule(0), isNull);
    expect(g.cellule(1)!.date, DateTime(2026, 12, 1));
    expect(g.cellule(32), isNull);
  });

  test('semaine commençant le dimanche : le décalage change', () {
    final g = construireGrille(systeme: SystemeCalendrier.gregorien, annee: 2026, mois: 12, aujourdhui: auj, premierJourSemaine: DateTime.sunday);
    expect(g.decalage, 2);
  });

  test('février bissextile et non bissextile', () {
    expect(construireGrille(systeme: SystemeCalendrier.gregorien, annee: 2028, mois: 2, aujourdhui: auj).jours.length, 29);
    expect(construireGrille(systeme: SystemeCalendrier.gregorien, annee: 2027, mois: 2, aujourdhui: auj).jours.length, 28);
  });

  test('aujourd\'hui est signalé une seule fois, et seulement dans son mois', () {
    final g = construireGrille(systeme: SystemeCalendrier.gregorien, annee: 2026, mois: 12, aujourdhui: DateTime(2026, 12, 2, 23, 59));
    expect(g.jours.where((c) => c.aujourdhui).length, 1);
    expect(g.jours.firstWhere((c) => c.aujourdhui).date, DateTime(2026, 12, 2));
    final autre = construireGrille(systeme: SystemeCalendrier.gregorien, annee: 2026, mois: 11, aujourdhui: auj);
    expect(autre.jours.where((c) => c.aujourdhui).length, 0);
  });

  test('chaque case grégorienne porte la même date hégirienne que la conversion', () {
    final g = construireGrille(systeme: SystemeCalendrier.gregorien, annee: 2026, mois: 12, aujourdhui: auj, ajustementFiqh: 1);
    for (final c in g.jours) {
      expect(c.hegirien, hegirienDe(c.date, ajustementFiqh: 1));
    }
  });

  test('tous les mois hégiriens de 1318 à 1640 : 29 ou 30 jours, 1er jour juste, dates consécutives, mois enchaînés', () {
    for (final ajust in <int>[-2, 0, 2]) {
      DateTime? finPrecedent;
      for (var a = anneeHegirienneMin; a <= anneeHegirienneMax; a++) {
        for (var m = 1; m <= 12; m++) {
          final g = construireGrille(systeme: SystemeCalendrier.hegirien, annee: a, mois: m, aujourdhui: auj, ajustementFiqh: ajust);
          expect(g.jours.length >= 29 && g.jours.length <= 30, true, reason: '$a/$m : ${g.jours.length} jours');
          expect(g.jours.first.hegirien.jour, 1, reason: '$a/$m');
          for (var i = 0; i < g.jours.length; i++) {
            final c = g.jours[i];
            expect(c.hegirien.annee == a && c.hegirien.moisNum == m && c.hegirien.jour == i + 1, true, reason: '$a/$m jour ${i + 1}');
            if (i > 0) expect(c.date, DateTime(g.jours[i - 1].date.year, g.jours[i - 1].date.month, g.jours[i - 1].date.day + 1));
          }
          if (finPrecedent != null) expect(g.jours.first.date, DateTime(finPrecedent.year, finPrecedent.month, finPrecedent.day + 1), reason: '$a/$m');
          finPrecedent = g.jours.last.date;
        }
      }
    }
  });

  test('tout jour grégorien se retrouve dans le mois hégirien que la conversion lui donne', () {
    var d = DateTime(1990, 1, 1);
    while (d.year < 2060) {
      final h = hegirienDe(d, ajustementFiqh: 0);
      final g = grilleDeLaDate(d, systeme: SystemeCalendrier.hegirien, aujourdhui: auj);
      expect(g.annee == h.annee && g.mois == h.moisNum, true, reason: '$d');
      expect(g.jours[h.jour - 1].date, d, reason: '$d');
      d = DateTime(d.year, d.month, d.day + 37);
    }
  });

  test('les grandes dates sont portées par les bonnes cases, comme evenementHegirien le dit', () {
    final g = construireGrille(systeme: SystemeCalendrier.hegirien, annee: 1448, mois: 9, aujourdhui: auj);
    expect(g.jours.first.evenement, 'evt_ramadan');
    var avecEvenement = 0;
    for (final c in g.jours) {
      expect(c.evenement, evenementHegirien(9, c.hegirien.jour), reason: 'jour ${c.hegirien.jour}');
      if (c.evenement != null) avecEvenement++;
    }
    expect(avecEvenement, greaterThan(5));
    expect(g.principal(g.jours[0]), 1);
    expect(g.secondaire(g.jours[0]), g.jours[0].date.day);
    // Vu depuis le calendrier grégorien, la même case porte la même grande date.
    final greg = construireGrille(systeme: SystemeCalendrier.gregorien, annee: g.jours.first.date.year, mois: g.jours.first.date.month, aujourdhui: auj);
    expect(greg.jours.firstWhere((c) => c.date == g.jours.first.date).evenement, 'evt_ramadan');
  });

  test('navigation : suivant et précédent changent d\'année en décembre et en janvier', () {
    final dec = construireGrille(systeme: SystemeCalendrier.gregorien, annee: 2026, mois: 12, aujourdhui: auj);
    final jan = dec.suivant;
    expect(jan.annee, 2027);
    expect(jan.mois, 1);
    expect(jan.precedent.annee, 2026);
    expect(jan.precedent.mois, 12);
    final h = construireGrille(systeme: SystemeCalendrier.hegirien, annee: 1448, mois: 12, aujourdhui: auj);
    expect(h.suivant.annee, 1449);
    expect(h.suivant.mois, 1);
    expect(h.decaler(-12).annee, 1447);
    expect(h.decaler(-12).mois, 12);
    expect(h.decaler(13).mois, 1);
  });

  test('on remonte dans le passé et on avance dans le futur de plusieurs années', () {
    final g = construireGrille(systeme: SystemeCalendrier.gregorien, annee: 2026, mois: 12, aujourdhui: auj);
    final passe = g.decaler(-12 * 30);
    expect(passe.annee, 1996);
    expect(passe.mois, 12);
    final futur = g.decaler(12 * 40 + 3);
    expect(futur.annee, 2067);
    expect(futur.mois, 3);
  });

  test('bornes : on ne sort pas du calendrier', () {
    final premier = construireGrille(systeme: SystemeCalendrier.gregorien, annee: anneeGregorienneMin, mois: 1, aujourdhui: auj);
    expect(premier.peutReculer, false);
    expect(premier.precedent.annee, anneeGregorienneMin);
    expect(premier.precedent.mois, 1);
    final dernier = construireGrille(systeme: SystemeCalendrier.gregorien, annee: anneeGregorienneMax, mois: 12, aujourdhui: auj);
    expect(dernier.peutAvancer, false);
    expect(dernier.suivant.mois, 12);
    final hmin = construireGrille(systeme: SystemeCalendrier.hegirien, annee: anneeHegirienneMin, mois: 1, aujourdhui: auj);
    expect(hmin.peutReculer, false);
    final hmax = construireGrille(systeme: SystemeCalendrier.hegirien, annee: anneeHegirienneMax, mois: 12, aujourdhui: auj);
    expect(hmax.peutAvancer, false);
    expect(() => construireGrille(systeme: SystemeCalendrier.gregorien, annee: 1899, mois: 12), throwsArgumentError);
    expect(() => construireGrille(systeme: SystemeCalendrier.gregorien, annee: 2026, mois: 13), throwsArgumentError);
    // Une date hors bornes est ramenée au bord.
    expect(grilleDeLaDate(DateTime(1850, 5, 5), systeme: SystemeCalendrier.gregorien, aujourdhui: auj).annee, anneeGregorienneMin);
  });

  test('changer de calendrier garde le jour de repère (aujourd\'hui s\'il est dans le mois)', () {
    final g = construireGrille(systeme: SystemeCalendrier.gregorien, annee: 2026, mois: 12, aujourdhui: auj);
    expect(g.repere, DateTime(2026, 12, 2));
    final h = g.basculer();
    expect(h.systeme, SystemeCalendrier.hegirien);
    expect(h.jours.any((c) => c.date == DateTime(2026, 12, 2)), true);
    final retour = h.basculer();
    expect(retour.systeme, SystemeCalendrier.gregorien);
    expect(retour.annee, 2026);
    expect(retour.mois, 12);
    // Loin d'aujourd'hui : le repère est le milieu du mois, et il reste dans le mois d'arrivée.
    final loin = construireGrille(systeme: SystemeCalendrier.gregorien, annee: 2010, mois: 3, aujourdhui: auj);
    expect(loin.basculer().jours.any((c) => c.date == loin.repere), true);
  });

  test('l\'ajustement lunaire décale les dates hégiriennes comme partout ailleurs', () {
    final a = construireGrille(systeme: SystemeCalendrier.gregorien, annee: 2026, mois: 12, aujourdhui: auj, ajustementFiqh: 0);
    final b = construireGrille(systeme: SystemeCalendrier.gregorien, annee: 2026, mois: 12, aujourdhui: auj, ajustementFiqh: 2);
    expect(a.jours[10].hegirien == b.jours[10].hegirien, false);
    // Le mois navigué garde l'ajustement.
    expect(b.suivant.ajustementFiqh, 2);
  });
}
