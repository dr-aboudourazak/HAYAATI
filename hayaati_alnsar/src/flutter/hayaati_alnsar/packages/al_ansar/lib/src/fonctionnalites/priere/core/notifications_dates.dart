/// Notifications des grandes dates du calendrier hégirien : quelles dates, à quelle heure, avec quel texte. Dart pur : le système de
/// notifications est derrière [MoteurNotification] (implémentation réelle : services/notification_dates.dart), de sorte que toute la
/// logique se teste sans téléphone.
///
/// Les dates viennent du calendrier calculé (voir [evenementHegirien]) : le jour réel peut différer d'un jour selon l'annonce locale.
/// C'est pourquoi le titre de chaque notification le dit, et pourquoi le réglage d'ajustement lunaire (en jours) est pris en compte.
library;

import 'dart:developer' as dev;

import 'calendrier_hegirien.dart';
import 'texte_evenement.dart';

const int _baseIdentifiants = 700000000;
const int _largeurIdentifiants = 100000;

/// Identifiant stable de la notification de la date [jour] (un seul événement notifié par jour). Les identifiants de ce lot occupent
/// [700000000, 700100000) : ils ne croisent pas ceux des alarmes d'adhan (date × 10 + rang, au plus 2,7e8).
int identifiantNotificationDate(DateTime jour) {
  final jours = DateTime.utc(jour.year, jour.month, jour.day).difference(DateTime.utc(2020, 1, 1)).inDays;
  return _baseIdentifiants + jours;
}

/// Vrai pour un identifiant de la plage des notifications de dates : le gestionnaire n'annule que ceux-là.
bool estIdentifiantNotificationDate(int id) => id >= _baseIdentifiants && id < _baseIdentifiants + _largeurIdentifiants;

/// Quand prévenir pour une date : [decalageJours] = -1 la veille, 0 le jour même ; [heure] locale ; [jourHegire] limite la règle à un
/// jour du mois hégirien (l'événement « jours blancs » revient les 13, 14 et 15 : on ne prévient que le 13).
class _Regle {
  const _Regle({required this.decalageJours, required this.heure, this.jourHegire});

  final int decalageJours;
  final int heure;
  final int? jourHegire;
}

/// Les grandes dates notifiées. Les jeûnes sont annoncés la veille à 20 h (le jeûne commence à l'aube) ; les nuits impaires de Ramadan
/// à 17 h le jour qui les précède ; le nouvel an et les jours de Tachriq le matin. Ne sont pas notifiés : « fin de Ramadan » (couvert
/// par les nuits impaires) et les jours 2 à 8 de Dhu al-Hijjah (le premier suffit).
const Map<String, _Regle> _regles = <String, _Regle>{
  'evt_nouvel_an_hegirien': _Regle(decalageJours: 0, heure: 8),
  'evt_tasua': _Regle(decalageJours: -1, heure: 20),
  'evt_achoura': _Regle(decalageJours: -1, heure: 20),
  'evt_ramadan': _Regle(decalageJours: -1, heure: 20),
  'evt_nuit_impaire_21': _Regle(decalageJours: 0, heure: 17),
  'evt_nuit_impaire_23': _Regle(decalageJours: 0, heure: 17),
  'evt_nuit_impaire_25': _Regle(decalageJours: 0, heure: 17),
  'evt_nuit_impaire_27': _Regle(decalageJours: 0, heure: 17),
  'evt_nuit_impaire_29': _Regle(decalageJours: 0, heure: 17),
  'evt_aid_fitr': _Regle(decalageJours: -1, heure: 20),
  'evt_six_shawwal': _Regle(decalageJours: -1, heure: 20, jourHegire: 2),
  'evt_dhu_hijjah_1': _Regle(decalageJours: -1, heure: 20),
  'evt_arafa': _Regle(decalageJours: -1, heure: 20),
  'evt_aid_adha': _Regle(decalageJours: -1, heure: 20),
  'evt_tachriq': _Regle(decalageJours: 0, heure: 8, jourHegire: 11),
  'evt_jours_blancs': _Regle(decalageJours: -1, heure: 20, jourHegire: 13),
};

/// Les clés d'événements qui déclenchent une notification (pour les tests et l'affichage).
List<String> clesDatesNotifiees() => List<String>.unmodifiable(_regles.keys);

/// Une notification à programmer pour une grande date.
class NotificationDate {
  const NotificationDate({
    required this.id,
    required this.cle,
    required this.instant,
    required this.dateEvenement,
    required this.veille,
  });

  final int id;

  /// La clé d'événement (par exemple evt_aid_adha), celle de [evenementHegirien].
  final String cle;

  /// Le moment de la notification, en heure locale.
  final DateTime instant;

