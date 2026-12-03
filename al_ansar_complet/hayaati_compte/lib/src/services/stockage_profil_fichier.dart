import 'dart:io';

import '../core/profil_local.dart';

/// Les profils dans des fichiers du dossier privé de l'application (un fichier par compte). L'écriture passe par un fichier
/// temporaire puis un renommage : une coupure en plein enregistrement ne laisse pas un profil à moitié écrit.
class StockageProfilFichier implements StockageProfil {
  StockageProfilFichier(this.dossier);

  final Directory dossier;

  File _fichier(String uid) {
    if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(uid)) throw ArgumentError.value(uid, 'uid', 'identifiant de compte invalide');
    return File('${dossier.path}${Platform.pathSeparator}profil_$uid.json');
  }

  @override
  Future<String?> lire(String uid) async {
    final f = _fichier(uid);
    return await f.exists() ? f.readAsString() : null;
  }

  @override
  Future<void> ecrire(String uid, String json) async {
    final f = _fichier(uid);
    await dossier.create(recursive: true);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(json, flush: true);
    await tmp.rename(f.path);
  }

  @override
  Future<void> effacer(String uid) async {
    final f = _fichier(uid);
    if (await f.exists()) await f.delete();
  }
}
