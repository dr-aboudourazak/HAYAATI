import 'package:al_ansar/al_ansar.dart';
import 'package:flutter_test/flutter_test.dart';

class _Faux implements MoteurNotification {
  _Faux({this.permission = true, this.enAttenteInitiale = const <int>[]});

  final bool permission;
  final List<int> enAttenteInitiale;
  final List<NotificationProgrammee> programmees = <NotificationProgrammee>[];
  final List<int> annulees = <int>[];
  int demandes = 0;

  @override
  Future<bool> demanderPermission() async {
    demandes++;
    return permission;
  }

  @override
  Future<void> programmer(NotificationProgrammee notification) async => programmees.add(notification);

  @override
  Future<void> annuler(int id) async => annulees.add(id);

  @override
  Future<List<int>> enAttente() async => enAttenteInitiale;
}

/// Lot G1c : notifications des grandes dates du calendrier hégirien.
void main() {
  final depart = DateTime(2026, 11, 25, 10);

  group('Planification', () {
    test('les notifications sont à venir, dans l\'ordre, en nombre limité, avec des identifiants distincts', () {
      final l = planifierNotificationsDates(maintenant: depart, horizonJours: 400, maximum: 8);
      expect(l, isNotEmpty);
      expect(l.length, lessThanOrEqualTo(8));
      for (final n in l) {
        expect(n.instant.isAfter(depart), isTrue, reason: n.cle);
        expect(clesDatesNotifiees(), contains(n.cle));
        expect(estIdentifiantNotificationDate(n.id), isTrue);
      }
      for (var i = 1; i < l.length; i++) {
        expect(l[i].instant.isBefore(l[i - 1].instant), isFalse);
      }
      expect(l.map((n) => n.id).toSet().length, l.length);
    });

    test('la veille à 20 h pour les jeûnes, le jour même pour le nouvel an et les nuits impaires', () {
      final l = planifierNotificationsDates(maintenant: DateTime(2026, 6, 1), horizonJours: 400, maximum: 200);
      for (final n in l) {
        if (n.veille) {
          expect(n.instant.hour, 20, reason: n.cle);
          final jourAvant = DateTime(n.dateEvenement.year, n.dateEvenement.month, n.dateEvenement.day - 1);
          expect(DateTime(n.instant.year, n.instant.month, n.instant.day), jourAvant, reason: n.cle);
        } else {
          expect(DateTime(n.instant.year, n.instant.month, n.instant.day), n.dateEvenement, reason: n.cle);
        }
      }
    });

    test('une année hégirienne contient les grandes dates attendues, une seule fois les jours blancs par mois', () {
      final l = planifierNotificationsDates(maintenant: DateTime(2026, 6, 1), horizonJours: 400, maximum: 400);
      final cles = l.map((n) => n.cle).toList();
      for (final attendue in <String>['evt_nouvel_an_hegirien', 'evt_tasua', 'evt_achoura', 'evt_ramadan', 'evt_aid_fitr', 'evt_dhu_hijjah_1', 'evt_arafa', 'evt_aid_adha']) {
        expect(cles, contains(attendue));
      }
      final blancs = cles.where((c) => c == 'evt_jours_blancs').length;
      expect(blancs, inInclusiveRange(9, 13));
      expect(cles, isNot(contains('evt_fin_ramadan')));
      expect(cles.where((c) => c.startsWith('evt_dhu_hijjah_') && c != 'evt_dhu_hijjah_1'), isEmpty);
    });

    test('l\'ajustement lunaire décale les dates d\'un jour', () {
      final a = planifierNotificationsDates(maintenant: depart, horizonJours: 200, maximum: 3);
      final b = planifierNotificationsDates(maintenant: depart, horizonJours: 200, maximum: 3, ajustementFiqh: 1);
      expect(b.first.dateEvenement == a.first.dateEvenement && b.first.cle == a.first.cle, isFalse);
    });

    test('les identifiants ne croisent pas ceux des alarmes d\'adhan', () {
      final alarme = identifiantAlarmePriere(DateTime(2026, 11, 25), 4);
      expect(estIdentifiantNotificationDate(alarme), isFalse);
      expect(estIdentifiantNotificationDate(identifiantNotificationDate(DateTime(2026, 11, 25))), isTrue);
    });
  });

  group('Gestionnaire', () {
    test('programme les prochaines dates avec les textes traduits', () async {
      final faux = _Faux();
      final t = Textes('fr').call;
      final n = await GestionnaireNotificationsDates(faux).replanifier(maintenant: depart, t: t, actives: true);
      expect(n, faux.programmees.length);
      expect(n, greaterThan(0));
      expect(faux.demandes, 1);
      for (final p in faux.programmees) {
        expect(p.titre, anyOf('Demain, selon le calendrier calculé', 'Aujourd\'hui, selon le calendrier calculé'));
        expect(p.corps.trim(), isNotEmpty);
        expect(p.corps, isNot(startsWith('evt_')));
      }
    });

    test('annule seulement ses propres notifications, avant de reprogrammer', () async {
      final propre = identifiantNotificationDate(DateTime(2026, 12, 1));
      final faux = _Faux(enAttenteInitiale: <int>[propre, 5, identifiantAlarmePriere(DateTime(2026, 11, 26), 0)]);
      await GestionnaireNotificationsDates(faux).replanifier(maintenant: depart, t: Textes('fr').call, actives: true);
      expect(faux.annulees, <int>[propre]);
    });

    test('désactivé : annule, ne programme rien et ne demande aucune autorisation', () async {
      final propre = identifiantNotificationDate(DateTime(2026, 12, 1));
      final faux = _Faux(enAttenteInitiale: <int>[propre]);
      final n = await GestionnaireNotificationsDates(faux).replanifier(maintenant: depart, t: Textes('fr').call, actives: false);
      expect(n, 0);
      expect(faux.annulees, <int>[propre]);
      expect(faux.programmees, isEmpty);
      expect(faux.demandes, 0);
    });

    test('autorisation refusée : rien n\'est programmé', () async {
      final faux = _Faux(permission: false);
      final n = await GestionnaireNotificationsDates(faux).replanifier(maintenant: depart, t: Textes('fr').call, actives: true);
      expect(n, 0);
      expect(faux.programmees, isEmpty);
    });

    test('les textes existent dans les quatre langues', () {
      for (final l in <String>['fr', 'en', 'ar', 'ha']) {
        final t = Textes(l).call;
        for (final cle in <String>['notif_date_titre_veille', 'notif_date_titre_jour', 'priere_reglages_dates', 'priere_reglages_dates_note']) {
          expect(t(cle), isNot(cle), reason: '$l : $cle');
        }
      }
    });
  });
}
