/// Cap de boussole fiable à partir des trois capteurs bruts du téléphone : port de core/qibla_engine.py (FiltreBoussole,
/// calculer_cap_boussole, appliquer_calibration_cap) et de la logique d'appariement de gui/pages/page_priere.py.
///
/// Pourquoi trois capteurs : le magnétomètre seul mesure aussi le champ des masses métalliques proches (carrosserie et moteur d'une
/// voiture, aimant d'une coque, structure d'un bâtiment). Le gyroscope, lui, ignore le champ magnétique : il fait avancer le cap en
/// continu, et le magnétomètre ne sert qu'à le recaler doucement, quand sa lecture est plausible. L'accéléromètre donne la gravité
/// pour compenser l'inclinaison du téléphone. Quand l'intensité du champ mesuré s'écarte trop de sa référence, le recalage est
/// suspendu : c'est ce qui protège la boussole d'une perturbation locale et des déplacements en voiture. Après un changement
/// durable (voyage, étalonnage après le geste en huit), une nouvelle référence est reprise au bout d'environ 5 s de lectures stables.
///
/// Les constantes de calibration ont été fixées sur téléphone réel avec les capteurs bruts de Flutter (ceux que Flet exposait) : elles
/// valent donc telles quelles ici. Dart pur : testé contre le moteur Python par test/fixtures/boussole_reference.json.
library;

import 'dart:math' as math;

/// Voir core/qibla_engine.py. Vrai : le sens de rotation du cap est inversé. Fixé à faux après essai sur téléphone.
const bool inverserSensRotation = false;

/// Décalage ajouté au cap brut. Fixé à -90° le 17/09/2026 après essai sur téléphone posé à plat (la lettre « E » apparaissait en haut
/// quand le téléphone pointait vers le nord réel).
const double decalageCalibrationDeg = -90.0;

/// Signe du gyroscope autour de l'axe Z. Fixé à -1 le 19/09/2026 après essai sur téléphone (le disque tournait à l'envers).
const double signeGyroZ = -1.0;

/// Au-delà de cet écart entre une lecture du magnétomètre et la dernière de l'accéléromètre, la paire est écartée : les deux capteurs
/// n'ont pas la même inclinaison et la compensation donnerait un cap faux.
const double seuilDesynchroCapteursS = 0.10;

double _enDegres(double radians) => radians * (180.0 / math.pi);

/// Cap de boussole compensé de l'inclinaison, en degrés depuis le nord magnétique, sens horaire, d'après une lecture du magnétomètre
/// (µT) et de l'accéléromètre (m/s²). Null si les vecteurs sont dégénérés (chute libre, capteur défaillant, champ parallèle à la
/// gravité) plutôt qu'une valeur aberrante. Axes à la convention Android : x à droite, y vers le haut de l'écran, z hors de l'écran.
double? calculerCapBoussole(double mx, double my, double mz, double ax, double ay, double az) {
  final normeA = math.sqrt(ax * ax + ay * ay + az * az);
  if (normeA < 1e-6) return null;
  ax = ax / normeA;
  ay = ay / normeA;
  az = az / normeA;

  // Est = M x G
  var ex = my * az - mz * ay;
  var ey = mz * ax - mx * az;
  var ez = mx * ay - my * ax;
  final normeE = math.sqrt(ex * ex + ey * ey + ez * ez);
  if (normeE < 1e-6) return null;
  ex = ex / normeE;
  ey = ey / normeE;
  ez = ez / normeE;

  // Nord = G x Est (seule la composante x sert).
  final nx = ay * ez - az * ey;

  final cap = _enDegres(math.atan2(ex, nx));
  return (cap + 360.0) % 360.0;
}

/// Applique la calibration manuelle (sens et décalage) à un cap brut.
double appliquerCalibrationCap(double capBrut) {
  final cap = inverserSensRotation ? (360.0 - capBrut) % 360.0 : capBrut;
  return (cap + decalageCalibrationDeg) % 360.0;
}

/// Le filtre de fusion. À chaque lecture du gyroscope, [integrerGyroscope] fait avancer le cap ; à chaque lecture du magnétomètre et
/// de l'accéléromètre, [calculerCap] le recale si la lecture est plausible.
class FiltreBoussole {
  FiltreBoussole({this.alphaAccel = 0.12, this.alphaCap = 0.25});

