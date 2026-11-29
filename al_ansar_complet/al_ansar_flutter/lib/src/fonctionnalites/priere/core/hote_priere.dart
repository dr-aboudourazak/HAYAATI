/// Ce que l'application hôte (HAYAATI) fournit à la fonctionnalité Prière : le lieu, les réglages choisis par la personne et les
/// prières déjà cochées aujourd'hui. Dart pur : aucune dépendance Flutter, donc testable sans appareil.
library;

import 'methodes_calcul.dart';
import 'precautions.dart';

/// Le lieu pour lequel on calcule les horaires.
class LieuPriere {
  const LieuPriere({required this.latitude, required this.longitude, this.nom = '', this.decalageUtc});

  final double latitude;
  final double longitude;

  /// Nom affiché (ville), vide si inconnu.
  final String nom;

  /// Décalage UTC fixe en heures. Null : le moteur prend le décalage que l'appareil applique ce jour-là (heure d'été comprise).
  /// Un décalage fixe est le bon choix pour un lieu qui n'est pas celui de l'appareil.
  final double? decalageUtc;

  /// Mêmes bornes que la validation de core/agenda_engine.py : latitude [-90, 90], longitude [-180, 180], valeurs finies.
  bool get estValide =>
      latitude.isFinite && longitude.isFinite && latitude >= -90 && latitude <= 90 && longitude >= -180 && longitude <= 180;
}

/// Hauteur de l'ombre retenue pour l'Asr.
enum EcoleAsr {
  /// Ombre simple : écoles chafiite, malikite et hanbalite.
  standard,

  /// Ombre double : école hanafite.
  hanafite;

  bool get estHanafite => this == EcoleAsr.hanafite;

  /// Convertit le nom d'école enregistré par HAYAATI (« Malikite », « Hanafite », « Chafiite »...). Seule l'école hanafite change
  /// le calcul ; toute autre valeur, y compris absente, donne [standard] (comme `obtenir_heures_prieres_journee` du moteur Python).
  static EcoleAsr depuisDoctrine(String? doctrine) {
    final d = (doctrine ?? '').trim().toLowerCase();
    return d == 'hanafite' || d == 'hanafi' ? EcoleAsr.hanafite : EcoleAsr.standard;
  }
}

/// Les réglages de Prière choisis par la personne.
class ReglagesPriere {
  const ReglagesPriere({
    this.methode = MethodeCalcul.mwl,
    this.ecoleAsr = EcoleAsr.standard,
    this.precaution = PrecautionHoraires.prudente,
    this.regleHautesLatitudes = RegleHautesLatitudes.automatique,
    this.ajustementLunaireJours = 0,
    this.fenetreRappelMinutes = 5,
  });

  final MethodeCalcul methode;
  final EcoleAsr ecoleAsr;
  final PrecautionHoraires precaution;
  final RegleHautesLatitudes regleHautesLatitudes;

  /// Décalage du calendrier hégirien en jours (réglage « selon l'observation du croissant dans mon pays »), borné à ±2 par le
  /// calendrier lui-même.
  final int ajustementLunaireJours;

  /// Durée avant l'heure d'une prière non cochée pendant laquelle elle est « imminente ».
  final int fenetreRappelMinutes;

  /// Copie où seuls la méthode de calcul et l'école de l'Asr changent (les deux réglages que la personne fait elle-même).
  ReglagesPriere copieAvec({MethodeCalcul? methode, EcoleAsr? ecoleAsr}) => ReglagesPriere(
        methode: methode ?? this.methode,
        ecoleAsr: ecoleAsr ?? this.ecoleAsr,
        precaution: precaution,
        regleHautesLatitudes: regleHautesLatitudes,
        ajustementLunaireJours: ajustementLunaireJours,
        fenetreRappelMinutes: fenetreRappelMinutes,
      );

  /// Ce que l'hôte enregistre : la clé de la méthode et le nom de l'école de l'Asr.
  Map<String, Object> toJson() => <String, Object>{'methode': methode.cle, 'ecole_asr': ecoleAsr.name};

  /// Relit des réglages enregistrés par-dessus [base]. Une clé inconnue, absente ou abîmée laisse la valeur de [base] : un fichier
  /// abîmé ne doit jamais empêcher le calcul des horaires.
  static ReglagesPriere depuisJson(Object? json, {ReglagesPriere base = const ReglagesPriere()}) {
    if (json is! Map) return base;
    final cle = json['methode'];
    final ecole = json['ecole_asr'];
    return base.copieAvec(
      methode: cle is String ? MethodeCalcul.depuisCle(cle) : null,
      ecoleAsr: ecole is String ? EcoleAsr.depuisDoctrine(ecole) : null,
    );
  }
}

/// Tout ce que l'hôte transmet à la fonctionnalité Prière.
class PriereHote {
  const PriereHote({
    required this.lieu,
    this.reglages = const ReglagesPriere(),
    this.faites = const <String>{},
  });

  final LieuPriere lieu;
  final ReglagesPriere reglages;

  /// Clés (fajr, dhuhr, asr, maghrib, isha) des prières que la personne a cochées aujourd'hui dans Mouhasabah. LECTURE SEULE : le
  /// suivi des prières appartient à Mouhasabah (c'est lui qui coche, et c'est lui qui décide où commence la journée : dans le code
  /// Python, une heure avant Fajr, pas à minuit). L'écran Prière n'affiche que cet état.
  final Set<String> faites;
}

/// La présentation de l'écran Prière, au choix de la personne.
enum StyleEcranPriere {
  /// La rosace : la boussole au centre, six branches (cinq prières et le lever du soleil) reliées par des tiges. Présentation par défaut.
  rosace,

  /// Boussole, puis la liste des prières avec leur heure et leur alarme.
  liste;

  /// Nom enregistré par l'hôte.
  String get nomStocke => name;

  /// Relit un nom enregistré ; toute valeur inconnue ou absente donne [rosace] (la liste doit avoir été choisie).
  static StyleEcranPriere depuisNom(String? nom) => nom == 'liste' ? StyleEcranPriere.liste : StyleEcranPriere.rosace;
}
