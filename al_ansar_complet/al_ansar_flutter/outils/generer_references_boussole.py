#!/usr/bin/env python3
"""
Génère test/fixtures/boussole_reference.json : des flux de capteurs rejoués dans le moteur Python (core/qibla_engine.py, avec la
logique d'appariement de gui/pages/page_priere.py), avec le cap obtenu après chaque lecture. Le test de parité
(test/fonctionnalites/priere/filtre_boussole_test.dart) rejoue les mêmes flux dans le port Dart et exige les mêmes caps.

Usage : python outils/generer_references_boussole.py --hayaati F:\\HAYAATI [--sortie test/fixtures/boussole_reference.json]

Les flux sont synthétiques et déterministes (graine fixe). Ils couvrent chaque branche du filtre : rotation continue avec passage du
nord, perturbation de véhicule, nouveau palier magnétique après un déplacement ou un étalonnage (geste en huit), secousse, capteurs
désynchronisés, lectures dégénérées, trou dans le gyroscope, et un flux aléatoire long.
"""
from __future__ import annotations

import argparse
import importlib.util
import json
import math
import random
import sys
from datetime import datetime, timedelta
from pathlib import Path

DEBUT = datetime(2026, 11, 21, 12, 0, 0)
SEUIL_DESYNCHRO_CAPTEURS_S = 0.10  # gui/pages/page_priere.py


def charger_moteur(hayaati: Path):
    chemin = hayaati / "core" / "qibla_engine.py"
    spec = importlib.util.spec_from_file_location("qibla_engine_ref", chemin)
    module = importlib.util.module_from_spec(spec)
    sys.modules["qibla_engine_ref"] = module
    spec.loader.exec_module(module)
    return module


def rejouer(moteur, evenements):
    """Rejoue les événements comme le fait page_priere.py : l'accéléromètre mémorise sa dernière lecture, le gyroscope intègre,
    le magnétomètre ignore la lecture si l'accéléromètre date de plus de SEUIL_DESYNCHRO_CAPTEURS_S."""
    filtre = moteur.FiltreBoussole()
    dernier_accel = (0.0, 0.0, 9.8)
    dernier_accel_t = None
    sorties = []
    for type_, t_ms, a, b, c in evenements:
        t = DEBUT + timedelta(milliseconds=t_ms)
        if type_ == "acc":
            dernier_accel = (a, b, c)
            dernier_accel_t = t
            sorties.append(None)
        elif type_ == "gyr":
            sorties.append(filtre.integrer_gyroscope(c, t))
        elif type_ == "mag":
            ecart = 0.0
            if dernier_accel_t is not None:
                ecart = abs((t - dernier_accel_t).total_seconds())
            if ecart > SEUIL_DESYNCHRO_CAPTEURS_S:
                sorties.append(None)
            else:
                ax, ay, az = dernier_accel
                sorties.append(filtre.calculer_cap(a, b, c, ax, ay, az))
        else:
            raise ValueError(type_)
    return sorties


def mag(cap_deg, intensite=30.0, mz=-20.0, bruit=0.0, rng=None):
    """Champ magnétique tel que, téléphone à plat, calculer_cap_boussole renvoie cap_deg (avant calibration)."""
    mx = intensite * math.cos(math.radians(cap_deg))
    my = intensite * math.sin(math.radians(cap_deg))
    if bruit and rng:
        mx += rng.uniform(-bruit, bruit)
        my += rng.uniform(-bruit, bruit)
    return mx, my, mz


def flux(duree_ms, cap_a, intensite_a, rng, gyro_dps=0.0, accel_decalage_ms=50, bruit=0.4):
    """Flux de base : magnétomètre toutes les 200 ms, accéléromètre toutes les 200 ms (décalé), gyroscope toutes les 40 ms.
    cap_a(t_ms) et intensite_a(t_ms) donnent le cap et l'intensité du champ à l'instant t_ms."""
    ev = []
    for t in range(0, duree_ms, 40):
        ev.append(("gyr", t, 0.0, 0.0, -math.radians(gyro_dps) + rng.uniform(-0.002, 0.002)))
    for t in range(0, duree_ms, 200):
        mx, my, mz = mag(cap_a(t), intensite_a(t), bruit=bruit, rng=rng)
        ev.append(("mag", t + 10, mx, my, mz))
        ev.append(("acc", t + 10 - accel_decalage_ms if t + 10 - accel_decalage_ms >= 0 else 0,
                   rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), 9.81 + rng.uniform(-0.1, 0.1)))
    ev.sort(key=lambda e: (e[1], {"acc": 0, "gyr": 1, "mag": 2}[e[0]]))
    return ev


