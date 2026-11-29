import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hayaati_ui/hayaati_ui.dart' show CharteHayaati;

import '../../../commun/core/i18n.dart';
import '../../../commun/gui/theme/theme_hayaati.dart';
import '../controleur/controleur_priere.dart';
import '../core/alarmes_priere.dart';
import '../core/format_date.dart';
import '../core/hote_priere.dart';
import '../core/pilote_cap.dart';
import '../core/situation_priere.dart';
import '../core/texte_evenement.dart';
import 'boussole_qibla.dart';
import 'rosace_priere.dart';

/// L'écran Prière : la date, la prochaine prière avec son compte à rebours, la boussole Qibla avec l'heure exacte en direct, les heures
/// des six temps du jour avec leur alarme, et les grandes dates du mois. Deux présentations au choix : [StyleEcranPriere.liste] et
/// [StyleEcranPriere.rosace].
///
/// Tout le calcul vient du [ControleurPriere] ; cet écran ne fait qu'afficher. Il ne coche aucune prière : l'état « faite » (coche verte,
/// lecture seule) vient de Mouhasabah, par l'hôte. Ce qu'on règle ici, ce sont les alarmes (une cloche par prière) et la présentation.
///
/// Le contrôleur appartient à l'hôte. L'écran lance son minuteur à l'ouverture et l'arrête à la fermeture.
class EcranPriere extends StatefulWidget {
  const EcranPriere({
    super.key,
    required this.controleur,
    required this.t,
    required this.alarmes,
    required this.surBasculerAlarme,
    this.cap,
    this.surAlignement,
    this.integre = false,
    this.positionParDefaut = false,
    this.style = StyleEcranPriere.rosace,
    this.surChangerStyle,
    this.surTesterAlarme,
    this.permissionAlarmesRefusee = false,
    this.surOuvrirReglages,
  });

  final ControleurPriere controleur;
  final Textes t;

  /// Les préférences d'alarme actuelles et la façon de les changer (l'hôte, ou le module, les enregistre).
  final ReglagesAlarmes alarmes;
  final void Function(String cle) surBasculerAlarme;

  /// Le flux des caps de la boussole, fourni par un [PiloteCap] ; sans lui, la boussole reste fixe.
  final Stream<LectureCap>? cap;

  /// Appelé une fois à chaque alignement avec la Qibla : la vibration.
  final void Function()? surAlignement;

  /// Vrai quand l'écran est affiché dans l'application hôte (barre de titre adaptée, comme les autres écrans).
  final bool integre;

  /// Vrai quand les horaires sont calculés pour un lieu par défaut faute de position : l'écran le dit.
  final bool positionParDefaut;

  final StyleEcranPriere style;
  final void Function(StyleEcranPriere style)? surChangerStyle;

  /// Programme l'alarme d'essai ; vrai si le système l'a acceptée. Sans lui, le bouton d'essai n'est pas affiché.
  final Future<bool> Function()? surTesterAlarme;

  /// Vrai quand le système a refusé les autorisations d'alarme : l'écran explique quoi faire.
  final bool permissionAlarmesRefusee;

  /// Ouvre la feuille de réglages de la personne (méthode de calcul, école de l'Asr, adhan). Sans lui, le bouton n'est pas affiché.
  final VoidCallback? surOuvrirReglages;

  @override
  State<EcranPriere> createState() => _EtatEcranPriere();
}

class _EtatEcranPriere extends State<EcranPriere> {
  /// Résultat du dernier essai d'alarme : null (pas d'essai), vrai (programmée) ou faux (refusée).
  bool? _essai;

  @override
  void initState() {
    super.initState();
    widget.controleur.demarrer();
  }

  @override
  void didUpdateWidget(EcranPriere ancien) {
    super.didUpdateWidget(ancien);
    if (ancien.controleur != widget.controleur) {
      ancien.controleur.arreter();
      widget.controleur.demarrer();
    }
  }

  @override
  void dispose() {
    widget.controleur.arreter();
    super.dispose();
  }

