import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:al_ansar/al_ansar.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lot F5 : le pilote qui relie les trois flux de capteurs au filtre. Les flux sont simulés (contrôleurs synchrones), donc l'ordre des
/// lectures est exactement celui des scénarios de test/fixtures/boussole_reference.json.
final DateTime _debut = DateTime(2026, 11, 21, 12);

class _Capteurs {
  int ecouteurs = 0;
  late final StreamController<LectureXyz> acc = StreamController<LectureXyz>.broadcast(sync: true, onListen: () => ecouteurs++, onCancel: () => ecouteurs--);
  late final StreamController<LectureXyz> mag = StreamController<LectureXyz>.broadcast(sync: true, onListen: () => ecouteurs++, onCancel: () => ecouteurs--);
  late final StreamController<LectureXyz> gyr = StreamController<LectureXyz>.broadcast(sync: true, onListen: () => ecouteurs++, onCancel: () => ecouteurs--);

  PiloteCap pilote({Duration intervalle = const Duration(milliseconds: 70)}) =>
      PiloteCap(accelerometre: acc.stream, magnetometre: mag.stream, gyroscope: gyr.stream, intervalleAffichage: intervalle);

  void pousser(List<dynamic> e) {
    final t = _debut.add(Duration(milliseconds: e[1] as int));
    final l = LectureXyz((e[2] as num).toDouble(), (e[3] as num).toDouble(), (e[4] as num).toDouble(), t);
    switch (e[0] as String) {
      case 'acc':
        acc.add(l);
      case 'mag':
        mag.add(l);
      case 'gyr':
        gyr.add(l);
    }
  }
}

