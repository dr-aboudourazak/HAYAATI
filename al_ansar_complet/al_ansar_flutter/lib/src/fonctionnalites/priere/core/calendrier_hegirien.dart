/// Calendrier hégirien « arithmétique » (cycle de 30 ans), avec ajustement manuel de -2 à +2 jours pour suivre l'observation
/// réelle du croissant. Port de core/time_engine.py (conversion, âge, événements). Dart pur, sans Flutter.
///
/// Ce calendrier est une approximation : la date réelle d'un mois dépend de l'observation du croissant et peut différer d'un ou de
/// deux jours selon le pays et l'autorité religieuse. C'est le rôle de `ajustementFiqh`, que la personne règle elle-même.
library;

const List<String> moisHegiriens = <String>[
  'Muharram',
  'Safar',
  "Rabi' al-Awwal",
  "Rabi' al-Thani",
  'Jumada al-Awwal',
  'Jumada al-Thani',
  'Rajab',
  "Sha'ban",
  'Ramadan',
  'Shawwal',
  "Dhu al-Qa'dah",
  'Dhu al-Hijjah',
];

/// Une date hégirienne.
class DateHegirienne {
  const DateHegirienne({required this.annee, required this.moisNum, required this.jour});

  final int annee;

  /// 1 (Muharram) à 12 (Dhu al-Hijjah).
  final int moisNum;
  final int jour;

  String get moisNom => moisHegiriens[moisNum - 1];

  @override
  bool operator ==(Object other) =>
      other is DateHegirienne && other.annee == annee && other.moisNum == moisNum && other.jour == jour;

  @override
  int get hashCode => Object.hash(annee, moisNum, jour);

  @override
  String toString() => '$jour $moisNom $annee';
}

/// Convertit une date grégorienne en date hégirienne. [ajustementFiqh] (borné à -2..+2 jours) décale la date avant conversion.
DateHegirienne gregorienVersHegirien(int annee, int mois, int jour, {int ajustementFiqh = 0}) {
  final delta = ajustementFiqh.clamp(-2, 2);
  final civile = DateTime(annee, mois, jour + delta);
  var gAnnee = civile.year;
  var gMois = civile.month;
  final gJour = civile.day;
  if (gMois <= 2) {
    gAnnee -= 1;
    gMois += 12;
  }
  final a = (gAnnee / 100).truncate();
  final b = 2 - a + (a / 4).truncate();

  // Jour julien (à minuit)
  final jd = (365.25 * (gAnnee + 4716)).truncate() + (30.6001 * (gMois + 1)).truncate() + gJour + b - 1524.5;

  const jdEpoque = 1948439.5; // 1er Muharram de l'an 1 (époque civile)
  final joursEcoules = jd - jdEpoque;

  // L'année est celle dont les bornes encadrent le jour : le 1er Muharram de l'an A tombe au jour floor((A - 1) x 10631 / 30), et
  // l'année suivante commence au jour qui suit le dernier jour de celle-ci. Les mois 1 à 11 alternent 30 et 29 jours ; le mois 12
  // prend ce qui reste de l'année (29 ou 30). Avant ce lot, le mois 12 suivait une autre règle ((11 A + 14) mod 30 < 11) que le
  // début d'année : à une quinzaine d'endroits par siècle, un ou deux jours de Muharram retombaient dans l'année précédente ou le
  // 1er Muharram sautait (505 jours entre 1900 et 2200). Les autres jours donnent exactement les mêmes dates qu'avant.
  final j = joursEcoules.round();
  int debutAnnee(int an) => ((an - 1) * 10631 / 30).floor();
  var anneeH = ((j * 30) / 10631.0).floor() + 1;
  while (j < debutAnnee(anneeH)) {
    anneeH -= 1;
  }
  while (j >= debutAnnee(anneeH + 1)) {
    anneeH += 1;
  }
  var cycleJours = (j - debutAnnee(anneeH)).toDouble();
  final longueurAnnee = debutAnnee(anneeH + 1) - debutAnnee(anneeH);

  var moisH = 1;
  for (var m = 1; m <= 12; m++) {
    final joursMois = m == 12 ? longueurAnnee - 325 : (m % 2 != 0 ? 30 : 29);
    if (cycleJours < joursMois) {
      moisH = m;
      break;
    }
    cycleJours -= joursMois;
  }
  return DateHegirienne(annee: anneeH, moisNum: moisH, jour: cycleJours.truncate() + 1);
}

/// La même conversion à partir d'une [DateTime] (seule la date compte).
DateHegirienne hegirienDe(DateTime date, {int ajustementFiqh = 0}) =>
    gregorienVersHegirien(date.year, date.month, date.day, ajustementFiqh: ajustementFiqh);

/// Âge en années lunaires. [aujourdhui] est injectable pour les tests ; l'ajustement ne s'applique qu'à aujourd'hui, pas à la naissance.
int calculerAgeIslamique(DateTime naissance, {DateTime? aujourdhui, int ajustementFiqh = 0}) {
  final auj = aujourdhui ?? DateTime.now();
  final hNaissance = gregorienVersHegirien(naissance.year, naissance.month, naissance.day);
  final hActuel = gregorienVersHegirien(auj.year, auj.month, auj.day, ajustementFiqh: ajustementFiqh);
  var age = hActuel.annee - hNaissance.annee;
  if (hActuel.moisNum < hNaissance.moisNum || (hActuel.moisNum == hNaissance.moisNum && hActuel.jour < hNaissance.jour)) {
    age -= 1;
  }
  return age < 0 ? 0 : age;
}

