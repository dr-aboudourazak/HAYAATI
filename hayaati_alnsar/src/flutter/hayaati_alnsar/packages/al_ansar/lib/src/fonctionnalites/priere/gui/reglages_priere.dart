import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hayaati_ui/hayaati_ui.dart' show CharteHayaati;

import '../../../commun/core/i18n.dart';
import '../core/alarmes_priere.dart';
import '../core/hote_priere.dart';
import '../core/methodes_calcul.dart';

/// Ouvre la feuille de réglages de la personne : méthode de calcul, école de l'Asr, adhan et volume. Chaque choix est transmis
/// tout de suite à l'appelant ([surReglages], [surAlarmes]) : c'est lui qui enregistre, recalcule les horaires et reprogramme les
/// alarmes. Le volume n'est transmis qu'au relâchement du curseur, pour ne pas reprogrammer les alarmes à chaque pixel.
Future<void> ouvrirReglagesPriere(
  BuildContext contexte, {
  required Textes t,
  required ReglagesPriere reglages,
  required ReglagesAlarmes alarmes,
  required void Function(ReglagesPriere reglages) surReglages,
  required void Function(ReglagesAlarmes alarmes) surAlarmes,
  Future<bool> Function()? surTester,
  bool notificationsDates = false,
  void Function(bool actives)? surNotificationsDates,
}) {
  return showModalBottomSheet<void>(
    context: contexte,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FeuilleReglagesPriere(
      t: t,
      reglages: reglages,
      alarmes: alarmes,
      surReglages: surReglages,
      surAlarmes: surAlarmes,
      surTester: surTester,
      notificationsDates: notificationsDates,
      surNotificationsDates: surNotificationsDates,
    ),
  );
}

class FeuilleReglagesPriere extends StatefulWidget {
  const FeuilleReglagesPriere({
    super.key,
    required this.t,
    required this.reglages,
    required this.alarmes,
    required this.surReglages,
    required this.surAlarmes,
    this.surTester,
    this.notificationsDates = false,
    this.surNotificationsDates,
  });

  final Textes t;
  final ReglagesPriere reglages;
  final ReglagesAlarmes alarmes;
  final void Function(ReglagesPriere reglages) surReglages;
  final void Function(ReglagesAlarmes alarmes) surAlarmes;

  /// Programme l'alarme d'essai ; vrai si le système l'a acceptée. Sans lui, le bouton d'essai n'est pas affiché.
  final Future<bool> Function()? surTester;

  /// Le réglage actuel des notifications des grandes dates, et l'appel quand la personne le change. Sans [surNotificationsDates], la
  /// ligne n'est pas affichée.
  final bool notificationsDates;
  final void Function(bool actives)? surNotificationsDates;

  @override
  State<FeuilleReglagesPriere> createState() => _EtatFeuilleReglagesPriere();
}

class _EtatFeuilleReglagesPriere extends State<FeuilleReglagesPriere> {
  late ReglagesPriere _reglages;
  late ReglagesAlarmes _alarmes;
  late double _volume;
  late bool _dates;
  bool? _essai;

  @override
  void initState() {
    super.initState();
    _reglages = widget.reglages;
    _alarmes = widget.alarmes;
    _volume = _alarmes.volumeAdhan.clamp(0.1, 1.0).toDouble();
    _dates = widget.notificationsDates;
  }

  void _changerReglages(ReglagesPriere reglages) {
    setState(() => _reglages = reglages);
    widget.surReglages(reglages);
  }

  void _changerSon(ChoixSon choix, {double? volume}) {
    final alarmes = _alarmes.avecSon(choix, volume: volume ?? _volume);
    setState(() => _alarmes = alarmes);
    widget.surAlarmes(alarmes);
  }

  Future<void> _tester() async {
    final essai = widget.surTester;
    if (essai == null) return;
    final ok = await essai();
    if (mounted) setState(() => _essai = ok);
  }

  static String _nombre(double v) => v == v.roundToDouble() ? v.round().toString() : v.toString();

  String _detailMethode(MethodeCalcul m) {
    final t = widget.t;
    final isha = m.angleIsha != null ? '${_nombre(m.angleIsha!)}°' : '+${m.ishaApresMaghrib}\u2032';
    return '${t('priere_fajr')} ${_nombre(m.angleFajr)}° · ${t('priere_isha')} $isha';
  }

