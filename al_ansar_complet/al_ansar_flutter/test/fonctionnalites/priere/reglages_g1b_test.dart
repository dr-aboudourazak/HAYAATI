import 'package:al_ansar/al_ansar.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lot G1b : chaque méthode de calcul a un nom dans les quatre langues (la feuille de réglages n'affiche plus le nom anglais).
void main() {
  test('les six méthodes de calcul ont un nom traduit dans chaque langue', () {
    for (final l in <String>['fr', 'en', 'ar', 'ha']) {
      final t = Textes(l);
      for (final m in MethodeCalcul.toutes) {
        final cle = 'priere_methode_${m.cle.toLowerCase()}';
        expect(t(cle), isNot(cle), reason: '$l : clé $cle absente');
        expect(t(cle).trim(), isNotEmpty, reason: '$l : $cle');
      }
    }
  });

  test('le nom arabe de la Ligue islamique mondiale n\'est plus le nom anglais', () {
    expect(Textes('ar')('priere_methode_mwl'), isNot(MethodeCalcul.mwl.nom));
  });
}
