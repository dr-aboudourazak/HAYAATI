/// Grille d'un mois, hégirien ou grégorien, avec navigation libre dans le passé et dans le futur (lot H1). Dart pur, sans Flutter.
///
/// Chaque case porte les deux dates et la grande date éventuelle (clé de traduction). Le mois hégirien est celui du calendrier
/// arithmétique de calendrier_hegirien.dart, avec le même ajustement de -2 à +2 jours que le reste de l'application.
library;

import 'calendrier_hegirien.dart';

enum SystemeCalendrier { hegirien, gregorien }

/// Bornes de navigation : de 1900 à 2200 en grégorien, ce qui correspond aux années 1318 à 1640 de l'Hégire.
const int anneeGregorienneMin = 1900;
const int anneeGregorienneMax = 2200;
const int anneeHegirienneMin = 1318;
const int anneeHegirienneMax = 1640;

/// Une case du calendrier.
class CelluleJour {
  const CelluleJour({required this.date, required this.hegirien, this.evenement, this.aujourdhui = false});

  /// Le jour, à minuit, heure locale.
  final DateTime date;
  final DateHegirienne hegirien;

  /// Clé de traduction de la grande date (voir evenementHegirien), ou null.
  final String? evenement;
  final bool aujourdhui;
}

/// Un mois affiché. Se construit avec [construireGrille] ou [grilleDeLaDate] ; se parcourt avec [suivant], [precedent] et [decaler].
class GrilleMois {
  const GrilleMois._({
    required this.systeme,
    required this.annee,
    required this.mois,
    required this.jours,
    required this.decalage,
    required this.premierJourSemaine,
    required this.ajustementFiqh,
    required this.aujourdhui,
  });

  final SystemeCalendrier systeme;

  /// Année et mois (1 à 12) dans le système affiché.
  final int annee;
  final int mois;
  final List<CelluleJour> jours;

  /// Nombre de cases vides avant le 1er du mois (0 à 6).
  final int decalage;

  /// DateTime.monday (1) à DateTime.sunday (7).
  final int premierJourSemaine;
  final int ajustementFiqh;
  final DateTime aujourdhui;

  int get semaines => ((decalage + jours.length) / 7).ceil();

  /// La case de rang [rang] dans la grille de [semaines] x 7 cases, ou null pour une case vide.
  CelluleJour? cellule(int rang) {
    final i = rang - decalage;
    return i >= 0 && i < jours.length ? jours[i] : null;
  }

  /// Le nombre mis en avant dans une case : le jour du système affiché.
  int principal(CelluleJour c) => systeme == SystemeCalendrier.hegirien ? c.hegirien.jour : c.date.day;

  /// Le petit nombre de la case : le jour de l'autre calendrier.
  int secondaire(CelluleJour c) => systeme == SystemeCalendrier.hegirien ? c.date.day : c.hegirien.jour;

  bool get peutReculer => _index(annee, mois) > _indexMin(systeme);
  bool get peutAvancer => _index(annee, mois) < _indexMax(systeme);

  /// Le mois [nombre] mois plus loin (négatif : plus tôt). Reste sur place si la borne est atteinte.
  GrilleMois decaler(int nombre) {
    final cible = (_index(annee, mois) + nombre).clamp(_indexMin(systeme), _indexMax(systeme));
    if (cible == _index(annee, mois)) return this;
    return construireGrille(
      systeme: systeme,
      annee: cible ~/ 12,
      mois: cible % 12 + 1,
      aujourdhui: aujourdhui,
      ajustementFiqh: ajustementFiqh,
      premierJourSemaine: premierJourSemaine,
    );
  }

  GrilleMois get suivant => decaler(1);
  GrilleMois get precedent => decaler(-1);

  /// Le jour qui sert de repère quand on change de calendrier : aujourd'hui s'il est dans ce mois, sinon le milieu du mois.
  DateTime get repere {
    final auj = DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day);
    for (final c in jours) {
      if (c.date == auj) return auj;
    }
    return jours[jours.length ~/ 2].date;
  }

  /// Le même repère dans l'autre calendrier.
  GrilleMois basculer() => grilleDeLaDate(
        repere,
        systeme: systeme == SystemeCalendrier.hegirien ? SystemeCalendrier.gregorien : SystemeCalendrier.hegirien,
        aujourdhui: aujourdhui,
        ajustementFiqh: ajustementFiqh,
        premierJourSemaine: premierJourSemaine,
      );
}

int _index(int annee, int mois) => annee * 12 + (mois - 1);
int _indexMin(SystemeCalendrier s) => _index(s == SystemeCalendrier.hegirien ? anneeHegirienneMin : anneeGregorienneMin, 1);
int _indexMax(SystemeCalendrier s) => _index(s == SystemeCalendrier.hegirien ? anneeHegirienneMax : anneeGregorienneMax, 12);

DateTime _minuit(DateTime d) => DateTime(d.year, d.month, d.day);

