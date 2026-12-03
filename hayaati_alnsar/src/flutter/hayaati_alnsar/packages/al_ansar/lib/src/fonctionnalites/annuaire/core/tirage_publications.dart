/// Choix aléatoire des publications d'Al Ansâr affichées sur l'accueil (lot H1). Dart pur, sans Flutter.
///
/// Deux thèmes : « hadj » (agences proposant le Hadj ou la Omra) et « apprendre » (madrassas). Le tirage alterne les thèmes pour que
/// l'accueil ne montre pas deux publications du même genre, évite celles déjà vues récemment, et ne retient que les fiches publiées
/// qui ont de quoi s'afficher (une image, une vidéo ou une description).
library;

import 'dart:math';

import 'modeles.dart';

enum ThemePublication { hadj, apprendre }

/// Le thème d'une fiche, ou null si elle n'entre pas dans les publications de l'accueil.
ThemePublication? themeDe(Fiche f) {
  if (f.type == 'madrassa') return ThemePublication.apprendre;
  if (f.type == 'agence' && f.agence.services.any((s) => s == 'hadj' || s == 'omra')) return ThemePublication.hadj;
  return null;
}

bool _affichable(Fiche f, Set<String> statuts) => statuts.contains(f.statut) && (f.medias != null || f.description.values.any((v) => v.trim().isNotEmpty));

/// Choisit au plus [nombre] publications. [alea] est injectable pour des tests déterministes ; [dejaVues] liste des identifiants
/// montrés récemment : ils ne reviennent que si rien d'autre n'est disponible. [statuts] : les statuts de fiche acceptés (« publie » ;
/// ajouter « brouillon » en démonstration, où toutes les fiches d'exemple sont des brouillons).
List<Fiche> choisirPublications(
  Iterable<Fiche> fiches, {
  int nombre = 2,
  Random? alea,
  Set<String> dejaVues = const <String>{},
  Set<String> statuts = const <String>{'publie'},
}) {
  if (nombre <= 0) return const <Fiche>[];
  final hasard = alea ?? Random();
  final eligibles = fiches.where((f) => themeDe(f) != null && _affichable(f, statuts)).toList();
  final choisies = <Fiche>[];
  // Deux passes : d'abord les publications pas encore vues, puis, s'il en manque, celles qui l'ont été.
  for (final passe in <bool>[false, true]) {
    if (choisies.length >= nombre) break;
    final deja = choisies.map((f) => f.id).toSet();
    final reste = eligibles.where((f) => !deja.contains(f.id) && dejaVues.contains(f.id) == passe).toList();
    final parTheme = <ThemePublication, List<Fiche>>{
      for (final t in ThemePublication.values) t: reste.where((f) => themeDe(f) == t).toList()..shuffle(hasard),
    };
    final ordre = ThemePublication.values.toList()..shuffle(hasard);
    var encore = true;
    while (encore && choisies.length < nombre) {
      encore = false;
      for (final t in ordre) {
        final liste = parTheme[t]!;
        if (liste.isNotEmpty && choisies.length < nombre) {
          choisies.add(liste.removeLast());
          encore = true;
        }
      }
    }
  }
  return choisies;
}

/// Met à jour la liste des identifiants déjà montrés : les nouveaux en dernier, sans doublon, bornée à [maximum] (les plus anciens partent).
List<String> memoriserVues(List<String> anciens, Iterable<Fiche> montrees, {int maximum = 20}) {
  final liste = <String>[...anciens.where((id) => !montrees.any((f) => f.id == id)), ...montrees.map((f) => f.id)];
  return liste.length > maximum ? liste.sublist(liste.length - maximum) : liste;
}
