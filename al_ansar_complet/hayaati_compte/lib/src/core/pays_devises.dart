/// Pays et devises du monde, dans les 4 langues de l'application (fr, en, ar, ha). Dart pur.
///
/// Données : assets/pays/pays.json (liste de {c: code ISO, n: noms par langue, d: devise courante}) et assets/pays/devises.json
/// ({code: {fr, en, ar, ha, s: symbole}}), les mêmes fichiers que la version Python. Chaque pays porte sa devise courante.
library;

import 'dart:convert';

const List<String> languesCatalogue = <String>['fr', 'en', 'ar', 'ha'];

class Pays {
  const Pays({required this.code, required this.noms, required this.devise});

  /// Code ISO 3166-1 alpha-2 (« TG »).
  final String code;
  final Map<String, String> noms;

  /// Code ISO 4217 de la devise courante (« XOF »).
  final String devise;

  String nom(String langue) => noms[langue] ?? noms['en'] ?? noms['fr'] ?? code;
}

class Devise {
  const Devise({required this.code, required this.noms, required this.symbole});

  final String code;
  final Map<String, String> noms;
  final String symbole;

  String nom(String langue) => noms[langue] ?? noms['en'] ?? noms['fr'] ?? code;
}

const Map<String, String> _plis = <String, String>{
  'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'ā': 'a', 'ç': 'c', 'ć': 'c', 'č': 'c',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ė': 'e', 'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ı': 'i',
  'ñ': 'n', 'ń': 'n', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ø': 'o', 'ő': 'o', 'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
  'ý': 'y', 'ÿ': 'y', 'š': 's', 'ş': 's', 'ś': 's', 'ž': 'z', 'ź': 'z', 'ż': 'z', 'ğ': 'g', 'ł': 'l', 'ř': 'r',
  'ß': 'ss', 'œ': 'oe', 'æ': 'ae',
  // Haoussa : lettres crochetées.
  'ɓ': 'b', 'ɗ': 'd', 'ƙ': 'k', 'ƴ': 'y',
  // Arabe : alif, yâ' et tâ' marbûta unifiés.
  'أ': 'ا', 'إ': 'ا', 'آ': 'ا', 'ٱ': 'ا', 'ى': 'ي', 'ة': 'ه',
};

/// Forme de comparaison : minuscules, sans accents, sans voyelles brèves arabes, séparateurs ramenés à une espace.
String normaliser(String texte) {
  final sortie = StringBuffer();
  for (final r in texte.runes) {
    // Accents combinants, voyelles brèves arabes (U+064B à U+065F, U+0670), tatwîl (U+0640).
    if ((r >= 0x0300 && r <= 0x036F) || (r >= 0x064B && r <= 0x065F) || r == 0x0670 || r == 0x0640) continue;
    final c = String.fromCharCode(r).toLowerCase();
    if ("-'’ʼ.,()".contains(c)) {
      sortie.write(' ');
    } else {
      sortie.write(_plis[c] ?? c);
    }
  }
  return sortie.toString().trim().split(RegExp(r'\s+')).join(' ');
}

class CataloguePays {
  CataloguePays._(this.pays, this.devises) : _parCode = <String, Pays>{for (final p in pays) p.code: p};

  /// À partir du contenu des deux fichiers JSON.
  factory CataloguePays.depuisJson(String paysJson, String devisesJson) {
    final listePays = (jsonDecode(paysJson) as List<dynamic>).map((e) {
      final j = e as Map<String, dynamic>;
      return Pays(
        code: (j['c'] as String).toUpperCase(),
        noms: <String, String>{for (final k in (j['n'] as Map<String, dynamic>).entries) k.key: k.value as String},
        devise: (j['d'] as String?) ?? '',
      );
    }).toList();
    final mapDevises = <String, Devise>{};
    (jsonDecode(devisesJson) as Map<String, dynamic>).forEach((code, v) {
      final j = v as Map<String, dynamic>;
      mapDevises[code] = Devise(
        code: code,
        noms: <String, String>{for (final l in languesCatalogue) if (j[l] is String) l: j[l] as String},
        symbole: (j['s'] as String?) ?? code,
      );
    });
    return CataloguePays._(List<Pays>.unmodifiable(listePays), Map<String, Devise>.unmodifiable(mapDevises));
  }

  final List<Pays> pays;
  final Map<String, Devise> devises;
  final Map<String, Pays> _parCode;

  Pays? paysParCode(String? code) => code == null ? null : _parCode[code.toUpperCase()];

  /// La devise courante du pays, ou null si le pays ou la devise sont inconnus.
  Devise? deviseDuPays(String? codePays) {
    final p = paysParCode(codePays);
    return p == null ? null : devises[p.devise];
  }

  /// Recherche « pendant la saisie » : les pays dont le nom (dans la langue, en français ou en anglais) commence par la saisie, puis
  /// ceux dont un mot commence par elle, puis ceux qui la contiennent. Insensible à la casse, aux accents et aux voyelles arabes.
  List<Pays> rechercherPays(String saisie, String langue, {int max = 8}) {
    final q = normaliser(saisie);
    if (q.isEmpty) return const <Pays>[];
    final scores = <Pays, int>{};
    for (final p in pays) {
      var meilleur = 99;
      for (final l in <String>{langue, 'fr', 'en'}) {
        final nom = p.noms[l];
        if (nom == null) continue;
        final n = normaliser(nom);
        int s;
        if (n.startsWith(q)) {
          s = 0;
        } else if (n.split(' ').any((m) => m.startsWith(q))) {
          s = 1;
        } else if (n.contains(q)) {
          s = 2;
        } else {
          continue;
        }
        if (s < meilleur) meilleur = s;
      }
      if (p.code.toLowerCase() == q) meilleur = 0;
      if (meilleur < 99) scores[p] = meilleur;
    }
    final liste = scores.keys.toList()
      ..sort((a, b) {
        final c = scores[a]!.compareTo(scores[b]!);
        return c != 0 ? c : normaliser(a.nom(langue)).compareTo(normaliser(b.nom(langue)));
      });
    return liste.take(max).toList();
  }
}
