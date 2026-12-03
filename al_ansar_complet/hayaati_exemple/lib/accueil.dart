import 'package:al_ansar/al_ansar.dart' as ansar;
import 'package:flutter/material.dart';
import 'package:hayaati_compte/hayaati_compte.dart' as compte;

/// L'accueil de HAYAATI, en deux états. Visiteur : un mot de bienvenue et l'invitation à se connecter, jamais imposée. Connecté : le
/// salut par le nom et l'entrée vers le compte. Dans les deux cas : la prochaine prière avec son compte à rebours, les prochaines
/// grandes dates et les raccourcis vers les modules.
///
/// Rien de privé ici : ni fortune, ni statut de Zakat, ni taux de suivi de Mouhasabah. Ces informations iront dans l'espace privé de
/// la personne connectée, derrière un écran à part.
class AccueilHayaati extends StatefulWidget {
  const AccueilHayaati({
    super.key,
    required this.t,
    required this.gestionnaire,
    required this.lieu,
    required this.reglages,
    required this.surConnexion,
    required this.surCompte,
    required this.surPriere,
    required this.raccourcis,
    this.publications,
    this.surEspacePrive,
    this.libelleEspacePrive,
  });

  final ansar.Textes t;
  final compte.GestionnaireCompte gestionnaire;

  /// Le lieu des horaires. Sans position enregistrée, c'est le lieu par défaut de l'hôte : son nom est affiché pour que ce soit clair.
  final ansar.LieuPriere lieu;
  final ansar.ReglagesPriere reglages;
  final VoidCallback surConnexion;
  final VoidCallback surCompte;
  final VoidCallback surPriere;

  /// Les entrées vers les modules (une tuile chacune), fournies par l'hôte.
  final List<Widget> raccourcis;

  /// Les publications d'Al Ansâr tirées au hasard, sous les grandes dates (null : rien à montrer).
  final Widget? publications;

  /// Pour la personne connectée : le bouton qui ouvre le verrou de l'espace privé (absent si null).
  final VoidCallback? surEspacePrive;
  final String? libelleEspacePrive;

  @override
  State<AccueilHayaati> createState() => _EtatAccueilHayaati();
}

class _EtatAccueilHayaati extends State<AccueilHayaati> {
  late final ansar.ControleurPriere _priere;

  @override
  void initState() {
    super.initState();
    _priere = ansar.ControleurPriere(ansar.PriereHote(lieu: widget.lieu, reglages: widget.reglages))..demarrer();
  }

  @override
  void didUpdateWidget(AccueilHayaati ancien) {
    super.didUpdateWidget(ancien);
    _priere.mettreAJour(ansar.PriereHote(lieu: widget.lieu, reglages: widget.reglages));
  }

  @override
  void dispose() {
    _priere.arreter();
    _priere.dispose();
    super.dispose();
  }

  static String _deuxChiffres(int n) => n.toString().padLeft(2, '0');

  static String _decompte(Duration d) {
    final s = d.isNegative ? 0 : d.inSeconds;
    return '${_deuxChiffres(s ~/ 3600)}:${_deuxChiffres((s % 3600) ~/ 60)}:${_deuxChiffres(s % 60)}';
  }

  Widget _bienvenue(BuildContext context) {
    final t = widget.t;
    final theme = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: widget.gestionnaire,
      builder: (context, _) {
        switch (widget.gestionnaire.etat) {
          case compte.EtatCompte.initialisation:
            return const SizedBox.shrink();
          case compte.EtatCompte.visiteur:
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(t('accueil_bienvenue'), style: theme.headlineSmall),
                    const SizedBox(height: 6),
                    Text(t('accueil_visiteur_info'), style: theme.bodyMedium),
                    const SizedBox(height: 12),
                    FilledButton.icon(onPressed: widget.surConnexion, icon: const Icon(Icons.account_circle_outlined), label: Text(t('accueil_se_connecter'))),
                  ],
                ),
              ),
            );
          case compte.EtatCompte.connecte:
            final nom = widget.gestionnaire.compte?.nom ?? '';
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(t('accueil_bonjour_nom').replaceAll('{nom}', nom), style: theme.headlineSmall),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        OutlinedButton.icon(onPressed: widget.surCompte, icon: const Icon(Icons.account_circle), label: Text(t('accueil_mon_espace'))),
                        if (widget.surEspacePrive != null)
                          FilledButton.tonalIcon(onPressed: widget.surEspacePrive, icon: const Icon(Icons.lock_outline), label: Text(widget.libelleEspacePrive ?? '')),
                      ],
                    ),
                  ],
                ),
              ),
            );
        }
      },
    );
  }

  Widget _prochainePriere(BuildContext context) {
    final t = widget.t;
    final theme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: ListenableBuilder(
          listenable: _priere,
          builder: (context, _) {
            final prochaine = _priere.situation?.prochaine;
            if (prochaine == null) return Text(t('accueil_pas_de_priere'));
            final heure = '${_deuxChiffres(prochaine.instant.hour)}:${_deuxChiffres(prochaine.instant.minute)}';
            final ville = widget.lieu.nom;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(t('accueil_prochaine_priere'), style: theme.labelLarge),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(t('priere_${prochaine.cle}'), style: theme.headlineSmall),
                    Text(heure, style: theme.headlineSmall),
                  ],
                ),
                Text(_decompte(prochaine.restant), style: theme.titleLarge?.copyWith(fontFeatures: const <FontFeature>[FontFeature.tabularFigures()])),
                if (ville.isNotEmpty) Text(t('accueil_pour_ville').replaceAll('{ville}', ville), style: theme.bodySmall),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(onPressed: widget.surPriere, child: Text(t('accueil_ouvrir_priere'))),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _grandesDates(BuildContext context) {
    final t = widget.t;
    final dates = ansar.planifierNotificationsDates(
      maintenant: DateTime.now(),
      horizonJours: 400,
      maximum: 3,
      ajustementFiqh: widget.reglages.ajustementLunaireJours,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(t('accueil_grandes_dates'), style: Theme.of(context).textTheme.labelLarge),
            if (dates.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(t('accueil_aucune_date'))),
            for (final d in dates)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.event),
                title: Text(ansar.texteEvenement(d.cle, t.call)),
                subtitle: Text(
                  '${ansar.libelleDateGregorienne(d.dateEvenement, t.call)} · '
                  '${ansar.libelleDateHegirienne(ansar.hegirienDe(d.dateEvenement, ajustementFiqh: widget.reglages.ajustementLunaireJours), t.call)}',
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return Directionality(
      textDirection: t.rtl ? TextDirection.rtl : TextDirection.ltr,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          _bienvenue(context),
          _prochainePriere(context),
          _grandesDates(context),
          if (widget.publications != null) widget.publications!,
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
            child: Text(t('accueil_modules'), style: Theme.of(context).textTheme.titleMedium),
          ),
          ...widget.raccourcis,
        ],
      ),
    );
  }
}