  /// Si la norme du champ mesuré s'écarte de plus de ce ratio de sa référence récente, la lecture est jugée peu fiable (perturbation
  /// locale plutôt que rotation du téléphone) : pas de recalage, le gyroscope continue seul.
  static const double seuilAnomalieMagnetiqueRatio = 1.35;

  /// Nombre de lectures écartées d'affilée (environ 5 s à 5 Hz) qui doivent former un palier stable pour devenir la nouvelle référence.
  static const int lecturesStablesPourNouvelleReference = 25;

  /// Écart relatif maximal (max - min) / médiane de ces lectures pour parler de palier stable.
  static const double dispersionMaxNouvelleReference = 0.10;

  /// Plage plausible d'un champ terrestre mesuré, en µT ; au-delà, on ne se cale pas dessus.
  static const double normeTerrestreMinUt = 15.0;
  static const double normeTerrestreMaxUt = 90.0;

  final double alphaAccel;
  final double alphaCap;

  double? _accelX, _accelY, _accelZ;
  double? _normeMagRef;
  double? _capFusion;
  DateTime? _gyroHorodatage;
  final List<double> _normesRejetees = <double>[];
  bool _perturbe = false;

  /// Le dernier cap fusionné, ou null avant la toute première lecture valide.
  double? get cap => _capFusion;

  /// Vrai quand la dernière lecture magnétique a été jugée peu fiable : le cap repose alors sur le seul gyroscope. Sert à conseiller
  /// à la personne de s'éloigner des masses métalliques ou de dessiner un 8. N'influence aucun calcul.
  bool get perturbe => _perturbe;

  void _lisserAccel(double ax, double ay, double az) {
    final px = _accelX;
    if (px == null) {
      _accelX = ax;
      _accelY = ay;
      _accelZ = az;
    } else {
      final a = alphaAccel;
      _accelX = a * ax + (1 - a) * px;
      _accelY = a * ay + (1 - a) * _accelY!;
      _accelZ = a * az + (1 - a) * _accelZ!;
    }
  }

  /// À appeler à chaque lecture du gyroscope (vitesse de rotation autour de l'axe Z, en rad/s). Sans effet tant qu'aucune lecture du
  /// magnétomètre n'a donné de cap de départ : le gyroscope seul ne connaît qu'une vitesse, pas un cap absolu. Un intervalle de plus
  /// de 0,5 s depuis la lecture précédente n'est pas intégré (trou dans les données). Suppose le téléphone à peu près à plat.
  double? integrerGyroscope(double gzRadS, DateTime horodatage) {
    final cap = _capFusion;
    final precedent = _gyroHorodatage;
    if (cap != null && precedent != null) {
      final dt = horodatage.difference(precedent).inMicroseconds / 1000000.0;
      if (dt > 0.0 && dt < 0.5) {
        _capFusion = (cap + signeGyroZ * _enDegres(gzRadS) * dt) % 360.0;
      }
    }
    _gyroHorodatage = horodatage;
    return _capFusion;
  }

