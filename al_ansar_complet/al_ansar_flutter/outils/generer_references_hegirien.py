"""
Génère test/fixtures/hegirien_reference.json à partir de core/time_engine.py de HAYAATI : conversions grégorien -> hégirien (avec
ajustements), âges, événements, liste des événements d'un mois. Référence de parité du calendrier Dart
(lib/src/fonctionnalites/priere/core/calendrier_hegirien.dart).

    python outils/generer_references_hegirien.py --hayaati "F:\\HAYAATI-main"        (dossier qui contient core/time_engine.py)
"""
from __future__ import annotations

import argparse
import importlib.util
import json
import sys
from datetime import date, timedelta
from pathlib import Path


def charger(chemin: Path):
    spec = importlib.util.spec_from_file_location("time_engine_ref", chemin)
    mod = importlib.util.module_from_spec(spec)
    sys.modules["time_engine_ref"] = mod
    spec.loader.exec_module(mod)
    return mod


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--hayaati", required=True)
    ap.add_argument("--sortie", default=str(Path(__file__).resolve().parent.parent / "test" / "fixtures" / "hegirien_reference.json"))
    a = ap.parse_args()
    te = charger(Path(a.hayaati) / "core" / "time_engine.py")

    conversions = []  # [a, m, j, ajustement, annee_h, mois_h, jour_h]

    def ajouter(d: date, adj: int):
        h = te.gregorien_vers_hegiri(d.year, d.month, d.day, adj)
        conversions.append([d.year, d.month, d.day, adj, h["annee"], h["mois_num"], h["jour"]])

    d = date(1990, 1, 1)
    while d <= date(2070, 12, 31):          # un jour sur sept sur 80 ans
        ajouter(d, 0)
        d += timedelta(days=7)
    d = date(2026, 1, 1)
    while d <= date(2028, 12, 31):          # tous les jours sur trois ans, avec tous les ajustements
        for adj in (-3, -2, -1, 0, 1, 2, 3):  # -3 et 3 : bornés à -2 et 2
            ajouter(d, adj)
        d += timedelta(days=1)
    for d in (date(2000, 1, 1), date(1999, 12, 31), date(2024, 2, 29), date(2025, 3, 1), date(2025, 2, 28), date(622, 7, 19), date(1900, 3, 1)):
        for adj in (0, 2):
            ajouter(d, adj)

    evenements = [[m, j, te.obtenir_evenement_hegiri(m, j)] for m in range(1, 13) for j in range(1, 31)]

    ages = []
    for naissance, auj, adj in (("1990-05-17", date(2026, 11, 19), 0), ("2000-01-01", date(2026, 1, 1), 1), ("2020-02-29", date(2026, 11, 19), -1),
                                ("1985-12-31", date(2026, 6, 15), 2), ("2026-11-19", date(2026, 11, 19), 0)):
        h_n = te.gregorien_vers_hegiri(*map(int, naissance.split("-")), ajustement_fiqh=0)
        h_a = te.gregorien_vers_hegiri(auj.year, auj.month, auj.day, ajustement_fiqh=adj)
        age = h_a["annee"] - h_n["annee"]
        if h_a["mois_num"] < h_n["mois_num"] or (h_a["mois_num"] == h_n["mois_num"] and h_a["jour"] < h_n["jour"]):
            age -= 1
        ages.append({"naissance": naissance, "aujourdhui": auj.isoformat(), "ajustement": adj, "age": max(0, age)})

    # liste des événements d'un mois : recalculée ici comme page_priere._obtenir_evenements_mois_hegiri_courant, avec un « aujourd'hui » donné
    def evenements_du_mois(auj: date, adj: int):
        h_auj = te.gregorien_vers_hegiri(auj.year, auj.month, auj.day, adj)
        d = auj
        while True:
            h = te.gregorien_vers_hegiri(d.year, d.month, d.day, adj)
            if h["mois_num"] != h_auj["mois_num"] or h["annee"] != h_auj["annee"]:
                d = d + timedelta(days=1)
                break
            d = d - timedelta(days=1)
        sortie = []
        for _ in range(32):
            h = te.gregorien_vers_hegiri(d.year, d.month, d.day, adj)
            if h["mois_num"] != h_auj["mois_num"] or h["annee"] != h_auj["annee"]:
                break
            cle = te.obtenir_evenement_hegiri(h["mois_num"], h["jour"])
            if cle:
                sortie.append([cle, d.isoformat(), h["jour"], h["mois_num"], h["annee"]])
            d = d + timedelta(days=1)
        return sortie

    mois = [{"aujourdhui": a_.isoformat(), "ajustement": adj, "evenements": evenements_du_mois(a_, adj)}
            for a_, adj in ((date(2026, 11, 19), 0), (date(2027, 3, 1), 0), (date(2026, 5, 20), 0), (date(2026, 5, 20), 2), (date(2026, 2, 25), -1),
                            (date(2026, 6, 10), 0), (date(2026, 6, 25), 1),
                            # lot F3 : mois qui contiennent les grandes dates ajoutées (Muharram, Ramadan, Shawwal)
                            (date(2026, 6, 20), 0), (date(2027, 2, 12), 0), (date(2027, 2, 25), 0), (date(2027, 2, 25), -2),
                            (date(2027, 3, 12), 0), (date(2027, 3, 28), 1))]
    Path(a.sortie).write_text(json.dumps({"conversions": conversions, "evenements": evenements, "ages": ages, "mois": mois},
                                         ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"{len(conversions)} conversions, {len(ages)} âges, {len(mois)} mois -> {a.sortie}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
