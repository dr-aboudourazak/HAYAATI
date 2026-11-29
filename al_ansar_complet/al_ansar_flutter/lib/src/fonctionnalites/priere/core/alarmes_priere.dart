/// Les alarmes d'adhan : préférences par prière et planificateur. Port de la logique de core/notification_scheduler.py et du module
/// hayaati_alarm, en Dart pur : ce fichier décide QUELLES alarmes programmer et QUAND ; c'est [MoteurAlarme] (voir
/// gestionnaire_alarmes.dart) qui les confie au système.
///
/// Règles reprises du code Python :
///   - six alarmes possibles par jour, dans cet ordre : fajr, sunrise, dhuhr, asr, maghrib, isha ;
///   - par défaut, cinq alarmes actives (volume 1, vibration) et le lever du soleil désactivé (volume 0,5, sans vibration) ;
///   - fajr sonne avec adhan_fajr.mp3, les autres avec adhan.mp3 ;
///   - on programme deux jours à l'avance (la fenêtre est reprogrammée régulièrement), jamais une heure déjà passée ;
///   - identifiant stable : 100000 + 10 x (jours depuis le 1er janvier 2026) + rang, pour pouvoir annuler sans rien mémoriser ;
///   - trois sonneries, puis silence.
library;

import 'dart:math' as math;

import 'horaires.dart';
import 'hote_priere.dart';
import 'situation_priere.dart';

/// Les six alarmes possibles, dans l'ordre du jour. Le rang sert à l'identifiant.
const List<String> clesAlarmes = <String>['fajr', 'sunrise', 'dhuhr', 'asr', 'maghrib', 'isha'];

/// Nombre de sonneries de l'adhan (le fichier audio est répété autant de fois, puis plus rien).
const int nombreSonneries = 3;

/// Nombre de jours programmés à l'avance.
const int fenetrePlanificationJours = 2;

/// Durée de la montée progressive du volume, en secondes.
const double fonduSecondes = 3.0;

/// Chemins des sons dans le paquet (clés d'assets déclarées dans le pubspec du module).
const String sonAdhan = 'packages/al_ansar/assets/sounds/adhan.mp3';
const String sonAdhanFajr = 'packages/al_ansar/assets/sounds/adhan_fajr.mp3';

/// Premier jour des identifiants (comme `_EPOQUE_ID` du code Python).
final DateTime _epoqueIds = DateTime.utc(2026, 1, 1);

/// Plage d'identifiants réservée aux alarmes de prière. Les identifiants de 500000 et plus sont ceux des notifications lunaires.
const int identifiantPrieresMin = 100000;
const int identifiantPrieresMax = 499999;

/// Identifiant de l'alarme d'essai (« Tester l'alarme »), hors de la plage des prières et des notifications lunaires.
const int identifiantAlarmeEssai = 900000;

/// Identifiant stable de l'alarme de [rang] (0 à 5, voir [clesAlarmes]) du jour [date] (seuls l'année, le mois et le jour comptent).
int identifiantAlarmePriere(DateTime date, int rang) {
  final jours = DateTime.utc(date.year, date.month, date.day).difference(_epoqueIds).inDays;
  return 100000 + jours * 10 + rang;
}

/// Ce que la personne a réglé pour une prière.
class PreferenceAlarme {
  const PreferenceAlarme({required this.actif, required this.son, this.volume = 1.0, this.vibrer = true});

  final bool actif;

  /// Clé d'asset du son.
  final String son;

  /// Volume de 0 à 1.
  final double volume;
  final bool vibrer;

  PreferenceAlarme copieAvec({bool? actif, String? son, double? volume, bool? vibrer}) =>
      PreferenceAlarme(actif: actif ?? this.actif, son: son ?? this.son, volume: volume ?? this.volume, vibrer: vibrer ?? this.vibrer);

  Map<String, Object> toJson() => <String, Object>{'actif': actif, 'son': son, 'volume': volume, 'vibrer': vibrer};

  /// Relit une préférence enregistrée. Toute valeur absente ou de mauvais type retombe sur celle de [defaut] : un fichier abîmé ne
  /// doit jamais empêcher l'adhan de sonner.
  static PreferenceAlarme depuisJson(Object? json, PreferenceAlarme defaut) {
    if (json is! Map) return defaut;
    final actif = json['actif'];
    final son = json['son'];
    final volume = json['volume'];
    final vibrer = json['vibrer'];
    return PreferenceAlarme(
      actif: actif is bool ? actif : defaut.actif,
      son: son is String && son.isNotEmpty ? son : defaut.son,
      volume: volume is num && volume.isFinite ? math.min(1.0, math.max(0.0, volume.toDouble())) : defaut.volume,
      vibrer: vibrer is bool ? vibrer : defaut.vibrer,
    );
  }