  /// Nouvelle lecture du magnétomètre (mx, my, mz en µT) et de l'accéléromètre (ax, ay, az en m/s²) : recale, ou pas si la lecture est
  /// jugée peu fiable, le cap fusionné. Null uniquement avant la toute première lecture valide.
  double? calculerCap(double mx, double my, double mz, double ax, double ay, double az) {
    _lisserAccel(ax, ay, az);
    final axl = _accelX!;
    final ayl = _accelY!;
    final azl = _accelZ!;

    final normeAccel = math.sqrt(axl * axl + ayl * ayl + azl * azl);
    if (normeAccel < 6.0 || normeAccel > 13.5) {
      // Téléphone en mouvement franc (secousse) : pas de recalage, le gyroscope tient le cap.
      return _capFusion;
    }

    final capBrutNul = calculerCapBoussole(mx, my, mz, axl, ayl, azl);
    if (capBrutNul == null) return _capFusion;
    final capBrut = appliquerCalibrationCap(capBrutNul);

    // Détection d'anomalie magnétique : une rotation du téléphone ne change pas l'intensité du champ terrestre, seulement sa direction
    // apparente. Si l'intensité s'écarte fortement de sa référence, une source locale s'ajoute au champ terrestre.
    final normeMag = math.sqrt(mx * mx + my * my + mz * mz);
    _normeMagRef ??= normeMag;
    final ref = _normeMagRef!;
    final ratio = ref > 1e-6 ? normeMag / ref : 1.0;
    final fiable = (1.0 / seuilAnomalieMagnetiqueRatio) <= ratio && ratio <= seuilAnomalieMagnetiqueRatio;
    _perturbe = !fiable;

    // Sortie de l'impasse « référence bloquée » (10/10/2026) : si l'intensité change durablement de plus de 35 % (voyage, étalonnage
    // après le geste en huit), toutes les lectures seraient écartées pour toujours. Si les lectures écartées forment pendant environ
    // 5 s un nouveau palier stable et plausible comme champ terrestre, c'est un changement durable : la référence est reprise et le cap
    // est recalé franchement sur le magnétomètre, puisque le gyroscope seul a dérivé depuis.
    if (fiable) {
      _normesRejetees.clear();
    } else {
      _normesRejetees.add(normeMag);
      if (_normesRejetees.length > lecturesStablesPourNouvelleReference) {
        _normesRejetees.removeAt(0);
      }
      final nouvelleReference = _nouvelleReferenceSiStable();
      if (nouvelleReference != null) {
        _normeMagRef = nouvelleReference;
        _normesRejetees.clear();
        _capFusion = capBrut;
        _perturbe = false;
        return _capFusion;
      }
    }

    final fusion = _capFusion;
    if (fusion == null) {
      // Tout premier recalage : rien à fusionner, on démarre sur la lecture du magnétomètre.
      _capFusion = capBrut;
    } else if (fiable) {
      final ecart = ((capBrut - fusion + 540.0) % 360.0) - 180.0;
      _capFusion = (fusion + alphaCap * ecart) % 360.0;
    }
    // Sinon (anomalie passagère) le cap n'est pas touché ici : il continue d'avancer avec le gyroscope.

    if (fiable) {
      // Référence mise à jour lentement et seulement sur des lectures fiables.
      _normeMagRef = 0.98 * _normeMagRef! + 0.02 * normeMag;
    }
    return _capFusion;
  }

  double? _nouvelleReferenceSiStable() {
    if (_normesRejetees.length < lecturesStablesPourNouvelleReference) return null;
    final valeurs = List<double>.of(_normesRejetees)..sort();
    final mediane = valeurs[valeurs.length ~/ 2];
    if (!(normeTerrestreMinUt <= mediane && mediane <= normeTerrestreMaxUt)) return null;
    if ((valeurs.last - valeurs.first) / mediane > dispersionMaxNouvelleReference) return null;
    return mediane;
  }
}

/// Le chaînon entre les trois flux de capteurs et le [FiltreBoussole] : il fait ce que fait gui/pages/page_priere.py. L'accéléromètre
/// mémorise sa dernière lecture ; le gyroscope fait avancer le cap ; le magnétomètre n'est utilisé que si l'accéléromètre date de
/// moins de [seuilDesynchroS], sinon la paire est écartée (le prochain cycle réessaie avec une paire plus fraîche).
class FusionBoussole {
  FusionBoussole({FiltreBoussole? filtre, this.seuilDesynchroS = seuilDesynchroCapteursS}) : _filtre = filtre ?? FiltreBoussole();

  final double seuilDesynchroS;
  final FiltreBoussole _filtre;
  double _ax = 0.0, _ay = 0.0, _az = 9.8;
  DateTime? _horodatageAccel;

  /// Vrai quand le magnétisme ambiant perturbe le cap (voir [FiltreBoussole.perturbe]).
  bool get perturbe => _filtre.perturbe;

  /// Le dernier cap connu, ou null avant la première lecture valide.
  double? get cap => _filtre.cap;

  /// Retourne toujours null : l'accéléromètre ne produit pas de cap, il mémorise la gravité.
  double? surAccelerometre(double x, double y, double z, DateTime horodatage) {
    _ax = x;
    _ay = y;
    _az = z;
    _horodatageAccel = horodatage;
    return null;
  }

  /// Fait avancer le cap. Null tant qu'aucune lecture du magnétomètre n'a amorcé le cap.
  double? surGyroscope(double z, DateTime horodatage) => _filtre.integrerGyroscope(z, horodatage);

  /// Recale le cap. Null si la lecture est écartée (désynchronisation) ou si aucun cap n'est encore connu.
  double? surMagnetometre(double x, double y, double z, DateTime horodatage) {
    final precedent = _horodatageAccel;
    var ecartS = 0.0;
    if (precedent != null) {
      ecartS = (horodatage.difference(precedent).inMicroseconds / 1000000.0).abs();
    }
    if (ecartS > seuilDesynchroS) return null;
    return _filtre.calculerCap(x, y, z, _ax, _ay, _az);
  }
}
