import 'dart:math';

import 'package:al_ansar/src/fonctionnalites/annuaire/core/modeles.dart';
import 'package:al_ansar/src/fonctionnalites/annuaire/core/tirage_publications.dart';
import 'package:flutter_test/flutter_test.dart';

Fiche _fiche(String id, String type, {String statut = 'publie', List<String> services = const <String>[], String desc = 'Texte'}) => Fiche(
      id: id,
      type: type,
      nom: id,
      villeId: 'tg-lome',
      niveau: 1,
      statut: statut,
      description: desc.isEmpty ? const <String, String>{} : <String, String>{'fr': desc},
      agence: BlocAgence(services: services),
    );

void main() {
  final mad1 = _fiche('mad1', 'madrassa');
  final mad2 = _fiche('mad2', 'madrassa');
  final mad3 = _fiche('mad3', 'madrassa');
  final ag1 = _fiche('ag1', 'agence', services: <String>['hadj', 'visa']);
  final ag2 = _fiche('ag2', 'agence', services: <String>['omra']);
  final tout = <Fiche>[mad1, mad2, mad3, ag1, ag2, _fiche('bou1', 'boutique'), _fiche('mos1', 'mosquee')];

  test('thèmes : madrassa = apprendre ; agence avec Hadj ou Omra = hadj ; le reste est écarté', () {
    expect(themeDe(mad1), ThemePublication.apprendre);
    expect(themeDe(ag1), ThemePublication.hadj);
    expect(themeDe(ag2), ThemePublication.hadj);
    expect(themeDe(_fiche('a', 'agence', services: <String>['visa'])), isNull);
    expect(themeDe(_fiche('b', 'boutique')), isNull);
  });

  test('deux publications de deux thèmes différents, sans doublon, toujours', () {
    for (var graine = 0; graine < 200; graine++) {
      final r = choisirPublications(tout, alea: Random(graine));
      expect(r.length, 2);
      expect(r[0].id == r[1].id, false);
      expect(themeDe(r[0]) == themeDe(r[1]), false, reason: 'graine $graine');
    }
  });

  test('le tirage varie vraiment : toutes les fiches finissent par sortir', () {
    final vues = <String>{};
    for (var graine = 0; graine < 300; graine++) {
      vues.addAll(choisirPublications(tout, alea: Random(graine)).map((f) => f.id));
    }
    expect(vues, <String>{'mad1', 'mad2', 'mad3', 'ag1', 'ag2'});
  });

  test('même graine, même résultat', () {
    final a = choisirPublications(tout, alea: Random(7)).map((f) => f.id).toList();
    final b = choisirPublications(tout, alea: Random(7)).map((f) => f.id).toList();
    expect(a, b);
  });

  test('les fiches non publiées ou sans contenu ne sortent jamais', () {
    final fiches = <Fiche>[
      _fiche('brouillon', 'madrassa', statut: 'brouillon'),
      _fiche('vide', 'madrassa', desc: ''),
      _fiche('retire', 'agence', services: <String>['hadj'], statut: 'retire'),
      mad1,
    ];
    for (var graine = 0; graine < 50; graine++) {
      final r = choisirPublications(fiches, alea: Random(graine));
      expect(r.map((f) => f.id).toList(), <String>['mad1']);
    }
  });

  test('les publications déjà vues passent après les autres, mais reviennent s\'il n\'y a rien d\'autre', () {
    final vues = <String>{'mad1', 'mad2', 'ag1'};
    for (var graine = 0; graine < 100; graine++) {
      final r = choisirPublications(tout, alea: Random(graine), dejaVues: vues);
      expect(r.map((f) => f.id).toSet(), <String>{'mad3', 'ag2'});
    }
    final seul = choisirPublications(<Fiche>[mad1, ag1], alea: Random(1), dejaVues: <String>{'mad1', 'ag1'});
    expect(seul.length, 2);
  });

  test('en démonstration, les fiches d\'exemple (brouillons) sortent seulement si on accepte ce statut', () {
    final exemples = <Fiche>[_fiche('ex1', 'madrassa', statut: 'brouillon'), _fiche('ex2', 'agence', statut: 'brouillon', services: <String>['hadj'])];
    expect(choisirPublications(exemples, alea: Random(1)), isEmpty);
    final r = choisirPublications(exemples, alea: Random(1), statuts: <String>{'publie', 'brouillon'});
    expect(r.map((f) => f.id).toSet(), <String>{'ex1', 'ex2'});
    expect(choisirPublications(<Fiche>[...exemples, mad1], alea: Random(1)).map((f) => f.id).toList(), <String>['mad1']);
  });

  test('cas limites : aucune fiche, nombre nul, plus demandé que disponible', () {
    expect(choisirPublications(const <Fiche>[]), isEmpty);
    expect(choisirPublications(tout, nombre: 0), isEmpty);
    expect(choisirPublications(<Fiche>[mad1], nombre: 5).length, 1);
    expect(choisirPublications(tout, nombre: 5, alea: Random(3)).length, 5);
  });

  test('mémoire des publications vues : sans doublon, bornée, les plus récentes à la fin', () {
    expect(memoriserVues(<String>['a', 'b'], <Fiche>[mad1, ag1]), <String>['a', 'b', 'mad1', 'ag1']);
    expect(memoriserVues(<String>['a', 'mad1'], <Fiche>[mad1]), <String>['a', 'mad1']);
    final longue = List<String>.generate(25, (i) => 'x$i');
    final r = memoriserVues(longue, <Fiche>[mad1], maximum: 20);
    expect(r.length, 20);
    expect(r.last, 'mad1');
    expect(r.first, 'x6');
  });
}
