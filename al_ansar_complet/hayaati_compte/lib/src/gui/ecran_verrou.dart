import 'dart:async';

import 'package:flutter/material.dart';

import '../core/biometrie.dart';
import '../core/textes_espace.dart';
import '../core/verrou_prive.dart';

/// Porte de l'espace privé : crée le verrou la première fois (PIN à 4 chiffres ou schéma), puis le demande à chaque ouverture.
/// « Code oublié ? » propose de créer un nouvel espace privé vierge : les données locales sont effacées (elles ne quittent jamais le
/// téléphone), après une confirmation claire.
///
/// L'écran ne décide rien : [verrou] compte les erreurs, impose les délais et efface. [surOuvert] est appelé quand l'espace est ouvert.
class EcranVerrou extends StatefulWidget {
  const EcranVerrou({super.key, required this.verrou, required this.textes, required this.surOuvert, this.surAnnuler, this.biometrie});

  final VerrouEspacePrive verrou;
  final TextesEspace textes;
  final VoidCallback surOuvert;

  /// Si fourni, une flèche de retour est affichée.
  final VoidCallback? surAnnuler;

  /// Empreinte ou visage de l'appareil. Sans lui (ou sur un appareil qui n'en a pas), seul le code ouvre l'espace.
  final Biometrie? biometrie;

  @override
  State<EcranVerrou> createState() => _EtatEcranVerrou();
}

enum _Phase { chargement, choixType, creation, confirmation, ouverture }

class _EtatEcranVerrou extends State<EcranVerrou> {
  _Phase _phase = _Phase.chargement;
  TypeSecret _type = TypeSecret.pin;
  String _saisie = '';
  SecretVerrou? _premier;
  String? _message;
  bool _occupe = false;
  bool _boutonBio = false;
  Duration? _attente;
  Timer? _minuteur;

  TextesEspace get t => widget.textes;

  @override
  void initState() {
    super.initState();
    _demarrer();
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    super.dispose();
  }

  Future<void> _demarrer() async {
    final type = await widget.verrou.typeConfigure();
    if (!mounted) return;
    setState(() {
      _saisie = '';
      _premier = null;
      _message = null;
      _boutonBio = false;
      if (type == null) {
        _phase = _Phase.choixType;
      } else {
        _type = type;
        _phase = _Phase.ouverture;
      }
    });
    if (type != null) {
      await _majAttente();
      await _initBiometrie();
    }
  }

  /// Si la personne a activé l'empreinte, elle est proposée tout de suite à l'ouverture ; le bouton reste là si elle annule.
  Future<void> _initBiometrie() async {
    final bio = widget.biometrie;
    if (bio == null || !await widget.verrou.biometrieActivee() || !await bio.disponible()) return;
    if (!mounted) return;
    setState(() => _boutonBio = true);
    await _ouvrirParBiometrie();
  }

  Future<void> _ouvrirParBiometrie() async {
    final bio = widget.biometrie;
    if (bio == null || _occupe) return;
    setState(() => _occupe = true);
    final ok = await widget.verrou.deverrouillerParBiometrie(bio, t('verrou_bio_raison'));
    if (!mounted) return;
    setState(() => _occupe = false);
    if (ok) {
      widget.surOuvert();
    } else {
      await _majAttente();
    }
  }

