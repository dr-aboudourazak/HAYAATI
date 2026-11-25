import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../fonctionnalites/priere/core/pilote_cap.dart';

/// Les capteurs réels du téléphone, branchés sur un [PiloteCap] : le seul fichier qui dépend du plugin sensors_plus.
///
/// Cadences du code Python (qui lui-même les avait réglées sur téléphone) : accéléromètre et magnétomètre toutes les 200 ms, gyroscope
/// toutes les 40 ms. Les flux ne sont créés qu'à l'écoute (donc ouverts avec l'écran Prière et fermés avec lui) et toute erreur
/// (plateforme sans capteurs, plugin absent) devient une lecture sans cap, jamais une exception. Les trois capteurs sont horodatés avec
/// la même horloge, celle de l'appareil à la réception, pour que l'écart de synchronisation entre eux soit comparable.
PiloteCap creerPiloteCapSensorsPlus() {
  return PiloteCap(
    accelerometre: _flux(() => accelerometerEventStream(samplingPeriod: const Duration(milliseconds: 200)), (e) => LectureXyz(e.x, e.y, e.z, DateTime.now())),
    magnetometre: _flux(() => magnetometerEventStream(samplingPeriod: const Duration(milliseconds: 200)), (e) => LectureXyz(e.x, e.y, e.z, DateTime.now())),
    gyroscope: _flux(() => gyroscopeEventStream(samplingPeriod: const Duration(milliseconds: 40)), (e) => LectureXyz(e.x, e.y, e.z, DateTime.now())),
  );
}

/// Android et iOS seulement : ailleurs (PC, web), le plugin n'a pas de capteurs à offrir.
bool get capteursDeCapSupportes => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

Stream<LectureXyz> _flux<E>(Stream<E> Function() creer, LectureXyz Function(E) convertir) {
  return Stream<LectureXyz>.multi((c) {
    if (!capteursDeCapSupportes) {
      c.addError(UnsupportedError('Capteurs de cap indisponibles sur cette plateforme'));
      c.close();
      return;
    }
    try {
      final abonnement = creer().listen((e) => c.add(convertir(e)), onError: c.addError, onDone: c.close);
      c.onCancel = abonnement.cancel;
    } catch (e, pile) {
      c.addError(e, pile);
      c.close();
    }
  });
}