  Widget _titre(String texte) {
    final ch = CharteHayaati.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Text(texte, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: ch.vertProfond, fontWeight: FontWeight.bold)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final ch = CharteHayaati.of(context);
    final theme = Theme.of(context).textTheme;
    final choixSon = _alarmes.choixSon;
    final libellesSon = <ChoixSon, String>{
      ChoixSon.automatique: t('priere_son_auto'),
      ChoixSon.adhan: t('priere_son_adhan'),
      ChoixSon.adhanFajr: t('priere_son_fajr'),
    };
    return Directionality(
      textDirection: t.rtl ? TextDirection.rtl : TextDirection.ltr,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(t('priere_reglages_titre'), style: theme.titleLarge?.copyWith(color: ch.vertProfond, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(t('priere_reglages_note'), style: theme.bodySmall?.copyWith(color: ch.grisTexte)),
              _titre(t('priere_reglages_methode')),
              for (final m in MethodeCalcul.toutes)
                _LigneChoix(
                  titre: t('priere_methode_${m.cle.toLowerCase()}'),
                  detail: _detailMethode(m),
                  choisi: _reglages.methode.cle == m.cle,
                  surToucher: () => _changerReglages(_reglages.copieAvec(methode: m)),
                ),
              _titre(t('priere_reglages_asr')),
              _LigneChoix(
                titre: t('priere_asr_standard'),
                choisi: _reglages.ecoleAsr == EcoleAsr.standard,
                surToucher: () => _changerReglages(_reglages.copieAvec(ecoleAsr: EcoleAsr.standard)),
              ),
              _LigneChoix(
                titre: t('priere_asr_hanafite'),
                choisi: _reglages.ecoleAsr == EcoleAsr.hanafite,
                surToucher: () => _changerReglages(_reglages.copieAvec(ecoleAsr: EcoleAsr.hanafite)),
              ),
              _titre(t('priere_reglages_son')),
              for (final c in ChoixSon.values)
                _LigneChoix(titre: libellesSon[c]!, choisi: choixSon == c, surToucher: () => _changerSon(c)),
              const SizedBox(height: 8),
              Text(t('priere_reglages_volume'), style: theme.bodyMedium?.copyWith(color: ch.texteFonce)),
              Row(
                children: <Widget>[
                  Icon(Icons.volume_down, color: ch.grisTexte),
                  Expanded(
                    child: Slider(
                      value: _volume,
                      min: 0.1,
                      max: 1.0,
                      divisions: 9,
                      label: '${(_volume * 100).round()} %',
                      onChanged: (v) => setState(() => _volume = v),
                      onChangeEnd: (v) => _changerSon(choixSon, volume: v),
                    ),
                  ),
                  Icon(Icons.volume_up, color: ch.grisTexte),
                ],
              ),
              if (widget.surTester != null) ...<Widget>[
                const SizedBox(height: 4),
                OutlinedButton.icon(
                  onPressed: _tester,
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: Text(t('priere_tester_alarme')),
                ),
                if (_essai != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _essai! ? t('priere_essai_programme') : t('priere_permission_alarmes'),
                      style: theme.bodySmall?.copyWith(color: _essai! ? ch.vertSucces : ch.ambreAttente),
                    ),
                  ),
              ],
              if (widget.surNotificationsDates != null) ...<Widget>[
                _titre(t('priere_reglages_dates')),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _dates,
                  onChanged: (actives) {
                    setState(() => _dates = actives);
                    widget.surNotificationsDates!(actives);
                  },
                  title: Text(t('priere_reglages_dates_note'), style: theme.bodySmall?.copyWith(color: ch.grisTexte)),
                ),
              ],
              const SizedBox(height: 16),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(t('priere_reglages_fermer'))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Une ligne de choix exclusif : pastille pleine quand elle est choisie. Sans RadioListTile, dont l'interface change d'une version de
/// Flutter à l'autre.
class _LigneChoix extends StatelessWidget {
  const _LigneChoix({required this.titre, required this.choisi, required this.surToucher, this.detail});

  final String titre;
  final String? detail;
  final bool choisi;
  final VoidCallback surToucher;

  @override
  Widget build(BuildContext context) {
    final ch = CharteHayaati.of(context);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: choisi,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        leading: Icon(choisi ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: choisi ? ch.terracotta : ch.grisTexte),
        title: Text(titre, style: TextStyle(color: ch.texteFonce, fontWeight: choisi ? FontWeight.bold : FontWeight.normal)),
        subtitle: detail == null ? null : Text(detail!, style: TextStyle(color: ch.grisTexte)),
        onTap: surToucher,
      ),
    );
  }
}
