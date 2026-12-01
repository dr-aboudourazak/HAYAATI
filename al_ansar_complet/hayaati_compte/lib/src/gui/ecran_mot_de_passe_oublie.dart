import 'package:flutter/material.dart';

import '../core/gestionnaire_compte.dart';
import '../core/service_comptes.dart';
import '../core/textes_compte.dart';
import '../core/validation.dart';
import 'champs.dart';

/// Mot de passe oublié : l'adresse e-mail, puis Firebase envoie un lien pour choisir un nouveau mot de passe. L'écran répond pareil que
/// l'adresse ait un compte ou non (« si un compte existe, un e-mail vient d'être envoyé ») : personne ne peut s'en servir pour deviner
/// quelles adresses sont inscrites. Se ferme avec `true` après l'envoi.
class EcranMotDePasseOublie extends StatefulWidget {
  const EcranMotDePasseOublie({super.key, required this.gestionnaire, required this.textes, this.emailInitial = ''});

  final GestionnaireCompte gestionnaire;
  final TextesCompte textes;
  final String emailInitial;

  @override
  State<EcranMotDePasseOublie> createState() => _EtatEcranMotDePasseOublie();
}

class _EtatEcranMotDePasseOublie extends State<EcranMotDePasseOublie> {
  final GlobalKey<FormState> _formulaire = GlobalKey<FormState>();
  late final TextEditingController _email = TextEditingController(text: widget.emailInitial);
  String? _erreur;
  bool _envoi = false;
  bool _envoye = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
    if (_envoi || !(_formulaire.currentState?.validate() ?? false)) return;
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await widget.gestionnaire.demanderReinitialisation(email: _email.text, langue: widget.textes.langue);
      if (mounted) {
        setState(() {
          _envoi = false;
          _envoye = true;
        });
      }
    } on ErreurCompte catch (e) {
      if (mounted) {
        setState(() {
          _envoi = false;
          _erreur = widget.textes(cleErreurCompte(e.code));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.textes;
    return Directionality(
      textDirection: t.rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(t('compte_titre_oubli'))),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: _envoye
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const Icon(Icons.mark_email_read_outlined, size: 56),
                      const SizedBox(height: 16),
                      Text(t('compte_oubli_envoye')),
                      const SizedBox(height: 20),
                      FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(t('compte_retour_connexion'))),
                    ],
                  )
                : Form(
                    key: _formulaire,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (!widget.gestionnaire.serviceDisponible) MessageErreur(t('compte_err_indisponible')),
                        if (_erreur != null) MessageErreur(_erreur!),
                        Text(t('compte_oubli_aide')),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          enableSuggestions: false,
                          autofillHints: const <String>[AutofillHints.email],
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _envoyer(),
                          decoration: InputDecoration(labelText: t('compte_email'), border: const OutlineInputBorder()),
                          validator: (v) => validerEmail(v ?? '') == null ? null : t('compte_err_email'),
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _envoi ? null : _envoyer,
                          child: _envoi ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(t('compte_envoyer_lien')),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