  /// Le jour (à minuit, heure locale) où tombe l'événement.
  final DateTime dateEvenement;

  /// Vrai quand la notification est envoyée la veille de l'événement.
  final bool veille;
}

/// Les prochaines notifications de grandes dates après [maintenant], dans l'ordre, au plus [maximum] dans les [horizonJours] jours.
List<NotificationDate> planifierNotificationsDates({
  required DateTime maintenant,
  int horizonJours = 120,
  int maximum = 8,
  int ajustementFiqh = 0,
}) {
  final liste = <NotificationDate>[];
  for (var delta = 0; delta <= horizonJours + 1; delta++) {
    final jour = DateTime(maintenant.year, maintenant.month, maintenant.day + delta);
    final h = hegirienDe(jour, ajustementFiqh: ajustementFiqh);
    final cle = evenementHegirien(h.moisNum, h.jour);
    if (cle == null) continue;
    final regle = _regles[cle];
    if (regle == null) continue;
    if (regle.jourHegire != null && regle.jourHegire != h.jour) continue;
    final instant = DateTime(jour.year, jour.month, jour.day + regle.decalageJours, regle.heure);
    if (!instant.isAfter(maintenant)) continue;
    liste.add(NotificationDate(
      id: identifiantNotificationDate(jour),
      cle: cle,
      instant: instant,
      dateEvenement: jour,
      veille: regle.decalageJours < 0,
    ));
  }
  liste.sort((a, b) => a.instant.compareTo(b.instant));
  return liste.length > maximum ? liste.sublist(0, maximum) : liste;
}

/// Une notification prête pour le système : l'identifiant, le moment et les textes déjà traduits.
class NotificationProgrammee {
  const NotificationProgrammee({required this.id, required this.instant, required this.titre, required this.corps});

  final int id;
  final DateTime instant;
  final String titre;
  final String corps;
}

/// Ce que le système doit savoir faire pour les notifications. L'implémentation réelle est dans `services/notification_dates.dart`.
abstract class MoteurNotification {
  /// Demande l'autorisation d'afficher des notifications. Vrai si elle est accordée (ou sans objet).
  Future<bool> demanderPermission();

  /// Programme une notification. Reprogrammer un identifiant existant la remplace.
  Future<void> programmer(NotificationProgrammee notification);

  /// Annule la notification [id]. Annuler un identifiant inconnu est sans effet.
  Future<void> annuler(int id);

  /// Les identifiants des notifications actuellement programmées.
  Future<List<int>> enAttente();
}

/// Programme, annule et reprogramme les notifications de grandes dates. À appeler à chaque ouverture de l'écran Prière, au changement
/// de langue et quand la personne active ou coupe le réglage : les identifiants sont stables, rien n'est mémorisé.
class GestionnaireNotificationsDates {
  GestionnaireNotificationsDates(this.moteur, {this.horizonJours = 120, this.maximum = 8});

  final MoteurNotification moteur;
  final int horizonJours;
  final int maximum;

  /// Annule d'abord toutes les notifications de dates déjà programmées (et elles seules), puis, si [actives], programme les
  /// prochaines avec les textes de [t]. Rend le nombre de notifications programmées. Une panne du système ne lève jamais d'erreur :
  /// l'écran Prière doit rester utilisable.
  Future<int> replanifier({
    required DateTime maintenant,
    required String Function(String) t,
    required bool actives,
    int ajustementFiqh = 0,
  }) async {
    try {
      for (final id in await moteur.enAttente()) {
        if (estIdentifiantNotificationDate(id)) await moteur.annuler(id);
      }
    } catch (e) {
      dev.log('Annulation des notifications de dates impossible : $e', name: 'hayaati.notifications');
    }
    if (!actives) return 0;
    final prevues = planifierNotificationsDates(
      maintenant: maintenant,
      horizonJours: horizonJours,
      maximum: maximum,
      ajustementFiqh: ajustementFiqh,
    );
    if (prevues.isEmpty) return 0;
    try {
      if (!await moteur.demanderPermission()) return 0;
    } catch (e) {
      dev.log('Autorisation des notifications impossible : $e', name: 'hayaati.notifications');
      return 0;
    }
    var programmees = 0;
    for (final p in prevues) {
      final titre = p.veille ? t('notif_date_titre_veille') : t('notif_date_titre_jour');
      try {
        await moteur.programmer(NotificationProgrammee(id: p.id, instant: p.instant, titre: titre, corps: texteEvenement(p.cle, t)));
        programmees++;
      } catch (e) {
        dev.log('Notification ${p.cle} non programmée : $e', name: 'hayaati.notifications');
      }
    }
    return programmees;
  }
}
