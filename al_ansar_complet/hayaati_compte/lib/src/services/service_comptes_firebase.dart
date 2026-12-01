import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import '../core/config_firebase.dart';
import '../core/erreurs_firebase.dart';
import '../core/modeles.dart';
import '../core/service_comptes.dart';

/// L'identité par Firebase Auth. Firebase garde la session sur le téléphone, la restaure sans réseau et la renouvelle ; l'application ne
/// stocke aucun jeton ni aucun mot de passe. Le serveur de données (Cloudflare) reçoit le jeton d'identité de Firebase et le vérifie.
class ServiceComptesFirebase implements ServiceComptes {
  ServiceComptesFirebase._(this._auth, this._serveur, this._client, this._googleServerClientId);

  /// Initialise Firebase avec [config]. Rend null si la configuration est incomplète ou si l'initialisation échoue : l'application
  /// utilise alors [ServiceComptesIndisponible] et reste pleinement utilisable en visiteur. [serveur] est l'adresse du serveur de données
  /// (https, sans « / » final) ; null pour ne pas en utiliser.
  static Future<ServiceComptesFirebase?> initialiser({required ConfigFirebase config, Uri? serveur, http.Client? client}) async {
    if (!config.complete) return null;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: FirebaseOptions(apiKey: config.apiKey, appId: config.appId, messagingSenderId: config.messagingSenderId, projectId: config.projectId),
        );
      }
      return ServiceComptesFirebase._(fb.FirebaseAuth.instance, adresseSure(serveur), client ?? http.Client(), config.googleServerClientId);
    } catch (_) {
      return null;
    }
  }

  /// L'adresse du serveur si elle est en https (ou vers la machine locale pendant le développement), sinon null : un jeton d'identité ne doit
  /// jamais partir en clair.
  static Uri? adresseSure(Uri? adresse) {
    if (adresse == null) return null;
    final local = <String>{'localhost', '127.0.0.1', '10.0.2.2'}.contains(adresse.host);
    return adresse.scheme == 'https' || local ? adresse : null;
  }

  final fb.FirebaseAuth _auth;
  final Uri? _serveur;
  final http.Client _client;
  final String _googleServerClientId;
  Future<void>? _initialisationGoogle;

  Compte? _depuis(fb.User? u) {
    if (u == null) return null;
    final fournisseurs = u.providerData.map((p) => p.providerId).toSet();
    return Compte(
      id: u.uid,
      email: u.email ?? '',
      nom: u.displayName ?? '',
      emailVerifie: u.emailVerified,
      aMotDePasse: fournisseurs.contains('password'),
      aGoogle: fournisseurs.contains('google.com'),
    );
  }

  @override
  Stream<Compte?> get changements => _auth.userChanges().map(_depuis);

  @override
  Compte? get courant => _depuis(_auth.currentUser);

  Future<T> _proteger<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ErreurCompte {
      rethrow;
    } on fb.FirebaseAuthException catch (e) {
      throw ErreurCompte(codeErreurDepuisFirebase(e.code));
    } catch (_) {
      throw const ErreurCompte(CodeErreurCompte.serveur);
    }
  }

  @override
  Future<void> inscrire({required String email, required String motDePasse, required String nom, required String langue}) => _proteger(() async {
        await _auth.setLanguageCode(langue);
        final u = (await _auth.createUserWithEmailAndPassword(email: email, password: motDePasse)).user!;
        await u.updateDisplayName(nom);
        try {
          await u.sendEmailVerification();
        } catch (_) {
          // L'envoi de l'e-mail de vérification peut échouer sans que l'inscription soit à refaire : la personne peut le redemander depuis son compte.
        }
        await u.reload();
      });

  @override
  Future<void> connecter({required String email, required String motDePasse}) =>
      _proteger(() => _auth.signInWithEmailAndPassword(email: email, password: motDePasse));

  @override
  bool get googleDisponible => !kIsWeb && defaultTargetPlatform == TargetPlatform.android && _googleServerClientId.isNotEmpty;

  Future<void> _preparerGoogle() => _initialisationGoogle ??= GoogleSignIn.instance.initialize(serverClientId: _googleServerClientId);

  /// Le justificatif Firebase obtenu avec Google, ou null si la personne a fermé la fenêtre sans choisir de compte.
  Future<fb.AuthCredential?> _justificatifGoogle() async {
    await _preparerGoogle();
    try {
      final compte = await GoogleSignIn.instance.authenticate();
      final jeton = compte.authentication.idToken;
      if (jeton == null) throw const ErreurCompte(CodeErreurCompte.serveur);
      return fb.GoogleAuthProvider.credential(idToken: jeton);
    } on GoogleSignInException catch (e) {
      return switch (e.code) {
        GoogleSignInExceptionCode.canceled || GoogleSignInExceptionCode.interrupted => null,
        GoogleSignInExceptionCode.clientConfigurationError || GoogleSignInExceptionCode.providerConfigurationError =>
          throw const ErreurCompte(CodeErreurCompte.serviceIndisponible),
        GoogleSignInExceptionCode.uiUnavailable || GoogleSignInExceptionCode.userMismatch || GoogleSignInExceptionCode.unknownError =>
          throw const ErreurCompte(CodeErreurCompte.serveur),
      };
    }
  }

  @override
  Future<bool> connecterAvecGoogle() => _proteger(() async {
        if (!googleDisponible) throw const ErreurCompte(CodeErreurCompte.serviceIndisponible);
        final justificatif = await _justificatifGoogle();
        if (justificatif == null) return false;
        await _auth.signInWithCredential(justificatif);
        return true;
      });

  @override
  Future<void> deconnecter() async {
    await _auth.signOut();
    if (googleDisponible) {
      try {
        await _preparerGoogle();
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // La session Google de l'appareil n'est pas essentielle : la session Firebase, elle, est bien fermée.
      }
    }
  }

  @override
  Future<void> demanderReinitialisation({required String email, required String langue}) => _proteger(() async {
        await _auth.setLanguageCode(langue);
        try {
          await _auth.sendPasswordResetEmail(email: email);
        } on fb.FirebaseAuthException catch (e) {
          // Selon la configuration du projet, Firebase peut signaler « compte inconnu » : on ne le répète jamais à la personne.
          if (e.code != 'user-not-found') rethrow;
        }
      });

  /// Reconfirme l'identité avant une opération sensible (changer le mot de passe, supprimer le compte). Rend false si la personne a fermé la
  /// fenêtre de Google.
  Future<bool> _reconfirmer(fb.User u, {String? motDePasse}) async {
    final aMotDePasse = u.providerData.any((p) => p.providerId == 'password');
    if (aMotDePasse) {
      if (motDePasse == null || motDePasse.isEmpty || u.email == null) throw const ErreurCompte(CodeErreurCompte.identifiantsInvalides);
      await u.reauthenticateWithCredential(fb.EmailAuthProvider.credential(email: u.email!, password: motDePasse));
      return true;
    }
    final justificatif = await _justificatifGoogle();
    if (justificatif == null) return false;
    await u.reauthenticateWithCredential(justificatif);
    return true;
  }

  @override
  Future<void> changerMotDePasse({required String ancien, required String nouveau}) => _proteger(() async {
        final u = _auth.currentUser;
        if (u == null) throw const ErreurCompte(CodeErreurCompte.nonConnecte);
        if (!u.providerData.any((p) => p.providerId == 'password')) throw const ErreurCompte(CodeErreurCompte.serviceIndisponible);
        await _reconfirmer(u, motDePasse: ancien);
        await u.updatePassword(nouveau);
      });

  @override
  Future<void> supprimer({String? motDePasse}) => _proteger(() async {
        final u = _auth.currentUser;
        if (u == null) throw const ErreurCompte(CodeErreurCompte.nonConnecte);
        if (!await _reconfirmer(u, motDePasse: motDePasse)) return; // fenêtre Google fermée : rien n'est supprimé
        final jeton = await u.getIdToken(true);
        // Les données du serveur d'abord : si cette étape échoue, le compte reste en place et la suppression peut être refaite sans rien perdre.
        if (jeton != null) await _supprimerDonneesServeur(jeton);
        await u.delete();
        await deconnecter();
      });

  Future<void> _supprimerDonneesServeur(String jeton) async {
    final base = _serveur;
    if (base == null) return;
    final http.Response r;
    try {
      r = await _client
          .delete(Uri.parse('${base.toString().replaceAll(RegExp(r'/+$'), '')}/v1/compte'), headers: <String, String>{'authorization': 'Bearer $jeton'})
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      throw const ErreurCompte(CodeErreurCompte.reseau);
    }
    if (r.statusCode == 200 || r.statusCode == 204) return;
    if (r.statusCode == 401) throw const ErreurCompte(CodeErreurCompte.nonConnecte);
    throw const ErreurCompte(CodeErreurCompte.serveur);
  }

  @override
  Future<void> renvoyerVerification({required String langue}) => _proteger(() async {
        final u = _auth.currentUser;
        if (u == null) throw const ErreurCompte(CodeErreurCompte.nonConnecte);
        await _auth.setLanguageCode(langue);
        await u.sendEmailVerification();
      });

  @override
  Future<void> actualiser() => _proteger(() async {
        final u = _auth.currentUser;
        if (u == null) return;
        await u.reload();
        await u.getIdToken(true); // le jeton porte l'état de vérification : on le renouvelle pour que le serveur le voie aussi
      });

  @override
  Future<bool> verifierServeur() async {
    final base = _serveur;
    if (base == null) return false;
    try {
      final jeton = await _auth.currentUser?.getIdToken();
      if (jeton == null) return false;
      final r = await _client
          .get(Uri.parse('${base.toString().replaceAll(RegExp(r'/+$'), '')}/v1/moi'), headers: <String, String>{'authorization': 'Bearer $jeton'})
          .timeout(const Duration(seconds: 15));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> jeton() async {
    try {
      return await _auth.currentUser?.getIdToken();
    } catch (_) {
      return null;
    }
  }
}
