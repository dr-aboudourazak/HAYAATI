import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hayaati_ui/hayaati_ui.dart' show CharteHayaati;

import '../../../commun/core/i18n.dart';
import '../core/pilote_cap.dart';
import 'horloge_directe.dart';
import 'suivi_cap.dart';

/// La boussole Qibla : un disque dont l'aiguille pointe vers la Kaaba, avec l'heure exacte en direct en son centre.
///
/// [cap] est le flux des caps déjà fusionnés (accéléromètre, magnétomètre, gyroscope : voir [PiloteCap]), en degrés depuis le nord
/// MAGNÉTIQUE ; une lecture sans cap signale un capteur absent. Le flux est écouté tant que la boussole est affichée. Sans flux, le
/// disque reste orienté nord en haut et l'aiguille indique la direction de la qibla. Avec un flux, le disque tourne et l'aiguille se
/// tourne vers la qibla : elle pointe vers le haut de l'écran quand on fait face à la Kaaba (l'aiguille et le disque deviennent verts et
/// [surAlignement] est appelé une fois : c'est lui qui fait vibrer le téléphone). Aucun lissage n'est ajouté ici : le filtre fusionné
/// s'en charge déjà. Quand le champ magnétique est perturbé depuis plus de 2 s, un conseil remplace la note (s'éloigner des masses
/// métalliques, ou dessiner un 8 avec le téléphone).
class BoussoleQibla extends StatefulWidget {
  const BoussoleQibla({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.t,
    this.cap,
    this.surAlignement,
    this.taille = 260,
  });

  final double latitude;
  final double longitude;
  final Textes t;
  final Stream<LectureCap>? cap;

  /// Appelé une fois à chaque alignement avec la Qibla (la vibration).
  final void Function()? surAlignement;
  final double taille;

  @override
  State<BoussoleQibla> createState() => _EtatBoussoleQibla();
}

class _EtatBoussoleQibla extends State<BoussoleQibla> {
  late final SuiviCap _suivi;

  @override
  void initState() {
    super.initState();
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
  void didUpdateWidget(BoussoleQibla ancien) {
    super.didUpdateWidget(ancien);
    _suivi.latitude = widget.latitude;
    _suivi.longitude = widget.longitude;
    if (ancien.cap != widget.cap) _suivi.ecouter(widget.cap);
  }

  @override
  void dispose() {
    _suivi.annuler();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ch = CharteHayaati.of(context);
    final t = widget.t;
    final qibla = _suivi.qibla;
    final cap = _suivi.cap;
    final aligne = _suivi.aligne;
    final info = t('priere_info_distance').replaceAll('{cap}', qibla.round().toString()).replaceAll('{distance}', _suivi.distanceKm.round().toString());
    final theme = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Semantics(
          label: '${t('priere_qibla')} : $info',
          child: SizedBox(
            width: widget.taille,
            height: widget.taille,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                Positioned.fill(
                  child: CustomPaint(
                    painter: _PeintreBoussole(
                      qibla: qibla,
                      cap: cap,
                      aligne: aligne,
                      fond: ch.blanc,
                      trait: ch.vertProfond,
                      nord: ch.rougeErreur,
                      aiguille: aligne ? ch.vertSucces : ch.terracotta,
                      kaaba: ch.texteFonce,
                    ),
                  ),
                ),
                // L'heure exacte au centre, sur un petit disque qui cache le départ de l'aiguille.
                Container(
                  width: widget.taille * 0.34,
                  height: widget.taille * 0.34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ch.blanc,
                    border: Border.all(color: aligne ? ch.vertSucces : ch.vertProfond, width: 2),
                  ),
                  child: Center(
                    child: HorlogeDirecte(couleurHeure: ch.texteFonce, couleurSecondes: ch.grisTexte, tailleHeure: widget.taille * 0.085),
                  ),
                ),
              ],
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
            cap == null ? t('priere_note_pc') : t('priere_note_magnetique'),
            textAlign: TextAlign.center,
            style: theme.bodySmall?.copyWith(color: ch.grisTexte),
          ),
      ],
    );
  }
}

/// Point à la distance [r] du centre, dans la direction [degres] (0 = haut, sens horaire).
Offset _point(double r, double degres) {
  final a = degres * math.pi / 180.0;
  return Offset(r * math.sin(a), -r * math.cos(a));
}

class _PeintreBoussole extends CustomPainter {
  const _PeintreBoussole({
    required this.qibla,
    required this.cap,
    required this.aligne,
    required this.fond,
    required this.trait,
    required this.nord,
    required this.aiguille,
    required this.kaaba,
  });

  final double qibla;
  final double? cap;
  final bool aligne;
  final Color fond;
  final Color trait;
  final Color nord;
  final Color aiguille;
  final Color kaaba;

  @override
  void paint(Canvas canvas, Size size) {
    final rayon = math.min(size.width, size.height) / 2 - 4;
    final centre = Offset(size.width / 2, size.height / 2);

    canvas.drawCircle(centre, rayon, Paint()..color = fond);
    canvas.drawCircle(
      centre,
      rayon,
      Paint()
        ..color = aligne ? aiguille : trait
        ..style = PaintingStyle.stroke
        ..strokeWidth = aligne ? 6 : 3,
    );

    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.rotate(-(cap ?? 0) * math.pi / 180.0);

    // Graduations tous les 5 degrés, plus longues aux quatre points cardinaux.
    final graduation = Paint()..color = trait;
    for (var degres = 0; degres < 360; degres += 5) {
      final cardinal = degres % 90 == 0;
      graduation.strokeWidth = cardinal ? 3 : 1.5;
      canvas.drawLine(_point(rayon - (cardinal ? 18 : 9), degres.toDouble()), _point(rayon - 2, degres.toDouble()), graduation);
    }

    // Repère du nord : triangle plein.
    final triangle = Path()
      ..moveTo(0, -(rayon - 22))
      ..lineTo(-8, -(rayon - 42))
      ..lineTo(8, -(rayon - 42))
      ..close();
    canvas.drawPath(triangle, Paint()..color = nord);

    // Aiguille vers la qibla, terminée par un petit cube (la Kaaba).
    final bout = _point(rayon * 0.66, qibla);
    canvas.drawLine(
      Offset.zero,
      bout,
      Paint()
        ..color = aiguille
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    canvas.save();
    canvas.translate(bout.dx, bout.dy);
    canvas.rotate(qibla * math.pi / 180.0);
    canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: 24, height: 24), Paint()..color = kaaba);
    canvas.drawRect(Rect.fromCenter(center: const Offset(0, -4), width: 24, height: 4), Paint()..color = aiguille);
    canvas.restore();

    canvas.drawCircle(Offset.zero, 6, Paint()..color = trait);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PeintreBoussole ancien) =>
      ancien.qibla != qibla || ancien.cap != cap || ancien.aligne != aligne || ancien.fond != fond || ancien.trait != trait;
}
