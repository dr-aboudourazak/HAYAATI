/// La date du jour écrite dans la langue choisie : noms des mois hégiriens et grégoriens, jour de la semaine. Dart pur : on lui passe la
/// fonction de traduction. Les chiffres restent latins dans toutes les langues, comme l'heure et le reste de l'application.
library;

import 'calendrier_hegirien.dart';

/// « 14 Joumada ath-thania 1448 H » : jour, nom du mois (clé mois_heg_1 à mois_heg_12), année, suffixe (clé suffixe_hegire).
String libelleDateHegirienne(DateHegirienne date, String Function(String) t) =>
    '${date.jour} ${t('mois_heg_${date.moisNum}')} ${date.annee} ${t('suffixe_hegire')}';

/// « Mercredi 25 novembre 2026 » : jour de la semaine (clés jour_sem_1 = lundi à jour_sem_7 = dimanche), jour, mois (mois_greg_1 à
/// mois_greg_12), année.
String libelleDateGregorienne(DateTime date, String Function(String) t) =>
    '${t('jour_sem_${date.weekday}')} ${date.day} ${t('mois_greg_${date.month}')} ${date.year}';
