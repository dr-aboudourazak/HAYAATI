import 'package:al_ansar/al_ansar.dart' as ansar;
import 'package:flutter/material.dart';

import 'textes_h1b.dart';

/// Une ou deux publications d'Al Ansâr tirées au hasard (voir choisirPublications), sous les grandes dates de l'accueil. Touche la
/// fiche pour l'ouvrir dans Al Ansâr. Sans publication à montrer, ne prend aucune place.
class PublicationsAccueil extends StatelessWidget {
  const PublicationsAccueil({super.key, required this.fiches, required this.langue, required this.surOuvrir});

  final List<ansar.Fiche> fiches;
  final String langue;

  /// Appelé avec l'identifiant de la fiche touchée.
  final ValueChanged<String> surOuvrir;

  static String _texte(Map<String, String> m, String langue) {
    for (final l in <String>[langue, 'fr', 'en']) {
      final v = m[l];
      if (v != null && v.trim().isNotEmpty) return v.trim();
    }
    for (final v in m.values) {
      if (v.trim().isNotEmpty) return v.trim();
    }
    return '';
  }

  Widget? _image(ansar.Fiche f) {
    final img = f.medias?.image;
    if (img != null) {
      Widget vide(BuildContext c, Object e, StackTrace? s) => const SizedBox.shrink();
      return img.estAsset
          ? Image.asset(img.cheminAsset, height: 150, width: double.infinity, fit: BoxFit.cover, cacheWidth: 900, errorBuilder: vide)
          : Image.network(img.url, height: 150, width: double.infinity, fit: BoxFit.cover, cacheWidth: 900, errorBuilder: vide);
    }
    final video = f.medias?.video;
    if (video != null) {
      return Image.network(video.miniature, height: 150, width: double.infinity, fit: BoxFit.cover, cacheWidth: 900, errorBuilder: (c, e, s) => const SizedBox.shrink());
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (fiches.isEmpty) return const SizedBox.shrink();
    final t = TextesH1b(langue);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 4), child: Text(t('pub_titre'), style: theme.textTheme.titleMedium)),
        for (final f in fiches)
          Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => surOuvrir(f.id),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (_image(f) != null) _image(f)!,
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(ansar.themeDe(f) == ansar.ThemePublication.hadj ? t('pub_hadj') : t('pub_apprendre')),
                        ),
                        const SizedBox(height: 4),
                        Text(f.nom, style: theme.textTheme.titleMedium),
                        if (_texte(f.description, langue).isNotEmpty) ...<Widget>[
                          const SizedBox(height: 4),
                          Text(_texte(f.description, langue), maxLines: 3, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
                        ],
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton(onPressed: () => surOuvrir(f.id), child: Text(t('pub_voir'))),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
