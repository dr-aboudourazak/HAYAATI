/// PBKDF2-HMAC-SHA256 (RFC 8018) en Dart pur, au-dessus de package:crypto. Sert à transformer un code court en empreinte lente.
library;

import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Dérive [longueur] octets à partir de [motDePasse] et [sel], avec [iterations] tours de HMAC-SHA256.
Uint8List pbkdf2HmacSha256(List<int> motDePasse, List<int> sel, int iterations, int longueur) {
  if (iterations < 1) throw ArgumentError.value(iterations, 'iterations', 'au moins 1');
  if (longueur < 1) throw ArgumentError.value(longueur, 'longueur', 'au moins 1');
  final hmac = Hmac(sha256, motDePasse);
  final blocs = (longueur + 31) ~/ 32;
  final sortie = BytesBuilder(copy: false);
  for (var i = 1; i <= blocs; i++) {
    var u = Uint8List.fromList(hmac.convert(<int>[...sel, (i >> 24) & 255, (i >> 16) & 255, (i >> 8) & 255, i & 255]).bytes);
    final t = Uint8List.fromList(u);
    for (var j = 1; j < iterations; j++) {
      u = Uint8List.fromList(hmac.convert(u).bytes);
      for (var k = 0; k < t.length; k++) {
        t[k] ^= u[k];
      }
    }
    sortie.add(t);
  }
  return Uint8List.fromList(sortie.toBytes().sublist(0, longueur));
}