  /// Après la création du code : propose d'ouvrir aussi par empreinte, si l'appareil en a une d'enregistrée.
  Future<void> _proposerBiometrie() async {
    final bio = widget.biometrie;
    if (bio == null || !await bio.disponible() || !mounted) return;
    final oui = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: t.rtl ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          title: Text(t('verrou_bio_titre')),
          content: Text(t('verrou_bio_texte')),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(t('verrou_bio_non'))),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(t('verrou_bio_oui'))),
          ],
        ),
      ),
    );
    if (oui == true) await widget.verrou.activerBiometrie(bio, t('verrou_bio_raison'));
  }

  Future<void> _majAttente() async {
    final reste = await widget.verrou.attenteRestante();
    if (!mounted) return;
    _minuteur?.cancel();
    setState(() => _attente = reste);
    if (reste != null) {
      _minuteur = Timer.periodic(const Duration(seconds: 1), (_) async {
        final r = await widget.verrou.attenteRestante();
        if (!mounted) return;
        setState(() => _attente = r);
        if (r == null) _minuteur?.cancel();
      });
    }
  }

  // ---- saisie du PIN
  void _chiffre(String c) {
    if (_occupe || _attente != null || _saisie.length >= 4) return;
    setState(() {
      _saisie += c;
      _message = null;
    });
    if (_saisie.length == 4) _valider(SecretVerrou.pin(_saisie));
  }

  void _effacerChiffre() {
    if (_saisie.isEmpty || _occupe) return;
    setState(() => _saisie = _saisie.substring(0, _saisie.length - 1));
  }

  // ---- saisie du schéma
  void _schemaFini(List<int> points) {
    if (_occupe || _attente != null) return;
    if (points.length < 4) {
      setState(() => _message = t('verrou_schema_court'));
      return;
    }
    _valider(SecretVerrou.schema(points));
  }

  Future<void> _valider(SecretVerrou secret) async {
    setState(() => _occupe = true);
    try {
      switch (_phase) {
        case _Phase.creation:
          if (secret.tropSimple) {
            setState(() {
              _message = t('verrou_trop_simple');
              _saisie = '';
            });
          } else {
            setState(() {
              _premier = secret;
              _saisie = '';
              _message = null;
              _phase = _Phase.confirmation;
            });
          }
          break;
        case _Phase.confirmation:
          final premier = _premier!;
          final memes = _type == TypeSecret.pin ? _saisieEgalePin(premier, secret) : _saisieEgaleSchema(premier, secret);
          if (!memes) {
            setState(() {
              _message = t('verrou_differents');
              _saisie = '';
              _premier = null;
              _phase = _Phase.creation;
            });
          } else {
            await widget.verrou.definir(premier);
            await _proposerBiometrie();
            if (mounted) widget.surOuvert();
          }
          break;
        case _Phase.ouverture:
          final r = await widget.verrou.deverrouiller(secret);
          if (!mounted) return;
          if (r.reussie) {
            widget.surOuvert();
          } else {
            setState(() {
              _saisie = '';
              _message = r.attente != null
                  ? null
                  : r.tentativesAvantDelai > 0
                      ? t('verrou_incorrect').replaceAll('{n}', '${r.tentativesAvantDelai}')
                      : t('verrou_incorrect_court');
            });
            await _majAttente();
          }
          break;
        case _Phase.chargement:
        case _Phase.choixType:
          break;
      }
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  bool _saisieEgalePin(SecretVerrou a, SecretVerrou b) => a.type == b.type && a.egal(b);
  bool _saisieEgaleSchema(SecretVerrou a, SecretVerrou b) => a.type == b.type && a.egal(b);

  Future<void> _codeOublie() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('verrou_oublie_titre')),
        content: Text(t('verrou_oublie_texte')),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(t('annuler'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t('verrou_oublie_confirmer')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await widget.verrou.reinitialiser();
    _minuteur?.cancel();
    _attente = null;
    await _demarrer();
  }

  String get _consigne {
    switch (_phase) {
      case _Phase.creation:
        return _type == TypeSecret.pin ? t('verrou_creer_pin') : t('verrou_creer_schema');
      case _Phase.confirmation:
        return _type == TypeSecret.pin ? t('verrou_confirmer_pin') : t('verrou_confirmer_schema');
      case _Phase.ouverture:
        return _type == TypeSecret.pin ? t('verrou_saisir_pin') : t('verrou_saisir_schema');
      case _Phase.chargement:
      case _Phase.choixType:
        return t('verrou_choisir_type');
    }
  }

  @override
  Widget build(BuildContext context) {
    final schema = Theme.of(context).colorScheme;
    return Directionality(
      textDirection: t.rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_phase == _Phase.ouverture ? t('verrou_titre_ouvrir') : t('verrou_creer_titre')),
          automaticallyImplyLeading: false,
          leading: widget.surAnnuler == null ? null : BackButton(onPressed: widget.surAnnuler),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: _phase == _Phase.chargement
                    ? const CircularProgressIndicator()
                    : _phase == _Phase.choixType
                        ? _choixType()
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(Icons.lock_outline, size: 40, color: schema.primary),
                              const SizedBox(height: 12),
                              Text(_consigne, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 16),
                              if (_type == TypeSecret.pin) _pastilles(schema),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 40,
                                child: Center(
                                  child: _attente != null
                                      ? Text(t('verrou_bloque').replaceAll('{duree}', t.duree(_attente!)), textAlign: TextAlign.center, style: TextStyle(color: schema.error))
                                      : _message != null
                                          ? Text(_message!, textAlign: TextAlign.center, style: TextStyle(color: schema.error))
                                          : const SizedBox.shrink(),
                                ),
                              ),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: _type == TypeSecret.pin ? _pave() : _PadSchema(key: ValueKey<String>('${_phase.name}${_premier == null}$_occupe'), surFin: _schemaFini),
                              ),
                              if (_phase == _Phase.ouverture) ...<Widget>[
                                const SizedBox(height: 12),
                                if (_boutonBio)
                                  IconButton.filledTonal(
                                    iconSize: 32,
                                    tooltip: t('verrou_bio_bouton'),
                                    icon: const Icon(Icons.fingerprint),
                                    onPressed: _occupe ? null : _ouvrirParBiometrie,
                                  ),
                                TextButton(onPressed: _codeOublie, child: Text(t('verrou_oublie'))),
                              ],
                            ],
                          ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _choixType() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(t('verrou_choisir_type'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 20),
        FilledButton.icon(
          icon: const Icon(Icons.dialpad),
          label: Text(t('verrou_pin')),
          onPressed: () => setState(() {
            _type = TypeSecret.pin;
            _phase = _Phase.creation;
          }),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.pattern),
          label: Text(t('verrou_schema')),
          onPressed: () => setState(() {
            _type = TypeSecret.schema;
            _phase = _Phase.creation;
          }),
        ),
      ],
    );
  }

  Widget _pastilles(ColorScheme schema) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          for (var i = 0; i < 4; i++)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 8),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < _saisie.length ? schema.primary : null,
                border: Border.all(color: schema.primary, width: 2),
              ),
            ),
        ],
      );

  Widget _pave() {
    Widget touche(String c) => Padding(
          padding: const EdgeInsets.all(6),
          child: SizedBox(
            width: 72,
            height: 56,
            child: OutlinedButton(onPressed: _occupe || _attente != null ? null : () => _chiffre(c), child: Text(c, style: const TextStyle(fontSize: 22))),
          ),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final ligne in const <List<String>>[<String>['1', '2', '3'], <String>['4', '5', '6'], <String>['7', '8', '9']])
          Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[for (final c in ligne) touche(c)]),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const SizedBox(width: 84, height: 68),
            touche('0'),
            SizedBox(width: 84, height: 68, child: IconButton(icon: const Icon(Icons.backspace_outlined), onPressed: _effacerChiffre)),
          ],
        ),
      ],
    );
  }
}

