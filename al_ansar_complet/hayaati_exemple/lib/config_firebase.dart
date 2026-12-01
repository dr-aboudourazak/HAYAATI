import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:hayaati_compte/hayaati_compte.dart' as compte;

import 'config_comptes.dart';

/// Configuration de Firebase Auth (l'identité : comptes, mots de passe, mot de passe oublié, Google). Voir GUIDE_FIREBASE.md pour obtenir ces
/// valeurs. Ce sont des identifiants PUBLICS, pas des secrets : ils se trouvent dans toute application Firebase publiée. Ce qui protège les
/// comptes, ce sont les réglages du projet (fournisseurs, clé d'API restreinte, protection contre l'énumération d'e-mails).
///
/// Deux façons de les donner : les écrire ci-dessous (valeurs « ParDefaut »), ou lancer avec --dart-define=NOM=valeur. Tant qu'elles sont vides,
/// l'application fonctionne entièrement en visiteur et les écrans de connexion annoncent que le service n'est pas configuré.

// --- Android (valeurs de l'application Android du projet : fichier google-services.json, lu une fois)
const String firebaseAndroidApiKeyParDefaut = 'AIzaSyCtWND0UxAh7YrByGp4RtzZ8J-H6t-nJ88';
const String firebaseAndroidAppIdParDefaut = '1:475244939263:android:32ca068c936d11048049ca';

// --- Windows (valeurs d'une application Web du projet : Windows n'a pas de fichier google-services.json)
const String firebaseWindowsApiKeyParDefaut = '';
const String firebaseWindowsAppIdParDefaut = '';

// --- Communes aux deux
const String firebaseProjectIdParDefaut = 'hayaati-islam';
const String firebaseMessagingSenderIdParDefaut = '475244939263';

/// Identifiant de client OAuth « Application Web » (Console Firebase > Authentication > Méthode de connexion > Google > Configuration du SDK Web).
/// Sans lui, le bouton « Continuer avec Google » n'est pas proposé. Le bouton n'existe de toute façon que sur Android.
const String firebaseGoogleServerClientIdParDefaut = '475244939263-4qjtjmc5v7s69dpqu1clsbch2670u6vs.apps.googleusercontent.com';

const compte.ConfigFirebase _android = compte.ConfigFirebase(
  apiKey: String.fromEnvironment('FIREBASE_ANDROID_API_KEY', defaultValue: firebaseAndroidApiKeyParDefaut),
  appId: String.fromEnvironment('FIREBASE_ANDROID_APP_ID', defaultValue: firebaseAndroidAppIdParDefaut),
  projectId: String.fromEnvironment('FIREBASE_PROJECT_ID', defaultValue: firebaseProjectIdParDefaut),
  messagingSenderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID', defaultValue: firebaseMessagingSenderIdParDefaut),
  googleServerClientId: String.fromEnvironment('FIREBASE_GOOGLE_SERVER_CLIENT_ID', defaultValue: firebaseGoogleServerClientIdParDefaut),
);

const compte.ConfigFirebase _windows = compte.ConfigFirebase(
  apiKey: String.fromEnvironment('FIREBASE_WINDOWS_API_KEY', defaultValue: firebaseWindowsApiKeyParDefaut),
  appId: String.fromEnvironment('FIREBASE_WINDOWS_APP_ID', defaultValue: firebaseWindowsAppIdParDefaut),
  projectId: String.fromEnvironment('FIREBASE_PROJECT_ID', defaultValue: firebaseProjectIdParDefaut),
  messagingSenderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID', defaultValue: firebaseMessagingSenderIdParDefaut),
);

/// Le service d'identité à utiliser : Firebase s'il est configuré pour cette plateforme et démarre, sinon « indisponible » (visiteur seulement).
Future<compte.ServiceComptes> creerServiceComptes() async {
  final config = defaultTargetPlatform == TargetPlatform.android ? _android : _windows;
  final serveur = urlComptes.isEmpty ? null : Uri.tryParse(urlComptes);
  final service = await compte.ServiceComptesFirebase.initialiser(config: config, serveur: serveur);
  return service ?? const compte.ServiceComptesIndisponible();
}
