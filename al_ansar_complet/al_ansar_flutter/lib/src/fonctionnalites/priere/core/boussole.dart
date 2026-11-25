/// Calculs d'angles de la boussole Qibla, en Dart pur : lissage du cap, écart avec la Qibla, détection de l'alignement.
///
/// Un capteur de cap oscille de quelques degrés d'une lecture à l'autre, et le cap passe brutalement de 359° à 0° : on ne peut ni
/// moyenner ni comparer ces valeurs comme de simples nombres. Tout ce qui suit travaille en angles circulaires.
library;

import 'dart:math' as math;

/// Ramène un angle dans [0, 360).
double normaliser360(double degres) {
  final r = degres % 360.0;
  return r < 0 ? r + 360.0 : r;
}

/// L'écart signé de [a] par rapport à [b] sur le plus court chemin, dans (-180, 180]. Positif : [a] est à droite (sens horaire) de [b].
/// Exemple : ecartAngulaire(350, 10) vaut -20, ecartAngulaire(10, 350) vaut 20.
double ecartAngulaire(double a, double b) {
  var d = normaliser360(a - b);
  if (d > 180.0) d -= 360.0;
  return d;
}

/// Vrai quand l'aiguille de la Qibla pointe vers le haut de l'écran, à [tolerance] degrés près (3° par défaut).
/// [angleRelatif] est la valeur renvoyée par `angleRelatifAiguille` : 0 = on fait face à la Qibla.
bool estAligne(double angleRelatif, {double tolerance = 3.0}) => ecartAngulaire(angleRelatif, 0).abs() <= tolerance;

/// Lissage exponentiel d'un cap : renvoie le nouveau cap affiché, entre l'ancien ([precedent], null au premier relevé) et la
/// [mesure]. [facteur] (0 à 1) est la part de la nouvelle mesure : 1 = pas de lissage. Le chemin le plus court est toujours pris,
/// donc passer de 359° à 1° donne un cap voisin de 0°, jamais de 180°.
double lisserCap(double? precedent, double mesure, {double facteur = 0.2}) {
  if (precedent == null) return normaliser360(mesure);
  final f = math.min(1.0, math.max(0.0, facteur));
  return normaliser360(precedent + f * ecartAngulaire(mesure, precedent));
}
