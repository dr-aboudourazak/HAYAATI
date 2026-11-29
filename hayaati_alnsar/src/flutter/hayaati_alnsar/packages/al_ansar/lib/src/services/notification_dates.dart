import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../fonctionnalites/priere/core/notifications_dates.dart';

/// Le vrai système de notifications (paquet flutter_local_notifications), pour les grandes dates du calendrier. Android seulement pour
/// l'instant : ailleurs (Windows, web) il ne fait rien et refuse poliment, l'écran Prière reste utilisable.
///
/// Les notifications sont programmées en mode « inexact, même en veille » : une grande date n'a pas besoin de la précision à la minute
/// des alarmes d'adhan, et on évite ainsi toute autorisation d'alarme exacte de plus. Le moment est donné en UTC : c'est un instant
/// absolu, aucune base de fuseaux horaires n'est nécessaire.
class MoteurNotificationLocale implements MoteurNotification {
  MoteurNotificationLocale({
    this.nomCanal = 'Hayaati · grandes dates',
    this.descriptionCanal = 'Rappels des grandes dates du calendrier hégirien',
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String _identifiantCanal = 'hayaati_grandes_dates';

  /// Nom du canal, tel que l'affiche le système dans les réglages de notifications.
  final String nomCanal;
  final String descriptionCanal;
  final FlutterLocalNotificationsPlugin _plugin;
  Future<void>? _initialisation;

  /// Vrai sur les plateformes où ce moteur agit (Android).
  static bool get priseEnCharge => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Initialise le plugin une seule fois, avant la première utilisation.
  Future<void> _initialiser() => _initialisation ??= () async {
        await _plugin.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
        // Le canal est créé tout de suite : sans cela, Android ne le montre dans ses réglages qu'à la première notification affichée.
        final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        await android?.createNotificationChannel(
          AndroidNotificationChannel(_identifiantCanal, nomCanal, description: descriptionCanal, importance: Importance.defaultImportance),
        );
      }();

  @override
  Future<bool> demanderPermission() async {
    if (!priseEnCharge) return false;
    await _initialiser();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return false;
    return await android.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> programmer(NotificationProgrammee notification) async {
    if (!priseEnCharge) return;
    await _initialiser();
    await _plugin.zonedSchedule(
      id: notification.id,
      scheduledDate: tz.TZDateTime.from(notification.instant, tz.UTC),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _identifiantCanal,
          nomCanal,
          channelDescription: descriptionCanal,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          styleInformation: BigTextStyleInformation(notification.corps),
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: notification.titre,
      body: notification.corps,
    );
  }

  @override
  Future<void> annuler(int id) async {
    if (!priseEnCharge) return;
    await _initialiser();
    await _plugin.cancel(id: id);
  }

  @override
  Future<List<int>> enAttente() async {
    if (!priseEnCharge) return const <int>[];
    await _initialiser();
    final liste = await _plugin.pendingNotificationRequests();
    return <int>[for (final p in liste) p.id];
  }
}
