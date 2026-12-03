import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hayaati_compte/src/core/pays_devises.dart';
import 'package:hayaati_compte/src/core/profil_local.dart';
import 'package:hayaati_compte/src/services/stockage_profil_fichier.dart';

void main() {
  final auj = DateTime(2026, 12, 2);
  final c = CataloguePays.depuisJson(File('test/fixtures/pays.json').readAsStringSync(), File('test/fixtures/devises.json').readAsStringSync());

  group('date de naissance', () {
    test('valides', () {
      for (final d in <String>['1990-05-17', '2000-02-29', '1900-01-01', '2026-12-02']) {
        expect(ProfilLocal.naissanceValide(d, aujourdhui: auj), true, reason: d);
      }
    });
    test('refusées : futur, avant 1900, jour inexistant, mauvais format', () {
      for (final d in <String>['2026-12-03', '1899-12-31', '2001-02-29', '2026-04-31', '1990-13-01', '1990-5-17', '17/05/1990', 'abc', '']) {
        expect(ProfilLocal.naissanceValide(d, aujourdhui: auj), false, reason: d);
      }
      expect(ProfilLocal.naissanceValide(null, aujourdhui: auj), false);
    });
    test('âge grégorien : avant et après l\'anniversaire', () {
      expect(const ProfilLocal(naissance: '1990-12-02').ageGregorien(aujourdhui: auj), 36);
      expect(const ProfilLocal(naissance: '1990-12-03').ageGregorien(aujourdhui: auj), 35);
      expect(const ProfilLocal(naissance: '2026-12-02').ageGregorien(aujourdhui: auj), 0);
      expect(ProfilLocal.vide.ageGregorien(aujourdhui: auj), isNull);
    });
  });

  group('pays et devise', () {
    test('choisir un pays propose sa devise ; la devise choisie à la main est gardée si on le demande', () {
      var p = ProfilLocal.vide.avecPays(c.paysParCode('TG')!);
      expect(p.codePays, 'TG');
      expect(p.devise, 'XOF');
      p = p.avecDevise('EUR');
      expect(p.devise, 'EUR');
      expect(p.avecPays(c.paysParCode('GH')!, garderDevise: true).devise, 'EUR');
      expect(p.avecPays(c.paysParCode('GH')!).devise, 'GHS');
    });
    test('complet seulement avec les trois champs', () {
      var p = ProfilLocal.vide;
      expect(p.complet, false);
      p = p.avecPays(c.paysParCode('TG')!);
      expect(p.complet, false);
      expect(p.avecNaissance('1990-05-17').complet, true);
    });
  });

  group('lecture et écriture', () {
    test('aller-retour par JSON', () {
      const p = ProfilLocal(codePays: 'TG', devise: 'XOF', naissance: '1990-05-17');
      final r = ProfilLocal.depuisJson(jsonDecode(jsonEncode(p.toJson())), aujourdhui: auj);
      expect(r.codePays, 'TG');
      expect(r.devise, 'XOF');
      expect(r.naissance, '1990-05-17');
    });
    test('un fichier modifié à la main : ce qui est invalide est ignoré, le reste est gardé', () {
      final r = ProfilLocal.depuisJson(<String, Object?>{'pays': 'togo', 'devise': 'xof', 'naissance': '2099-01-01'}, aujourdhui: auj);
      expect(r.codePays, isNull);
      expect(r.devise, 'XOF');
      expect(r.naissance, isNull);
      expect(ProfilLocal.depuisJson('pas un objet').complet, false);
      expect(ProfilLocal.depuisJson(null).codePays, isNull);
    });
    test('dépôt en mémoire : un profil par compte, suppression avec le compte, fichier abîmé = profil vide', () async {
      final m = MemoireProfil();
      final depot = DepotProfilLocal(m);
      expect((await depot.charger('uidA')).complet, false);
      await depot.enregistrer('uidA', const ProfilLocal(codePays: 'TG', devise: 'XOF', naissance: '1990-05-17'));
      await depot.enregistrer('uidB', const ProfilLocal(codePays: 'FR', devise: 'EUR'));
      expect((await depot.charger('uidA', aujourdhui: auj)).codePays, 'TG');
      expect((await depot.charger('uidB', aujourdhui: auj)).codePays, 'FR');
      await depot.supprimer('uidA');
      expect((await depot.charger('uidA')).codePays, isNull);
      expect((await depot.charger('uidB', aujourdhui: auj)).codePays, 'FR');
      m.donnees['uidC'] = '{abîmé';
      expect((await depot.charger('uidC')).complet, false);
    });
    test('stockage sur disque : écriture, relecture, suppression, identifiant dangereux refusé', () async {
      final dossier = await Directory.systemTemp.createTemp('hayaati_profil_');
      try {
        final depot = DepotProfilLocal(StockageProfilFichier(Directory('${dossier.path}${Platform.pathSeparator}sous')));
        await depot.enregistrer('Abc-123_x', const ProfilLocal(codePays: 'TG', devise: 'XOF', naissance: '1990-05-17'));
        expect((await depot.charger('Abc-123_x', aujourdhui: auj)).naissance, '1990-05-17');
        expect(dossier.listSync(recursive: true).whereType<File>().any((f) => f.path.endsWith('.tmp')), false);
        await depot.supprimer('Abc-123_x');
        expect((await depot.charger('Abc-123_x')).complet, false);
        await expectLater(depot.enregistrer('../evasion', ProfilLocal.vide), throwsArgumentError);
        await expectLater(depot.enregistrer('a/b', ProfilLocal.vide), throwsArgumentError);
      } finally {
        await dossier.delete(recursive: true);
      }
    });
  });
}