def scenarios():
    rng = random.Random(20261121)
    s = []

    # 1. Rotation continue de 20°/s en partant de 340° : franchit le nord (359° vers 0°).
    s.append(("rotation_avec_passage_du_nord",
              flux(12000, lambda t: (340 + 20 * t / 1000.0) % 360, lambda t: 30.0, rng, gyro_dps=20.0)))

    # 2. Cap fixe à 100°, perturbation de véhicule de 4 s à 6 s : intensité x1,8 et direction fausse, puis retour à la normale.
    def cap_perturbe(t):
        return 250.0 if 4000 <= t < 6000 else 100.0
    def int_perturbe(t):
        return 54.0 if 4000 <= t < 6000 else 30.0
    s.append(("perturbation_vehicule", flux(10000, cap_perturbe, int_perturbe, rng)))

    # 3. Voyage ou étalonnage : l'intensité passe durablement de 30 à 50 µT (ratio 1,67) ; le filtre doit adopter le nouveau palier
    #    après 25 lectures écartées stables (environ 5 s), puis se recaler sur le magnétomètre.
    s.append(("nouveau_palier_apres_geste_en_huit",
              flux(14000, lambda t: 200.0, lambda t: 30.0 if t < 3000 else 50.0, rng, bruit=0.3)))

    # 4. Secousse : l'accélération sort de la bande 6 à 13,5 m/s² de 3 s à 5 s ; pas de recalage pendant ce temps.
    ev = flux(8000, lambda t: 60.0, lambda t: 30.0, rng)
    ev2 = []
    for type_, t, a, b, c in ev:
        if type_ == "acc" and 3000 <= t < 5000:
            a, b, c = rng.uniform(-12, 12), rng.uniform(-12, 12), rng.uniform(15, 25)
        ev2.append((type_, t, a, b, c))
    s.append(("secousse", ev2))

    # 5. Capteurs désynchronisés : l'accéléromètre arrive 150 ms avant chaque lecture du magnétomètre (au-delà de 0,10 s).
    s.append(("desynchronisation", flux(6000, lambda t: 45.0, lambda t: 30.0, rng, accel_decalage_ms=150)))

    # 6. Cas dégénérés : gyroscope avant toute lecture magnétique ; magnétomètre sans accéléromètre (valeur par défaut) ;
    #    accélération nulle ; champ parallèle à la gravité ; trous de 700 ms et de 500 ms exactement dans le gyroscope (intégration sautée).
    ev = [("gyr", 0, 0, 0, 0.3), ("gyr", 40, 0, 0, 0.3), ("mag", 100, 20.0, 10.0, -15.0), ("gyr", 120, 0, 0, 0.3),
          ("gyr", 160, 0, 0, 0.3), ("acc", 200, 0.0, 0.0, 0.0), ("mag", 210, 18.0, 12.0, -14.0),
          ("acc", 400, 0.0, 0.0, 9.8), ("mag", 410, 0.0, 0.0, -30.0),
          ("gyr", 440, 0, 0, 0.5), ("gyr", 1140, 0, 0, 0.5), ("gyr", 1180, 0, 0, 0.5),
          ("mag", 1200, 15.0, -25.0, -10.0), ("gyr", 1220, 0, 0, -0.4),
          # intervalles limites du gyroscope : exactement 0,5 s (sauté), puis 0,499 s (intégré), puis 20 ms
          ("gyr", 1720, 0, 0, 0.9), ("gyr", 2219, 0, 0, 0.9), ("gyr", 2239, 0, 0, -0.7)]
    s.append(("cas_degeneres", ev))

    # 7. Téléphone incliné (accéléromètre non vertical) en rotation lente.
    ev = flux(9000, lambda t: (10 + 8 * t / 1000.0) % 360, lambda t: 31.0, rng, gyro_dps=8.0)
    ev3 = []
    for type_, t, a, b, c in ev:
        if type_ == "acc":
            a, b, c = 3.0 + rng.uniform(-0.1, 0.1), -2.0 + rng.uniform(-0.1, 0.1), 9.0 + rng.uniform(-0.1, 0.1)
        ev3.append((type_, t, a, b, c))
    s.append(("telephone_incline", ev3))

    # 8. Long flux aléatoire : types, valeurs et cadences quelconques (intensités de 10 à 80 µT, accélérations de 0 à 20 m/s²).
    ev = []
    t = 0
    for _ in range(900):
        t += rng.choice([10, 20, 40, 40, 40, 90, 200])
        type_ = rng.choice(["gyr", "gyr", "gyr", "mag", "mag", "acc", "acc"])
        if type_ == "gyr":
            ev.append(("gyr", t, 0.0, 0.0, rng.uniform(-1.5, 1.5)))
        elif type_ == "mag":
            ev.append(("mag", t, rng.uniform(-60, 60), rng.uniform(-60, 60), rng.uniform(-60, 60)))
        else:
            ev.append(("acc", t, rng.uniform(-9, 9), rng.uniform(-9, 9), rng.uniform(-3, 14)))
    s.append(("flux_aleatoire", ev))
    return s


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--hayaati", required=True, help="dossier qui contient core\\qibla_engine.py")
    ap.add_argument("--sortie", default=str(Path(__file__).resolve().parent.parent / "test" / "fixtures" / "boussole_reference.json"))
    a = ap.parse_args()
    moteur = charger_moteur(Path(a.hayaati))
    resultat = {
        "constantes": {
            "decalage": moteur.DECALAGE_CALIBRATION_DEG,
            "inverser": moteur.INVERSER_SENS_ROTATION,
            "signe_gyro_z": moteur.SIGNE_GYRO_Z,
        },
        "scenarios": [],
    }
    for nom, evenements in scenarios():
        sorties = rejouer(moteur, evenements)
        resultat["scenarios"].append({"nom": nom, "evenements": [list(e) for e in evenements], "sorties": sorties})
    chemin = Path(a.sortie)
    chemin.parent.mkdir(parents=True, exist_ok=True)
    chemin.write_text(json.dumps(resultat, ensure_ascii=False), encoding="utf-8")
    total = sum(len(sc["evenements"]) for sc in resultat["scenarios"])
    non_nuls = sum(1 for sc in resultat["scenarios"] for v in sc["sorties"] if v is not None)
    print(f"{len(resultat['scenarios'])} scénarios, {total} lectures dont {non_nuls} avec un cap -> {chemin}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