  Future<void> _tester() async {
    final essai = widget.surTesterAlarme;
    if (essai == null) return;
    final ok = await essai();
    if (mounted) setState(() => _essai = ok);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final c = widget.controleur;
    return Scaffold(
      appBar: barreHayaati(
        t('priere_titre'),
        integre: widget.integre,
        actions: <Widget>[
          if (widget.surOuvrirReglages != null)
            IconButton(icon: const Icon(Icons.tune), tooltip: t('priere_reglages_titre'), onPressed: widget.surOuvrirReglages),
        ],
      ),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final s = c.situation;
          if (s == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(t('priere_lieu_invalide'), textAlign: TextAlign.center),
              ),
            );
          }
          final lieu = c.hote.lieu;
          final rosace = widget.style == StyleEcranPriere.rosace;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              _EnteteDate(situation: s, ville: lieu.nom, t: t, positionParDefaut: widget.positionParDefaut),
              const SizedBox(height: 8),
              _ChoixStyle(t: t, style: widget.style, surChanger: widget.surChangerStyle),
              const SizedBox(height: 12),
              _CarteProchaine(situation: s, t: t),
              const SizedBox(height: 12),
              if (rosace)
                CarteHayaati(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: LayoutBuilder(
                      builder: (context, contraintes) => Center(
                        child: RosacePriere(
                          situation: s,
                          alarmes: widget.alarmes,
                          t: t,
                          surBasculerAlarme: widget.surBasculerAlarme,
                          latitude: lieu.latitude,
                          longitude: lieu.longitude,
                          cap: widget.cap,
                          surAlignement: widget.surAlignement,
                          taille: math.min(340.0, contraintes.maxWidth),
                        ),
                      ),
                    ),
                  ),
                )
              else ...<Widget>[
                _CarteHoraires(situation: s, t: t, alarmes: widget.alarmes, surBasculerAlarme: widget.surBasculerAlarme),
                const SizedBox(height: 12),
                CarteHayaati(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _TitreCarte(t('priere_qibla')),
                        const SizedBox(height: 12),
                        Center(
                          child: BoussoleQibla(
                            latitude: lieu.latitude,
                            longitude: lieu.longitude,
                            t: t,
                            cap: widget.cap,
                            surAlignement: widget.surAlignement,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _CarteAlarmes(
                t: t,
                refusee: widget.permissionAlarmesRefusee,
                essai: _essai,
                surTester: widget.surTesterAlarme == null ? null : _tester,
              ),
              const SizedBox(height: 12),
              _CarteEvenements(situation: s, t: t),
            ],
          );
        },
      ),
    );
  }
}

String _hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String _jjmm(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

class _TitreCarte extends StatelessWidget {
  const _TitreCarte(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) {
    final ch = CharteHayaati.of(context);
    return Text(texte, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: ch.vertProfond, fontWeight: FontWeight.bold));
  }
}

/// Le choix de la présentation : deux pastilles, toujours visibles.
class _ChoixStyle extends StatelessWidget {
  const _ChoixStyle({required this.t, required this.style, required this.surChanger});

  final Textes t;
  final StyleEcranPriere style;
  final void Function(StyleEcranPriere style)? surChanger;

  @override
  Widget build(BuildContext context) {
    final ch = CharteHayaati.of(context);
    final theme = Theme.of(context).textTheme;
    final choisir = surChanger;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Text(t('priere_choisir_style'), style: theme.bodySmall?.copyWith(color: ch.grisTexte)),
        ChoiceChip(
          label: Text(t('priere_style_rosace')),
          selected: style == StyleEcranPriere.rosace,
          onSelected: choisir == null ? null : (_) => choisir(StyleEcranPriere.rosace),
        ),
        ChoiceChip(
          label: Text(t('priere_style_liste')),
          selected: style == StyleEcranPriere.liste,
          onSelected: choisir == null ? null : (_) => choisir(StyleEcranPriere.liste),
        ),
      ],
    );
  }
}

class _EnteteDate extends StatelessWidget {
  const _EnteteDate({required this.situation, required this.ville, required this.t, required this.positionParDefaut});

  final SituationPriere situation;
  final String ville;
  final Textes t;
  final bool positionParDefaut;

