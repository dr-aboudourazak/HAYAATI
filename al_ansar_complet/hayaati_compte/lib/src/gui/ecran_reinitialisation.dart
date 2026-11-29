import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/gestionnaire_compte.dart';
import '../core/service_comptes.dart';
import '../core/textes_compte.dart';
import '../core/validation.dart';
import 'champs.dart';

/// Deuxième étape du mot de passe oublié : le code à 6 chiffres reçu par e-mail et le nouveau mot de passe. Se ferme avec `true`
/// quand le mot de passe est changé. Un nouveau code ne peut être demandé qu'après une minute.
class EcranReinitialisation extends StatefulWidget {
  const EcranReinitialisation({super.key, required this.gestionnaire, required this.textes, required this.email});

  final GestionnaireCompte gestionnaire;
  final TextesCompte textes;
  final String email;

  @override
  State<EcranReinitialisation> createState() => _EtatEcranReinitialisation();
}

class _EtatEcranReinitialisation extends State<EcranReinitialisation> {
  static const int _attenteSecondes = 60;

  final GlobalKey<FormState> _formulaire = GlobalKey<FormState>();
  final TextEditingController _code = TextEditingController();
  final TextEditingController _nouveau = TextEditingController();
  final TextEditingController _confirmation = TextEditingController();
  Timer? _minuteur;
  int _reste = _attenteSecondes;
  String? _erreur;
  String? _info;
  bool _envoi = false;

  @override
  void initState() {
    super.initState();
    _lancerMinuteur();
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    _code.dispose();
    _nouveau.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _demarrerAttente() {
    setState(() => _reste = _attenteSecondes);
    _lancerMinuteur();
  }

  void _lancerMinuteur() {
    _minuteur?.cancel();
    _reste = _attenteSecondes;
    _minuteur = Timer.periodic(const Duration(seconds: 1), (m) {
      if (!mounted) return;
      setState(() => _reste = _reste > 0 ? _reste - 1 : 0);
      if (_reste == 0) m.cancel();
    });
  }

  Future<void> _renvoyer() async {
    if (_reste > 0 || _envoi) return;
    setState(() {
      _erreur = null;
      _info = null;
    });
    try {
      await widget.gestionnaire.demanderReinitialisation(email: widget.email, langue: widget.textes.langue);
      if (!mounted) return;
      setState(() => _info = widget.textes('compte_code_envoye'));
      _demarrerAttente();
    } on ErreurCompte catch (e) {
      if (mounted) setState(() => _erreur = widget.textes(cleErreurCompte(e.code)));
    }
  }

  Future<void> _valider() async {
    if (_envoi || !(_formulaire.currentState?.validate() ?? false)) return;
    setState(() {
      _envoi = true;
      _erreur = null;
      _info = null;
    });
    try {
      await widget.gestionnaire.reinitialiserMotDePasse(email: widget.email, code: _code.text, nouveau: _nouveau.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.textes('compte_reinit_ok'))));
      Navigator.of(context).pop(true);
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
        appBar: AppBar(title: Text(t('compte_titre_reinit'))),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formulaire,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (_erreur != null) MessageErreur(_erreur!),
                  Text(_info ?? t('compte_code_envoye'), style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 4),
                  Text(widget.email, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _code,
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                    autofillHints: const <String>[AutofillHints.oneTimeCode],
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(labelText: t('compte_code'), border: const OutlineInputBorder()),
                    validator: (v) => codeReinitialisationValide(v ?? '') ? null : t('compte_err_code'),
                  ),
                  const SizedBox(height: 14),
                  ChampMotDePasse(
                    controleur: _nouveau,
                    textes: t,
                    libelle: t('compte_nouveau'),
                    nouveau: true,
                    actionClavier: TextInputAction.next,
                    validateur: (v) => validerMotDePasse(v ?? '', email: widget.email) == null ? null : t('compte_err_mdp_faible'),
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
                    validateur: (v) => v == _nouveau.text ? null : t('compte_err_mdp_differents'),
                    surValidation: _valider,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _envoi ? null : _valider,
                    child: _envoi ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(t('compte_reinit_valider')),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _reste > 0 || _envoi ? null : _renvoyer,
                    child: Text(_reste > 0 ? '${t('compte_renvoyer_code')} (${_reste}s)' : t('compte_renvoyer_code')),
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
