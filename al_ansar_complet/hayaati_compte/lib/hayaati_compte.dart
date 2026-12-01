/// Comptes Hayaati Islam : visiteur par défaut, compte facultatif. L'identité est gérée par Firebase Auth ; voir serveur_comptes/ pour le
/// serveur de données (Cloudflare) qui vérifie le jeton d'identité.
library;

export 'src/core/config_firebase.dart' show ConfigFirebase;
export 'src/core/gestionnaire_compte.dart' show EtatCompte, GestionnaireCompte;
export 'src/core/modeles.dart' show Compte;
export 'src/core/service_comptes.dart' show CodeErreurCompte, ErreurCompte, ServiceComptes, ServiceComptesIndisponible;
export 'src/core/textes_compte.dart' show TextesCompte;
export 'src/core/validation.dart' show ErreurValidation, normaliserEmail, validerEmail, validerMotDePasse, validerNom;
export 'src/gui/ecran_compte.dart' show EcranCompte;
export 'src/gui/ecran_connexion.dart' show EcranConnexion;
export 'src/gui/ecran_inscription.dart' show EcranInscription;
export 'src/gui/ecran_mot_de_passe_oublie.dart' show EcranMotDePasseOublie;
export 'src/services/service_comptes_firebase.dart' show ServiceComptesFirebase;
