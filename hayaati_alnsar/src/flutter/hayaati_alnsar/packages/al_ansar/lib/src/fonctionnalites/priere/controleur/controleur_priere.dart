/// Le contrôleur de l'écran Prière : il garde la [SituationPriere] à jour et prévient l'écran quand elle change.
///
/// Toute la logique vit dans `priere/core` (Dart pur, testé). Ce fichier ne fait que deux choses : recalculer la situation une fois par
/// minute (les horaires sont à la minute : rien ne change entre deux minutes) et notifier. Il ne coche rien : les prières cochées
/// viennent de Mouhasabah, par l'hôte, en lecture seule (voir [PriereHote.faites]).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/hote_priere.dart';
import '../core/situation_priere.dart';

class ControleurPriere extends ChangeNotifier {
  /// [horloge] remplace `DateTime.now` dans les tests. [pas] est la période de vérification du minuteur (1 s par défaut ; le calcul,
  /// lui, n'est refait qu'au changement de minute).
  ControleurPriere(PriereHote hote, {DateTime Function()? horloge, this.pas = const Duration(seconds: 1)})
      : _hote = hote,
        _horloge = horloge ?? DateTime.now,
        _faites = <String>{...hote.faites} {
    _recalculer();
  }

  final Duration pas;
  final DateTime Function() _horloge;
  PriereHote _hote;
  Set<String> _faites;
  SituationPriere? _situation;
  String? _erreur;
  DateTime? _dernierCalcul;
  Timer? _minuteur;

  /// La situation actuelle, ou null si le lieu est invalide (voir [erreur]).
  SituationPriere? get situation => _situation;

  /// Le message d'erreur quand le lieu est invalide, sinon null.
  String? get erreur => _erreur;

  PriereHote get hote => _hote;

  /// Les prières cochées dans Mouhasabah, telles que l'hôte les a transmises (copie : la modifier ne change rien).
  Set<String> get faites => Set<String>.unmodifiable(_faites);

  /// Lance le minuteur. Sans effet s'il tourne déjà.
  void demarrer() {
    _minuteur ??= Timer.periodic(pas, (_) => tic());
  }

  /// Arrête le minuteur (écran masqué, application en arrière-plan).
  void arreter() {
    _minuteur?.cancel();
    _minuteur = null;
  }

  /// Une vérification du minuteur : recalcule et notifie seulement si la minute (ou le jour) a changé depuis le dernier calcul.
  /// Public pour que les tests avancent l'horloge sans attendre.
  void tic() {
    final maintenant = _horloge();
    final dernier = _dernierCalcul;
    if (dernier != null &&
        maintenant.year == dernier.year &&
        maintenant.month == dernier.month &&
        maintenant.day == dernier.day &&
        maintenant.hour == dernier.hour &&
        maintenant.minute == dernier.minute) {
      return;
    }
    _recalculer();
    notifyListeners();
  }

  /// L'hôte a changé quelque chose (position, réglages, prières cochées dans Mouhasabah) : on repart de ses valeurs.
  void mettreAJour(PriereHote hote) {
    _hote = hote;
    _faites = <String>{...hote.faites};
    _recalculer();
    notifyListeners();
  }

  void _recalculer() {
    final maintenant = _horloge();
    try {
      // Les prières cochées ne sont jamais remises à zéro ici : Mouhasabah décide où commence la journée et l'hôte rappelle
      // mettreAJour avec l'état du moment.
      _situation = calculerSituationPriere(
        PriereHote(lieu: _hote.lieu, reglages: _hote.reglages, faites: _faites),
        maintenant,
      );
      _erreur = null;
    } on ArgumentError catch (e) {
      _situation = null;
      _erreur = '${e.message}';
    }
    _dernierCalcul = maintenant;
  }

  @override
  void dispose() {
    arreter();
    super.dispose();
  }
}
