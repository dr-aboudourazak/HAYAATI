import 'service_comptes.dart';

/// Ramène un code d'erreur de Firebase Auth (FirebaseAuthException.code, sans le préfixe « auth/ ») à une erreur que l'écran sait dire.
/// Pure : se teste sans Firebase.
CodeErreurCompte codeErreurDepuisFirebase(String code) {
  switch (code) {
    case 'invalid-email':
    case 'missing-email':
      return CodeErreurCompte.emailInvalide;
    case 'email-already-in-use':
    case 'credential-already-in-use':
      return CodeErreurCompte.emailDejaUtilise;
    case 'weak-password':
      return CodeErreurCompte.motDePasseFaible;
    // Firebase ne distingue plus (volontairement) « compte inconnu » de « mauvais mot de passe » : l'application non plus.
    case 'user-not-found':
    case 'wrong-password':
    case 'invalid-credential':
    case 'invalid-login-credentials':
    case 'INVALID_LOGIN_CREDENTIALS':
    case 'missing-password':
      return CodeErreurCompte.identifiantsInvalides;
    case 'user-disabled':
      return CodeErreurCompte.compteDesactive;
    case 'too-many-requests':
    case 'quota-exceeded':
      return CodeErreurCompte.tropDeTentatives;
    case 'network-request-failed':
      return CodeErreurCompte.reseau;
    case 'requires-recent-login':
    case 'user-token-expired':
    case 'invalid-user-token':
    case 'no-current-user':
    case 'user-mismatch':
      return CodeErreurCompte.nonConnecte;
    // Le projet Firebase n'est pas (bien) configuré : fournisseur e-mail/mot de passe non activé, clé d'API refusée...
    case 'operation-not-allowed':
    case 'admin-restricted-operation':
    case 'configuration-not-found':
    case 'invalid-api-key':
    case 'app-not-authorized':
      return CodeErreurCompte.serviceIndisponible;
  }
  return CodeErreurCompte.serveur;
}
