import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hayaati_exemple/main.dart';

void main() {
  testWidgets('l\'application démarre : la barre de titre est là, et soit la liste des modules, soit une erreur claire', (tester) async {
    await tester.pumpWidget(const HayaatiExemple(ecouterLiens: false));
    await tester.pump();
    // Les fichiers (langues, annuaire) se lisent en temps réel : pump() seul n'attend pas ces lectures. On laisse la main aux vraies
    // lectures par petits pas, jusqu'à 10 secondes, puis on redessine.
    for (var i = 0; i < 40 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
      await tester.pump();
    }
    if (find.byType(CircularProgressIndicator).evaluate().isNotEmpty) debugDumpApp(); // aide au diagnostic dans le journal
    expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'le chargement ne se termine pas en 10 secondes');
    // La barre de titre est présente dans tous les cas.
    expect(find.text('Hayaati Islam'), findsWidgets);
    if (find.textContaining('Chargement impossible').evaluate().isEmpty) {
      // L'accueil est une liste qui ne construit que ce qui est visible : on fait défiler jusqu'à la tuile Al Ansâr.
      await tester.scrollUntilVisible(find.text('Al Ansâr'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Al Ansâr'), findsWidgets);
    }
    // On retire l'application de l'arbre : ses minuteries s'arrêtent avant la fin du test.
    await tester.pumpWidget(const SizedBox());
  });
}
