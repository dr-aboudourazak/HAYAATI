import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hayaati_compte/src/core/pays_devises.dart';

void main() {
  final c = CataloguePays.depuisJson(File('test/fixtures/pays.json').readAsStringSync(), File('test/fixtures/devises.json').readAsStringSync());

  test('tous les pays du monde, chacun avec une devise connue du catalogue et ses 4 noms', () {
    expect(c.pays.length, greaterThan(230));
    final sansDevise = c.pays.where((p) => c.devises[p.devise] == null).map((p) => '${p.code}:${p.devise}').toList();
    // Quelques territoires sans monnaie propre peuvent ne pas en avoir ; on veut que ce soit l'exception.
    expect(sansDevise.length, lessThan(10), reason: sansDevise.join(', '));
    for (final p in c.pays) {
      for (final l in languesCatalogue) {
        expect(p.noms[l] != null && p.noms[l]!.isNotEmpty, true, reason: '${p.code} $l');
      }
    }
  });

  test('pays vers devise : Togo, Ghana, France, Maroc, Arabie saoudite, Nigéria, États-Unis', () {
    expect(c.deviseDuPays('TG')!.code, 'XOF');
    expect(c.deviseDuPays('BJ')!.code, 'XOF');
    expect(c.deviseDuPays('GH')!.code, 'GHS');
    expect(c.deviseDuPays('FR')!.code, 'EUR');
    expect(c.deviseDuPays('MA')!.code, 'MAD');
    expect(c.deviseDuPays('SA')!.code, 'SAR');
    expect(c.deviseDuPays('NG')!.code, 'NGN');
    expect(c.deviseDuPays('US')!.code, 'USD');
    expect(c.deviseDuPays('tg')!.code, 'XOF'); // casse indifférente
    expect(c.deviseDuPays('ZZ'), isNull);
    expect(c.deviseDuPays(null), isNull);
  });

  test('noms dans les quatre langues', () {
    final tg = c.paysParCode('TG')!;
    expect(tg.nom('fr'), 'Togo');
    expect(tg.nom('ar'), isNot('Togo'));
    expect(tg.nom('xx'), tg.noms['en']); // langue inconnue : anglais
    expect(c.devises['XOF']!.nom('fr').toLowerCase().contains('cfa'), true);
  });

  test('normalisation : casse, accents français, haoussa et arabe', () {
    expect(normaliser('  Émirats   arabes-unis '), 'emirats arabes unis');
    expect(normaliser('Côte d\'Ivoire'), 'cote d ivoire');
    expect(normaliser('Ƙasar Nijar'), 'kasar nijar');
    expect(normaliser('مَصْر'), normaliser('مصر'));
    expect(normaliser('أنغويلا'), normaliser('انغويلا'));
    expect(normaliser('ة'), 'ه');
  });

  test('recherche pendant la saisie', () {
    expect(c.rechercherPays('tog', 'fr').first.code, 'TG');
    expect(c.rechercherPays('TOGO', 'en').first.code, 'TG');
    expect(c.rechercherPays('cote d', 'fr').map((p) => p.code), contains('CI'));
    expect(c.rechercherPays('ivoire', 'fr').map((p) => p.code), contains('CI')); // un mot du nom
    expect(c.rechercherPays('emirats', 'fr').first.code, 'AE');
    expect(c.rechercherPays('الإمارات', 'ar').first.code, 'AE');
    expect(c.rechercherPays('imarat', 'ar'), isEmpty);
    expect(c.rechercherPays('', 'fr'), isEmpty);
    expect(c.rechercherPays('zzzzzz', 'fr'), isEmpty);
    expect(c.rechercherPays('a', 'fr', max: 3).length, 3);
    expect(c.rechercherPays('tg', 'fr').first.code, 'TG'); // le code ISO marche aussi
  });

  test('les débuts de nom passent avant les noms qui contiennent seulement la saisie', () {
    final r = c.rechercherPays('niger', 'fr').map((p) => p.code).toList();
    expect(r.take(2).toSet(), <String>{'NE', 'NG'});
  });
}
