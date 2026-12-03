import 'package:flutter/material.dart';

import '../core/gestionnaire_compte.dart';
import '../core/service_comptes.dart';
import '../core/textes_compte.dart';
import 'champs.dart';

/// Le compte de la personne connectée : changer le mot de passe, se déconnecter, supprimer le compte. Se ferme tout seul quand la
/// personne repasse en visiteur.
class EcranCompte extends StatefulWidget {
  const EcranCompte({super.key, required this.gestionnaire, required this.textes, this.sections = const <Widget>[]});

  final GestionnaireCompte gestionnaire;
  final TextesCompte textes;

  /// Sections que l'hôte ajoute sous la fiche du compte (le profil local, par exemple).
  final List<Widget> sections;

  @override
  State<EcranCompte> createState() => _EtatEcranCompte();
}

class _EtatEcranCompte extends State<EcranCompte> {
  void _message(String texte) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));

  Future<void> _renvoyerVerification() async {
    final t = widget.textes;
    try {
      await widget.gestionnaire.renvoyerVerification(langue: t.langue);
      if (mounted) _message(t('compte_verif_envoyee'));
    } on ErreurCompte catch (e) {
      if (mounted) _message(t(cleErreurCompte(e.code)));
    }
  }

  Future<void> _actualiser() async {
    final t = widget.textes;
    try {
      await widget.gestionnaire.actualiser();
      if (!mounted) return;
      _message(widget.gestionnaire.compte?.emailVerifie ?? false ? t('compte_verif_ok') : t('compte_verif_pas_encore'));
    } on ErreurCompte catch (e) {
      if (mounted) _message(t(cleErreurCompte(e.code)));
    }
  }

  Future<void> _deconnecter() async {
    final t = widget.textes;
    final oui = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: t.rtl ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          content: Text(t('compte_deconnecter_confirmer')),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(t('compte_annuler'))),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(t('compte_deconnecter'))),
          ],
        ),
      ),
    );
    if (oui != true) return;
    await widget.gestionnaire.deconnecter();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _changerMotDePasse() async {
    final t = widget.textes;
    final ancien = TextEditingController();
    final nouveau = TextEditingController();
    final formulaire = GlobalKey<FormState>();
    String? erreur;
    var occupe = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: t.rtl ? TextDirection.rtl : TextDirection.ltr,
        child: StatefulBuilder(
          builder: (ctx, majDialogue) => AlertDialog(
            title: Text(t('compte_changer_mdp')),
            content: SingleChildScrollView(
              child: Form(
                key: formulaire,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (erreur != null) MessageErreur(erreur!),
                    ChampMotDePasse(
                      controleur: ancien,
                      textes: t,
                      libelle: t('compte_ancien'),
                      actionClavier: TextInputAction.next,
                      validateur: (v) => (v == null || v.isEmpty) ? t('compte_err_obligatoire') : null,
                    ),
                    const SizedBox(height: 12),
                    ChampMotDePasse(controleur: nouveau, textes: t, libelle: t('compte_nouveau'), nouveau: true),
                    Padding(padding: const EdgeInsets.only(top: 6), child: Text(t('compte_mdp_aide'), style: Theme.of(ctx).textTheme.bodySmall)),
                  ],
                ),
              ),
            ),
            actions: <Widget>[
              TextButton(onPressed: occupe ? null : () => Navigator.of(ctx).pop(false), child: Text(t('compte_annuler'))),
              FilledButton(
                onPressed: occupe
                    ? null
                    : () async {
                        if (!(formulaire.currentState?.validate() ?? false)) return;
                        majDialogue(() {
                          occupe = true;
                          erreur = null;
                        });
                        try {
                          await widget.gestionnaire.changerMotDePasse(ancien: ancien.text, nouveau: nouveau.text);
                          if (ctx.mounted) Navigator.of(ctx).pop(true);
                        } on ErreurCompte catch (e) {
                          majDialogue(() {
                            occupe = false;
                            erreur = t(cleErreurCompte(e.code));
                          });
                        }
                      },
                child: Text(t('compte_valider')),
              ),
            ],
          ),
        ),
      ),
    );
    ancien.dispose();
    nouveau.dispose();
    if (ok == true && mounted) _message(t('compte_mdp_change'));
  }

  Future<void> _supprimer() async {
    final t = widget.textes;
    final avecMotDePasse = widget.gestionnaire.compte?.aMotDePasse ?? true;
    final mdp = TextEditingController();
    final formulaire = GlobalKey<FormState>();
    String? erreur;
    var occupe = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: t.rtl ? TextDirection.rtl : TextDirection.ltr,
        child: StatefulBuilder(
          builder: (ctx, majDialogue) => AlertDialog(
            title: Text(t('compte_supprimer')),
            content: SingleChildScrollView(
              child: Form(
                key: formulaire,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(t('compte_supprimer_avertissement')),
                    const SizedBox(height: 12),
                    Text(avecMotDePasse ? t('compte_supprimer_confirmer') : t('compte_supprimer_google')),
                    const SizedBox(height: 12),
                    if (erreur != null) MessageErreur(erreur!),
                    if (avecMotDePasse)
                      ChampMotDePasse(
                        controleur: mdp,
                        textes: t,
                        libelle: t('compte_mot_de_passe'),
                        validateur: (v) => (v == null || v.isEmpty) ? t('compte_err_obligatoire') : null,
                      ),
                  ],
                ),
              ),
            ),
            actions: <Widget>[
              TextButton(onPressed: occupe ? null : () => Navigator.of(ctx).pop(false), child: Text(t('compte_annuler'))),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error, foregroundColor: Theme.of(ctx).colorScheme.onError),
                onPressed: occupe
                    ? null
                    : () async {
                        if (!(formulaire.currentState?.validate() ?? false)) return;
                        majDialogue(() {
                          occupe = true;
                          erreur = null;
                        });
                        try {
                          await widget.gestionnaire.supprimerCompte(motDePasse: avecMotDePasse ? mdp.text : null);
                          // Si la personne a fermé la fenêtre de Google sans confirmer, rien n'a été supprimé : on ne l'annonce pas.
                          final supprime = widget.gestionnaire.compte == null;
                          if (!ctx.mounted) return;
                          if (supprime) {
                            Navigator.of(ctx).pop(true);
                          } else {
                            majDialogue(() => occupe = false);
                          }
                        } on ErreurCompte catch (e) {
                          majDialogue(() {
                            occupe = false;
                            erreur = t(cleErreurCompte(e.code));
                          });
                        }
                      },
                child: Text(t('compte_supprimer')),
              ),
            ],
          ),
        ),
      ),
    );
    mdp.dispose();
    if (ok == true && mounted) {
      _message(t('compte_compte_supprime'));
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.textes;
    return Directionality(
      textDirection: t.rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(t('compte_titre_compte'))),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: widget.gestionnaire,
            builder: (context, _) {
              final compte = widget.gestionnaire.compte;
              if (compte == null) {
                // La session n'existe plus (le serveur ne la reconnaît plus) : rien à gérer ici.
                return Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      MessageErreur(t('compte_err_non_connecte')),
                      FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(t('compte_fermer'))),
                    ],
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.all(20),
                children: <Widget>[
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.account_circle, size: 40),
                      title: Text(compte.nom, style: Theme.of(context).textTheme.titleMedium),
                      subtitle: Text('${t('compte_connecte_en')}\n${compte.email}'),
                      isThreeLine: true,
                    ),
                  ),
                  if (!compte.emailVerifie) ...<Widget>[
                    const SizedBox(height: 12),
                    Card(
                      color: Theme.of(context).colorScheme.secondaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(t('compte_verif_titre'), style: Theme.of(context).textTheme.titleSmall),
                            const SizedBox(height: 6),
                            Text(t('compte_verif_aide')),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: <Widget>[
                                TextButton(onPressed: _renvoyerVerification, child: Text(t('compte_verif_renvoyer'))),
                                FilledButton.tonal(onPressed: _actualiser, child: Text(t('compte_verif_fait'))),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  for (final s in widget.sections) ...<Widget>[const SizedBox(height: 12), s],
                  const SizedBox(height: 12),
                  if (compte.aMotDePasse) ...<Widget>[
                    OutlinedButton.icon(onPressed: _changerMotDePasse, icon: const Icon(Icons.password), label: Text(t('compte_changer_mdp'))),
                    const SizedBox(height: 8),
                  ],
                  OutlinedButton.icon(onPressed: _deconnecter, icon: const Icon(Icons.logout), label: Text(t('compte_deconnecter'))),
                  const SizedBox(height: 32),
                  TextButton.icon(
                    onPressed: _supprimer,
                    style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                    icon: const Icon(Icons.delete_outline),
                    label: Text(t('compte_supprimer')),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
