/// Ce que le serveur sait d'une personne : un identifiant, son e-mail et le nom qu'elle a choisi. Jamais de mot de passe.
class Compte {
  const Compte({required this.id, required this.email, required this.nom});

  factory Compte.depuisJson(Map<String, dynamic> j) => Compte(id: j['id'] as String, email: j['email'] as String, nom: j['nom'] as String);

  final String id;
  final String email;
  final String nom;

  Map<String, Object> toJson() => <String, Object>{'id': id, 'email': email, 'nom': nom};

  @override
  bool operator ==(Object other) => other is Compte && other.id == id && other.email == email && other.nom == nom;

  @override
  int get hashCode => Object.hash(id, email, nom);
}

/// Le jeton d'une session et son échéance.
class Session {
  const Session({required this.jeton, required this.expireLe});

  /// [expireLe] arrive du serveur en secondes Unix.
  factory Session.depuisJson(Map<String, dynamic> j) =>
      Session(jeton: j['jeton'] as String, expireLe: DateTime.fromMillisecondsSinceEpoch((j['expire_le'] as num).toInt() * 1000, isUtc: true));

  final String jeton;
  final DateTime expireLe;

  Map<String, Object> toJson() => <String, Object>{'jeton': jeton, 'expire_le': expireLe.millisecondsSinceEpoch ~/ 1000};
}

/// Une session et le compte auquel elle appartient : ce que le téléphone garde dans son stockage sécurisé.
class SessionCompte {
  const SessionCompte({required this.session, required this.compte});

  factory SessionCompte.depuisJson(Map<String, dynamic> j) => SessionCompte(
        session: Session.depuisJson(j['session'] as Map<String, dynamic>),
        compte: Compte.depuisJson(j['compte'] as Map<String, dynamic>),
      );

  final Session session;
  final Compte compte;

  Map<String, Object> toJson() => <String, Object>{'session': session.toJson(), 'compte': compte.toJson()};
}