  @override
  bool operator ==(Object autre) =>
      autre is PreferenceAlarme && autre.actif == actif && autre.son == son && autre.volume == volume && autre.vibrer == vibrer;

  @override
  int get hashCode => Object.hash(actif, son, volume, vibrer);
}

/// Les préférences d'alarme des six prières.
class ReglagesAlarmes {
  ReglagesAlarmes([Map<String, PreferenceAlarme>? valeurs]) : _valeurs = <String, PreferenceAlarme>{...defauts, ...?valeurs};

  /// Réglages par défaut (comme `charger_preferences_prieres` du code Python).
  static const Map<String, PreferenceAlarme> defauts = <String, PreferenceAlarme>{
    'fajr': PreferenceAlarme(actif: true, son: sonAdhanFajr),
    'sunrise': PreferenceAlarme(actif: false, son: sonAdhan, volume: 0.5, vibrer: false),
    'dhuhr': PreferenceAlarme(actif: true, son: sonAdhan),
    'asr': PreferenceAlarme(actif: true, son: sonAdhan),
    'maghrib': PreferenceAlarme(actif: true, son: sonAdhan),
    'isha': PreferenceAlarme(actif: true, son: sonAdhan),
  };

  final Map<String, PreferenceAlarme> _valeurs;

  PreferenceAlarme operator [](String cle) => _valeurs[cle] ?? (throw ArgumentError.value(cle, 'cle', 'alarme inconnue'));

  /// Nouveaux réglages où la prière [cle] a la préférence [pref].
  ReglagesAlarmes avec(String cle, PreferenceAlarme pref) {
    if (!clesAlarmes.contains(cle)) throw ArgumentError.value(cle, 'cle', 'alarme inconnue');
    return ReglagesAlarmes(<String, PreferenceAlarme>{..._valeurs, cle: pref});
  }

  /// Active ou désactive l'alarme de [cle].
  ReglagesAlarmes basculer(String cle) => avec(cle, this[cle].copieAvec(actif: !this[cle].actif));

  /// Les cinq prières (sans le lever du soleil) : celles que concernent [avecSon], [choixSon] et [volumeAdhan].
  static const List<String> clesPrieres = <String>['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];

  /// L'adhan choisi, déduit des sons de Fajr et de Dhuhr (tout autre mélange compte comme [ChoixSon.automatique]).
  ChoixSon get choixSon {
    final fajr = _valeurs['fajr']!.son;
    final dhuhr = _valeurs['dhuhr']!.son;
    if (fajr == sonAdhan && dhuhr == sonAdhan) return ChoixSon.adhan;
    if (fajr == sonAdhanFajr && dhuhr == sonAdhanFajr) return ChoixSon.adhanFajr;
    return ChoixSon.automatique;
  }

  /// Le volume de l'adhan (celui de Dhuhr ; les cinq prières le partagent quand elles ont été réglées par [avecSon]).
  double get volumeAdhan => _valeurs['dhuhr']!.volume;

  /// Nouveaux réglages où les cinq prières sonnent avec l'adhan de [choix] et, si [volume] est donné, à ce volume. Les alarmes
  /// actives ou coupées, la vibration et le lever du soleil ne changent pas.
  ReglagesAlarmes avecSon(ChoixSon choix, {double? volume}) {
    var r = this;
    for (final c in clesPrieres) {
      r = r.avec(c, r[c].copieAvec(son: choix.sonPour(c), volume: volume));
    }
    return r;
  }

  int get nombreActives => clesAlarmes.where((c) => _valeurs[c]!.actif).length;

  Map<String, Object> toJson() => <String, Object>{for (final c in clesAlarmes) c: _valeurs[c]!.toJson()};

  /// Relit des réglages enregistrés. Une clé inconnue est ignorée, une clé absente ou abîmée retombe sur sa valeur par défaut.
  static ReglagesAlarmes depuisJson(Object? json) {
    if (json is! Map) return ReglagesAlarmes();
    return ReglagesAlarmes(<String, PreferenceAlarme>{
      for (final c in clesAlarmes) c: PreferenceAlarme.depuisJson(json[c], defauts[c]!),
    });
  }

  @override
  bool operator ==(Object autre) => autre is ReglagesAlarmes && clesAlarmes.every((c) => autre._valeurs[c] == _valeurs[c]);

  @override
  int get hashCode => Object.hashAll(clesAlarmes.map((c) => _valeurs[c]));
}

/// Quel adhan sonne pour les cinq prières (le lever du soleil garde son propre réglage).
enum ChoixSon {
  /// Réglage d'origine : Fajr avec son adhan propre, les autres prières avec l'adhan standard.
  automatique,

