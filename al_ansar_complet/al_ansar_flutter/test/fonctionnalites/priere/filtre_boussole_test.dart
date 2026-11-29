import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:al_ansar/al_ansar.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lot F5 : le filtre de boussole (fusion accéléromètre + magnétomètre + gyroscope) et l'appariement des capteurs.
///
/// test/fixtures/boussole_reference.json est produit par outils/generer_references_boussole.py en rejouant des flux de capteurs dans
/// le moteur Python (core/qibla_engine.py et la logique de gui/pages/page_priere.py). Chaque flux est rejoué ici ; le cap obtenu
/// après chaque lecture doit être le même.
final DateTime _debut = DateTime(2026, 11, 21, 12);

void main() {
  final ref = jsonDecode(File('test/fixtures/boussole_reference.json').readAsStringSync()) as Map<String, dynamic>;
  final scenarios = (ref['scenarios'] as List<dynamic>).cast<Map<String, dynamic>>();

  group('parité avec le moteur Python', () {
    test('les constantes de calibration sont celles du moteur Python', () {
      final c = ref['constantes'] as Map<String, dynamic>;
      expect(decalageCalibrationDeg, (c['decalage'] as num).toDouble());
      expect(signeGyroZ, (c['signe_gyro_z'] as num).toDouble());
      expect(inverserSensRotation, c['inverser'] as bool);
    });

    test('la fixture couvre les huit scénarios attendus', () {
      expect(scenarios.map((s) => s['nom']).toList(), <String>[
        'rotation_avec_passage_du_nord',
        'perturbation_vehicule',
        'nouveau_palier_apres_geste_en_huit',
        'secousse',
        'desynchronisation',
        'cas_degeneres',
        'telephone_incline',
        'flux_aleatoire',
      ]);
    });

    for (final nom in <String>[
      'rotation_avec_passage_du_nord',
      'perturbation_vehicule',
      'nouveau_palier_apres_geste_en_huit',
      'secousse',
      'desynchronisation',
      'cas_degeneres',
      'telephone_incline',
      'flux_aleatoire',
    ]) {
      test('scénario $nom : même cap après chaque lecture', () {
        final sc = scenarios.firstWhere((s) => s['nom'] == nom);
        final evenements = (sc['evenements'] as List<dynamic>).cast<List<dynamic>>();
        final attendus = sc['sorties'] as List<dynamic>;
        final fusion = FusionBoussole();
        final ecarts = <String>[];
        for (var i = 0; i < evenements.length; i++) {
          final e = evenements[i];
          final t = _debut.add(Duration(milliseconds: e[1] as int));
          final a = (e[2] as num).toDouble(), b = (e[3] as num).toDouble(), c = (e[4] as num).toDouble();
          final double? obtenu = switch (e[0] as String) {
            'acc' => fusion.surAccelerometre(a, b, c, t),
            'gyr' => fusion.surGyroscope(c, t),
            'mag' => fusion.surMagnetometre(a, b, c, t),
            final autre => throw StateError('type inconnu $autre'),
          };
          final attendu = (attendus[i] as num?)?.toDouble();
          final ok = (obtenu == null && attendu == null) ||
              (obtenu != null && attendu != null && ecartAngulaire(obtenu, attendu).abs() < 1e-6);
          if (!ok) ecarts.add('lecture $i (${e[0]} à ${e[1]} ms) : attendu $attendu, obtenu $obtenu');
        }
        expect(ecarts, isEmpty, reason: '${ecarts.length} écart(s), par exemple :\n${ecarts.take(8).join('\n')}');
      });
    }
  });

  group('calcul du cap compensé de l\'inclinaison', () {
    test('à plat, le cap est celui du champ magnétique (atan2 de my et mx)', () {
      for (final cap in <double>[0, 45, 90, 135, 180, 225, 270, 315]) {
        final mx = 30 * _cos(cap), my = 30 * _sin(cap);
        expect(ecartAngulaire(calculerCapBoussole(mx, my, -20, 0, 0, 9.81)!, cap).abs(), lessThan(1e-9), reason: '$cap°');
      }
    });

    test('vecteurs dégénérés : null plutôt qu\'une valeur aberrante', () {
      expect(calculerCapBoussole(20, 10, -15, 0, 0, 0), isNull, reason: 'accélération nulle : chute libre');
      expect(calculerCapBoussole(0, 0, -30, 0, 0, 9.8), isNull, reason: 'champ parallèle à la gravité');
      expect(calculerCapBoussole(0, 0, 0, 0, 0, 9.8), isNull, reason: 'champ nul');
    });

    test('la calibration applique le décalage de -90° sans inversion', () {
      expect(appliquerCalibrationCap(90), 0);
      expect(appliquerCalibrationCap(0), 270);
      expect(appliquerCalibrationCap(359), 269);
      expect(appliquerCalibrationCap(100), 10);
    });
  });

  group('protection contre le magnétisme et les mouvements', () {
    // Flux régulier : magnétomètre et accéléromètre toutes les 200 ms, gyroscope toutes les 40 ms, téléphone à plat.
    FusionBoussole nouvelle() => FusionBoussole();
    DateTime a(int ms) => _debut.add(Duration(milliseconds: ms));
    double? lecture(FusionBoussole f, int ms, {double cap = 100, double intensite = 30, double gz = 0}) {
      f.surAccelerometre(0, 0, 9.81, a(ms));
      f.surGyroscope(gz, a(ms));
      return f.surMagnetometre(intensite * _cos(cap), intensite * _sin(cap), -20, a(ms));
    }

    test('sans lecture du magnétomètre, le gyroscope seul ne donne aucun cap', () {
      final f = nouvelle();
      expect(f.surGyroscope(0.3, a(0)), isNull);
      expect(f.surGyroscope(0.3, a(40)), isNull);
      expect(f.cap, isNull);
    });

    test('perturbation de véhicule : le cap ne bouge presque pas pendant que l\'intensité est anormale, puis revient seul', () {
      final f = nouvelle();
      var ms = 0;
      for (; ms < 3000; ms += 200) {
        lecture(f, ms);
      }
      final avant = f.cap!;
      expect(f.perturbe, isFalse);
      // Voiture : intensité x1,8 et direction fausse, pendant 2 s.
      for (; ms < 5000; ms += 200) {
        lecture(f, ms, cap: 250, intensite: 54);
        expect(f.perturbe, isTrue, reason: 'à $ms ms');
        expect(ecartAngulaire(f.cap!, avant).abs(), lessThan(0.5), reason: 'à $ms ms');
      }
      // Retour à la normale.
      for (; ms < 7000; ms += 200) {
        lecture(f, ms);
      }
      expect(f.perturbe, isFalse);
      expect(ecartAngulaire(f.cap!, avant).abs(), lessThan(0.5));
    });

    test('le gyroscope fait avancer le cap pendant la perturbation (rotation de 30°/s pendant 2 s)', () {
      final f = nouvelle();
      var ms = 0;
      for (; ms < 2000; ms += 200) {
        lecture(f, ms);
      }
      final avant = f.cap!;
      // Rotation de 30°/s dans le sens du cap qui augmente (gz négatif avec signeGyroZ = -1), pendant que le champ est perturbé.
      for (var t = ms; t < ms + 2000; t += 40) {
        f.surGyroscope(-30 * math.pi / 180, a(t));
        if (t % 200 == 0) {
          f.surAccelerometre(0, 0, 9.81, a(t));
          f.surMagnetometre(60 * _cos(250), 60 * _sin(250), -20, a(t + 10));
        }
      }
      // La dernière lecture du gyroscope avant la boucle date de 1800 ms et la dernière de la boucle de 3960 ms : 2,16 s à 30°/s.
      expect(ecartAngulaire(f.cap!, avant), closeTo(64.8, 0.5), reason: '30°/s pendant 2,16 s');
    });

    test('nouveau palier durable (voyage, étalonnage après le geste en huit) : référence reprise au bout d\'environ 5 s', () {
      final f = nouvelle();
      var ms = 0;
      for (; ms < 3000; ms += 200) {
        lecture(f, ms, cap: 200);
      }
      var perturbeLongtemps = 0;
      var repris = false;
      for (; ms < 12000; ms += 200) {
        lecture(f, ms, cap: 200, intensite: 50);
        if (f.perturbe) perturbeLongtemps++;
        if (!f.perturbe) repris = true;
      }
      expect(repris, isTrue, reason: 'le filtre doit adopter les 50 µT comme nouvelle référence');
      expect(perturbeLongtemps, greaterThanOrEqualTo(20), reason: 'environ 5 s d\'écart avant l\'adoption');
      expect(perturbeLongtemps, lessThan(30));
      expect(ecartAngulaire(f.cap!, appliquerCalibrationCap(200)).abs(), lessThan(0.5));
    });

    test('secousse : le téléphone agité n\'altère pas le cap', () {
      final f = nouvelle();
      var ms = 0;
      for (; ms < 2000; ms += 200) {
        lecture(f, ms);
      }
      final avant = f.cap!;
      for (; ms < 4000; ms += 200) {
        f.surAccelerometre(8, -9, 22, a(ms));
        f.surMagnetometre(10, -20, 5, a(ms + 10));
      }
      expect(ecartAngulaire(f.cap!, avant).abs(), lessThan(1e-9));
    });

    test('capteurs désynchronisés : une lecture du magnétomètre dont l\'accéléromètre date de plus de 0,10 s est écartée', () {
      final f = nouvelle();
      f.surAccelerometre(0, 0, 9.81, a(0));
      expect(f.surMagnetometre(30, 0, -20, a(90)), isNotNull);
      f.surAccelerometre(0, 0, 9.81, a(1000));
      expect(f.surMagnetometre(30, 0, -20, a(1150)), isNull);
      expect(f.surMagnetometre(30, 0, -20, a(1100)), isNotNull, reason: 'pile 0,10 s : encore accepté');
    });

    test('le cap passe le nord sans saut : 359° vers 1°', () {
      final f = nouvelle();
      var ms = 0;
      double? precedent;
      for (var cap = 330.0; cap <= 390; cap += 2, ms += 200) {
        lecture(f, ms, cap: cap % 360, gz: 0);
        final c = f.cap!;
        if (precedent != null) expect(ecartAngulaire(c, precedent).abs(), lessThan(10), reason: 'saut à $cap°');
        precedent = c;
      }
    });
  });
}

double _cos(double deg) => math.cos(deg * math.pi / 180.0);
double _sin(double deg) => math.sin(deg * math.pi / 180.0);