/// Grille de 3 x 3 points que l'on relie du doigt ; rend la liste des points touchés (0 à 8, ligne par ligne) quand le doigt se lève.
class _PadSchema extends StatefulWidget {
  const _PadSchema({super.key, required this.surFin});

  final void Function(List<int> points) surFin;

  @override
  State<_PadSchema> createState() => _EtatPadSchema();
}

class _EtatPadSchema extends State<_PadSchema> {
  static const double _taille = 240;
  final List<int> _points = <int>[];
  Offset? _doigt;

  Offset _centre(int i) => Offset(_taille / 6 + (i % 3) * _taille / 3, _taille / 6 + (i ~/ 3) * _taille / 3);

  void _toucher(Offset p) {
    _doigt = p;
    for (var i = 0; i < 9; i++) {
      if ((p - _centre(i)).distance < _taille / 8 && !_points.contains(i)) _points.add(i);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final couleur = Theme.of(context).colorScheme.primary;
    return GestureDetector(
      onPanStart: (d) => _toucher(d.localPosition),
      onPanUpdate: (d) => _toucher(d.localPosition),
      onPanEnd: (_) {
        final p = List<int>.of(_points);
        setState(() {
          _points.clear();
          _doigt = null;
        });
        widget.surFin(p);
      },
      child: SizedBox(
        width: _taille,
        height: _taille,
        child: CustomPaint(painter: _PeintreSchema(points: List<int>.of(_points), doigt: _doigt, couleur: couleur, centre: _centre)),
      ),
    );
  }
}

class _PeintreSchema extends CustomPainter {
  _PeintreSchema({required this.points, required this.doigt, required this.couleur, required this.centre});

  final List<int> points;
  final Offset? doigt;
  final Color couleur;
  final Offset Function(int) centre;

  @override
  void paint(Canvas canvas, Size size) {
    final trait = Paint()
      ..color = couleur
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i < points.length; i++) {
      canvas.drawLine(centre(points[i - 1]), centre(points[i]), trait);
    }
    if (points.isNotEmpty && doigt != null) canvas.drawLine(centre(points.last), doigt!, trait..color = couleur.withValues(alpha: 0.5));
    for (var i = 0; i < 9; i++) {
      final actif = points.contains(i);
      canvas.drawCircle(centre(i), actif ? 12 : 8, Paint()..color = actif ? couleur : couleur.withValues(alpha: 0.35));
    }
  }

  @override
  bool shouldRepaint(_PeintreSchema ancien) => true;
}
