import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hayaati_compte/src/core/biometrie.dart';
import 'package:hayaati_compte/src/core/verrou_prive.dart';

/// Horloge que le test fait avancer.
class Horloge {
  DateTime maintenant = DateTime(2026, 12, 2, 10, 0, 0);
  DateTime lire() => maintenant;
  void avancer(Duration d) => maintenant = maintenant.add(d);
}

class FausseBiometrie implements Biometrie {
  FausseBiometrie({this.presente = true, this.reconnue = true});
  bool presente;
  bool reconnue;
  int demandes = 0;
  String? derniereRaison;
  @override
  Future<bool> disponible() async => presente;
  @override
  Future<bool> authentifier(String raison) async {
    demandes++;
    derniereRaison = raison;
    return reconnue;
  }
}

VerrouEspacePrive _verrou(MemoireSecretVerrou m, Horloge h, {Future<void> Function()? efface}) =>
    VerrouEspacePrive(stockage: m, maintenant: h.lire, alea: Random(1), iterations: 3, utiliserIsolat: false, effacerDonnees: efface);

void main() {
  group('codes', () {
    test('PIN : exactement 4 chiffres', () {
      expect(() => SecretVerrou.pin('123'), throwsArgumentError);
      expect(() => SecretVerrou.pin('12345'), throwsArgumentError);
      expect(() => SecretVerrou.pin('12a4'), throwsArgumentError);
      expect(() => SecretVerrou.pin(''), throwsArgumentError);
      expect(SecretVerrou.pin('0472').type, TypeSecret.pin);
    });
    test('schéma : 4 à 9 points distincts entre 0 et 8', () {
      expect(() => SecretVerrou.schema(<int>[0, 1, 2]), throwsArgumentError);
      expect(() => SecretVerrou.schema(<int>[0, 1, 2, 2]), throwsArgumentError);
      expect(() => SecretVerrou.schema(<int>[0, 1, 2, 9]), throwsArgumentError);
      expect(() => SecretVerrou.schema(<int>[0, 1, 2, -1]), throwsArgumentError);
      expect(() => SecretVerrou.schema(List<int>.generate(10, (i) => i)), throwsArgumentError);
      expect(SecretVerrou.schema(<int>[0, 4, 8, 5]).type, TypeSecret.schema);
    });
    test('égalité de deux saisies : même type et même contenu', () {
      expect(SecretVerrou.pin('2468').egal(SecretVerrou.pin('2468')), true);
      expect(SecretVerrou.pin('2468').egal(SecretVerrou.pin('2469')), false);
      expect(SecretVerrou.schema(<int>[0, 1, 2, 5]).egal(SecretVerrou.schema(<int>[0, 1, 2, 5])), true);
      expect(SecretVerrou.schema(<int>[0, 1, 2, 5]).egal(SecretVerrou.schema(<int>[5, 2, 1, 0])), false);
      expect(SecretVerrou.pin('0125').egal(SecretVerrou.schema(<int>[0, 1, 2, 5])), false);
    });
    test('PIN trop simple : mêmes chiffres, suites montantes et descendantes', () {
      for (final p in <String>['0000', '1111', '9999', '1234', '4567', '0123', '4321', '9876']) {
        expect(SecretVerrou.pin(p).tropSimple, true, reason: p);
      }
      for (final p in <String>['1235', '2580', '0472', '1122', '1357']) {
        expect(SecretVerrou.pin(p).tropSimple, false, reason: p);
      }
      expect(SecretVerrou.schema(<int>[0, 1, 2, 5]).tropSimple, false);
    });
  });

  group('verrou', () {
    test('pas configuré au départ ; définir ouvre l\'espace', () async {
      final m = MemoireSecretVerrou();
      final h = Horloge();
      final v = _verrou(m, h);
      expect(await v.estConfigure(), false);
      expect(await v.typeConfigure(), isNull);
      expect((await v.deverrouiller(SecretVerrou.pin('2468'))).issue, IssueVerification.nonConfigure);
      await v.definir(SecretVerrou.pin('2468'));
      expect(await v.estConfigure(), true);
      expect(await v.typeConfigure(), TypeSecret.pin);
      expect(v.deverrouille, true);
    });

    test('le PIN trop simple est refusé par définir', () async {
      final v = _verrou(MemoireSecretVerrou(), Horloge());
      await expectLater(v.definir(SecretVerrou.pin('1234')), throwsArgumentError);
    });

    test('rien de lisible dans le stockage : ni le PIN ni le schéma', () async {
      final m = MemoireSecretVerrou();
      final v = _verrou(m, Horloge());
      await v.definir(SecretVerrou.pin('7391'));
      expect(m.valeur!.contains('7391'), false);
      final m2 = MemoireSecretVerrou();
      await _verrou(m2, Horloge()).definir(SecretVerrou.schema(<int>[0, 3, 6, 7, 8]));
      expect(m2.valeur!.contains('0-3-6'), false);
    });

    test('bon et mauvais PIN', () async {
      final h = Horloge();
      final v = _verrou(MemoireSecretVerrou(), h);
      await v.definir(SecretVerrou.pin('2468'));
      v.verrouiller();
      expect(v.deverrouille, false);
      final mauvais = await v.deverrouiller(SecretVerrou.pin('2469'));
      expect(mauvais.issue, IssueVerification.incorrect);
      expect(mauvais.tentativesAvantDelai, 4);
      expect(v.deverrouille, false);
      expect((await v.deverrouiller(SecretVerrou.pin('2468'))).reussie, true);
      expect(v.deverrouille, true);
    });

    test('le schéma fonctionne comme le PIN, et un PIN ne déverrouille pas un schéma', () async {
      final v = _verrou(MemoireSecretVerrou(), Horloge());
      await v.definir(SecretVerrou.schema(<int>[0, 4, 8, 5]));
      v.verrouiller();
      expect((await v.deverrouiller(SecretVerrou.schema(<int>[0, 4, 8, 7]))).issue, IssueVerification.incorrect);
      expect((await v.deverrouiller(SecretVerrou.pin('0485'))).issue, IssueVerification.incorrect);
      expect((await v.deverrouiller(SecretVerrou.schema(<int>[0, 4, 8, 5]))).reussie, true);
    });

    test('cinq erreurs : blocage de 30 s ; même le bon code est refusé pendant le blocage', () async {
      final h = Horloge();
      final v = _verrou(MemoireSecretVerrou(), h);
      await v.definir(SecretVerrou.pin('2468'));
      v.verrouiller();
      for (var i = 1; i <= 4; i++) {
        final r = await v.deverrouiller(SecretVerrou.pin('0000'));
        expect(r.issue, IssueVerification.incorrect);
        expect(r.attente, isNull);
        expect(r.tentativesAvantDelai, 5 - i);
      }
      final cinquieme = await v.deverrouiller(SecretVerrou.pin('0000'));
      expect(cinquieme.attente, const Duration(seconds: 30));
      final bloque = await v.deverrouiller(SecretVerrou.pin('2468'));
      expect(bloque.issue, IssueVerification.bloque);
      expect(bloque.attente, const Duration(seconds: 30));
      expect(v.deverrouille, false);
      h.avancer(const Duration(seconds: 10));
      expect((await v.attenteRestante())!.inSeconds, 20);
      h.avancer(const Duration(seconds: 21));
      expect(await v.attenteRestante(), isNull);
      expect((await v.deverrouiller(SecretVerrou.pin('2468'))).reussie, true);
    });

    test('les délais grandissent : 30 s, 1 min, 5 min, 15 min, puis 1 h', () {
      expect(delaiApresEchecs(4), isNull);
      expect(delaiApresEchecs(5), const Duration(seconds: 30));
      expect(delaiApresEchecs(6), const Duration(minutes: 1));
      expect(delaiApresEchecs(7), const Duration(minutes: 5));
      expect(delaiApresEchecs(8), const Duration(minutes: 15));
      expect(delaiApresEchecs(9), const Duration(hours: 1));
      expect(delaiApresEchecs(40), const Duration(hours: 1));
    });

    test('les erreurs survivent à la fermeture de l\'application (même stockage, nouveau verrou)', () async {
      final m = MemoireSecretVerrou();
      final h = Horloge();
      final v1 = _verrou(m, h);
      await v1.definir(SecretVerrou.pin('2468'));
      for (var i = 0; i < 5; i++) {
        await v1.deverrouiller(SecretVerrou.pin('0000'));
      }
      final v2 = _verrou(m, h); // l'application a été relancée
      final r = await v2.deverrouiller(SecretVerrou.pin('2468'));
      expect(r.issue, IssueVerification.bloque);
      h.avancer(const Duration(seconds: 31));
      expect((await v2.deverrouiller(SecretVerrou.pin('0000'))).issue, IssueVerification.incorrect); // 6e erreur : 1 min
      expect((await v2.deverrouiller(SecretVerrou.pin('2468'))).issue, IssueVerification.bloque);
    });

    test('un succès remet le compteur d\'erreurs à zéro', () async {
      final v = _verrou(MemoireSecretVerrou(), Horloge());
      await v.definir(SecretVerrou.pin('2468'));
      v.verrouiller();
      for (var i = 0; i < 3; i++) {
        await v.deverrouiller(SecretVerrou.pin('0000'));
      }
      expect((await v.deverrouiller(SecretVerrou.pin('2468'))).reussie, true);
      v.verrouiller();
      expect((await v.deverrouiller(SecretVerrou.pin('0000'))).tentativesAvantDelai, 4);
    });

    test('reverrouillage automatique après inactivité ; l\'activité le repousse', () async {
      final h = Horloge();
      final v = _verrou(MemoireSecretVerrou(), h);
      await v.definir(SecretVerrou.pin('2468'));
      h.avancer(const Duration(seconds: 100));
      expect(v.deverrouille, true);
      v.activite();
      h.avancer(const Duration(seconds: 100));
      expect(v.deverrouille, true);
      h.avancer(const Duration(seconds: 30));
      expect(v.deverrouille, false);
      v.activite(); // sans effet : l'espace est fermé
      expect(v.deverrouille, false);
    });

    test('changer le code : l\'ancien doit être juste', () async {
      final v = _verrou(MemoireSecretVerrou(), Horloge());
      await v.definir(SecretVerrou.pin('2468'));
      v.verrouiller();
      expect((await v.changer(SecretVerrou.pin('1111'), SecretVerrou.pin('3579'))).issue, IssueVerification.incorrect);
      expect((await v.changer(SecretVerrou.pin('2468'), SecretVerrou.schema(<int>[1, 3, 5, 7]))).reussie, true);
      expect(await v.typeConfigure(), TypeSecret.schema);
      v.verrouiller();
      expect((await v.deverrouiller(SecretVerrou.pin('2468'))).issue, IssueVerification.incorrect);
      expect((await v.deverrouiller(SecretVerrou.schema(<int>[1, 3, 5, 7]))).reussie, true);
    });

    test('code oublié : la réinitialisation efface les données locales et laisse un espace vierge', () async {
      final m = MemoireSecretVerrou();
      var effaces = 0;
      final v = _verrou(m, Horloge(), efface: () async => effaces++);
      await v.definir(SecretVerrou.pin('2468'));
      await v.reinitialiser();
      expect(effaces, 1);
      expect(v.deverrouille, false);
      expect(m.valeur, isNull);
      expect(await v.estConfigure(), false);
      await v.definir(SecretVerrou.pin('8642')); // nouveau code
      expect(v.deverrouille, true);
      v.verrouiller();
      expect((await v.deverrouiller(SecretVerrou.pin('2468'))).issue, IssueVerification.incorrect);
      expect((await v.deverrouiller(SecretVerrou.pin('8642'))).reussie, true);
    });

    test('l\'effacement des données est demandé avant la suppression du verrou (rien ne reste si l\'effacement échoue)', () async {
      final m = MemoireSecretVerrou();
      final v = _verrou(m, Horloge(), efface: () async => throw StateError('disque'));
      await v.definir(SecretVerrou.pin('2468'));
      await expectLater(v.reinitialiser(), throwsA(isA<StateError>()));
      expect(await v.estConfigure(), true); // le verrou reste : on peut réessayer
    });

    test('état abîmé dans le stockage : comme s\'il n\'y avait pas de verrou', () async {
      final m = MemoireSecretVerrou()..valeur = '{pas du json';
      final v = _verrou(m, Horloge());
      expect(await v.estConfigure(), false);
      await v.definir(SecretVerrou.pin('2468'));
      expect(await v.estConfigure(), true);
    });

    test('même code, sel différent : deux empreintes différentes', () async {
      final m1 = MemoireSecretVerrou();
      final m2 = MemoireSecretVerrou();
      await VerrouEspacePrive(stockage: m1, alea: Random(1), iterations: 3, utiliserIsolat: false).definir(SecretVerrou.pin('2468'));
      await VerrouEspacePrive(stockage: m2, alea: Random(2), iterations: 3, utiliserIsolat: false).definir(SecretVerrou.pin('2468'));
      expect(m1.valeur == m2.valeur, false);
    });

    test('avec l\'isolat (comme sur le téléphone) : mêmes résultats', () async {
      final v = VerrouEspacePrive(stockage: MemoireSecretVerrou(), alea: Random(1), iterations: 50);
      await v.definir(SecretVerrou.pin('2468'));
      v.verrouiller();
      expect((await v.deverrouiller(SecretVerrou.pin('2468'))).reussie, true);
      v.verrouiller();
      expect((await v.deverrouiller(SecretVerrou.pin('2469'))).issue, IssueVerification.incorrect);
    });
  });

  group('biométrie', () {
    test('par défaut elle n\'est pas activée ; la biométrie absente est toujours « non »', () async {
      final v = _verrou(MemoireSecretVerrou(), Horloge());
      await v.definir(SecretVerrou.pin('2468'));
      expect(await v.biometrieActivee(), false);
      expect(await const BiometrieAbsente().disponible(), false);
      expect(await const BiometrieAbsente().authentifier('x'), false);
      expect(await v.activerBiometrie(const BiometrieAbsente(), 'x'), false);
    });

    test('activer demande une première reconnaissance, puis ouvre l\'espace', () async {
      final v = _verrou(MemoireSecretVerrou(), Horloge());
      final bio = FausseBiometrie();
      await v.definir(SecretVerrou.pin('2468'));
      expect(await v.activerBiometrie(bio, 'Activer'), true);
      expect(bio.demandes, 1);
      expect(bio.derniereRaison, 'Activer');
      expect(await v.biometrieActivee(), true);
      v.verrouiller();
      expect(v.deverrouille, false);
      expect(await v.deverrouillerParBiometrie(bio, 'Ouvrir'), true);
      expect(v.deverrouille, true);
    });

    test('pas de reconnaissance, pas d\'activation ; appareil sans capteur : refusé sans même demander', () async {
      final v = _verrou(MemoireSecretVerrou(), Horloge());
      await v.definir(SecretVerrou.pin('2468'));
      final refus = FausseBiometrie(reconnue: false);
      expect(await v.activerBiometrie(refus, 'x'), false);
      expect(await v.biometrieActivee(), false);
      final sansCapteur = FausseBiometrie(presente: false);
      expect(await v.activerBiometrie(sansCapteur, 'x'), false);
      expect(sansCapteur.demandes, 0);
    });

    test('sans verrou créé : rien à activer ; non activée : l\'empreinte n\'ouvre rien', () async {
      final v = _verrou(MemoireSecretVerrou(), Horloge());
      final bio = FausseBiometrie();
      expect(await v.activerBiometrie(bio, 'x'), false);
      expect(bio.demandes, 0);
      await v.definir(SecretVerrou.pin('2468'));
      v.verrouiller();
      expect(await v.deverrouillerParBiometrie(bio, 'x'), false);
      expect(v.deverrouille, false);
      expect(bio.demandes, 0);
    });

    test('annulation ou échec : l\'espace reste fermé et aucune erreur de code n\'est comptée', () async {
      final v = _verrou(MemoireSecretVerrou(), Horloge());
      final bio = FausseBiometrie();
      await v.definir(SecretVerrou.pin('2468'));
      await v.activerBiometrie(bio, 'x');
      v.verrouiller();
      bio.reconnue = false;
      for (var i = 0; i < 8; i++) {
        expect(await v.deverrouillerParBiometrie(bio, 'x'), false);
      }
      expect(await v.attenteRestante(), isNull);
      expect((await v.deverrouiller(SecretVerrou.pin('0000'))).tentativesAvantDelai, 4);
    });

    test('elle fonctionne pendant le délai d\'attente et remet le compteur à zéro', () async {
      final h = Horloge();
      final v = _verrou(MemoireSecretVerrou(), h);
      final bio = FausseBiometrie();
      await v.definir(SecretVerrou.pin('2468'));
      await v.activerBiometrie(bio, 'x');
      v.verrouiller();
      for (var i = 0; i < 5; i++) {
        await v.deverrouiller(SecretVerrou.pin('0000'));
      }
      expect((await v.deverrouiller(SecretVerrou.pin('2468'))).issue, IssueVerification.bloque);
      expect(await v.deverrouillerParBiometrie(bio, 'x'), true);
      expect(v.deverrouille, true);
      expect(await v.attenteRestante(), isNull);
      v.verrouiller();
      expect((await v.deverrouiller(SecretVerrou.pin('0000'))).tentativesAvantDelai, 4);
    });

    test('un nouveau code remet la biométrie à « non activée » ; la couper marche ; la réinitialisation efface tout', () async {
      final v = _verrou(MemoireSecretVerrou(), Horloge());
      final bio = FausseBiometrie();
      await v.definir(SecretVerrou.pin('2468'));
      await v.activerBiometrie(bio, 'x');
      await v.desactiverBiometrie();
      expect(await v.biometrieActivee(), false);
      await v.activerBiometrie(bio, 'x');
      await v.definir(SecretVerrou.pin('8642'));
      expect(await v.biometrieActivee(), false);
      await v.activerBiometrie(bio, 'x');
      await v.reinitialiser();
      expect(await v.biometrieActivee(), false);
      expect(await v.estConfigure(), false);
    });

    test('un état enregistré avant la biométrie (sans le champ) se relit comme « non activée »', () async {
      final m = MemoireSecretVerrou();
      final v = _verrou(m, Horloge());
      await v.definir(SecretVerrou.pin('2468'));
      final sansChamp = m.valeur!.replaceAll(RegExp(r',"bio":(true|false)'), '');
      expect(sansChamp.contains('bio'), false);
      m.valeur = sansChamp;
      expect(await v.biometrieActivee(), false);
      v.verrouiller();
      expect((await v.deverrouiller(SecretVerrou.pin('2468'))).reussie, true);
    });
  });
}
