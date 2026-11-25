/// Programme, annule et reprogramme les alarmes d'adhan. Il ne parle pas au système lui-même : il passe par un [MoteurAlarme], de sorte
/// que toute la logique (quoi annuler, quoi programmer, quand compléter) se teste sans téléphone.
library;

import 'alarmes_priere.dart';
import 'hote_priere.dart';

/// Ce que le système doit savoir faire pour les alarmes. L'implémentation réelle (paquet `alarm`) est dans `services/alarme_adhan.dart`.
abstract class MoteurAlarme {
  /// Demande les autorisations nécessaires (notifications, alarmes exactes). Vrai si le système peut programmer des alarmes.
  Future<bool> demanderPermissions();

  /// Programme une alarme. Reprogrammer un identifiant existant remplace l'alarme.
  Future<void> programmer(AlarmePrevue alarme);

  /// Annule l'alarme [id]. Annuler un identifiant inconnu est sans effet.
  Future<void> annuler(int id);
}

/// Ce qu'une replanification a fait.
class ResultatPlanification {
  const ResultatPlanification({
    required this.programmees,
    required this.echecs,
    required this.annulees,
    this.couvertureJusqua,
    this.permissionsAccordees = true,
  });

  final int programmees;
  final int echecs;
  final int annulees;

  /// L'instant de la dernière alarme programmée, ou null s'il n'y en a aucune.
  final DateTime? couvertureJusqua;

  /// Faux quand le système a refusé les autorisations (notifications, alarmes exactes) : les alarmes risquent de ne pas sonner, et
  /// l'écran doit le dire. Vrai aussi quand il n'y avait rien à programmer.
  final bool permissionsAccordees;
}

class GestionnaireAlarmes {
  GestionnaireAlarmes(this.moteur, {this.jours = fenetrePlanificationJours});

  final MoteurAlarme moteur;
  final int jours;
  DateTime? _couverture;

  /// L'instant jusqu'où les alarmes sont programmées, ou null avant la première replanification (ou sans alarme active).
  DateTime? get couvertureJusqua => _couverture;

  /// Tous les identifiants que cette fenêtre peut avoir utilisés, avec un jour de marge de chaque côté. Les identifiants sont stables :
  /// on annule par balayage, sans rien mémoriser, et cela marche aussi après un redémarrage de l'application.
  static List<int> identifiantsAAnnuler(DateTime maintenant, int jours) {
    return <int>[
      for (var delta = -1; delta <= jours + 1; delta++)
        for (var rang = 0; rang < clesAlarmes.length; rang++)
          identifiantAlarmePriere(DateTime(maintenant.year, maintenant.month, maintenant.day + delta), rang),
    ];
  }

  /// Annule les alarmes de prière puis programme celles de la fenêtre. À appeler au lancement, quand la position, les réglages ou les
  /// préférences d'alarme changent, et par [verifierCouverture] quand la couverture s'amenuise.
  ///
  /// Une alarme qui échoue n'empêche pas les suivantes : elle est comptée dans `echecs`.
  Future<ResultatPlanification> replanifier({
    required LieuPriere lieu,
    required ReglagesPriere reglages,
    required ReglagesAlarmes alarmes,
    required DateTime maintenant,
    required String Function(String) t,
  }) async {
    final prevues = planifierAlarmesPrieres(lieu: lieu, reglages: reglages, alarmes: alarmes, maintenant: maintenant, t: t, jours: jours);

    var annulees = 0;
    for (final id in identifiantsAAnnuler(maintenant, jours)) {
      try {
        await moteur.annuler(id);
        annulees++;
      } catch (_) {
        // Un identifiant qui ne s'annule pas ne doit pas bloquer le reste.
      }
    }

    var programmees = 0;
    var echecs = 0;
    var permissions = true;
    if (prevues.isNotEmpty) {
      try {
        permissions = await moteur.demanderPermissions();
      } catch (_) {
        permissions = false; // on essaie quand même : le système tranchera à la programmation
      }
    }
    DateTime? derniere;
    for (final a in prevues) {
      try {
        await moteur.programmer(a);
        programmees++;
        if (derniere == null || a.instant.isAfter(derniere)) derniere = a.instant;
      } catch (_) {
        echecs++;
      }
    }
    _couverture = derniere;
    return ResultatPlanification(
      programmees: programmees,
      echecs: echecs,
      annulees: annulees,
      couvertureJusqua: derniere,
      permissionsAccordees: permissions,
    );
  }

  /// L'alarme d'essai : l'adhan sonne une fois dans 10 secondes, pour vérifier que les alarmes fonctionnent sur ce téléphone (son,
  /// autorisations, économiseur de batterie). Rend faux si le système la refuse.
  Future<bool> tester(DateTime maintenant, String Function(String) t) async {
    try {
      await moteur.demanderPermissions();
      await moteur.programmer(AlarmePrevue(
        id: identifiantAlarmeEssai,
        cle: 'essai',
        instant: maintenant.add(const Duration(seconds: 10)),
        son: sonAdhan,
        volume: 1.0,
        vibrer: true,
        titre: t('alarme_test_titre'),
        corps: t('alarme_test_corps'),
        sonneries: 1,
      ));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Annule toutes les alarmes de prière (par exemple quand la personne désactive les six).
  Future<void> toutAnnuler(DateTime maintenant) async {
    for (final id in identifiantsAAnnuler(maintenant, jours)) {
      try {
        await moteur.annuler(id);
      } catch (_) {}
    }
    _couverture = null;
  }

  /// Heures restantes avant la fin de la couverture (0 si aucune alarme n'est programmée).
  double heuresDeCouverture(DateTime maintenant) {
    final c = _couverture;
    if (c == null) return 0;
    final h = c.difference(maintenant).inMinutes / 60.0;
    return h < 0 ? 0 : h;
  }

  /// Vrai quand il faut reprogrammer : la couverture est inférieure à [seuilHeures] (12 h par défaut, comme le code Python qui vérifie
  /// toutes les 6 h). Sans alarme programmée, c'est faux : s'il n'y a rien à programmer, rien ne manque.
  bool verifierCouverture(DateTime maintenant, {double seuilHeures = 12}) {
    if (_couverture == null) return false;
    return heuresDeCouverture(maintenant) < seuilHeures;
  }
}
