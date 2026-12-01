/// Les quatre valeurs de l'application Firebase (Console Firebase > Paramètres du projet > Vos applications). Ce sont des identifiants
/// publics, pas des secrets : ils sont dans toute application Firebase publiée. Ce qui protège les comptes, ce sont les règles du projet
/// (fournisseurs activés, domaines autorisés), pas le secret de ces valeurs.
class ConfigFirebase {
  const ConfigFirebase({
    required this.apiKey,
    required this.appId,
    required this.projectId,
    required this.messagingSenderId,
    this.googleServerClientId = '',
  });

  final String apiKey;
  final String appId;
  final String projectId;
  final String messagingSenderId;

  /// Identifiant du client OAuth « Application Web » du projet (Console Google Cloud > Identifiants, créé automatiquement par Firebase). Sans lui,
  /// le bouton Google n'est pas proposé. Public lui aussi.
  final String googleServerClientId;

  /// Vrai quand les quatre valeurs sont renseignées.
  bool get complete => apiKey.isNotEmpty && appId.isNotEmpty && projectId.isNotEmpty && messagingSenderId.isNotEmpty;
}
