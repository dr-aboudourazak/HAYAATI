import 'package:flutter_test/flutter_test.dart';
import 'package:hayaati_compte/src/core/pbkdf2.dart';

String hex(List<int> o) => o.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  // Vecteurs de PBKDF2-HMAC-SHA256 (mot de passe « password », sel « salt »), repris des jeux d'essai publics de la RFC 7914 / 6070.
  final mdp = 'password'.codeUnits;
  final sel = 'salt'.codeUnits;

  test('1 tour', () => expect(hex(pbkdf2HmacSha256(mdp, sel, 1, 32)), '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b'));
  test('2 tours', () => expect(hex(pbkdf2HmacSha256(mdp, sel, 2, 32)), 'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43'));
  test('4096 tours', () => expect(hex(pbkdf2HmacSha256(mdp, sel, 4096, 32)), 'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a'));
  test('longueur de 40 octets : deux blocs, le premier est identique', () {
    final long = pbkdf2HmacSha256(mdp, sel, 2, 40);
    expect(long.length, 40);
    expect(hex(long.sublist(0, 32)), 'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43');
  });
  test('paramètres invalides', () {
    expect(() => pbkdf2HmacSha256(mdp, sel, 0, 32), throwsArgumentError);
    expect(() => pbkdf2HmacSha256(mdp, sel, 1, 0), throwsArgumentError);
  });
}