  @override
  Widget build(BuildContext context) {
    final ch = CharteHayaati.of(context);
    final theme = Theme.of(context).textTheme;
    final evenement = situation.evenementDuJour;
    return CarteHayaati(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(libelleDateHegirienne(situation.dateHegirienne, t.call), style: theme.titleLarge?.copyWith(color: ch.vertProfond, fontWeight: FontWeight.bold)),
            const SizedBox(height: 2),
            Text(
              ville.isEmpty ? libelleDateGregorienne(situation.maintenant, t.call) : '${libelleDateGregorienne(situation.maintenant, t.call)} · $ville',
              style: theme.bodyMedium?.copyWith(color: ch.grisTexte),
            ),
            if (positionParDefaut) ...<Widget>[
              const SizedBox(height: 6),
              Text(t('priere_position_par_defaut'), style: theme.bodySmall?.copyWith(color: ch.ambreAttente)),
            ],
            if (evenement != null) ...<Widget>[
              const SizedBox(height: 10),
              DecoratedBox(
                decoration: BoxDecoration(color: ch.ocreClair, borderRadius: BorderRadius.circular(8)),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(texteEvenement(evenement, t.call), style: theme.bodyMedium?.copyWith(color: ch.texteFonce)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CarteProchaine extends StatelessWidget {
  const _CarteProchaine({required this.situation, required this.t});

  final SituationPriere situation;
  final Textes t;

  @override
  Widget build(BuildContext context) {
    final p = situation.prochaine;
    if (p == null) return const SizedBox.shrink();
    final ch = CharteHayaati.of(context);
    final theme = Theme.of(context).textTheme;
    final nom = t('priere_${p.cle}');
    final d = p.decompte;
    final compte = d.heures > 0
        ? t('priere_dans_heures').replaceAll('{priere}', nom).replaceAll('{heures}', '${d.heures}').replaceAll('{minutes}', '${d.minutes}')
        : t('priere_dans_minutes').replaceAll('{priere}', nom).replaceAll('{minutes}', '${d.minutes}');
    final demain = p.instant.day != situation.maintenant.day || p.instant.month != situation.maintenant.month;
    return CarteHayaati(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _TitreCarte(t('priere_prochaine')),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(_hhmm(p.instant), style: theme.displaySmall?.copyWith(color: ch.terracottaFonce, fontWeight: FontWeight.bold)),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(demain ? '$nom · ${t('priere_demain')}' : nom, style: theme.titleMedium?.copyWith(color: ch.texteFonce)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(compte, style: theme.bodyLarge?.copyWith(color: ch.grisTexte)),
          ],
        ),
      ),
    );
  }
}

/// Les six temps du jour, avec une cloche d'alarme chacun (le lever du soleil compris). L'icône de gauche est l'état de la prière
/// (cochée dans Mouhasabah, imminente, heure passée, à venir) : lecture seule.
class _CarteHoraires extends StatelessWidget {
  const _CarteHoraires({required this.situation, required this.t, required this.alarmes, required this.surBasculerAlarme});

  final SituationPriere situation;
  final Textes t;
  final ReglagesAlarmes alarmes;
  final void Function(String cle) surBasculerAlarme;

  @override
  Widget build(BuildContext context) {
    final h = situation.horaires;
    final lignes = <Widget>[
      for (final cle in clesAlarmes)
        _LigneHoraire(
          nom: t('priere_$cle'),
          heure: cle == 'sunrise' ? h.lever : (h.toMap()[cle] ?? '--:--'),
          etat: cle == 'sunrise' ? null : (situation.etats[cle] ?? EtatPriere.aVenir),
          t: t,
          alarmeActive: alarmes[cle].actif,
          surBasculerAlarme: () => surBasculerAlarme(cle),
        ),
    ];
    return CarteHayaati(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        child: Column(children: lignes),
      ),
    );
  }
}

class _LigneHoraire extends StatelessWidget {
  const _LigneHoraire({
    required this.nom,
    required this.heure,
    required this.etat,
    required this.t,
    required this.alarmeActive,
    required this.surBasculerAlarme,
  });

  final String nom;
  final String heure;

  /// Null pour le lever du soleil, qui n'est pas une prière.
  final EtatPriere? etat;
  final Textes t;
  final bool alarmeActive;
  final void Function() surBasculerAlarme;

  @override
  Widget build(BuildContext context) {
    final ch = CharteHayaati.of(context);
    final theme = Theme.of(context).textTheme;
    final (IconData icone, Color couleur, String libelle) = switch (etat) {
      EtatPriere.faite => (Icons.check_circle, ch.vertSucces, t('priere_etat_faite')),
      EtatPriere.imminente => (Icons.notifications_active, ch.ambreAttente, t('priere_etat_proche')),
      EtatPriere.manquee => (Icons.history, ch.terracotta, t('priere_etat_passee')),
      EtatPriere.aVenir => (Icons.schedule, ch.grisTexte, t('priere_etat_a_venir')),
      null => (Icons.wb_twilight, ch.ocre, ''),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
      child: Row(
        children: <Widget>[
          Icon(icone, color: couleur),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(nom, style: theme.titleMedium?.copyWith(color: ch.texteFonce, fontWeight: FontWeight.w600)),
                if (libelle.isNotEmpty) Text(libelle, style: theme.bodySmall?.copyWith(color: couleur)),
              ],
            ),
          ),
          Text(heure, style: theme.titleMedium?.copyWith(color: ch.texteFonce)),
          IconButton(
            icon: Icon(alarmeActive ? Icons.notifications_active : Icons.notifications_off_outlined, color: alarmeActive ? ch.terracotta : ch.grisTexte),
            tooltip: alarmeActive ? t('priere_alarme_active') : t('priere_alarme_inactive'),
            onPressed: surBasculerAlarme,
          ),
        ],
      ),
    );
  }
}

