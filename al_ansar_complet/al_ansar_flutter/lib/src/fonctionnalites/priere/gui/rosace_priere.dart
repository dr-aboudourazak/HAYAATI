import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hayaati_ui/hayaati_ui.dart' show CharteHayaati;

import '../../../commun/core/i18n.dart';
import '../core/alarmes_priere.dart';
import '../core/pilote_cap.dart';
import '../core/situation_priere.dart';
import 'horloge_directe.dart';
import 'suivi_cap.dart';

/// Le second design de l'écran Prière : la rosace, comme dans l'ancienne page, retravaillée.
///
/// Au centre, la boussole (disque, étoile, lettres des points cardinaux) avec l'heure exacte en direct ; autour, six branches à 0°, 60°…
/// 300° : Fajr, le lever du soleil, Dhuhr, Asr, Maghrib, Isha. Chaque branche est un cercle (nom, heure, haut-parleur) relié à la boussole
/// par un cône dégradé. Toucher un cercle active ou coupe l'alarme de cette prière : cône et cercle passent de la couleur terre cuite
/// au gris. Le disque, l'aiguille et le cube de la Kaaba tournent d'un bloc avec le téléphone ; les branches restent fixes. La
/// prochaine prière respire doucement. Quand on fait face à la Qibla, l'aiguille et un halo passent au vert et [surAlignement] est
/// appelé une fois (la vibration).
///
/// Les proportions viennent de l'ancienne page (cadran de 340, boussole de 150, branches en cercles reliés par des cônes), resserrées pour
/// que le cube de la Kaaba ne chevauche plus un cercle quand l'aiguille pointe vers une branche : branches à 112 du centre, cercles de 64,
/// cônes de 92 sur 38 de large, orbite de la Kaaba à 156, halo à 168. Le tout est mis à l'échelle de [taille].
class RosacePriere extends StatefulWidget {
  const RosacePriere({
    super.key,
    required this.situation,
    required this.alarmes,
    required this.t,
    required this.surBasculerAlarme,
    required this.latitude,
    required this.longitude,
    this.cap,
    this.surAlignement,
    this.taille = 340,
  });

  final SituationPriere situation;
  final ReglagesAlarmes alarmes;
  final Textes t;

  /// Appelé avec la clé (fajr, sunrise, dhuhr, asr, maghrib, isha) quand la personne touche une branche.
  final void Function(String cle) surBasculerAlarme;
  final double latitude;
  final double longitude;
  final Stream<LectureCap>? cap;
  final void Function()? surAlignement;
  final double taille;

  @override
  State<RosacePriere> createState() => _EtatRosacePriere();
}

/// Les six branches : clé et angle (0 = haut, sens horaire), dans l'ordre de l'ancienne page.
const List<(String, double)> _branches = <(String, double)>[
  ('fajr', 0),
  ('sunrise', 60),
  ('dhuhr', 120),
  ('asr', 180),
  ('maghrib', 240),
  ('isha', 300),
];

class _EtatRosacePriere extends State<RosacePriere> with SingleTickerProviderStateMixin {
  late final AnimationController _pouls;
  late final SuiviCap _suivi;

  @override
  void initState() {
    super.initState();
    _pouls = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat(reverse: true);
    _suivi = SuiviCap(
      latitude: widget.latitude,
      longitude: widget.longitude,
      surChangement: () {
        if (mounted) setState(() {});
      },
      surAlignement: () => widget.surAlignement?.call(),
    )..ecouter(widget.cap);
  }

  @override
  void didUpdateWidget(RosacePriere ancien) {
    super.didUpdateWidget(ancien);
    _suivi.latitude = widget.latitude;
    _suivi.longitude = widget.longitude;
    if (ancien.cap != widget.cap) _suivi.ecouter(widget.cap);
  }

  @override
  void dispose() {
    _suivi.annuler();
    _pouls.dispose();
    super.dispose();
  }

  String _heure(String cle) {
    final h = widget.situation.horaires;
    return cle == 'sunrise' ? h.lever : (h.toMap()[cle] ?? '--:--');
  }