  /// L'adhan standard pour toutes les prières.
  adhan,

  /// L'adhan de Fajr pour toutes les prières.
  adhanFajr;

  /// Nom enregistré par l'hôte.
  String get nomStocke => name;

  static ChoixSon depuisNom(String? nom) {
    for (final c in values) {
      if (c.name == nom) return c;
    }
    return ChoixSon.automatique;
  }

  /// Clé d'asset du son pour la prière [cle].
  String sonPour(String cle) => switch (this) {
        ChoixSon.automatique => cle == 'fajr' ? sonAdhanFajr : sonAdhan,
        ChoixSon.adhan => sonAdhan,
        ChoixSon.adhanFajr => sonAdhanFajr,
      };
}

/// Une alarme à programmer.
class AlarmePrevue {
  const AlarmePrevue({
    required this.id,
    required this.cle,
    required this.instant,
    required this.son,
    required this.volume,
    required this.vibrer,
    required this.titre,
    required this.corps,
    this.sonneries = nombreSonneries,
  });

  final int id;

  /// fajr, sunrise, dhuhr, asr, maghrib ou isha.
  final String cle;

  /// L'instant exact, à confier tel quel au système.
  final DateTime instant;
  final String son;
  final double volume;
  final bool vibrer;
  final String titre;
  final String corps;
  final int sonneries;
}

/// Ramène une heure affichée « murale » du lieu à l'instant réel, quand le lieu a un décalage UTC fixe. Sans décalage fixe, le lieu est
/// celui de l'appareil et l'heure murale est déjà la bonne.
DateTime _instantReel(DateTime muralLieu, double? decalageUtc) {
  if (decalageUtc == null) return muralLieu;
  final utc = DateTime.utc(muralLieu.year, muralLieu.month, muralLieu.day, muralLieu.hour, muralLieu.minute)
      .subtract(Duration(minutes: (decalageUtc * 60).round()));
  return utc.toLocal();
}

/// Les alarmes à programmer à partir de [maintenant], sur [jours] jours (aujourd'hui compris), dans l'ordre chronologique.
///
/// [t] est la fonction de traduction : titre « 🕌 Fajr », corps « C'est l'heure de la prière Fajr. » (pour le lever du soleil, qui n'est
/// pas une prière : « Le soleil se lève : le temps de Fajr s'achève. »).
List<AlarmePrevue> planifierAlarmesPrieres({
  required LieuPriere lieu,
  required ReglagesPriere reglages,
  required ReglagesAlarmes alarmes,
  required DateTime maintenant,
  required String Function(String) t,
  int jours = fenetrePlanificationJours,
}) {
  final calculateur = CalculateurHoraires(latitude: lieu.latitude, longitude: lieu.longitude, fuseau: lieu.decalageUtc);
  final prevues = <AlarmePrevue>[];
  for (var delta = 0; delta < jours; delta++) {
    final date = DateTime(maintenant.year, maintenant.month, maintenant.day + delta);
    final h = calculateur.calculer(
      date,
      methode: reglages.methode,
      asrHanafi: reglages.ecoleAsr.estHanafite,
      precaution: reglages.precaution,
      regleHautesLatitudes: reglages.regleHautesLatitudes,
    );
    final instants = instantsPrieres(h);
    for (var rang = 0; rang < clesAlarmes.length; rang++) {
      final cle = clesAlarmes[rang];
      final pref = alarmes[cle];
      if (!pref.actif) continue;
      final mural = cle == 'sunrise' ? h.instant(h.lever) : instants[cle];
      if (mural == null) continue; // horaire inexistant ce jour-là (soleil de minuit, nuit polaire)
      final instant = _instantReel(mural, lieu.decalageUtc);
      if (!instant.isAfter(maintenant)) continue;
      final nom = t('priere_$cle');
      prevues.add(AlarmePrevue(
        id: identifiantAlarmePriere(date, rang),
        cle: cle,
        instant: instant,
        son: pref.son,
        volume: pref.volume,
        vibrer: pref.vibrer,
        titre: t('alarme_priere_titre').replaceAll('{priere}', nom),
        corps: cle == 'sunrise' ? t('alarme_lever_corps') : t('alarme_priere_corps').replaceAll('{priere}', nom),
      ));
    }
  }
  prevues.sort((a, b) => a.instant.compareTo(b.instant));
  return prevues;
}
