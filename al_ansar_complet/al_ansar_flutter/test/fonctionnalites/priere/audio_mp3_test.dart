import 'dart:io';
import 'dart:typed_data';

import 'package:al_ansar/al_ansar.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lot F6 : répétition du fichier audio de l'adhan (« trois sonneries puis silence »).
Uint8List _octets(List<int> l) => Uint8List.fromList(l);

/// Étiquette ID3v2 de [taille] octets de contenu (entier « synchsafe » sur 4 octets), avec ou sans pied.
List<int> _id3v2(int taille, {bool pied = false}) => <int>[
      0x49, 0x44, 0x33, 3, 0, pied ? 0x10 : 0, //
      (taille >> 21) & 0x7f, (taille >> 14) & 0x7f, (taille >> 7) & 0x7f, taille & 0x7f,
      ...List<int>.filled(taille + (pied ? 10 : 0), 0x41),
    ];

List<int> _id3v1() => <int>[0x54, 0x41, 0x47, ...List<int>.filled(125, 0x20)];

void main() {
  group('repéter un mp3 synthétique', () {
    final audio = List<int>.generate(300, (i) => i % 251);

    test('sans étiquette : le son est simplement répété', () {
      final r = repeterMp3(_octets(audio), 3);
      expect(r.length, 900);
      expect(r.sublist(0, 300), audio);
      expect(r.sublist(300, 600), audio);
      expect(r.sublist(600, 900), audio);
    });

    test('étiquette ID3v2 au début : gardée une seule fois, jamais répétée', () {
      final r = repeterMp3(_octets(<int>[..._id3v2(40), ...audio]), 3);
      expect(debutAudioMp3(_octets(<int>[..._id3v2(40), ...audio])), 50);
      expect(r.length, 50 + 900);
      expect(r.sublist(0, 50), _id3v2(40));
      for (var i = 0; i < 3; i++) {
        expect(r.sublist(50 + i * 300, 50 + (i + 1) * 300), audio, reason: 'répétition $i');
      }
    });

    test('étiquette ID3v1 en fin : exclue de chaque répétition', () {
      final entree = _octets(<int>[...audio, ..._id3v1()]);
      expect(finAudioMp3(entree), 300);
      final r = repeterMp3(entree, 2);
      expect(r.length, 600);
      expect(r.sublist(0, 300), audio);
      expect(r.sublist(300), audio);
    });

    test('les deux étiquettes ensemble, avec pied d\'étiquette ID3v2', () {
      final entree = _octets(<int>[..._id3v2(7, pied: true), ...audio, ..._id3v1()]);
      expect(debutAudioMp3(entree), 10 + 7 + 10);
      final r = repeterMp3(entree, 3);
      expect(r.length, 27 + 900);
      expect(r.sublist(27 + 300, 27 + 600), audio);
    });

    test('une fois ou moins : le fichier est rendu tel quel', () {
      final entree = _octets(<int>[..._id3v2(5), ...audio, ..._id3v1()]);
      expect(identical(repeterMp3(entree, 1), entree), isTrue);
      expect(identical(repeterMp3(entree, 0), entree), isTrue);
      expect(identical(repeterMp3(entree, -4), entree), isTrue);
    });

    test('étiquette ID3v2 qui annonce plus que le fichier : ignorée, pas de plantage', () {
      final faux = _octets(<int>[0x49, 0x44, 0x33, 3, 0, 0, 0, 0, 0x7f, 0x7f, 1, 2, 3]);
      expect(debutAudioMp3(faux), 0);
      expect(repeterMp3(faux, 2).length, faux.length * 2);
    });

    test('fichier minuscule ou vide : pas de plantage', () {
      expect(repeterMp3(_octets(<int>[]), 3).length, 0);
      expect(repeterMp3(_octets(<int>[1, 2, 3]), 3), <int>[1, 2, 3, 1, 2, 3, 1, 2, 3]);
    });
  });

  group('les vrais sons de l\'adhan', () {
    for (final nom in <String>['adhan.mp3', 'adhan_fajr.mp3']) {
      test('$nom x 3 : trois fois la durée audio, une seule étiquette de début, aucune étiquette de fin recopiée', () {
        final fichier = File('assets/sounds/$nom');
        expect(fichier.existsSync(), isTrue, reason: 'assets/sounds/$nom doit exister dans le module');
        final o = fichier.readAsBytesSync();
        final debut = debutAudioMp3(o);
        final fin = finAudioMp3(o);
        expect(fin, greaterThan(debut + 1000), reason: 'un vrai son');
        final r = repeterMp3(o, 3);
        expect(r.length, debut + 3 * (fin - debut));
        expect(r.sublist(0, debut), o.sublist(0, debut));
        for (var i = 0; i < 3; i++) {
          final tranche = r.sublist(debut + i * (fin - debut), debut + (i + 1) * (fin - debut));
          expect(tranche, o.sublist(debut, fin), reason: 'répétition $i');
        }
        // Chaque répétition commence sur un en-tête de trame MPEG (11 bits à 1) : les raccords tombent sur une frontière de trame.
        for (var i = 0; i < 3; i++) {
          final p = debut + i * (fin - debut);
          expect(r[p], 0xFF, reason: 'trame $i');
          expect(r[p + 1] & 0xE0, 0xE0, reason: 'trame $i');
        }
      });
    }
  });
}
