import 'package:local_auth/local_auth.dart';

import '../core/biometrie.dart';

/// L'empreinte ou le visage de l'appareil, par le paquet local_auth. Toute erreur (capteur absent, activité Android qui n'est pas une
/// FlutterFragmentActivity, plateforme non prise en charge) se traduit par « pas disponible » : le code reste la voie d'ouverture.
class BiometrieLocale implements Biometrie {
  BiometrieLocale([LocalAuthentication? auth]) : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> disponible() async {
    try {
      if (!await _auth.isDeviceSupported()) return false;
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authentifier(String raison) async {
    try {
      // biometricOnly : pas de repli sur le code de l'écran de verrouillage du téléphone, le verrou de l'application a le sien.
      return await _auth.authenticate(localizedReason: raison, biometricOnly: true);
    } catch (_) {
      return false;
    }
  }
}
