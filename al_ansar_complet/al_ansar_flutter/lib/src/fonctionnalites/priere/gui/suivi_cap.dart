import 'dart:async';

import '../core/boussole.dart';
import '../core/pilote_cap.dart';
import '../core/qibla.dart';

/// Suit le flux des caps pour une boussole (la liste ou la rosace) : dernier cap, alignement avec la Qibla, perturbation prolongée.
/// Partagé par les deux designs, pour qu'ils réagissent exactement de la même façon.
class SuiviCap {
  SuiviCap({required this.latitude, required this.longitude, required this.surChangement, this.surAlignement});

  double latitude;
  double longitude;

  /// Appelé à chaque nouvelle lecture (l'écran se redessine).
  final void Function() surChangement;

  /// Appelé une fois chaque fois que la boussole passe de « pas alignée » à « alignée » : la vibration.
  final void Function()? surAlignement;

  StreamSubscription<LectureCap>? _abonnement;
  DateTime? _perturbeDepuis;

  /// Le dernier cap, ou null (pas de flux, capteur absent ou illisible).
  double? cap;

  /// Vrai quand on fait face à la Qibla (à 3° près).
  bool aligne = false;

  double get qibla => calculerDirectionQibla(latitude, longitude);

  double get distanceKm => calculerDistanceKaabaKm(latitude, longitude);

  /// Vrai quand le champ magnétique est perturbé depuis plus de 2 s : le conseil remplace alors la note.
  bool get perturbe {
    final depuis = _perturbeDepuis;
    return depuis != null && DateTime.now().difference(depuis) >= const Duration(seconds: 2);
  }

  /// Commence à écouter [flux] (et arrête l'écoute précédente). Sans flux, le cap reste inconnu.
  void ecouter(Stream<LectureCap>? flux) {
    annuler();
    cap = null;
    aligne = false;
    _perturbeDepuis = null;
    if (flux == null) return;
    _abonnement = flux.listen(_recevoir);
  }

  void _recevoir(LectureCap lecture) {
    final nouveau = lecture.cap;
    final maintenantAligne = nouveau != null && estAligne(angleRelatifAiguille(qibla, nouveau));
    if (maintenantAligne && !aligne) surAlignement?.call();
    aligne = maintenantAligne;
    if (lecture.perturbe) {
      _perturbeDepuis ??= DateTime.now();
    } else {
      _perturbeDepuis = null;
    }
    cap = nouveau;
    surChangement();
  }

  void annuler() {
    _abonnement?.cancel();
    _abonnement = null;
  }
}
