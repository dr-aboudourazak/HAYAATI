"""
MOTEUR TEMPOREL ISLAMIQUE DYNAMIQUE (TIME_ENGINE.PY)
Version 5.5 - Intégration de l'ajustement visuel de terrain.
"""
from datetime import datetime, date, timedelta

# Noms des 12 mois sacrés et lunaires de l'année hégirienne
MOIS_HEGIRIENS = [
    "Muharram", "Safar", "Rabi' al-Awwal", "Rabi' al-Thani",
    "Jumada al-Awwal", "Jumada al-Thani", "Rajab", "Sha'ban",
    "Ramadan", "Shawwal", "Dhu al-Qa'dah", "Dhu al-Hijjah"
]

def gregorien_vers_hegiri(annee, mois, jour, ajustement_fiqh=0):
    """
    Convertit une date grégorienne en date hégirienne.
    ajustement_fiqh : entier entre -2 et +2 jours (saisi IHM)
    pour synchroniser sur l'observation réelle du croissant.
    """
    # 🎯 SÉCURISATION DU PARAMÈTRE : Forçage des limites du Fiqh
    try:
        delta_jours = int(ajustement_fiqh or 0)
    except Exception:
        delta_jours = 0
        
    if delta_jours > 2: delta_jours = 2
    if delta_jours < -2: delta_jours = -2

    date_civile = date(annee, mois, jour)
    if delta_jours != 0:
        date_civile = date_civile + timedelta(days=delta_jours)
        
    g_annee = date_civile.year
    g_mois = date_civile.month
    g_jour = date_civile.day

    if g_mois <= 2:
        g_annee -= 1
        g_mois += 12
        
    A = int(g_annee / 100)
    B = 2 - A + int(A / 4)
    
    # Calcul du Jour Julien (JD)
    jd = int(365.25 * (g_annee + 4716)) + int(30.6001 * (g_mois + 1)) + g_jour + B - 1524.5
    
    # Constantes d'alignement avec l'époque de l'Hégire
    jd_epoch = 1948439.5
    jours_ecoules = jd - jd_epoch
    
    # Calcul de l'année hégirienne et du reliquat de jours
    # L'année est celle dont les bornes encadrent le jour (le 1er Muharram de l'an A tombe au jour floor((A-1) x 10631 / 30)).
    # Les mois 1 à 11 alternent 30 et 29 jours ; le mois 12 prend le reste de l'année (29 ou 30 jours). L'ancienne règle du mois 12
    # ((11 A + 14) % 30 < 11) ne suivait pas le début d'année : 505 jours entre 1900 et 2200 tombaient dans la mauvaise année.
    j = int(round(jours_ecoules))

    def debut_annee(an):
        return int((an - 1) * 10631 / 30)

    annee_h = int((j * 30) / 10631.) + 1
    while j < debut_annee(annee_h):
        annee_h -= 1
    while j >= debut_annee(annee_h + 1):
        annee_h += 1
    cycle_jours = j - debut_annee(annee_h)
    longueur_annee = debut_annee(annee_h + 1) - debut_annee(annee_h)

    mois_h = 1
    for m in range(1, 13):
        jours_mois = longueur_annee - 325 if m == 12 else (30 if m % 2 != 0 else 29)
        if cycle_jours < jours_mois:
            mois_h = m
            break
        cycle_jours -= jours_mois

    jour_h = int(cycle_jours) + 1
    
    return {
        "annee": annee_h,
        "mois_num": mois_h,
        "mois_nom": MOIS_HEGIRIENS[mois_h - 1],
        "jour": jour_h
    }

def calculer_age_islamique(date_naissance_greg, ajustement_fiqh=0):
    """
    Calcule l'âge en années lunaires en prenant en compte
    l'ajustement du calendrier saisi manuellement.
    """
    if isinstance(date_naissance_greg, str):
        try:
            date_naissance_greg = datetime.strptime(
                date_naissance_greg, "%Y-%m-%d"
            ).date()
        except ValueError:
            return 0
            
    aujourdhui = date.today()
    
    h_naissance = gregorien_vers_hegiri(
        date_naissance_greg.year, 
        date_naissance_greg.month, 
        date_naissance_greg.day, 
        ajustement_fiqh=0
    )
    h_actuel = gregorien_vers_hegiri(
        aujourdhui.year, 
        aujourdhui.month, 
        aujourdhui.day, 
        ajustement_fiqh=ajustement_fiqh
    )
    
    age_h = h_actuel["annee"] - h_naissance["annee"]
    
    if h_actuel["mois_num"] < h_naissance["mois_num"] or \
       (h_actuel["mois_num"] == h_naissance["mois_num"] and \
        h_actuel["jour"] < h_naissance["jour"]):
        age_h -= 1
        
    return max(0, age_h)

def obtenir_evenement_hegiri(mois_h, jour_h):
    """Détecte les grandes dates du calendrier sunnite et renvoie des clés techniques i18n."""
    # --- Lot F3 (20/11/2026) : grandes dates ajoutées. Doit rester identique à evenementHegirien (calendrier_hegirien.dart). ---
    if mois_h == 10 and jour_h == 1:
        return "evt_aid_fitr"          # Aïd al-Fitr : le jeûne est interdit ce jour-là
    if mois_h == 9 and jour_h == 1:
        return "evt_ramadan"
    if mois_h == 1 and jour_h == 1:
        return "evt_nouvel_an_hegirien"
    if mois_h == 1 and jour_h == 9:
        return "evt_tasua"
    if mois_h == 10 and 2 <= jour_h <= 7:
        return "evt_six_shawwal"
    # Nuits impaires des dix dernières nuits de Ramadan : la date hégirienne change au coucher du soleil, ce calendrier à minuit.
    # Le soir du 20 (après Maghrib) commence la nuit du 21, etc.
    if mois_h == 9 and jour_h in (20, 22, 24, 26, 28):
        return f"evt_nuit_impaire_{jour_h + 1}"
    # --- fin du lot F3 ---
    # --- Lot F4 (20/11/2026) : jours de Tachriq, jeûne interdit. Doit rester identique à evenementHegirien (calendrier_hegirien.dart). ---
    if mois_h == 12 and 11 <= jour_h <= 13:
        return "evt_tachriq"
    # --- fin du lot F4 ---

    # Exclusion du mois de Ramadan (9) pour le jeûne surérogatoire
    if jour_h in [13, 14, 15] and mois_h != 9: 
        # Jours de Tashriq (13 Dhu al-Hijjah) exclu
        if not (mois_h == 12 and jour_h == 13):
            return "evt_jours_blancs"

    if mois_h == 9 and jour_h >= 25:
        return "evt_fin_ramadan"
    
    if mois_h == 12 and 1 <= jour_h <= 9:
        if jour_h == 9:
            return "evt_arafa"
        # Ajout du jour dynamique à la clé pour permettre la traduction composite (ex: "evt_dhu_hijjah_1")
        return f"evt_dhu_hijjah_{jour_h}"
    
    if mois_h == 12 and jour_h == 10:
        return "evt_aid_adha"
    
    if mois_h == 1 and jour_h == 10:
        return "evt_achoura"
    
    return None