void main() {
  final ref = jsonDecode(File('test/fixtures/boussole_reference.json').readAsStringSync()) as Map<String, dynamic>;
  Map<String, dynamic> scenario(String nom) => (ref['scenarios'] as List<dynamic>).cast<Map<String, dynamic>>().firstWhere((s) => s['nom'] == nom);

  group('démarrage paresseux', () {
    test('les capteurs ne sont écoutés que tant que quelqu\'un écoute le flux de caps', () async {
      final c = _Capteurs();
      final p = c.pilote();
      expect(c.ecouteurs, 0, reason: 'créer le pilote ne démarre rien');
      final abo = p.flux.listen((_) {});
      expect(c.ecouteurs, 3);
      await abo.cancel();
      expect(c.ecouteurs, 0);
      final abo2 = p.flux.listen((_) {});
      expect(c.ecouteurs, 3, reason: 'réouverture de l\'écran');
      await abo2.cancel();
      p.liberer();
    });

    test('à la réouverture, le filtre repart de zéro : aucun cap avant une nouvelle lecture du magnétomètre', () async {
      final c = _Capteurs();
      final p = c.pilote();
      final recus = <LectureCap>[];
      var abo = p.flux.listen(recus.add);
      c.acc.add(LectureXyz(0, 0, 9.81, _debut));
      c.mag.add(LectureXyz(30, 0, -20, _debut.add(const Duration(milliseconds: 10))));
      expect(recus.length, 1);
      await abo.cancel();
      recus.clear();
      abo = p.flux.listen(recus.add);
      // Le gyroscope seul ne donne aucun cap : l'ancien cap n'a pas été gardé.
      c.gyr.add(LectureXyz(0, 0, 0.3, _debut.add(const Duration(seconds: 1))));
      c.gyr.add(LectureXyz(0, 0, 0.3, _debut.add(const Duration(milliseconds: 1040))));
      expect(recus, isEmpty);
      await abo.cancel();
      p.liberer();
    });
  });

  group('rejeu d\'un scénario complet', () {
    test('rotation avec passage du nord : chaque cap émis vient du filtre, dans l\'ordre, et la limitation à 70 ms réduit le nombre', () async {
      final sc = scenario('rotation_avec_passage_du_nord');
      final evenements = (sc['evenements'] as List<dynamic>).cast<List<dynamic>>();
      final attendus = (sc['sorties'] as List<dynamic>).map((v) => (v as num?)?.toDouble()).toList();
      final c = _Capteurs();
      final p = c.pilote();
      final recus = <LectureCap>[];
      final abo = p.flux.listen(recus.add);
      for (final e in evenements) {
        c.pousser(e);
      }
      await abo.cancel();
      p.liberer();

      final nonNuls = <double>[for (final v in attendus) if (v != null) v];
      final magAvecCap = <int>[
        for (var i = 0; i < evenements.length; i++)
          if (evenements[i][0] == 'mag' && attendus[i] != null) i,
      ];
      expect(recus, isNotEmpty);
      expect(recus.length, lessThan(nonNuls.length), reason: 'la limitation réduit les émissions du gyroscope');
      expect(recus.length, greaterThanOrEqualTo(magAvecCap.length), reason: 'chaque cap du magnétomètre est émis');
      // Les caps émis forment une sous-suite, dans l'ordre, des caps produits par le filtre.
      var j = 0;
      for (final r in recus) {
        expect(r.cap, isNotNull);
        while (j < nonNuls.length && ecartAngulaire(nonNuls[j], r.cap!).abs() > 1e-6) {
          j++;
        }
        expect(j < nonNuls.length, isTrue, reason: 'cap ${r.cap} absent de la suite du filtre');
        j++;
      }
    });

    test('perturbation de véhicule : le drapeau « perturbé » est levé pendant la perturbation, et seulement alors', () async {
      final sc = scenario('perturbation_vehicule');
      final evenements = (sc['evenements'] as List<dynamic>).cast<List<dynamic>>();
      final c = _Capteurs();
      final p = c.pilote();
      var tMs = 0;
      final perturbees = <int>[];
      final saines = <int>[];
      final abo = p.flux.listen((l) => (l.perturbe ? perturbees : saines).add(tMs));
      for (final e in evenements) {
        tMs = e[1] as int;
        c.pousser(e);
      }
      await abo.cancel();
      p.liberer();
      expect(perturbees, isNotEmpty);
      // Les lectures du magnétomètre perturbées vont de 4 s à 6 s ; les émissions du gyroscope qui suivent portent le même drapeau.
      expect(perturbees.where((t) => t < 4000), isEmpty, reason: 'rien de perturbé avant 4 s');
      expect(perturbees.first, inInclusiveRange(4000, 4300));
      expect(perturbees.last, inInclusiveRange(5800, 6300));
      expect(saines.where((t) => t > 6400).length, greaterThan(20), reason: 'retour à la normale ensuite');
    });
  });

  group('limitation de l\'affichage et erreurs', () {
    test('le gyroscope n\'est émis qu\'à l\'intervalle demandé, pas plus vite', () async {
      final c = _Capteurs();
      final p = c.pilote(intervalle: const Duration(milliseconds: 100));
      final temps = <DateTime>[];
      var maintenant = _debut;
      final abo = p.flux.listen((_) => temps.add(maintenant));
      c.acc.add(LectureXyz(0, 0, 9.81, _debut));
      c.mag.add(LectureXyz(30, 0, -20, _debut.add(const Duration(milliseconds: 5))));
      temps.clear();
      for (var ms = 40; ms <= 2000; ms += 40) {
        maintenant = _debut.add(Duration(milliseconds: ms));
        c.gyr.add(LectureXyz(0, 0, 0.1, maintenant));
      }
      await abo.cancel();
      p.liberer();
      expect(temps, isNotEmpty);
      for (var i = 1; i < temps.length; i++) {
        expect(temps[i].difference(temps[i - 1]).inMilliseconds, greaterThanOrEqualTo(100));
      }
      expect(temps.length, lessThan(50), reason: '49 lectures du gyroscope, bien moins d\'émissions');
    });

    test('un capteur absent (erreur sur un flux) donne une seule lecture sans cap, puis tout s\'arrête', () async {
      final c = _Capteurs();
      final p = c.pilote();
      final recus = <LectureCap>[];
      final abo = p.flux.listen(recus.add);
      c.mag.addError(StateError('capteur indisponible'));
      expect(recus.length, 1);
      expect(recus.single.cap, isNull);
      expect(c.ecouteurs, 0, reason: 'les trois capteurs sont arrêtés');
      c.mag.addError(StateError('encore'));
      c.gyr.add(LectureXyz(0, 0, 0.3, _debut));
      expect(recus.length, 1);
      await abo.cancel();
      p.liberer();
    });
  });
}
