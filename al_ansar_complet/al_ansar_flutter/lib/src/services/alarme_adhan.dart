import 'dart:io';
import 'dart:typed_data';

import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../fonctionnalites/priere/core/alarmes_priere.dart';
import '../fonctionnalites/priere/core/audio_mp3.dart';
import '../fonctionnalites/priere/core/gestionnaire_alarmes.dart';

/// Les alarmes d'adhan sur le service natif du paquet `alarm` : ce qu'était l'extension Flet `hayaati_alarm`, sans Flet. Le seul
/// fichier qui dépend de `alarm` et de `permission_handler`.
///
/// Reprise, sans changement de comportement, du code qui tournait sur téléphone : le fichier audio est copié du paquet vers un fichier
/// réel (le paquet `alarm` ne sait pas lire un asset), le son est répété [AlarmePrevue.sonneries] fois dans ce fichier pour obtenir
/// « N sonneries puis silence » sans minuteur, et `loopAudio` est alors faux. Un fichier répété est mis en cache sous un nom qui
/// contient le nombre de répétitions, donc un ancien fichier d'une seule sonnerie n'est jamais réutilisé par erreur.
class MoteurAlarmeAdhan implements MoteurAlarme {
  /// [texteBoutonArret] donne le libellé du bouton d'arrêt de la notification, dans la langue du moment.
  MoteurAlarmeAdhan({required this.texteBoutonArret});

  final String Function() texteBoutonArret;
  Future<void>? _initialisation;

  /// `Alarm.init()` une seule fois, avant la première utilisation.
  Future<void> _initialiser() => _initialisation ??= Alarm.init();

  @override
  Future<bool> demanderPermissions() async {
    await _initialiser();
    // Notifications (Android 13 et plus) puis alarmes exactes (Android 12 et plus). Android donne normalement l'autorisation
    // d'afficher l'alarme en plein écran aux applications qui ont une fonction d'alarme.
    final notifications = await Permission.notification.status;
    if (notifications.isDenied) await Permission.notification.request();
    final exactes = await Permission.scheduleExactAlarm.status;
    if (exactes.isDenied) await Permission.scheduleExactAlarm.request();
    final n = await Permission.notification.status;
    final e = await Permission.scheduleExactAlarm.status;
    return !n.isDenied && !n.isPermanentlyDenied && !e.isDenied && !e.isPermanentlyDenied;
  }

  @override
  Future<void> programmer(AlarmePrevue alarme) async {
    await _initialiser();
    final chemin = await _fichierAudio(alarme.son, alarme.sonneries);
    final reglages = AlarmSettings(
      id: alarme.id,
      dateTime: alarme.instant,
      assetAudioPath: chemin,
      // Jamais en boucle : le fichier contient déjà toutes les sonneries, et l'alarme s'arrête seule à la fin de l'audio.
      loopAudio: false,
      vibrate: alarme.vibrer,
      androidFullScreenIntent: true,
      volumeSettings: VolumeSettings.fade(volume: alarme.volume, fadeDuration: Duration(milliseconds: (fonduSecondes * 1000).round())),
      warningNotificationOnKill: true,
      notificationSettings: NotificationSettings(title: alarme.titre, body: alarme.corps, stopButton: texteBoutonArret(), icon: 'ic_notification'),
    );
    await Alarm.set(alarmSettings: reglages);
  }

  @override
  Future<void> annuler(int id) async {
    await _initialiser();
    await Alarm.stop(id);
  }

  /// Copie l'asset [cleAsset] vers un fichier réel (une seule fois, puis réutilisé) et rend son chemin. Si [repetitions] est
  /// supérieur à 1, le fichier contient le son répété.
  Future<String> _fichierAudio(String cleAsset, int repetitions) async {
    final dossier = await getApplicationSupportDirectory();
    final nom = cleAsset.split('/').last;
    var nomFichier = nom;
    if (repetitions > 1) {
      final point = nom.lastIndexOf('.');
      final base = point > 0 ? nom.substring(0, point) : nom;
      final extension = point > 0 ? nom.substring(point) : '';
      nomFichier = '${base}_x${repetitions}_v1$extension';
    }
    final fichier = File('${dossier.path}${Platform.pathSeparator}$nomFichier');
    if (await fichier.exists() && await fichier.length() > 0) return fichier.path;

    final donnees = await rootBundle.load(cleAsset);
    var octets = Uint8List.sublistView(donnees);
    if (repetitions > 1) octets = repeterMp3(octets, repetitions);
    await fichier.writeAsBytes(octets, flush: true);
    debugPrint('[AlarmeAdhan] audio extrait vers ${fichier.path} (${await fichier.length()} octets)');
    return fichier.path;
  }
}
