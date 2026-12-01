/// Ce que l'application sait de la personne connectée : un identifiant, son e-mail, le nom qu'elle a choisi, si son adresse e-mail a
/// été vérifiée et comment elle se connecte (mot de passe, Google, ou les deux). Jamais de mot de passe.
class Compte {
  const Compte({
    required this.id,
    required this.email,
    required this.nom,
    this.emailVerifie = false,
    this.aMotDePasse = true,
    this.aGoogle = false,
  });

  final String id;
  final String email;
  final String nom;
  final bool emailVerifie;

  /// Vrai si le compte a un mot de passe (inscription par e-mail). Faux pour un compte créé seulement avec Google.
  final bool aMotDePasse;
  final bool aGoogle;

  @override
  bool operator ==(Object other) =>
      other is Compte &&
      other.id == id &&
      other.email == email &&
      other.nom == nom &&
      other.emailVerifie == emailVerifie &&
      other.aMotDePasse == aMotDePasse &&
      other.aGoogle == aGoogle;

  @override
  int get hashCode => Object.hash(id, email, nom, emailVerifie, aMotDePasse, aGoogle);
}
