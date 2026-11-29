import 'dart:convert';
import 'dart:io';

import 'package:al_ansar/al_ansar.dart';
import 'package:flutter_test/flutter_test.dart';

/// Parité avec core/time_engine.py : valeurs de test/fixtures/hegirien_reference.json, produites par
/// outils/generer_references_hegirien.py (près de 12 000 conversions, 80 ans, tous les ajustements).
void main() {
  final ref = jsonDecode(File('test/fixtures/hegirien_reference.json').readAsStringSync()) as Map<String, dynamic>;
  List<List<dynamic>> table(String cle) => (ref[cle] as List<dynamic>).map((e) => (e as List<dynamic>)).toList();
  String iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  test('conversion grégorien -> hégirien : mêmes dates que le moteur Python', () {
    final c = table('conversions');
    expect(c.length, greaterThan(10000));
    final ecarts = <String>[];
    for (final l in c) {
      final h = gregorienVersHegirien(l[0] as int, l[1] as int, l[2] as int, ajustementFiqh: l[3] as int);
      if (h.annee != l[4] || h.moisNum != l[5] || h.jour != l[6]) {
        ecarts.add('${l[0]}-${l[1]}-${l[2]} ajust ${l[3]} : attendu ${l[6]}/${l[5]}/${l[4]}, obtenu ${h.jour}/${h.moisNum}/${h.annee}');
      }
    }
    expect(ecarts, isEmpty, reason: '${ecarts.length} écart(s), par exemple :\n${ecarts.take(10).join('\n')}');
  });

  test('événements : mêmes clés que le moteur Python pour les 360 jours de l\'année', () {
    final ecarts = <String>[];
    for (final l in table('evenements')) {
      final r = evenementHegirien(l[0] as int, l[1] as int);
      if (r != l[2]) ecarts.add('mois ${l[0]} jour ${l[1]} : attendu ${l[2]}, obtenu $r');
    }
    expect(ecarts, isEmpty, reason: ecarts.take(10).join('\n'));
  });

  test('âge islamique : mêmes âges que le moteur Python', () {
    for (final c in (ref['ages'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      final r = calculerAgeIslamiqueDepuisTexte(
        c['naissance'] as String,
        aujourdhui: DateTime.parse(c['aujourdhui'] as String),
        ajustementFiqh: c['ajustement'] as int,
      );
      expect(r, c['age'], reason: '${c['naissance']} -> ${c['aujourdhui']} ajust ${c['ajustement']}');
    }
  });

  test('événements du mois : mêmes listes que la page Prière actuelle', () {
    for (final c in (ref['mois'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      final liste = evenementsDuMois(DateTime.parse(c['aujourdhui'] as String), ajustementFiqh: c['ajustement'] as int);
      final obtenu = liste.map((e) => <dynamic>[e.cle, iso(e.dateGregorienne), e.dateHegirienne.jour, e.dateHegirienne.moisNum, e.dateHegirienne.annee]).toList();
      expect(jsonEncode(obtenu), jsonEncode(c['evenements']), reason: '${c['aujourdhui']} ajust ${c['ajustement']}');
    }
  });

  test('le 19 novembre 2026 est le 9 Jumada al-Thani 1448', () {
    final h = hegirienDe(DateTime(2026, 11, 19));
    expect((h.annee, h.moisNum, h.jour), (1448, 6, 9));
    expect(h.moisNom, 'Jumada al-Thani');
    expect(h.toString(), '9 Jumada al-Thani 1448');
  });

  test('l\'ajustement est borné à deux jours', () {
    expect(gregorienVersHegirien(2026, 11, 19, ajustementFiqh: 9), gregorienVersHegirien(2026, 11, 19, ajustementFiqh: 2));
    expect(gregorienVersHegirien(2026, 11, 19, ajustementFiqh: -9), gregorienVersHegirien(2026, 11, 19, ajustementFiqh: -2));
  });

  test('âge depuis un texte : une date illisible ou impossible donne 0', () {
    expect(calculerAgeIslamiqueDepuisTexte('pas une date'), 0);
    expect(calculerAgeIslamiqueDepuisTexte('2026-02-30'), 0);
    expect(calculerAgeIslamiqueDepuisTexte(''), 0);
  });
}