/// Comme [calculerAgeIslamique] pour une date « AAAA-MM-JJ » ; 0 si le texte n'a pas cette forme.
int calculerAgeIslamiqueDepuisTexte(String naissance, {DateTime? aujourdhui, int ajustementFiqh = 0}) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(naissance.trim());
  if (m == null) return 0;
  final a = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final j = int.parse(m.group(3)!);
  final d = DateTime(a, mo, j);
  if (d.year != a || d.month != mo || d.day != j) return 0;
  return calculerAgeIslamique(d, aujourdhui: aujourdhui, ajustementFiqh: ajustementFiqh);
}

/// La clé de traduction de la grande date du calendrier sunnite correspondant à ce jour, ou null.
///
/// Lot F3 : même fonction que `obtenir_evenement_hegiri` de core/time_engine.py, corrigée des deux côtés. Dates signalées :
/// 1er Muharram (nouvel an hégirien), 9 Muharram (Tasoua), 10 Muharram (Achoura), 1er Ramadan, les nuits impaires des dix dernières
/// nuits (voir ci-dessous), les jours de fin de Ramadan (à partir du 25), l'Aïd al-Fitr (1er Shawwal), les six jours de Shawwal
/// (fenêtre du 2 au 7), les neuf premiers jours de Dhu al-Hijjah (evt_dhu_hijjah_N), Arafa (9), l'Aïd al-Adha (10 Dhu al-Hijjah) et
/// les jours de Tachriq (11, 12, 13 Dhu al-Hijjah, jeûne interdit, lot F4) et les jours blancs (13, 14, 15 de chaque mois sauf Ramadan,
/// et sauf le 13 Dhu al-Hijjah, déjà jour de Tachriq).
///
/// Nuits impaires : la date hégirienne change au coucher du soleil, alors que ce calendrier change à minuit. Le soir du 20 Ramadan
/// (après Maghrib) commence donc la nuit du 21 ; la clé evt_nuit_impaire_21 est renvoyée le 20, et ainsi de suite pour 23, 25, 27, 29.
/// Quand deux événements tombent le même jour, le plus précis l'emporte (la nuit du 27 prime sur « fin de Ramadan »).
String? evenementHegirien(int moisH, int jourH) {
  if (moisH == 10 && jourH == 1) return 'evt_aid_fitr';
  if (moisH == 9 && jourH == 1) return 'evt_ramadan';
  if (moisH == 1 && jourH == 1) return 'evt_nouvel_an_hegirien';
  if (moisH == 1 && jourH == 9) return 'evt_tasua';
  if (moisH == 10 && jourH >= 2 && jourH <= 7) return 'evt_six_shawwal';
  if (moisH == 9 && const <int>[20, 22, 24, 26, 28].contains(jourH)) return 'evt_nuit_impaire_${jourH + 1}';
  if (moisH == 12 && jourH >= 11 && jourH <= 13) return 'evt_tachriq';
  if (const <int>[13, 14, 15].contains(jourH) && moisH != 9) {
    if (!(moisH == 12 && jourH == 13)) return 'evt_jours_blancs';
  }
  if (moisH == 9 && jourH >= 25) return 'evt_fin_ramadan';
  if (moisH == 12 && jourH >= 1 && jourH <= 9) {
    if (jourH == 9) return 'evt_arafa';
    return 'evt_dhu_hijjah_$jourH';
  }
  if (moisH == 12 && jourH == 10) return 'evt_aid_adha';
  if (moisH == 1 && jourH == 10) return 'evt_achoura';
  return null;
}

/// Un événement du mois hégirien en cours, avec la date grégorienne correspondante.
class EvenementHegirien {
  const EvenementHegirien({required this.cle, required this.dateGregorienne, required this.dateHegirienne});

  final String cle;
  final DateTime dateGregorienne;
  final DateHegirienne dateHegirienne;
}

/// Les événements du mois hégirien qui contient [aujourdhui], dans l'ordre. Il n'existe pas de conversion hégirien -> grégorien
/// directe : on parcourt les jours (au plus une soixantaine de conversions).
List<EvenementHegirien> evenementsDuMois(DateTime aujourdhui, {int ajustementFiqh = 0}) {
  final hAuj = hegirienDe(aujourdhui, ajustementFiqh: ajustementFiqh);
  var d = DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day);
  // Recule jusqu'au premier jour du mois hégirien en cours (garde-fou : 40 jours).
  for (var i = 0; i < 40; i++) {
    final h = hegirienDe(d, ajustementFiqh: ajustementFiqh);
    if (h.moisNum != hAuj.moisNum || h.annee != hAuj.annee) {
      d = DateTime(d.year, d.month, d.day + 1);
      break;
    }
    d = DateTime(d.year, d.month, d.day - 1);
  }
  final evenements = <EvenementHegirien>[];
  for (var i = 0; i < 32; i++) {
    final h = hegirienDe(d, ajustementFiqh: ajustementFiqh);
    if (h.moisNum != hAuj.moisNum || h.annee != hAuj.annee) break;
    final cle = evenementHegirien(h.moisNum, h.jour);
    if (cle != null) evenements.add(EvenementHegirien(cle: cle, dateGregorienne: d, dateHegirienne: h));
    d = DateTime(d.year, d.month, d.day + 1);
  }
  return evenements;
}