CelluleJour _cellule(DateTime date, DateTime aujourdhui, int ajustementFiqh) {
  final h = hegirienDe(date, ajustementFiqh: ajustementFiqh);
  return CelluleJour(date: date, hegirien: h, evenement: evenementHegirien(h.moisNum, h.jour), aujourdhui: date == aujourdhui);
}

/// Premier jour grégorien du mois hégirien demandé. Il n'existe pas de conversion directe : la conversion dans l'autre sens ne recule
/// jamais, on cherche donc par dichotomie le premier jour dont le mois est au moins celui demandé, autour d'une estimation.
DateTime _premierJourHegirien(int annee, int mois, int ajustementFiqh) {
  final cible = _index(annee, mois);
  int indexDuJour(int decalage) {
    final h = hegirienDe(DateTime(622, 7, 19 + decalage), ajustementFiqh: ajustementFiqh);
    return _index(h.annee, h.moisNum);
  }

  final estimation = ((annee - 1) * 10631 / 30 + (mois - 1) * 29.53).round();
  var bas = estimation - 60;
  var haut = estimation + 60;
  // L'estimation est à quelques jours près ; on élargit par sécurité si elle ne encadre pas le mois.
  for (var i = 0; i < 8 && indexDuJour(bas) >= cible; i++) {
    bas -= 60;
  }
  for (var i = 0; i < 8 && indexDuJour(haut) < cible; i++) {
    haut += 60;
  }
  if (indexDuJour(bas) >= cible || indexDuJour(haut) < cible) throw StateError('Mois hégirien introuvable : $annee/$mois');
  while (haut - bas > 1) {
    final milieu = (bas + haut) ~/ 2;
    if (indexDuJour(milieu) >= cible) {
      haut = milieu;
    } else {
      bas = milieu;
    }
  }
  if (indexDuJour(haut) != cible) throw StateError('Mois hégirien introuvable : $annee/$mois');
  return DateTime(622, 7, 19 + haut);
}

/// Construit le mois [mois] de l'année [annee] dans le système demandé.
/// [aujourdhui] est injectable pour les tests ; [premierJourSemaine] vaut lundi par défaut.
GrilleMois construireGrille({
  required SystemeCalendrier systeme,
  required int annee,
  required int mois,
  DateTime? aujourdhui,
  int ajustementFiqh = 0,
  int premierJourSemaine = DateTime.monday,
}) {
  if (mois < 1 || mois > 12) throw ArgumentError.value(mois, 'mois', 'doit être entre 1 et 12');
  if (premierJourSemaine < 1 || premierJourSemaine > 7) throw ArgumentError.value(premierJourSemaine, 'premierJourSemaine');
  final i = _index(annee, mois);
  if (i < _indexMin(systeme) || i > _indexMax(systeme)) throw ArgumentError.value('$annee/$mois', 'mois', 'hors des bornes du calendrier');
  final auj = _minuit(aujourdhui ?? DateTime.now());
  final ajust = ajustementFiqh.clamp(-2, 2);

  final jours = <CelluleJour>[];
  if (systeme == SystemeCalendrier.gregorien) {
    final n = DateTime(annee, mois + 1, 0).day;
    for (var j = 1; j <= n; j++) {
      jours.add(_cellule(DateTime(annee, mois, j), auj, ajust));
    }
  } else {
    var d = _premierJourHegirien(annee, mois, ajust);
    for (var k = 0; k < 31; k++) {
      final h = hegirienDe(d, ajustementFiqh: ajust);
      if (h.annee != annee || h.moisNum != mois) break;
      jours.add(_cellule(d, auj, ajust));
      d = DateTime(d.year, d.month, d.day + 1);
    }
  }
  final decalage = (jours.first.date.weekday - premierJourSemaine + 7) % 7;
  return GrilleMois._(
    systeme: systeme,
    annee: annee,
    mois: mois,
    jours: List<CelluleJour>.unmodifiable(jours),
    decalage: decalage,
    premierJourSemaine: premierJourSemaine,
    ajustementFiqh: ajust,
    aujourdhui: auj,
  );
}

/// Le mois qui contient [date] dans le système demandé (ramené aux bornes si [date] en sort).
GrilleMois grilleDeLaDate(
  DateTime date, {
  required SystemeCalendrier systeme,
  DateTime? aujourdhui,
  int ajustementFiqh = 0,
  int premierJourSemaine = DateTime.monday,
}) {
  int annee;
  int mois;
  if (systeme == SystemeCalendrier.gregorien) {
    annee = date.year;
    mois = date.month;
  } else {
    final h = hegirienDe(date, ajustementFiqh: ajustementFiqh);
    annee = h.annee;
    mois = h.moisNum;
  }
  final i = _index(annee, mois).clamp(_indexMin(systeme), _indexMax(systeme));
  return construireGrille(
    systeme: systeme,
    annee: i ~/ 12,
    mois: i % 12 + 1,
    aujourdhui: aujourdhui,
    ajustementFiqh: ajustementFiqh,
    premierJourSemaine: premierJourSemaine,
  );
}
