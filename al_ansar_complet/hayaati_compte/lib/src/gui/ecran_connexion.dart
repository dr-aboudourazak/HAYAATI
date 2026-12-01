import 'package:flutter/material.dart';

import '../core/gestionnaire_compte.dart';
import '../core/service_comptes.dart';
import '../core/textes_compte.dart';
import '../core/validation.dart';
import 'champs.dart';
import 'ecran_inscription.dart';
import 'ecran_mot_de_passe_oublie.dart';

/// Écran de connexion. Se ferme tout seul avec `true` quand la connexion réussit ; « Continuer sans compte » le ferme avec `false`.
class EcranConnexion extends StatefulWidget {
  const EcranConnexion({super.key, required this.gestionnaire, required this.textes});

  final GestionnaireCompte gestionnaire;
  final TextesCompte textes;

  @override
  State<EcranConnexion> createState() => _EtatEcranConnexion();
}

class _EtatEcranConnexion extends State<EcranConnexion> {
  final GlobalKey<FormState> _formulaire = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _motDePasse = TextEditingController();
  String? _erreur;

  @override
  void dispose() {
    _email.dispose();
    _motDePasse.dispose();
    super.dispose();
  }

  Future<void> _soumettre() async {
    if (widget.gestionnaire.occupe || !(_formulaire.currentState?.validate() ?? false)) return;
    setState(() => _erreur = null);
    try {
      await widget.gestionnaire.connecter(email: _email.text, motDePasse: _motDePasse.text);
      if (mounted) Navigator.of(context).pop(true);
    } on ErreurCompte catch (e) {
      if (mounted) setState(() => _erreur = widget.textes(cleErreurCompte(e.code)));
    }
  }

  Future<void> _google() async {
    if (widget.gestionnaire.occupe) return;
    setState(() => _erreur = null);
    try {
      final connecte = await widget.gestionnaire.connecterAvecGoogle();
      if (connecte && mounted) Navigator.of(context).pop(true);
    } on ErreurCompte catch (e) {
      if (mounted) setState(() => _erreur = widget.textes(cleErreurCompte(e.code)));
    }
  }

  void _versInscription() {
    Navigator.of(context).pushReplacement<bool, bool>(
      MaterialPageRoute<bool>(builder: (_) => EcranInscription(gestionnaire: widget.gestionnaire, textes: widget.textes)),
      result: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.textes;
    return Directionality(
      textDirection: t.rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(t('compte_titre_connexion'))),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: widget.gestionnaire,
            builder: (context, _) => SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: AutofillGroup(
                child: Form(
                  key: _formulaire,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (!widget.gestionnaire.serviceDisponible) MessageErreur(t('compte_err_indisponible')),
                      if (_erreur != null) MessageErreur(_erreur!),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        enableSuggestions: false,
                        autofillHints: const <String>[AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(labelText: t('compte_email'), border: const OutlineInputBorder()),
                        validator: (v) => validerEmail(v ?? '') == null ? null : t('compte_err_email'),
                      ),
                      const SizedBox(height: 14),
                      ChampMotDePasse(
                        controleur: _motDePasse,
                        textes: t,
                        libelle: t('compte_mot_de_passe'),
                        validateur: (v) => (v == null || v.isEmpty) ? t('compte_err_obligatoire') : null,
                        surValidation: _soumettre,
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                          onPressed: widget.gestionnaire.occupe
                              ? null
                              : () => Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
                                    builder: (_) => EcranMotDePasseOublie(gestionnaire: widget.gestionnaire, textes: widget.textes, emailInitial: _email.text),
                                  )),
                          child: Text(t('compte_mot_de_passe_oublie')),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: widget.gestionnaire.occupe ? null : _soumettre,
                        child: widget.gestionnaire.occupe
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : Text(t('compte_se_connecter')),
                      ),
                      if (widget.gestionnaire.googleDisponible) SectionGoogle(textes: t, occupe: widget.gestionnaire.occupe, surAppui: _google),
                      const SizedBox(height: 8),
                      TextButton(onPressed: widget.gestionnaire.occupe ? null : _versInscription, child: Text(t('compte_pas_de_compte'))),
                      TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(t('compte_continuer_visiteur'))),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
