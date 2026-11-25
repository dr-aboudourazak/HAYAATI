/// « Trois sonneries puis silence », même application tuée : on joue UN fichier qui contient le son répété trois fois.
///
/// Pourquoi : le paquet `alarm` sait jouer un son une fois ou en boucle sans fin ; une alarme non bouclée s'arrête d'elle-même quand son
/// audio se termine (le son, la vibration et la notification se coupent comme avec le bouton « Arrêter »). Un fichier répété est donc
/// géré entièrement par le service natif, sans minuteur Dart qui ne survivrait pas à l'arrêt de l'application.
///
/// Pour que les raccords soient propres, l'étiquette ID3v2 du début n'est conservée qu'une seule fois et l'étiquette ID3v1 de fin n'est
/// pas recopiée. Port à l'identique de `_repeterMp3` de hayaati_alarm (essayé sur adhan.mp3 et adhan_fajr.mp3 : décodage complet, sans
/// erreur, avec exactement trois fois la durée d'origine). Dart pur.
library;

import 'dart:typed_data';

/// Position du premier octet audio : juste après l'étiquette ID3v2 si le fichier en a une, sinon 0.
int debutAudioMp3(Uint8List b) {
  if (b.length > 10 && b[0] == 0x49 && b[1] == 0x44 && b[2] == 0x33) {
    final taille = ((b[6] & 0x7f) << 21) | ((b[7] & 0x7f) << 14) | ((b[8] & 0x7f) << 7) | (b[9] & 0x7f);
    final pied = (b[5] & 0x10) != 0;
    final fin = 10 + taille + (pied ? 10 : 0);
    if (fin < b.length) return fin;
  }
  return 0;
}

/// Position qui suit le dernier octet audio : début de l'étiquette ID3v1 (128 octets commençant par « TAG ») si elle existe, sinon la fin.
int finAudioMp3(Uint8List b) {
  if (b.length > 128 && b[b.length - 128] == 0x54 && b[b.length - 127] == 0x41 && b[b.length - 126] == 0x47) {
    return b.length - 128;
  }
  return b.length;
}

/// Le fichier [original] répété [fois] fois. Avec 1 fois ou moins, l'original est rendu tel quel.
Uint8List repeterMp3(Uint8List original, int fois) {
  if (fois <= 1) return original;
  final debut = debutAudioMp3(original);
  final fin = finAudioMp3(original);
  final longueur = fin - debut;
  final sortie = Uint8List(debut + longueur * fois);
  sortie.setRange(0, debut, original, 0);
  for (var i = 0; i < fois; i++) {
    sortie.setRange(debut + i * longueur, debut + (i + 1) * longueur, original, debut);
  }
  return sortie;
}
