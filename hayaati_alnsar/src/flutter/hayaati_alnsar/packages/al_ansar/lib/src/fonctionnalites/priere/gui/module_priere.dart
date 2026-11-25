import 'dart:async';

import 'package:flutter/material.dart';

import '../../../commun/core/config.dart';
import '../../../commun/core/i18n.dart';
import '../controleur/controleur_priere.dart';
import '../core/alarmes_priere.dart';
import '../core/gestionnaire_alarmes.dart';
import '../core/hote_priere.dart';
import '../core/pilote_cap.dart';
import 'ecran_priere.dart';

/// Le module Prière prêt à brancher : il crée le contrôleur, va chercher la position, programme les alarmes d'adhan et affiche l'écran.
/// L'hôte n'a qu'à fournir ce qui lui appartient : les textes, la position, le moteur d'alarme du système, les préférences enregistrées
/// et leur enregistrement.
///
/// Tant que la position n'est pas connue, ou si elle est refusée, le calcul se fait pour [lieuParDefaut] et l'écran le dit.
/// Les alarmes sont reprogrammées à l'ouverture, quand la position change et quand une préférence d'alarme change.
/// [faites] est l'état des prières cochées dans Mouhasabah, en lecture seule : ce module n'en écrit jamais.
class ModulePriere extends StatefulWidget {
  const ModulePriere({
    super.key,
    required this.t,
    required this.lieuParDefaut,
    this.reglages = const ReglagesPriere(),
    this.faites = const <String>{},
    this.alarmes,
    this.surAlarmes,
    this.styleInitial = StyleEcranPriere.liste,
    this.surStyle,
    this.moteurAlarme,
    this.fournisseurPosition,
    this.cap,
    this.surAlignement,
    this.integre = false,
  });

  final Textes t;
  final LieuPriere lieuParDefaut;
  final ReglagesPriere reglages;

  /// Prières cochées aujourd'hui dans Mouhasabah (lecture seule).
  final Set<String> faites;

  /// Préférences d'alarme enregistrées (null : réglages par défaut) et appel quand la personne les change : l'hôte enregistre.
  final ReglagesAlarmes? alarmes;
  final void Function(ReglagesAlarmes alarmes)? surAlarmes;

  /// Présentation choisie (liste ou rosace) et appel quand la personne en change : l'hôte enregistre.
  final StyleEcranPriere styleInitial;
  final void Function(StyleEcranPriere style)? surStyle;

  /// Le système d'alarmes (par exemple `MoteurAlarmeAdhan`). Sans lui, aucune alarme n'est programmée : l'écran reste utilisable.
  final MoteurAlarme? moteurAlarme;

  /// Source de la position (par exemple `fluxPositionGeolocator`). Sans elle, le lieu par défaut est utilisé.
  final FournisseurPosition? fournisseurPosition;

  /// Flux de la boussole (voir `creerPiloteCapSensorsPlus`) ; sans lui, la boussole reste fixe.
  final Stream<LectureCap>? cap;

  /// Appelé une fois à chaque alignement avec la Qibla (par exemple `vibrerAlignement`).
  final void Function()? surAlignement;
  final bool integre;

  @override
  State<ModulePriere> createState() => _EtatModulePriere();
}

class _EtatModulePriere extends State<ModulePriere> {
  late final ControleurPriere _controleur;
  late ReglagesAlarmes _alarmes;
  late StyleEcranPriere _style;
  late LieuPriere _lieu;
  GestionnaireAlarmes? _gestionnaire;
  StreamSubscription<ResultatPosition>? _position;
  bool _positionParDefaut = true;
  bool _permissionRefusee = false;
  bool _replanificationEnCours = false;
  bool _replanifierEncore = false;

  @override
  void initState() {
    super.initState();
    _lieu = widget.lieuParDefaut;
    _alarmes = widget.alarmes ?? ReglagesAlarmes();
    _style = widget.styleInitial;
    _controleur = ControleurPriere(PriereHote(lieu: _lieu, reglages: widget.reglages, faites: widget.faites));
    final moteur = widget.moteurAlarme;
    if (moteur != null) _gestionnaire = GestionnaireAlarmes(moteur);
    final fournisseur = widget.fournisseurPosition;
    if (fournisseur != null) {
      _position = fournisseur(precis: false).listen(_surPosition, onError: (Object _) {});
    }
    _replanifier();
  }

  @override
  void didUpdateWidget(ModulePriere ancien) {
    super.didUpdateWidget(ancien);
    if (ancien.faites != widget.faites) {
      _controleur.mettreAJour(PriereHote(lieu: _lieu, reglages: widget.reglages, faites: widget.faites));
    }
  }

  void _surPosition(ResultatPosition r) {
    final p = r.position;
    if (p == null || !mounted) return;
    final lieu = LieuPriere(latitude: p.coord.lat, longitude: p.coord.lon);
    if (!lieu.estValide) return;
    _lieu = lieu;
    _controleur.mettreAJour(PriereHote(lieu: lieu, reglages: widget.reglages, faites: widget.faites));
    setState(() => _positionParDefaut = false);
    _replanifier();
  }

  /// Reprogramme les alarmes. Une replanification déjà en cours n'est pas doublée : si quelque chose change pendant qu'elle tourne,
  /// une seule de plus est faite ensuite, avec les valeurs les plus récentes.
  Future<void> _replanifier() async {
    final gestionnaire = _gestionnaire;
    if (gestionnaire == null) return;
    if (_replanificationEnCours) {
      _replanifierEncore = true;
      return;
    }
    _replanificationEnCours = true;
    try {
      do {
        _replanifierEncore = false;
        final r = await gestionnaire.replanifier(
          lieu: _lieu,
          reglages: widget.reglages,
          alarmes: _alarmes,
          maintenant: DateTime.now(),
          t: widget.t.call,
        );
        if (mounted && _permissionRefusee == r.permissionsAccordees) {
          setState(() => _permissionRefusee = !r.permissionsAccordees);
        }
      } while (_replanifierEncore && mounted);
    } finally {
      _replanificationEnCours = false;
    }
  }

  void _basculerAlarme(String cle) {
    setState(() => _alarmes = _alarmes.basculer(cle));
    widget.surAlarmes?.call(_alarmes);
    _replanifier();
  }

  void _changerStyle(StyleEcranPriere style) {
    setState(() => _style = style);
    widget.surStyle?.call(style);
  }

  Future<bool> _tester() async {
    final g = _gestionnaire;
    if (g == null) return false;
    return g.tester(DateTime.now(), widget.t.call);
  }

  @override
  void dispose() {
    _position?.cancel();
    _controleur.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EcranPriere(
      controleur: _controleur,
      t: widget.t,
      alarmes: _alarmes,
      surBasculerAlarme: _basculerAlarme,
      cap: widget.cap,
      surAlignement: widget.surAlignement,
      integre: widget.integre,
      positionParDefaut: _positionParDefaut,
      style: _style,
      surChangerStyle: _changerStyle,
      surTesterAlarme: _gestionnaire == null ? null : _tester,
      permissionAlarmesRefusee: _permissionRefusee,
    );
  }
}
