import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hayaati_compte/hayaati_compte.dart' as compte;

import 'textes_h1b.dart';

/// L'espace privé de la personne connectée, une fois le verrou ouvert. Pour l'instant : la coquille. L'inventaire (patrimoine, famille,
/// testament), les devoirs (Zakat, succession) et les cadrans arrivent au lot H2.
///
/// L'espace se referme et on revient en arrière : quand l'application passe en arrière-plan, après 2 minutes sans geste (délai du
/// verrou), ou quand la personne touche « Verrouiller ».
class EcranEspacePrive extends StatefulWidget {
  const EcranEspacePrive({super.key, required this.verrou, required this.langue});

  final compte.VerrouEspacePrive verrou;
  final String langue;

  @override
  State<EcranEspacePrive> createState() => _EtatEcranEspacePrive();
}

class _EtatEcranEspacePrive extends State<EcranEspacePrive> with WidgetsBindingObserver {
  Timer? _garde;
  bool _ferme = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Toutes les 3 secondes : si le verrou s'est refermé (inactivité), on sort.
    _garde = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!widget.verrou.deverrouille) _fermer();
    });
  }

  @override
  void dispose() {
    _garde?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.verrou.verrouiller();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState etat) {
    if (etat == AppLifecycleState.paused || etat == AppLifecycleState.hidden) {
      widget.verrou.verrouiller();
      _fermer();
    }
  }

  void _fermer() {
    if (_ferme || !mounted) return;
    _ferme = true;
    widget.verrou.verrouiller();
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final t = TextesH1b(widget.langue);
    final theme = Theme.of(context);
    final rtl = widget.langue == 'ar';
    return Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => widget.verrou.activite(),
        child: Scaffold(
          appBar: AppBar(
            title: Text(t('espace_titre')),
            actions: <Widget>[IconButton(tooltip: t('espace_verrouiller'), icon: const Icon(Icons.lock), onPressed: _fermer)],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(t('espace_ouvert'), style: theme.textTheme.bodyMedium))),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(t('espace_bientot'), style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        ListTile(contentPadding: EdgeInsets.zero, dense: true, leading: const Icon(Icons.inventory_2_outlined), title: Text(t('espace_inventaire'))),
                        ListTile(contentPadding: EdgeInsets.zero, dense: true, leading: const Icon(Icons.balance_outlined), title: Text(t('espace_devoirs'))),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
