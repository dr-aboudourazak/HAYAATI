import 'package:flutter_test/flutter_test.dart';
import 'package:hayaati_compte/hayaati_compte.dart';

void main() {
  group('E-mail', () {
    test('acceptés', () {
      for (final e in <String>['amina@exemple.tg', ' Amina.Traore+hayaati@Exemple.TG ', 'a@b.cd']) {
        expect(validerEmail(e), isNull, reason: e);
      }
    });
    test('refusés', () {
      for (final e in <String>['', 'pas-un-email', 'a@b', 'a@b.c', '@exemple.tg', 'a b@exemple.tg', '${'x' * 250}@exemple.tg']) {
        expect(validerEmail(e), ErreurValidation.emailInvalide, reason: e);
      }
    });
    test('normalisation : espaces et casse', () => expect(normaliserEmail('  Amina@Exemple.TG '), 'amina@exemple.tg'));
  });

  group('Nom', () {
    test('entre 2 et 60 caractères après suppression des espaces', () {
      expect(validerNom('Amina'), isNull);
      expect(validerNom('  Ab  '), isNull);
      expect(validerNom('A'), ErreurValidation.nomInvalide);
      expect(validerNom('   '), ErreurValidation.nomInvalide);
      expect(validerNom('x' * 61), ErreurValidation.nomInvalide);
    });
  });

  group('Mot de passe (mêmes règles que le serveur)', () {
    test('acceptés', () {
      expect(validerMotDePasse('Zakat-et-Salat-2026'), isNull);
      expect(validerMotDePasse('Zakat-et-Salat-2026', email: 'amina@exemple.tg'), isNull);
    });
    test('trop court ou trop long', () {
      expect(validerMotDePasse('court1'), ErreurValidation.motDePasseFaible);
      expect(validerMotDePasse('a1B2c3D4e'), ErreurValidation.motDePasseFaible);
      expect(validerMotDePasse('aB1-' * 40), ErreurValidation.motDePasseFaible);
    });
    test('trop peu de caractères différents', () => expect(validerMotDePasse('aaaaaaaaaaaa'), ErreurValidation.motDePasseFaible));
    test('mots de passe courants, quelle que soit la casse', () {
      expect(validerMotDePasse('1234567890'), ErreurValidation.motDePasseFaible);
      expect(validerMotDePasse('PASSWORD123'), ErreurValidation.motDePasseFaible);
      expect(validerMotDePasse('Bismillah12'), ErreurValidation.motDePasseFaible);
    });
    test('contenant l\'adresse e-mail ou sa partie locale', () {
      expect(validerMotDePasse('amina@exemple.tg', email: 'amina@exemple.tg'), ErreurValidation.motDePasseFaible);
      expect(validerMotDePasse('Amina-9999-xyz', email: 'amina@exemple.tg'), ErreurValidation.motDePasseFaible);
      expect(validerMotDePasse('Zakat-et-Salat-2026', email: 'amina@exemple.tg'), isNull);
    });
  });

  group('Code de réinitialisation', () {
    test('six chiffres exactement, espaces autour ignorés', () {
      expect(codeReinitialisationValide('123456'), isTrue);
      expect(codeReinitialisationValide(' 000123 '), isTrue);
      for (final c in <String>['', '12345', '1234567', '12345a', '12 456', 'abcdef']) {
        expect(codeReinitialisationValide(c), isFalse, reason: c);
      }
    });
  });

  test('les textes d\'erreur existent dans les quatre langues', () {
    for (final l in <String>['fr', 'en', 'ar', 'ha']) {
      final t = TextesCompte(l);
      for (final cle in <String>[
        'compte_err_email', 'compte_err_nom', 'compte_err_mdp_faible', 'compte_err_mdp_differents', 'compte_err_obligatoire',
        'compte_err_email_pris', 'compte_err_identifiants', 'compte_err_non_connecte', 'compte_err_trop_essais', 'compte_err_reseau',
        'compte_err_serveur', 'compte_err_indisponible', 'compte_se_connecter', 'compte_creer', 'compte_vie_privee',
        'compte_err_code', 'compte_mot_de_passe_oublie', 'compte_titre_oubli', 'compte_oubli_aide', 'compte_envoyer_code',
        'compte_titre_reinit', 'compte_code_envoye', 'compte_code', 'compte_reinit_valider', 'compte_renvoyer_code', 'compte_reinit_ok',
      ]) {
        expect(t(cle), isNot(cle), reason: '$l : $cle');
      }
    }
    expect(TextesCompte('ar').rtl, isTrue);
    expect(TextesCompte('xx').langue, 'fr');
  });
}