  @override
  Widget build(BuildContext context) {
    final ch = CharteHayaati.of(context);
    final t = widget.t;
    final theme = Theme.of(context).textTheme;
    final echelle = widget.taille / 340.0;
    final qibla = _suivi.qibla;
    final aligne = _suivi.aligne;
    final prochaine = widget.situation.prochaine?.cle;
    final info = t('priere_info_distance').replaceAll('{cap}', qibla.round().toString()).replaceAll('{distance}', _suivi.distanceKm.round().toString());

    final couleursCones = <Color>[
      for (final b in _branches) widget.alarmes[b.$1].actif ? (b.$1 == prochaine ? ch.terracottaFonce : ch.terracotta) : ch.grisClair,
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Semantics(
          label: '${t('priere_qibla')} : $info',
          child: SizedBox(
            width: widget.taille,
            height: widget.taille,
            child: AnimatedBuilder(
              animation: _pouls,
              builder: (context, _) {
                final pouls = _pouls.value;
                return Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _PeintreFondRosace(
                          echelle: echelle,
                          couleursCones: couleursCones,
                          ornement: ch.ocre,
                          halo: aligne ? ch.vertSucces : ch.ocreClair,
                          aligne: aligne,
                          pouls: pouls,
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _PeintreCompas(
                          echelle: echelle,
                          qibla: qibla,
                          cap: _suivi.cap,
                          fond: ch.sable,
                          contour: aligne ? ch.vertSucces : ch.ocre,
                          trait: ch.ocreClair,
                          nord: ch.rougeErreur,
                          aiguille: aligne ? ch.vertSucces : ch.terracotta,
                          kaaba: ch.texteFonce,
                          texte: ch.texteFonce,
                          lettres: <String>[t('priere_point_nord'), t('priere_point_est'), t('priere_point_sud'), t('priere_point_ouest')],
                        ),
                      ),
                    ),
                    for (final b in _branches) _branche(ch, b.$1, b.$2, echelle, pouls, prochaine == b.$1),
                    Center(
                      child: Container(
                        width: 78 * echelle,
                        height: 78 * echelle,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: ch.blanc,
                          border: Border.all(color: aligne ? ch.vertSucces : ch.ocre, width: 2),
                        ),
                        child: Center(
                          child: HorlogeDirecte(couleurHeure: ch.texteFonce, couleurSecondes: ch.grisTexte, tailleHeure: 22 * echelle),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(info, textAlign: TextAlign.center, style: theme.bodyMedium?.copyWith(color: ch.texteFonce)),
        const SizedBox(height: 4),
        if (aligne)
          Text(t('priere_aligne'), textAlign: TextAlign.center, style: theme.titleSmall?.copyWith(color: ch.vertSucces, fontWeight: FontWeight.bold))
        else if (_suivi.perturbe)
          Text(t('priere_champ_perturbe'), textAlign: TextAlign.center, style: theme.bodySmall?.copyWith(color: ch.ambreAttente))
        else
          Text(
            _suivi.cap == null ? t('priere_note_pc') : t('priere_note_magnetique'),
            textAlign: TextAlign.center,
            style: theme.bodySmall?.copyWith(color: ch.grisTexte),
          ),
      ],
    );
  }

  Widget _branche(CharteHayaati ch, String cle, double angle, double echelle, double pouls, bool prochaine) {
    final t = widget.t;
    final actif = widget.alarmes[cle].actif;
    final diametre = 64 * echelle;
    final rayon = 112 * echelle;
    final a = angle * math.pi / 180.0;
    final cx = widget.taille / 2 + rayon * math.sin(a);
    final cy = widget.taille / 2 - rayon * math.cos(a);
    final faite = widget.situation.etats[cle] == EtatPriere.faite;
    final nom = t('priere_$cle');
    final heure = _heure(cle);
    final couleurTexte = actif ? ch.blanc : ch.grisTexte;
    return Positioned(
      left: cx - diametre / 2,
      top: cy - diametre / 2,
      width: diametre,
      height: diametre,
      child: Semantics(
        button: true,
        label: '$nom $heure, ${actif ? t('priere_alarme_active') : t('priere_alarme_inactive')}',
        child: GestureDetector(
          onTap: () => widget.surBasculerAlarme(cle),
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: actif ? ch.terracotta : ch.grisClair,
                  border: Border.all(color: prochaine ? ch.ocreFonce : ch.ocre, width: prochaine ? 2.5 + 2.5 * pouls : 2),
                ),
                child: Padding(
                  padding: EdgeInsets.all(5 * echelle),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(nom, style: TextStyle(fontSize: 10, color: couleurTexte)),
                        Text(heure, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: couleurTexte)),
                        Icon(actif ? Icons.volume_up : Icons.volume_off, size: 14, color: couleurTexte),
                      ],
                    ),
                  ),
                ),
              ),
              if (faite)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Icon(Icons.check_circle, size: 18 * echelle, color: ch.vertSucces),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Offset _point(Offset centre, double r, double degres) {
  final a = degres * math.pi / 180.0;
  return Offset(centre.dx + r * math.sin(a), centre.dy - r * math.cos(a));
}

/// Fond fixe : halo, ornements entre les branches et cônes dégradés vers les six cercles.
class _PeintreFondRosace extends CustomPainter {
  const _PeintreFondRosace({
    required this.echelle,
    required this.couleursCones,
    required this.ornement,
    required this.halo,
    required this.aligne,
    required this.pouls,
  });

  final double echelle;
  final List<Color> couleursCones;
  final Color ornement;
  final Color halo;
  final bool aligne;
  final double pouls;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.height / 2);
    final s = echelle;

    // Halo : fin quand rien ne se passe, épais et qui respire quand on fait face à la Qibla.
    canvas.drawCircle(
      centre,
      168 * s,
      Paint()
        ..color = halo
        ..style = PaintingStyle.stroke
        ..strokeWidth = aligne ? 4 + 3 * pouls : 1.5,
    );

    // Ornements : un pétale entre deux branches voisines.
    final petale = Paint()
      ..color = ornement
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (var i = 0; i < 6; i++) {
      final milieu = i * 60.0 + 30.0;
      final trace = Path()
        ..moveTo(_point(centre, 80 * s, milieu).dx, _point(centre, 80 * s, milieu).dy)
        ..quadraticBezierTo(_point(centre, 116 * s, milieu - 13).dx, _point(centre, 116 * s, milieu - 13).dy, _point(centre, 142 * s, milieu).dx, _point(centre, 142 * s, milieu).dy)
        ..quadraticBezierTo(_point(centre, 116 * s, milieu + 13).dx, _point(centre, 116 * s, milieu + 13).dy, _point(centre, 80 * s, milieu).dx, _point(centre, 80 * s, milieu).dy);
      canvas.drawPath(trace, petale);
    }

    // Cônes : du centre vers chaque cercle, transparents au centre et pleins vers le cercle.
    final longueur = 92 * s;
    for (var i = 0; i < 6; i++) {
      final angle = i * 60.0;
      final a = angle * math.pi / 180.0;
      final couleur = couleursCones[i];
      final fin = _point(centre, longueur, angle);
      final bord = Offset(math.cos(a), math.sin(a)); // perpendiculaire à la direction
      final gauche = Offset(fin.dx - bord.dx * 19 * s, fin.dy - bord.dy * 19 * s);
      final droite = Offset(fin.dx + bord.dx * 19 * s, fin.dy + bord.dy * 19 * s);
      final bout = _point(centre, longueur + 13 * s, angle);
      final cone = Path()
        ..moveTo(centre.dx, centre.dy)
        ..lineTo(gauche.dx, gauche.dy)
        ..quadraticBezierTo(bout.dx, bout.dy, droite.dx, droite.dy)
        ..close();
      final pinceau = Paint()
        ..shader = LinearGradient(
          begin: Alignment.center,
          end: Alignment(math.sin(a), -math.cos(a)),
          colors: <Color>[Colors.transparent, couleur],
        ).createShader(Rect.fromCircle(center: centre, radius: longueur + 13 * s));
      canvas.drawPath(cone, pinceau);
    }
  }

  @override
  bool shouldRepaint(_PeintreFondRosace ancien) =>
      ancien.echelle != echelle || ancien.aligne != aligne || ancien.pouls != pouls || ancien.halo != halo || ancien.couleursCones != couleursCones;
}

/// Le bloc qui tourne : disque de la boussole (étoile à huit branches, lettres des points cardinaux), aiguille et cube de la Kaaba.
class _PeintreCompas extends CustomPainter {
  const _PeintreCompas({
    required this.echelle,
    required this.qibla,
    required this.cap,
    required this.fond,
    required this.contour,
    required this.trait,
    required this.nord,
    required this.aiguille,
    required this.kaaba,
    required this.texte,
    required this.lettres,
  });

