import 'package:flutter_test/flutter_test.dart';
import 'package:hayaati_compte/hayaati_compte.dart';
import 'package:hayaati_compte/src/core/erreurs_firebase.dart';
import 'package:hayaati_compte/src/gui/champs.dart';

void main() {
  group('Codes d\'erreur de Firebase Auth', () {
    const attendu = <String, CodeErreurCompte>{
      'invalid-email': CodeErreurCompte.emailInvalide,
      'email-already-in-use': CodeErreurCompte.emailDejaUtilise,
      'weak-password': CodeErreurCompte.motDePasseFaible,
      'wrong-password': CodeErreurCompte.identifiantsInvalides,
      'user-not-found': CodeErreurCompte.identifiantsInvalides,
      'invalid-credential': CodeErreurCompte.identifiantsInvalides,
      'invalid-login-credentials': CodeErreurCompte.identifiantsInvalides,
      'user-disabled': CodeErreurCompte.compteDesactive,
      'too-many-requests': CodeErreurCompte.tropDeTentatives,
      'network-request-failed': CodeErreurCompte.reseau,
      'requires-recent-login': CodeErreurCompte.nonConnecte,
      'user-token-expired': CodeErreurCompte.nonConnecte,
      'operation-not-allowed': CodeErreurCompte.serviceIndisponible,
      'invalid-api-key': CodeErreurCompte.serviceIndisponible,
      'app-not-authorized': CodeErreurCompte.serviceIndisponible,
    };
    test('chaque code connu donne l\'erreur prévue', () {
      attendu.forEach((code, erreur) => expect(codeErreurDepuisFirebase(code), erreur, reason: code));
    });

    test('un compte inconnu et un mauvais mot de passe sont indiscernables', () {
      expect(codeErreurDepuisFirebase('user-not-found'), codeErreurDepuisFirebase('wrong-password'));
    });

    test('un code inconnu donne une erreur de serveur, jamais une exception', () {
      expect(codeErreurDepuisFirebase('quelque-chose-de-nouveau'), CodeErreurCompte.serveur);
      expect(codeErreurDepuisFirebase(''), CodeErreurCompte.serveur);
    });
  });

  test('chaque erreur a un message dans chacune des quatre langues', () {
    for (final l in <String>['fr', 'en', 'ar', 'ha']) {
      final t = TextesCompte(l);
      for (final code in CodeErreurCompte.values) {
        final cle = cleErreurCompte(code);
        expect(t(cle), isNot(cle), reason: '$l : $code');
      }
    }
  });
}
