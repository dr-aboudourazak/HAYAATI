/// Le texte d'une grande date du calendrier hégirien dans la langue de la personne.
library;

const String _prefixeDhuHijjah = 'evt_dhu_hijjah_';

/// Convertit la clé renvoyée par `evenementHegirien` en texte. [t] est la fonction de traduction de l'application (par exemple
/// `Textes.call`). Les neuf premiers jours de Dhu al-Hijjah partagent un seul texte, où le marqueur `{jour}` est remplacé par le
/// numéro du jour ; toutes les autres clés ont leur texte propre.
String texteEvenement(String cle, String Function(String) t) {
  if (cle.startsWith(_prefixeDhuHijjah)) {
    final jour = cle.substring(_prefixeDhuHijjah.length);
    return t('evt_dhu_hijjah').replaceAll('{jour}', jour);
  }
  return t(cle);
}
