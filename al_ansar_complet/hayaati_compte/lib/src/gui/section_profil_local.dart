import 'package:flutter/material.dart';

import '../core/pays_devises.dart';
import '../core/profil_local.dart';
import '../core/textes_espace.dart';

/// Le profil local dans « Mon compte » : pays, devise, date de naissance. Tout reste sur le téléphone ; rien n'est envoyé au serveur.
/// Choisir un pays propose sa devise, que la personne peut changer. Chaque choix est enregistré tout de suite.
class SectionProfilLocal extends StatefulWidget {
  const SectionProfilLocal({super.key, required this.catalogue, required this.depot, required this.uid, required this.textes});

  final CataloguePays catalogue;
  final DepotProfilLocal depot;

  /// Identifiant du compte connecté : un profil par compte sur le téléphone.
  final String uid;
  final TextesEspace textes;

  @override
  State<SectionProfilLocal> createState() => _EtatSectionProfilLocal();
}

class _EtatSectionProfilLocal extends State<SectionProfilLocal> {
  ProfilLocal _profil = ProfilLocal.vide;
  bool _charge = false;
  final TextEditingController _champPays = TextEditingController();
  final FocusNode _focusPays = FocusNode();

  TextesEspace get t => widget.textes;

  @override
  void initState() {
    super.initState();
    _lire();
  }

  @override
  void dispose() {
    _champPays.dispose();
    _focusPays.dispose();
    super.dispose();
  }

  Future<void> _lire() async {
    final p = await widget.depot.charger(widget.uid);
    if (!mounted) return;
    setState(() {
      _profil = p;
      _charge = true;
      _champPays.text = widget.catalogue.paysParCode(p.codePays)?.nom(t.langue) ?? '';
    });
  }

  Future<void> _enregistrer(ProfilLocal p) async {
    setState(() => _profil = p);
    await widget.depot.enregistrer(widget.uid, p);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(duration: const Duration(seconds: 2), content: Text(t('profil_enregistre'))));
  }

  Future<void> _choisirNaissance() async {
    final auj = DateTime.now();
    final n = _profil.naissance;
    final initiale = ProfilLocal.naissanceValide(n) ? DateTime.parse(n!) : DateTime(auj.year - 30, 1, 1);
    final d = await showDatePicker(context: context, initialDate: initiale, firstDate: DateTime(1900), lastDate: DateTime(auj.year, auj.month, auj.day));
    if (d == null || !mounted) return;
    String deux(int v) => v.toString().padLeft(2, '0');
    await _enregistrer(_profil.avecNaissance('${d.year.toString().padLeft(4, '0')}-${deux(d.month)}-${deux(d.day)}'));
  }

  Future<void> _choisirDevise() async {
    final code = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _FeuilleDevises(catalogue: widget.catalogue, textes: t),
    );
    if (code != null && mounted) await _enregistrer(_profil.avecDevise(code));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final devise = _profil.devise == null ? null : widget.catalogue.devises[_profil.devise];
    final age = _profil.ageGregorien();
    return Directionality(
      textDirection: t.rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: !_charge
              ? const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(t('profil_titre'), style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(t('profil_info'), style: theme.textTheme.bodySmall),
                    const SizedBox(height: 12),
                    RawAutocomplete<Pays>(
                      textEditingController: _champPays,
                      focusNode: _focusPays,
                      displayStringForOption: (p) => p.nom(t.langue),
                      optionsBuilder: (v) => widget.catalogue.rechercherPays(v.text, t.langue),
                      onSelected: (p) => _enregistrer(_profil.avecPays(p)),
                      fieldViewBuilder: (context, controleur, focus, _) => TextField(
                        controller: controleur,
                        focusNode: focus,
                        decoration: InputDecoration(labelText: t('profil_pays'), helperText: t('profil_pays_aide'), prefixIcon: const Icon(Icons.public), border: const OutlineInputBorder()),
                      ),
                      optionsViewBuilder: (context, surChoix, options) => Align(
                        alignment: AlignmentDirectional.topStart,
                        child: Material(
                          elevation: 4,
                          borderRadius: BorderRadius.circular(8),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 260, maxWidth: 360),
                            child: ListView(
                              padding: EdgeInsets.zero,
                              shrinkWrap: true,
                              children: <Widget>[
                                for (final p in options)
                                  ListTile(dense: true, title: Text(p.nom(t.langue)), subtitle: Text(p.devise), onTap: () => surChoix(p)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.payments_outlined),
                      title: Text(t('profil_devise')),
                      subtitle: Text(devise == null ? (_profil.devise ?? '—') : '${devise.nom(t.langue)} (${_profil.devise}, ${devise.symbole})'),
                      trailing: TextButton(onPressed: _choisirDevise, child: Text(t('profil_devise_changer'))),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.cake_outlined),
                      title: Text(t('profil_naissance')),
                      subtitle: Text(_profil.naissance == null
                          ? t('profil_naissance_vide')
                          : age == null ? _profil.naissance! : '${_profil.naissance}  ·  ${t('profil_age').replaceAll('{n}', '$age')}'),
                      onTap: _choisirNaissance,
                      trailing: const Icon(Icons.edit_calendar_outlined),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Liste de toutes les devises, avec recherche par code ou par nom.
class _FeuilleDevises extends StatefulWidget {
  const _FeuilleDevises({required this.catalogue, required this.textes});

  final CataloguePays catalogue;
  final TextesEspace textes;

  @override
  State<_FeuilleDevises> createState() => _EtatFeuilleDevises();
}

class _EtatFeuilleDevises extends State<_FeuilleDevises> {
  String _recherche = '';

  @override
  Widget build(BuildContext context) {
    final t = widget.textes;
    final q = normaliser(_recherche);
    final liste = widget.catalogue.devises.values
        .where((d) => q.isEmpty || normaliser(d.code).contains(q) || normaliser(d.nom(t.langue)).contains(q) || normaliser(d.nom('en')).contains(q))
        .toList()
      ..sort((a, b) => a.code.compareTo(b.code));
    return Directionality(
      textDirection: t.rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.7,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  autofocus: true,
                  decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('profil_devise_chercher'), border: const OutlineInputBorder()),
                  onChanged: (v) => setState(() => _recherche = v),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: liste.length,
                  itemBuilder: (context, i) {
                    final d = liste[i];
                    return ListTile(dense: true, title: Text(d.nom(t.langue)), subtitle: Text('${d.code}  ·  ${d.symbole}'), onTap: () => Navigator.of(context).pop(d.code));
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
