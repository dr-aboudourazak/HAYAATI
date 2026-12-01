/// Règles de validation des comptes, appliquées par l'application pour répondre tout de suite. Firebase Auth impose de son côté un minimum
/// de 6 caractères pour le mot de passe : les 10 caractères et les autres règles ci-dessous sont donc des règles de l'application.
library;

enum ErreurValidation { emailInvalide, nomInvalide, motDePasseFaible }

const Set<String> _motsDePasseCourants = <String>{
  '1234567890',
  'password12',
  'password123',
  'motdepasse',
  'motdepasse1',
  'azertyuiop',
  'qwertyuiop',
  '0123456789',
  '1234567891',
  'azerty1234',
  'iloveyou12',
  'bismillah1',
  'bismillah12',
};

/// L'adresse e-mail sans espaces autour et en minuscules : c'est sous cette forme que le serveur la compare.
String normaliserEmail(String email) => email.trim().toLowerCase();

ErreurValidation? validerEmail(String email) {
  final e = normaliserEmail(email);
  if (e.length > 254 || !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(e)) return ErreurValidation.emailInvalide;
  return null;
}

ErreurValidation? validerNom(String nom) {
  final n = nom.trim();
  return n.length < 2 || n.length > 60 ? ErreurValidation.nomInvalide : null;
}

/// 10 à 128 caractères, au moins 4 caractères différents, pas un mot de passe courant, ni l'adresse e-mail, ni la partie avant le @.
ErreurValidation? validerMotDePasse(String motDePasse, {String? email}) {
  if (motDePasse.length < 10 || motDePasse.length > 128) return ErreurValidation.motDePasseFaible;
  if (motDePasse.runes.toSet().length < 4) return ErreurValidation.motDePasseFaible;
  final bas = motDePasse.toLowerCase();
  if (_motsDePasseCourants.contains(bas)) return ErreurValidation.motDePasseFaible;
  if (email != null && email.isNotEmpty) {
    final e = email.toLowerCase();
    final local = e.split('@').first;
    if (bas == e || (local.length >= 4 && bas.contains(local))) return ErreurValidation.motDePasseFaible;
  }
  return null;
}
