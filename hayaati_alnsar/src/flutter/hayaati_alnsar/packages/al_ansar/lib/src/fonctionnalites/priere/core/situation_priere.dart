/// La situation de Prière à un instant donné : état de chaque prière, prochaine prière avec compte à rebours, date hégirienne et
/// grandes dates. C'est la logique que l'écran Prière et le badge Kaaba affichent ; elle remplace `evaluer_etat_prieres_en_direct`
/// (core/agenda_engine.py) et le calcul du compte à rebours de page_onboarding_vivant.py. Dart pur : le contrôleur Flutter qui
/// l'appelle (lot F4) n'a plus qu'à notifier l'écran.
library;

import 'calendrier_hegirien.dart';
import 'horaires.dart';
import 'hote_priere.dart';
import 'methodes_calcul.dart';
import 'precautions.dart';

/// Les cinq prières obligatoires, dans l'ordre de la journée (clés du moteur Python). Le lever du soleil n'en fait pas partie.
const List<String> prieresObligatoires = <String>['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];

/// État d'une prière dans la journée.
enum EtatPriere {
  /// Cochée par la personne.
  faite,

  /// Pas cochée, et l'heure arrive dans la fenêtre de rappel (la fenêtre où l'alarme adhan sonne aussi).
  imminente,

  /// Pas cochée, et l'heure est passée.
  manquee,

  /// Pas cochée, et l'heure n'est pas encore proche. Une prière dont l'horaire n'existe pas ce jour-là (soleil de minuit, nuit
  /// polaire) reste aussi « à venir » : on ne la déclare jamais manquée.
  aVenir,
}

/// L'instant de chaque prière obligatoire pour le jour des [horaires], ou null si l'horaire n'existe pas.
///
/// Un Isha qui tombe après minuit (hautes latitudes, ou méthode à délai long) est affiché « HH:MM » du jour suivant : il est
/// ramené au lendemain pour que les comparaisons restent justes.
Map<String, DateTime?> instantsPrieres(HorairesJour horaires) {
  final h = horaires.toMap();
  final r = <String, DateTime?>{for (final cle in prieresObligatoires) cle: horaires.instant(h[cle]!)};
  final maghrib = r['maghrib'];
  final isha = r['isha'];
  if (maghrib != null && isha != null && !isha.isAfter(maghrib)) {
    r['isha'] = DateTime(isha.year, isha.month, isha.day + 1, isha.hour, isha.minute);
  }
  return r;
}

/// L'état de chacune des cinq prières à l'instant [maintenant]. Mêmes règles que `evaluer_etat_prieres_en_direct` : cochée = faite ;
/// sinon heure atteinte = manquée ; sinon dans les [fenetreMinutes] avant l'heure = imminente ; sinon à venir.
Map<String, EtatPriere> evaluerEtatPrieres(
  HorairesJour horaires,
  DateTime maintenant, {
  Set<String> faites = const <String>{},
  int fenetreMinutes = 5,
}) {
  final instants = instantsPrieres(horaires);
  final etats = <String, EtatPriere>{};
  for (final cle in prieresObligatoires) {
    if (faites.contains(cle)) {
      etats[cle] = EtatPriere.faite;
      continue;
    }
    final t = instants[cle];
    if (t == null) {
      etats[cle] = EtatPriere.aVenir;
    } else if (!maintenant.isBefore(t)) {
      etats[cle] = EtatPriere.manquee;
    } else if (!maintenant.isBefore(t.subtract(Duration(minutes: fenetreMinutes)))) {
      etats[cle] = EtatPriere.imminente;
    } else {
      etats[cle] = EtatPriere.aVenir;
    }
  }
  return etats;
}

/// La prochaine prière et le temps qu'il reste.
class ProchainePriere {
  const ProchainePriere({required this.cle, required this.instant, required this.restant});

  /// fajr, dhuhr, asr, maghrib ou isha.
  final String cle;
  final DateTime instant;
  final Duration restant;

  /// Minutes restantes, arrondies à la minute supérieure (« dans 5 min » tant qu'il reste 4 min 30 s). Jamais négatif.
  int get minutesRestantes => restant.isNegative ? 0 : (restant.inSeconds + 59) ~/ 60;

  /// Le même compte à rebours en heures et minutes (135 min = 2 h 15).
  ({int heures, int minutes}) get decompte => (heures: minutesRestantes ~/ 60, minutes: minutesRestantes % 60);
}

/// La première prière dont l'instant est strictement après [maintenant] : aujourd'hui, sinon demain (puis les jours suivants si un
/// jour polaire supprime toutes les prières). Null seulement si aucune prière n'existe sur les jours examinés.
///
/// On examine aussi la veille : un Isha rejeté après minuit appartient encore à la journée d'hier.
ProchainePriere? trouverProchainePriere(
  CalculateurHoraires calculateur,
  DateTime maintenant, {
  MethodeCalcul methode = MethodeCalcul.mwl,
  bool asrHanafi = false,
  double? decalageUtc,
  PrecautionHoraires precaution = PrecautionHoraires.prudente,
  RegleHautesLatitudes regleHautesLatitudes = RegleHautesLatitudes.automatique,
}) {
  for (var decalage = -1; decalage <= 4; decalage++) {
    final jour = DateTime(maintenant.year, maintenant.month, maintenant.day + decalage);
    final h = calculateur.calculer(
      jour,
      methode: methode,
      asrHanafi: asrHanafi,
      decalageUtc: decalageUtc,
      precaution: precaution,
      regleHautesLatitudes: regleHautesLatitudes,
    );
    final instants = instantsPrieres(h);
    for (final cle in prieresObligatoires) {
      final t = instants[cle];
      if (t != null && t.isAfter(maintenant)) {
        return ProchainePriere(cle: cle, instant: t, restant: t.difference(maintenant));
      }
    }
  }
  return null;
}

/// Tout ce que l'écran Prière affiche à un instant donné.
class SituationPriere {
  const SituationPriere({
    required this.maintenant,
    required this.horaires,
    required this.etats,
    required this.prochaine,
    required this.dateHegirienne,
    required this.evenementDuJour,
    required this.evenementsDuMois,
  });

  final DateTime maintenant;
  final HorairesJour horaires;
  final Map<String, EtatPriere> etats;
  final ProchainePriere? prochaine;
  final DateHegirienne dateHegirienne;

  /// Clé de traduction de la grande date d'aujourd'hui (voir [evenementHegirien]), ou null.
  final String? evenementDuJour;
  final List<EvenementHegirien> evenementsDuMois;

  /// Nombre de prières obligatoires cochées aujourd'hui.
  int get nombreFaites => etats.values.where((e) => e == EtatPriere.faite).length;
}

/// Calcule la situation de Prière de l'hôte à l'instant [maintenant].
///
/// Lève [ArgumentError] si le lieu est invalide (voir [LieuPriere.estValide]) : l'hôte doit alors afficher un état d'erreur ou
/// retomber sur sa position de secours, pas des horaires faux.
SituationPriere calculerSituationPriere(PriereHote hote, DateTime maintenant) {
  final lieu = hote.lieu;
  if (!lieu.estValide) {
    throw ArgumentError('Position invalide : ${lieu.latitude}, ${lieu.longitude}');
  }
  final r = hote.reglages;
  final calculateur = CalculateurHoraires(latitude: lieu.latitude, longitude: lieu.longitude, fuseau: lieu.decalageUtc);
  final aujourdhui = DateTime(maintenant.year, maintenant.month, maintenant.day);
  final horaires = calculateur.calculer(
    aujourdhui,
    methode: r.methode,
    asrHanafi: r.ecoleAsr.estHanafite,
    precaution: r.precaution,
    regleHautesLatitudes: r.regleHautesLatitudes,
  );
  final h = hegirienDe(maintenant, ajustementFiqh: r.ajustementLunaireJours);
  return SituationPriere(
    maintenant: maintenant,
    horaires: horaires,
    etats: evaluerEtatPrieres(horaires, maintenant, faites: hote.faites, fenetreMinutes: r.fenetreRappelMinutes),
    prochaine: trouverProchainePriere(
      calculateur,
      maintenant,
      methode: r.methode,
      asrHanafi: r.ecoleAsr.estHanafite,
      precaution: r.precaution,
      regleHautesLatitudes: r.regleHautesLatitudes,
    ),
    dateHegirienne: h,
    evenementDuJour: evenementHegirien(h.moisNum, h.jour),
    evenementsDuMois: evenementsDuMois(maintenant, ajustementFiqh: r.ajustementLunaireJours),
  );
}
