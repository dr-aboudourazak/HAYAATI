import 'package:flutter/material.dart';

import '../core/service_comptes.dart';
import '../core/textes_compte.dart';

/// La clé de texte qui décrit une erreur de compte.
String cleErreurCompte(CodeErreurCompte code) => switch (code) {
      CodeErreurCompte.emailInvalide => 'compte_err_email',
      CodeErreurCompte.nomInvalide => 'compte_err_nom',
      CodeErreurCompte.motDePasseFaible => 'compte_err_mdp_faible',
      CodeErreurCompte.emailDejaUtilise => 'compte_err_email_pris',
      CodeErreurCompte.identifiantsInvalides => 'compte_err_identifiants',
      CodeErreurCompte.nonConnecte => 'compte_err_non_connecte',
      CodeErreurCompte.tropDeTentatives => 'compte_err_trop_essais',
      CodeErreurCompte.compteDesactive => 'compte_err_desactive',
      CodeErreurCompte.reseau => 'compte_err_reseau',
      CodeErreurCompte.serveur => 'compte_err_serveur',
      CodeErreurCompte.serviceIndisponible => 'compte_err_indisponible',
    };

/// Un champ de mot de passe avec son bouton pour afficher ou masquer, et la saisie automatique des gestionnaires de mots de passe.
class ChampMotDePasse extends StatefulWidget {
  const ChampMotDePasse({
    super.key,
    required this.controleur,
    required this.textes,
    required this.libelle,
    this.validateur,
    this.nouveau = false,
    this.actionClavier = TextInputAction.done,
    this.surValidation,
  });

  final TextEditingController controleur;
  final TextesCompte textes;
  final String libelle;
  final String? Function(String?)? validateur;

  /// Vrai pour un mot de passe qu'on choisit (inscription, changement) : le gestionnaire de mots de passe propose d'en créer un.
  final bool nouveau;
  final TextInputAction actionClavier;
  final VoidCallback? surValidation;

  @override
  State<ChampMotDePasse> createState() => _EtatChampMotDePasse();
}

class _EtatChampMotDePasse extends State<ChampMotDePasse> {
  bool _masque = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controleur,
      obscureText: _masque,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: <String>[widget.nouveau ? AutofillHints.newPassword : AutofillHints.password],
      textInputAction: widget.actionClavier,
      onFieldSubmitted: (_) => widget.surValidation?.call(),
      validator: widget.validateur,
      decoration: InputDecoration(
        labelText: widget.libelle,
        border: const OutlineInputBorder(),
        suffixIcon: IconButton(
          tooltip: _masque ? widget.textes('compte_afficher') : widget.textes('compte_masquer'),
          icon: Icon(_masque ? Icons.visibility_outlined : Icons.visibility_off_outlined),
          onPressed: () => setState(() => _masque = !_masque),
        ),
      ),
    );
  }
}

/// Un message d'erreur de formulaire, lisible par les lecteurs d'écran.
class MessageErreur extends StatelessWidget {
  const MessageErreur(this.texte, {super.key});

  final String texte;

  @override
  Widget build(BuildContext context) {
    final couleur = Theme.of(context).colorScheme.error;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.error_outline, color: couleur, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(texte, style: TextStyle(color: couleur))),
          ],
        ),
      ),
    );
  }
}

/// « ou » puis le bouton « Continuer avec Google ». À utiliser seulement quand le service le propose ([GestionnaireCompte.googleDisponible]).
///
/// Avant la publication sur Google Play, ce bouton neutre devra être remplacé par le bouton officiel « Sign in with Google » : Google impose
/// ses propres visuels pour sa marque.
class SectionGoogle extends StatelessWidget {
  const SectionGoogle({super.key, required this.textes, required this.occupe, required this.surAppui});

  final TextesCompte textes;
  final bool occupe;
  final VoidCallback surAppui;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            const Expanded(child: Divider()),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(textes('compte_ou'))),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: occupe ? null : surAppui, icon: const Icon(Icons.login), label: Text(textes('compte_google'))),
      ],
    );
  }
}
