import 'package:al_ansar/al_ansar.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lot F4 : angles de la boussole Qibla (lissage, écart, alignement).
void main() {
  group('angles circulaires', () {
    test('normaliser360 ramène dans [0, 360)', () {
      expect(normaliser360(0), 0);
      expect(normaliser360(360), 0);
      expect(normaliser360(-10), 350);
      expect(normaliser360(725), 5);
      expect(normaliser360(-370), 350);
    });

    test('ecartAngulaire prend le plus court chemin, signé', () {
      expect(ecartAngulaire(10, 350), 20);
      expect(ecartAngulaire(350, 10), -20);
      expect(ecartAngulaire(90, 90), 0);
      expect(ecartAngulaire(180, 0), 180);
      expect(ecartAngulaire(0, 180), 180);
      expect(ecartAngulaire(270, 0), -90);
      expect(ecartAngulaire(359, 1), -2);
    });

    test('propriété : l\'écart reste dans (-180, 180] et ecartAngulaire(a, b) = -ecartAngulaire(b, a) hors demi-tour', () {
      for (var a = -400.0; a <= 400.0; a += 23.5) {
        for (var b = -400.0; b <= 400.0; b += 17.25) {
          final e = ecartAngulaire(a, b);
          expect(e, greaterThan(-180.0001));
          expect(e, lessThanOrEqualTo(180.0));
          if (e.abs() < 179.9) expect(ecartAngulaire(b, a), closeTo(-e, 1e-9));
          expect(normaliser360(b + e), closeTo(normaliser360(a), 1e-9));
        }
      }
    });
  });

  group('alignement avec la Qibla', () {
    test('aligné à 3° près, de part et d\'autre du haut de l\'écran, y compris autour de 0°/360°', () {
      expect(estAligne(0), isTrue);
      expect(estAligne(3), isTrue);
      expect(estAligne(357), isTrue);
      expect(estAligne(3.1), isFalse);
      expect(estAligne(356.9), isFalse);
      expect(estAligne(180), isFalse);
    });

    test('la tolérance se règle', () {
      expect(estAligne(8, tolerance: 10), isTrue);
      expect(estAligne(11, tolerance: 10), isFalse);
    });

    test('avec le cap réel : à Dapaong, tourné vers la qibla, l\'aiguille est alignée', () {
      final qibla = calculerDirectionQibla(10.86, 0.20);
      expect(estAligne(angleRelatifAiguille(qibla, qibla)), isTrue);
      expect(estAligne(angleRelatifAiguille(qibla, qibla + 2)), isTrue);
      expect(estAligne(angleRelatifAiguille(qibla, qibla + 30)), isFalse);
      expect(estAligne(angleRelatifAiguille(qibla, null)), isFalse, reason: 'sans capteur, l\'aiguille indique la qibla mais rien n\'est aligné');
    });
  });

  group('lissage du cap', () {
    test('le premier relevé est pris tel quel, normalisé', () {
      expect(lisserCap(null, 123.4), 123.4);
      expect(lisserCap(null, -10), 350);
    });

    test('le cap converge vers une mesure constante', () {
      double? c;
      for (var i = 0; i < 60; i++) {
        c = lisserCap(c, 80);
      }
      expect(c, closeTo(80, 0.01));
    });

    test('le passage 359° vers 1° prend le chemin court, jamais par 180°', () {
      final c = lisserCap(359, 1, facteur: 0.5);
      expect(c, closeTo(0, 1e-9));
      for (var i = 0; i < 20; i++) {
        final v = lisserCap(359, 1, facteur: 0.1 + i * 0.04);
        expect(ecartAngulaire(v, 0).abs(), lessThanOrEqualTo(1.0 + 1e-9));
      }
    });

    test('facteur 1 : pas de lissage ; facteur 0 : le cap ne bouge pas ; les valeurs hors bornes sont ramenées', () {
      expect(lisserCap(100, 200, facteur: 1), 200);
      expect(lisserCap(100, 200, facteur: 0), 100);
      expect(lisserCap(100, 200, facteur: 5), 200);
      expect(lisserCap(100, 200, facteur: -3), 100);
    });

    test('un bruit de ±4° autour de 90° est réduit', () {
      double? c;
      var pireEcart = 0.0;
      for (var i = 0; i < 200; i++) {
        c = lisserCap(c, 90 + (i.isEven ? 4 : -4));
        if (i > 30) pireEcart = pireEcart < ecartAngulaire(c, 90).abs() ? ecartAngulaire(c, 90).abs() : pireEcart;
      }
      expect(pireEcart, lessThan(1.0));
    });
  });
}