  final double echelle;
  final double qibla;
  final double? cap;
  final Color fond;
  final Color contour;
  final Color trait;
  final Color nord;
  final Color aiguille;
  final Color kaaba;
  final Color texte;

  /// Nord, est, sud, ouest.
  final List<String> lettres;

  @override
  void paint(Canvas canvas, Size size) {
    final s = echelle;
    final centre = Offset(size.width / 2, size.height / 2);
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.rotate(-(cap ?? 0) * math.pi / 180.0);
    const origine = Offset.zero;

    // Disque.
    canvas.drawCircle(origine, 75 * s, Paint()..color = fond);
    canvas.drawCircle(
      origine,
      75 * s,
      Paint()
        ..color = contour
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.drawCircle(
      origine,
      42 * s,
      Paint()
        ..color = trait
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // Croix et étoile à huit branches.
    final fin = Paint()
      ..color = trait
      ..strokeWidth = 1.2;
    for (var i = 0; i < 8; i++) {
      final longueur = i.isEven ? 73 * s : 56 * s;
      canvas.drawLine(origine, _point(origine, longueur, i * 45.0), fin);
    }

    // Repère du nord : petit triangle plein contre le bord.
    final triangle = Path()
      ..moveTo(0, -(72 * s))
      ..lineTo(-5 * s, -(60 * s))
      ..lineTo(5 * s, -(60 * s))
      ..close();
    canvas.drawPath(triangle, Paint()..color = nord);

    // Lettres N, E, S, O : elles tournent avec le disque, comme sur une vraie rose des vents.
    for (var i = 0; i < 4; i++) {
      _lettre(canvas, lettres[i], _point(origine, 56 * s, i * 90.0), i * 90.0, i == 0 ? nord : texte, 12 * s);
    }

    // Aiguille : du bord du disque jusqu'au cube de la Kaaba, en orbite au-delà des cercles.
    final base = _point(origine, 78 * s, qibla);
    final pointe = _point(origine, 146 * s, qibla);
    final a = qibla * math.pi / 180.0;
    final perp = Offset(math.cos(a), math.sin(a));
    final fleche = Path()
      ..moveTo(pointe.dx, pointe.dy)
      ..lineTo(base.dx - perp.dx * 5 * s, base.dy - perp.dy * 5 * s)
      ..lineTo(base.dx + perp.dx * 5 * s, base.dy + perp.dy * 5 * s)
      ..close();
    canvas.drawPath(fleche, Paint()..color = aiguille);

    final orbite = _point(origine, 156 * s, qibla);
    canvas.save();
    canvas.translate(orbite.dx, orbite.dy);
    canvas.rotate(a);
    canvas.drawRect(Rect.fromCenter(center: origine, width: 20 * s, height: 20 * s), Paint()..color = kaaba);
    canvas.drawRect(Rect.fromCenter(center: Offset(0, -3 * s), width: 20 * s, height: 3.5 * s), Paint()..color = aiguille);
    canvas.restore();

    canvas.restore();
  }

  void _lettre(Canvas canvas, String lettre, Offset position, double degres, Color couleur, double taille) {
    final peintre = TextPainter(
      text: TextSpan(text: lettre, style: TextStyle(color: couleur, fontSize: taille, fontWeight: FontWeight.bold)),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.translate(position.dx, position.dy);
    canvas.rotate(degres * math.pi / 180.0);
    peintre.paint(canvas, Offset(-peintre.width / 2, -peintre.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PeintreCompas ancien) =>
      ancien.echelle != echelle || ancien.qibla != qibla || ancien.cap != cap || ancien.aiguille != aiguille || ancien.contour != contour;
}