class _CarteAlarmes extends StatelessWidget {
  const _CarteAlarmes({required this.t, required this.refusee, required this.essai, required this.surTester});

  final Textes t;
  final bool refusee;
  final bool? essai;
  final void Function()? surTester;

  @override
  Widget build(BuildContext context) {
    final ch = CharteHayaati.of(context);
    final theme = Theme.of(context).textTheme;
    final test = surTester;
    return CarteHayaati(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _TitreCarte(t('priere_cadre_alarmes')),
            const SizedBox(height: 6),
            Text(t('priere_desc_alarmes'), style: theme.bodySmall?.copyWith(color: ch.grisTexte)),
            if (refusee) ...<Widget>[
              const SizedBox(height: 8),
              Text(t('priere_permission_alarmes'), style: theme.bodySmall?.copyWith(color: ch.rougeErreur)),
            ],
            if (test != null) ...<Widget>[
              const SizedBox(height: 8),
              OutlinedButton(onPressed: test, child: Text(t('priere_tester_alarme'))),
              if (essai == true) Text(t('priere_essai_programme'), style: theme.bodySmall?.copyWith(color: ch.vertSucces)),
              if (essai == false) Text(t('priere_permission_alarmes'), style: theme.bodySmall?.copyWith(color: ch.rougeErreur)),
            ],
          ],
        ),
      ),
    );
  }
}

class _CarteEvenements extends StatelessWidget {
  const _CarteEvenements({required this.situation, required this.t});

  final SituationPriere situation;
  final Textes t;

  @override
  Widget build(BuildContext context) {
    final ch = CharteHayaati.of(context);
    final theme = Theme.of(context).textTheme;
    final liste = situation.evenementsDuMois;
    final lignes = <Widget>[];
    for (final e in liste) {
      final aujourdhui = e.dateGregorienne.year == situation.maintenant.year &&
          e.dateGregorienne.month == situation.maintenant.month &&
          e.dateGregorienne.day == situation.maintenant.day;
      lignes.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 58,
                child: Text(
                  _jjmm(e.dateGregorienne),
                  style: theme.titleSmall?.copyWith(color: aujourdhui ? ch.terracottaFonce : ch.vertProfond, fontWeight: FontWeight.bold),
                ),
              ),
              Expanded(child: Text(texteEvenement(e.cle, t.call), style: theme.bodyMedium?.copyWith(color: ch.texteFonce))),
            ],
          ),
        ),
      );
    }
    return CarteHayaati(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _TitreCarte(t('priere_titre_evenements')),
            const SizedBox(height: 8),
            if (lignes.isEmpty)
              Text(t('priere_aucun_evenement_mois'), style: theme.bodyMedium?.copyWith(color: ch.grisTexte))
            else
              ...lignes,
          ],
        ),
      ),
    );
  }
}
