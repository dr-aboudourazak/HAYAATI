import 'package:flutter_test/flutter_test.dart';
import 'package:hayaati_compte/src/core/textes_espace.dart';

void main() {
  const langues = <String>['fr', 'en', 'ar', 'ha'];
  test('chaque clé du français existe dans les trois autres langues, non vide', () {
    final cles = <String>[
      'verrou_creer_titre', 'verrou_choisir_type', 'verrou_pin', 'verrou_schema', 'verrou_saisir_pin', 'verrou_saisir_schema', 'verrou_creer_pin',
      'verrou_confirmer_pin', 'verrou_creer_schema', 'verrou_confirmer_schema', 'verrou_differents', 'verrou_trop_simple', 'verrou_incorrect',
      'verrou_incorrect_court', 'verrou_bloque', 'verrou_oublie', 'verrou_oublie_titre', 'verrou_oublie_texte', 'verrou_oublie_confirmer',
      'verrou_schema_court', 'verrou_titre_ouvrir', 'annuler', 'unite_s', 'unite_min', 'unite_h', 'verrou_bio_raison', 'verrou_bio_titre',
      'verrou_bio_texte', 'verrou_bio_oui', 'verrou_bio_non', 'verrou_bio_bouton', 'profil_titre', 'profil_info', 'profil_pays', 'profil_pays_aide',
      'profil_devise', 'profil_devise_changer', 'profil_devise_chercher', 'profil_naissance', 'profil_naissance_vide', 'profil_age', 'profil_enregistre',
    ];
    for (final l in langues) {
      for (final c in cles) {
        final v = TextesEspace(l)(c);
        expect(v.isNotEmpty && v != c, true, reason: '$l / $c');
      }
    }
  });
  test('les marqueurs {n} et {duree} sont présents dans toutes les langues', () {
    for (final l in langues) {
      expect(TextesEspace(l)('verrou_incorrect').contains('{n}'), true, reason: l);
      expect(TextesEspace(l)('verrou_bloque').contains('{duree}'), true, reason: l);
      expect(TextesEspace(l)('profil_age').contains('{n}'), true, reason: l);
    }
  });
  test('durées et langue inconnue', () {
    expect(const TextesEspace('fr').duree(const Duration(seconds: 30)), '30 secondes');
    expect(const TextesEspace('fr').duree(const Duration(minutes: 5)), '5 minutes');
    expect(const TextesEspace('fr').duree(const Duration(hours: 1)), '1 heures');
    expect(const TextesEspace('fr').duree(const Duration(milliseconds: 200)), '1 secondes');
    expect(const TextesEspace('xx')('verrou_pin'), 'Code à 4 chiffres');
    expect(const TextesEspace('ar').rtl, true);
    expect(const TextesEspace('fr').rtl, false);
  });
}
