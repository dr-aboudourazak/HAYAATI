/// Règles de validation des comptes : les mêmes que celles du serveur (serveur_comptes/src/index.js). Le client les applique pour
/// répondre tout de suite ; le serveur les applique toujours, car on ne fait jamais confiance au client.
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

/// Le code reçu par e-mail : exactement six chiffres (les espaces autour sont ignorés).
bool codeReinitialisationValide(String code) => RegExp(r'^\d{6}$').hasMatch(code.trim());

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
