import 'package:flutter/material.dart';

import '../core/calendrier_grille.dart';
import '../core/format_date.dart';
import '../core/texte_evenement.dart';

/// Les mots de l'écran Calendrier qui ne sont pas déjà dans la table de traduction de l'application (fr, en, ar, ha). Les noms des mois
/// et des jours, eux, viennent de la table (mois_greg_N, mois_heg_N, jour_sem_N). Arabe et haoussa : propositions à relire.
const Map<String, Map<String, String>> _mots = <String, Map<String, String>>{
  'fr': <String, String>{
    'titre': 'Calendrier', 'aujourdhui': 'Aujourd\'hui', 'hegirien': 'Hégirien', 'gregorien': 'Grégorien', 'aller_a': 'Aller à une date',
    'grandes_dates': 'Grandes dates du mois', 'aucune_date': 'Aucune grande date ce mois-ci', 'precedent': 'Mois précédent', 'suivant': 'Mois suivant',
    'jours': 'L,M,M,J,V,S,D',
  },
  'en': <String, String>{
    'titre': 'Calendar', 'aujourdhui': 'Today', 'hegirien': 'Hijri', 'gregorien': 'Gregorian', 'aller_a': 'Go to a date',
    'grandes_dates': 'Key dates this month', 'aucune_date': 'No key dates this month', 'precedent': 'Previous month', 'suivant': 'Next month',
    'jours': 'M,T,W,T,F,S,S',
  },
  'ar': <String, String>{
    'titre': 'التقويم', 'aujourdhui': 'اليوم', 'hegirien': 'هجري', 'gregorien': 'ميلادي', 'aller_a': 'الانتقال إلى تاريخ',
    'grandes_dates': 'أهم تواريخ الشهر', 'aucune_date': 'لا توجد مناسبات هذا الشهر', 'precedent': 'الشهر السابق', 'suivant': 'الشهر التالي',
    'jours': 'ن,ث,ر,خ,ج,س,ح',
  },
  'ha': <String, String>{
    'titre': 'Kalanda', 'aujourdhui': 'Yau', 'hegirien': 'Hijira', 'gregorien': 'Miladiyya', 'aller_a': 'Je zuwa wata rana',
    'grandes_dates': 'Muhimman ranaku na wata', 'aucune_date': 'Babu muhimman ranaku a wannan watan', 'precedent': 'Watan da ya gabata', 'suivant': 'Wata mai zuwa',
    'jours': 'L,T,L,A,J,A,L',
  },
};

String _mot(String langue, String cle) => (_mots[langue] ?? _mots['fr']!)[cle] ?? _mots['fr']![cle]!;

/// Un vrai calendrier : le mois en hégirien ou en grégorien, avec les deux dates dans chaque case, les grandes dates marquées, et la
/// navigation libre vers le passé et vers le futur (flèches, glissement, choix d'une date). Toute la logique est dans
/// calendrier_grille.dart (testée) ; cet écran ne fait qu'afficher.
///
/// [t] est la fonction de traduction de l'application. [aujourdhui] est injectable pour les essais.
class EcranCalendrier extends StatefulWidget {
  const EcranCalendrier({
    super.key,
    required this.t,
    required this.langue,
    this.ajustementFiqh = 0,
    this.systemeInitial = SystemeCalendrier.hegirien,
    this.aujourdhui,
    this.integre = false,
  });

  final String Function(String) t;
  final String langue;
  final int ajustementFiqh;
  final SystemeCalendrier systemeInitial;
  final DateTime? aujourdhui;

  /// Vrai quand l'écran est un onglet : pas de barre de titre propre.
  final bool integre;

  @override
  State<EcranCalendrier> createState() => _EtatEcranCalendrier();
}

class _EtatEcranCalendrier extends State<EcranCalendrier> {
  late GrilleMois _grille;
  late DateTime _choisi;

  DateTime get _aujourdhui {
    final a = widget.aujourdhui ?? DateTime.now();
    return DateTime(a.year, a.month, a.day);
  }

  @override
  void initState() {
    super.initState();
    _grille = grilleDeLaDate(_aujourdhui, systeme: widget.systemeInitial, aujourdhui: _aujourdhui, ajustementFiqh: widget.ajustementFiqh);
    _choisi = _aujourdhui;
  }

  void _montrer(GrilleMois g, {DateTime? jour}) {
    setState(() {
      _grille = g;
      final voulu = jour ?? _choisi;
      _choisi = g.jours.any((c) => c.date == voulu) ? voulu : (g.jours.any((c) => c.date == _aujourdhui) ? _aujourdhui : g.jours.first.date);
    });
  }

