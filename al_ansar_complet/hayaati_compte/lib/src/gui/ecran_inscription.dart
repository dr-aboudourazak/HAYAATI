import 'package:flutter/material.dart';

import '../core/gestionnaire_compte.dart';
import '../core/service_comptes.dart';
import '../core/textes_compte.dart';
import '../core/validation.dart';
import 'champs.dart';
import 'ecran_connexion.dart';

/// Écran de création de compte. Se ferme avec `true` quand le compte est créé (la personne est alors connectée), `false` sinon.
class EcranInscription extends StatefulWidget {
  const EcranInscription({super.key, required this.gestionnaire, required this.textes});

  final GestionnaireCompte gestionnaire;
  final TextesCompte textes;

  @override
  State<EcranInscription> createState() => _EtatEcranInscription();
}

class _EtatEcranInscription extends State<EcranInscription> {
  final GlobalKey<FormState> _formulaire = GlobalKey<FormState>();
  final TextEditingController _nom = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _motDePasse = TextEditingController();
  final TextEditingController _confirmation = TextEditingController();
  String? _erreur;

  @override
  void dispose() {
    _nom.dispose();
    _email.dispose();
    _motDePasse.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _soumettre() async {
    if (widget.gestionnaire.occupe || !(_formulaire.currentState?.validate() ?? false)) return;
    setState(() => _erreur = null);
    try {
      await widget.gestionnaire.inscrire(email: _email.text, motDePasse: _motDePasse.text, nom: _nom.text, langue: widget.textes.langue);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.textes('compte_verif_envoyee'))));
      Navigator.of(context).pop(true);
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

  void _versConnexion() {
    Navigator.of(context).pushReplacement<bool, bool>(
      MaterialPageRoute<bool>(builder: (_) => EcranConnexion(gestionnaire: widget.gestionnaire, textes: widget.textes)),
      result: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.textes;
    return Directionality(
      textDirection: t.rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(t('compte_titre_inscription'))),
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
                        controller: _nom,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: const <String>[AutofillHints.name],
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(labelText: t('compte_nom'), border: const OutlineInputBorder()),
                        validator: (v) => validerNom(v ?? '') == null ? null : t('compte_err_nom'),
                      ),
                      const SizedBox(height: 14),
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
                        nouveau: true,
                        actionClavier: TextInputAction.next,
                        validateur: (v) => validerMotDePasse(v ?? '', email: _email.text) == null ? null : t('compte_err_mdp_faible'),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 14),
                        child: Text(t('compte_mdp_aide'), style: Theme.of(context).textTheme.bodySmall),
                      ),
                      ChampMotDePasse(
                        controleur: _confirmation,
                        textes: t,
                        libelle: t('compte_confirmer'),
                        nouveau: true,
                        validateur: (v) => v == _motDePasse.text ? null : t('compte_err_mdp_differents'),
                        surValidation: _soumettre,
                      ),
                      const SizedBox(height: 16),
                      Text(t('compte_vie_privee'), style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: widget.gestionnaire.occupe ? null : _soumettre,
                        child: widget.gestionnaire.occupe
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : Text(t('compte_creer')),
                      ),
                      if (widget.gestionnaire.googleDisponible) SectionGoogle(textes: t, occupe: widget.gestionnaire.occupe, surAppui: _google),
                      const SizedBox(height: 8),
                      TextButton(onPressed: widget.gestionnaire.occupe ? null : _versConnexion, child: Text(t('compte_deja_un_compte'))),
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
