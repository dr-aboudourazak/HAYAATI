import 'dart:async';

import 'package:flutter/material.dart';

/// L'heure exacte, en direct (heures et minutes en grand, secondes dessous), mise à jour chaque seconde. Au centre de la boussole.
class HorlogeDirecte extends StatefulWidget {
  const HorlogeDirecte({super.key, required this.couleurHeure, required this.couleurSecondes, this.tailleHeure = 24});

  final Color couleurHeure;
  final Color couleurSecondes;
  final double tailleHeure;

  @override
  State<HorlogeDirecte> createState() => _EtatHorlogeDirecte();
}

class _EtatHorlogeDirecte extends State<HorlogeDirecte> {
  Timer? _minuteur;
  DateTime _maintenant = DateTime.now();

  @override
  void initState() {
    super.initState();
    _minuteur = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _maintenant = DateTime.now());
    });
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    super.dispose();
  }

  String _deux(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    const chiffresFixes = <FontFeature>[FontFeature.tabularFigures()];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          '${_deux(_maintenant.hour)}:${_deux(_maintenant.minute)}',
          style: TextStyle(fontSize: widget.tailleHeure, fontWeight: FontWeight.bold, color: widget.couleurHeure, fontFeatures: chiffresFixes),
        ),
        Text(
          _deux(_maintenant.second),
          style: TextStyle(fontSize: widget.tailleHeure * 0.5, color: widget.couleurSecondes, fontFeatures: chiffresFixes),
        ),
      ],
    );
  }
}