  Future<void> _allerA() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _choisi,
      firstDate: DateTime(anneeGregorienneMin),
      lastDate: DateTime(anneeGregorienneMax, 12, 31),
    );
    if (d == null || !mounted) return;
    _montrer(grilleDeLaDate(d, systeme: _grille.systeme, aujourdhui: _aujourdhui, ajustementFiqh: widget.ajustementFiqh), jour: DateTime(d.year, d.month, d.day));
  }

  String _titre(GrilleMois g) {
    final t = widget.t;
    return g.systeme == SystemeCalendrier.hegirien ? '${t('mois_heg_${g.mois}')} ${g.annee} ${t('suffixe_hegire')}' : '${t('mois_greg_${g.mois}')} ${g.annee}';
  }

  /// Le ou les mois de l'autre calendrier couverts par le mois affiché, en petit sous le titre.
  String _sousTitre(GrilleMois g) {
    final t = widget.t;
    final a = g.jours.first, b = g.jours.last;
    if (g.systeme == SystemeCalendrier.hegirien) {
      final debut = '${t('mois_greg_${a.date.month}')} ${a.date.year}';
      final fin = '${t('mois_greg_${b.date.month}')} ${b.date.year}';
      return debut == fin ? debut : '$debut / $fin';
    }
    final debut = '${t('mois_heg_${a.hegirien.moisNum}')} ${a.hegirien.annee}';
    final fin = '${t('mois_heg_${b.hegirien.moisNum}')} ${b.hegirien.annee}';
    return debut == fin ? debut : '$debut / $fin';
  }

  @override
  Widget build(BuildContext context) {
    final contenu = _corps(context);
    if (widget.integre) return contenu;
    return Scaffold(appBar: AppBar(title: Text(_mot(widget.langue, 'titre'))), body: contenu);
  }

  Widget _corps(BuildContext context) {
    final g = _grille;
    final schema = Theme.of(context).colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final precedentIcone = rtl ? Icons.chevron_right : Icons.chevron_left;
    final suivantIcone = rtl ? Icons.chevron_left : Icons.chevron_right;
    final lettres = _mot(widget.langue, 'jours').split(',');
    final entetes = List<String>.generate(7, (i) => lettres[(g.premierJourSemaine - 1 + i) % 7]);
    final evenements = g.jours.where((c) => c.evenement != null).toList();
    final choisie = g.jours.firstWhere((c) => c.date == _choisi, orElse: () => g.jours.first);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() < 250) return;
        // Glisser vers la droite montre le mois précédent en LTR (le suivant en RTL).
        final versPrecedent = rtl ? v < 0 : v > 0;
        _montrer(versPrecedent ? g.precedent : g.suivant);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: <Widget>[
          Center(
            child: SegmentedButton<SystemeCalendrier>(
              segments: <ButtonSegment<SystemeCalendrier>>[
                ButtonSegment<SystemeCalendrier>(value: SystemeCalendrier.hegirien, label: Text(_mot(widget.langue, 'hegirien'))),
                ButtonSegment<SystemeCalendrier>(value: SystemeCalendrier.gregorien, label: Text(_mot(widget.langue, 'gregorien'))),
              ],
              selected: <SystemeCalendrier>{g.systeme},
              onSelectionChanged: (s) {
                if (s.first != g.systeme) _montrer(g.basculer());
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              IconButton(tooltip: _mot(widget.langue, 'precedent'), icon: Icon(precedentIcone), onPressed: g.peutReculer ? () => _montrer(g.precedent) : null),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _allerA,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: <Widget>[
                        Text(_titre(g), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
                        Text(_sousTitre(g), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: schema.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(tooltip: _mot(widget.langue, 'suivant'), icon: Icon(suivantIcone), onPressed: g.peutAvancer ? () => _montrer(g.suivant) : null),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              TextButton.icon(
                icon: const Icon(Icons.today, size: 18),
                label: Text(_mot(widget.langue, 'aujourdhui')),
                onPressed: () => _montrer(grilleDeLaDate(_aujourdhui, systeme: g.systeme, aujourdhui: _aujourdhui, ajustementFiqh: widget.ajustementFiqh), jour: _aujourdhui),
              ),
              TextButton.icon(icon: const Icon(Icons.calendar_month, size: 18), label: Text(_mot(widget.langue, 'aller_a')), onPressed: _allerA),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              for (final e in entetes)
                Expanded(child: Center(child: Text(e, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: schema.onSurfaceVariant)))),
            ],
          ),
          const SizedBox(height: 4),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 0.85,
            children: <Widget>[
              for (var rang = 0; rang < g.semaines * 7; rang++) _case(context, g, g.cellule(rang)),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(libelleDateGregorienne(choisie.date, widget.t), style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(libelleDateHegirienne(choisie.hegirien, widget.t), style: Theme.of(context).textTheme.bodyMedium),
                  if (choisie.evenement != null) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(texteEvenement(choisie.evenement!, widget.t), style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: schema.primary, fontWeight: FontWeight.w600)),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(_mot(widget.langue, 'grandes_dates'), style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          if (evenements.isEmpty)
            Text(_mot(widget.langue, 'aucune_date'), style: Theme.of(context).textTheme.bodySmall)
          else
            for (final c in evenements)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(radius: 14, child: Text('${g.principal(c)}', style: const TextStyle(fontSize: 12))),
                title: Text(texteEvenement(c.evenement!, widget.t)),
                subtitle: Text(g.systeme == SystemeCalendrier.hegirien ? libelleDateGregorienne(c.date, widget.t) : libelleDateHegirienne(c.hegirien, widget.t)),
                onTap: () => setState(() => _choisi = c.date),
              ),
        ],
      ),
    );
  }

  Widget _case(BuildContext context, GrilleMois g, CelluleJour? c) {
    if (c == null) return const SizedBox.shrink();
    final schema = Theme.of(context).colorScheme;
    final choisi = c.date == _choisi;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _choisi = c.date),
        child: Container(
          decoration: BoxDecoration(
            color: choisi ? schema.primaryContainer : null,
            borderRadius: BorderRadius.circular(10),
            border: c.aujourdhui ? Border.all(color: schema.primary, width: 2) : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text('${g.principal(c)}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: choisi ? schema.onPrimaryContainer : schema.onSurface)),
              Text('${g.secondaire(c)}', style: TextStyle(fontSize: 10, color: schema.onSurfaceVariant)),
              SizedBox(height: 6, child: c.evenement == null ? null : Icon(Icons.circle, size: 5, color: schema.primary)),
            ],
          ),
        ),
      ),
    );
  }
}
