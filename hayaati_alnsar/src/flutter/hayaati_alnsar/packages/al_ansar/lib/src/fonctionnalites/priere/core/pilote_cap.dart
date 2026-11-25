/// Relie trois flux bruts de capteurs (accéléromètre, magnétomètre, gyroscope) au [FusionBoussole] et produit le flux de caps que la
/// boussole affiche. Dart pur : les flux viennent de l'extérieur (le plugin de capteurs côté application, des flux simulés dans les
/// tests), donc tout est testable sans téléphone.
///
/// Les capteurs ne sont écoutés que tant que quelqu'un écoute le flux de sortie : on ouvre l'écran Prière, ils démarrent ; on le
/// ferme, ils s'arrêtent, et le filtre repart de zéro à la réouverture (comme `reprendre_capteurs` du code Python). Un capteur
/// absent ou en erreur (un PC, par exemple) se traduit par une lecture sans cap, après quoi tout est arrêté.
library;

import 'dart:async';

import 'filtre_boussole.dart';

/// Une lecture brute à trois axes : accélération en m/s², champ magnétique en µT ou vitesse de rotation en rad/s (seul z compte).
class LectureXyz {
  const LectureXyz(this.x, this.y, this.z, this.horodatage);

  final double x;
  final double y;
  final double z;
  final DateTime horodatage;
}

/// Un cap prêt à afficher. [cap] est en degrés depuis le nord magnétique, sens horaire, null si aucun capteur n'est utilisable.
/// [perturbe] est vrai quand le magnétisme ambiant est jugé peu fiable : le cap repose alors sur le gyroscope.
class LectureCap {
  const LectureCap(this.cap, {this.perturbe = false});

  final double? cap;
  final bool perturbe;
}

class PiloteCap {
  PiloteCap({
    required this.accelerometre,
    required this.magnetometre,
    required this.gyroscope,
    FusionBoussole Function()? creerFusion,
    this.intervalleAffichage = const Duration(milliseconds: 70),
  }) : _creerFusion = creerFusion ?? (() => FusionBoussole());

  final Stream<LectureXyz> accelerometre;
  final Stream<LectureXyz> magnetometre;
  final Stream<LectureXyz> gyroscope;

  /// Le gyroscope tourne bien plus vite que l'écran n'a besoin de se rafraîchir : ses caps ne sont émis qu'à cet intervalle au plus
  /// (70 ms, soit environ 14 par seconde, comme dans la version Python). Les caps issus du magnétomètre sont toujours émis.
  final Duration intervalleAffichage;

  final FusionBoussole Function() _creerFusion;
  // Synchrone : les lectures arrivent déjà de façon asynchrone depuis les capteurs, et l'ordre des caps reste exact.
  late final StreamController<LectureCap> _sortie =
      StreamController<LectureCap>.broadcast(sync: true, onListen: _demarrer, onCancel: _arreter);
  List<StreamSubscription<LectureXyz>> _abonnements = <StreamSubscription<LectureXyz>>[];
  late FusionBoussole _fusion = _creerFusion();
  DateTime? _dernierAffichage;

  /// Le flux des caps. Écouter le démarre, ne plus l'écouter l'arrête.
  Stream<LectureCap> get flux => _sortie.stream;

  void _demarrer() {
    _fusion = _creerFusion();
    _dernierAffichage = null;
    _abonnements = <StreamSubscription<LectureXyz>>[
      accelerometre.listen(_surAccelerometre, onError: _surErreur),
      magnetometre.listen(_surMagnetometre, onError: _surErreur),
      gyroscope.listen(_surGyroscope, onError: _surErreur),
    ];
  }

  void _arreter() {
    final aStopper = _abonnements;
    _abonnements = <StreamSubscription<LectureXyz>>[];
    for (final a in aStopper) {
      a.cancel();
    }
  }

  void _surErreur(Object erreur, StackTrace pile) {
    if (_abonnements.isEmpty) return; // déjà arrêté : une seule lecture sans cap
    _arreter();
    if (!_sortie.isClosed) _sortie.add(const LectureCap(null));
  }

  void _surAccelerometre(LectureXyz l) {
    _fusion.surAccelerometre(l.x, l.y, l.z, l.horodatage);
  }

  void _surGyroscope(LectureXyz l) {
    final cap = _fusion.surGyroscope(l.z, l.horodatage);
    if (cap == null) return; // pas encore de premier recalage du magnétomètre
    final dernier = _dernierAffichage;
    if (dernier != null && l.horodatage.difference(dernier) < intervalleAffichage) return;
    _dernierAffichage = l.horodatage;
    _emettre(cap);
  }

  void _surMagnetometre(LectureXyz l) {
    final cap = _fusion.surMagnetometre(l.x, l.y, l.z, l.horodatage);
    if (cap == null) return;
    _emettre(cap);
  }

  void _emettre(double cap) {
    if (!_sortie.isClosed) _sortie.add(LectureCap(cap, perturbe: _fusion.perturbe));
  }

  /// Ferme le flux de sortie. À appeler quand le pilote n'est plus utilisé.
  void liberer() {
    _arreter();
    _sortie.close();
  }
}
