import 'package:flutter/services.dart' show HapticFeedback;
import 'package:vibration/vibration.dart';

/// La vibration quand la boussole est alignée avec la Qibla : deux brèves impulsions, que le téléphone le veuille ou non.
///
/// Pourquoi pas `HapticFeedback.lightImpact()` : c'est un « retour tactile » du système, que beaucoup de téléphones coupent dans leurs
/// réglages (Son et vibration, Retour tactile) et qui est de toute façon très discret. Ici on commande vraiment le vibreur, avec la
/// permission VIBRATE. En dernier recours seulement (pas de vibreur, plugin absent), on retombe sur le retour tactile du système.
/// Ne lève jamais d'exception.
Future<void> vibrerAlignement() async {
  try {
    final aVibreur = await Vibration.hasVibrator();
    if (aVibreur) {
      await Vibration.vibrate(pattern: <int>[0, 70, 60, 70]);
      return;
    }
  } catch (_) {
    // retombée ci-dessous
  }
  try {
    await HapticFeedback.heavyImpact();
  } catch (_) {}
}
