import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:al_ansar/al_ansar.dart' as ansar;
import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:hayaati_compte/hayaati_compte.dart' as compte;
import 'package:hayaati_coran/hayaati_coran.dart' as coran;
import 'package:hayaati_ui/hayaati_ui.dart' as ui;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'accueil.dart';
import 'config_firebase.dart';
import 'espace_prive.dart';
import 'lecteur_youtube.dart';
import 'publications_accueil.dart';
import 'textes_h1b.dart';

/// Application d'exemple en Flutter pur : les mêmes modules que HAYAATI (Al Ansâr, Madrassa, Le Coran), sans Flet ni
/// Python. Elle sert à tester vite (flutter run, rechargement à chaud) avant de reconstruire l'application complète.
///
/// L'hôte fait ici ce que fait page_alansar.py / page_coran_native.py côté Python : il fournit la langue, les textes
/// traduits (fichiers de langue de HAYAATI copiés dans assets/locales), la progression et l'état de lecture.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Firebase démarre avant l'interface : la session restaurée sur le téléphone est connue dès le premier écran. Sans configuration, ou si
  // Firebase ne démarre pas, l'application reste utilisable en visiteur.
  runApp(HayaatiExemple(serviceComptes: await creerServiceComptes()));
}

const List<String> langues = <String>['fr', 'en', 'ar', 'ha'];
const List<String> sectionsMadrassa = <String>['madrassa', 'interface_savoir', 'encyclopedie', 'langue_arabe', 'sciences_islamiques'];

class HayaatiExemple extends StatefulWidget {
  const HayaatiExemple({super.key, this.ecouterLiens = true, this.serviceComptes = const compte.ServiceComptesIndisponible()});

  /// Faux dans les tests : sans plateforme réelle, l'écoute des liens n'a pas de canal à interroger.
  final bool ecouterLiens;

  /// Le service d'identité (Firebase Auth en production, « indisponible » dans les tests).
  final compte.ServiceComptes serviceComptes;

  @override
  State<HayaatiExemple> createState() => _HayaatiExempleState();
}

class _HayaatiExempleState extends State<HayaatiExemple> {
  String _langue = 'fr';
  Map<String, dynamic>? _dic;
  final Map<String, dynamic> _progres = <String, dynamic>{};
  Object? _etatCoran;
  Object? _erreur;

  /// Les comptes : visiteur par défaut. L'identité vient de [HayaatiExemple.serviceComptes] ; sans configuration Firebase, la connexion répond
  /// « service non configuré » et tout le reste fonctionne.
  late final compte.GestionnaireCompte _compte = compte.GestionnaireCompte(service: widget.serviceComptes);

  /// Préférences de l'écran Prière (alarmes par prière, présentation liste ou rosace), enregistrées dans priere_prefs.json.
  /// Le suivi des prières (cochées ou non) appartient à Mouhasabah : l'écran Prière ne l'écrit pas.
  Map<String, dynamic> _prefsPriere = <String, dynamic>{};

  /// Apparence choisie (arrière-plan et couleur principale), enregistrée dans apparence.json.
  final ValueNotifier<ui.ApparenceHayaati> _apparence = ValueNotifier<ui.ApparenceHayaati>(ui.ApparenceHayaati.defaut);

  final GlobalKey<NavigatorState> _nav = GlobalKey<NavigatorState>();

  /// Publications d'Al Ansâr tirées au hasard pour l'accueil (voir choisirPublications) ; vide tant qu'elles ne sont pas chargées.
  List<ansar.Fiche> _publications = <ansar.Fiche>[];

  /// Pays et devises du monde, lus une fois pour la section « Mon profil ».
  compte.CataloguePays? _catalogue;
  final AppLinks _liensApp = AppLinks();
  StreamSubscription<Uri>? _abonnementLiens;

  /// Publication demandée par un lien reçu avant la fin du chargement : elle s'ouvre dès que l'application est prête.
  String? _idEnAttente;

  @override
  void initState() {
    super.initState();
    _chargerApparence();
    _charger();
    unawaited(_chargerPublications());
    unawaited(_compte.demarrer());
    // Les réglages de la prière servent aussi à l'accueil (prochaine prière, grandes dates) : on les lit dès le départ.
    unawaited(_chargerPrefsPriere().then((_) {
      if (mounted) setState(() {});
    }));
    if (widget.ecouterLiens) _ecouterLiens();
  }

  @override
  void dispose() {
    _abonnementLiens?.cancel();
    _compte.dispose();
    _apparence.dispose();
    super.dispose();
  }

  /// Écoute les liens hayaati://a/<identifiant> (application déjà ouverte, ou ouverte par le lien).
  Future<void> _ecouterLiens() async {
    try {
      _abonnementLiens = _liensApp.uriLinkStream.listen((uri) => _recevoirLien(uri.toString()));
      final premier = await _liensApp.getInitialLink();
      if (premier != null) _recevoirLien(premier.toString());
    } catch (e) {
      // Plateforme sans réception de liens : l'application fonctionne sans.
      debugPrint('Réception de liens indisponible ($e)');
    }
  }

  /// Vrai si le texte est un lien de publication reconnu. Seul l'identifiant est retenu (voir idFicheDepuisLien).
  bool _recevoirLien(String lien) {
    final id = ansar.idFicheDepuisLien(lien);
    if (id == null) return false;
    if (_dic == null) {
      _idEnAttente = id;
    } else {
      _ouvrirFicheDemandee(id);
    }
    return true;
  }

  void _ouvrirFicheDemandee(String id) {
    final nav = _nav.currentState;
    if (nav == null) {
      _idEnAttente = id;
      return;
    }
    _pousserAlAnsar(nav, ficheInitiale: id);
  }

  Future<void> _collerLien(BuildContext contexte) async {
    final saisie = TextEditingController();
    final lien = await showDialog<String>(
      context: contexte,
      builder: (ctx) => AlertDialog(
        title: const Text('Ouvrir une publication par lien'),
        content: TextField(
          controller: saisie,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(hintText: 'hayaati://a/tg-lome-mad-001'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(saisie.text), child: const Text('Ouvrir')),
        ],
      ),
    );
    if (lien == null || lien.trim().isEmpty || !contexte.mounted) return;
    if (!_recevoirLien(lien)) {
      ScaffoldMessenger.of(contexte).showSnackBar(const SnackBar(content: Text('Lien non reconnu')));
    }
  }

  Future<File> _fichierEtatCoran() async {
    final dossier = await getApplicationDocumentsDirectory();
    return File('${dossier.path}${Platform.pathSeparator}coran_lecture.json');
  }

  Future<File> _fichierApparence() async {
    final dossier = await getApplicationDocumentsDirectory();
    return File('${dossier.path}${Platform.pathSeparator}apparence.json');
  }

  Future<void> _chargerApparence() async {
    try {
      final f = await _fichierApparence();
      if (await f.exists()) _apparence.value = ui.ApparenceHayaati.depuisJson(jsonDecode(await f.readAsString()));
    } catch (_) {
      // Fichier illisible : l'apparence par défaut s'applique.
    }
  }

  Future<void> _changerApparence(ui.ApparenceHayaati a) async {
    _apparence.value = a;
    try {
      await (await _fichierApparence()).writeAsString(jsonEncode(a.toJson()));
    } catch (_) {
      // Un enregistrement impossible ne doit pas empêcher d'essayer les thèmes.
    }
  }

  Future<void> _charger({String? langue}) async {
    try {
      final code = langue ?? _langue;
      final dic = Map<String, dynamic>.from(jsonDecode(await rootBundle.loadString('assets/locales/$code.json')) as Map);
      Object? etat = _etatCoran;
      if (etat == null) {
        try {
          final f = await _fichierEtatCoran();
          if (await f.exists()) etat = jsonDecode(await f.readAsString());
        } catch (_) {
          etat = null;
        }
      }
      if (!mounted) return;
      setState(() {
        _langue = code;
        _dic = dic;
        _etatCoran = etat;
        _erreur = null;
      });
      final enAttente = _idEnAttente;
      if (enAttente != null) {
        _idEnAttente = null;
        WidgetsBinding.instance.addPostFrameCallback((_) => _ouvrirFicheDemandee(enAttente));
      }
    } catch (e) {
      if (mounted) setState(() => _erreur = e);
    }
  }

  Future<void> _sauverEtatCoran(Map<String, dynamic> etat) async {
    _etatCoran = etat;
    try {
      await (await _fichierEtatCoran()).writeAsString(jsonEncode(etat));
    } catch (_) {
      // L'exemple continue même si l'enregistrement est impossible.
    }
  }

  Map<String, String> _textes(String section) {
    final s = _dic?[section];
    if (s is! Map) return const <String, String>{};
    return s.map((k, v) => MapEntry(k.toString(), v.toString()));
  }

  ansar.AlAnsarConfig _configAlAnsar({String? ecranInitial, String? ficheInitiale, required ValueChanged<int> surProfondeur}) {
    final dic = _dic!;
    return ansar.AlAnsarConfig(
      baseUrl: '',
      langue: _langue,
      pays: 'TG',
      modeDemo: true,
      ecranInitial: ecranInitial,
      textes: _textes('al_ansar'),
      apparence: _apparence.value,
      fournisseurPosition: ansar.fluxPositionGeolocator,
      // Adresse fictive : aucun site de partage n'existe encore. Sans baseLien, le bouton Partager n'est pas proposé.
      baseLien: 'https://exemple.org/a/',
      surPartager: (texte) => SharePlus.instance.share(ShareParams(text: texte)),
      // Lecture des vidéos dans l'application (Android, iOS, macOS, web) ; ailleurs, YouTube s'ouvre à l'extérieur.
      lecteurVideo: lecteurYoutubeDisponible
          ? (contexte, idYoutube) => LecteurYoutube(idYoutube: idYoutube, langue: _langue)
          : null,
      ficheInitiale: ficheInitiale,
      madrassa: ansar.MadrassaHote(
        contenu: <String, dynamic>{for (final k in sectionsMadrassa) k: dic[k] ?? const <String, dynamic>{}},
        progres: _progres,
        visiteur: true,
        surSauver: (module, donnees) => _progres[module] = donnees,
      ),
      surProfondeur: surProfondeur,
    );
  }

  /// Choix de l'apparence : le thème de toute l'application change en direct, derrière la feuille.
  void _ouvrirApparence(BuildContext contexte) {
    showModalBottomSheet<void>(
      context: contexte,
      showDragHandle: true,
      builder: (_) => ValueListenableBuilder<ui.ApparenceHayaati>(
        valueListenable: _apparence,
        builder: (context, apparence, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: ui.SelecteurApparence(apparence: apparence, surChangement: _changerApparence),
          ),
        ),
      ),
    );
  }

  void _ouvrirAlAnsar(BuildContext contexte, {String? ecranInitial}) =>
      _pousserAlAnsar(Navigator.of(contexte), ecranInitial: ecranInitial);

  void _pousserAlAnsar(NavigatorState nav, {String? ecranInitial, String? ficheInitiale}) {
    nav.push(MaterialPageRoute<void>(
      builder: (_) => _EcranModule(
        construire: (cle, surProfondeur) => ansar.AlAnsarModule(
          config: _configAlAnsar(ecranInitial: ecranInitial, ficheInitiale: ficheInitiale, surProfondeur: surProfondeur),
          navigatorKey: cle,
        ),
      ),
    ));
  }

  Future<File> _fichierPriere() async {
    final dossier = await getApplicationDocumentsDirectory();
    return File('${dossier.path}${Platform.pathSeparator}priere_prefs.json');
  }

  Future<void> _chargerPrefsPriere() async {
    _prefsPriere = <String, dynamic>{};
    try {
      final f = await _fichierPriere();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString());
      if (j is Map<String, dynamic>) _prefsPriere = j;
    } catch (_) {
      // Fichier illisible : réglages par défaut.
    }
  }

  Future<void> _enregistrerPrefsPriere() async {
    try {
      final f = await _fichierPriere();
      await f.writeAsString(jsonEncode(_prefsPriere));
    } catch (_) {
      // L'exemple continue même si l'enregistrement est impossible.
    }
  }

  /// Écran Prière et Qibla. Position : celle de l'appareil si elle est accordée, sinon Dapaong (l'écran le signale). La boussole
  /// fusionne l'accéléromètre, le magnétomètre et le gyroscope ; les capteurs ne tournent que pendant que l'écran est ouvert. Les
  /// alarmes d'adhan sont programmées par le service natif (paquet alarm) et reprogrammées à chaque changement.
  Future<void> _ouvrirPriere(BuildContext contexte) async {
    final nav = Navigator.of(contexte);
    await _chargerPrefsPriere();
    if (!mounted) return;
    final langue = _langue;
    nav.push(MaterialPageRoute<void>(
      builder: (_) => ansar.ModulePriere(
        t: ansar.Textes(langue),
        lieuParDefaut: const ansar.LieuPriere(latitude: 10.86, longitude: 0.20, nom: 'Dapaong', decalageUtc: 0),
        reglages: ansar.ReglagesPriere.depuisJson(_prefsPriere['reglages']),
        alarmes: ansar.ReglagesAlarmes.depuisJson(_prefsPriere['alarmes']),
        surAlarmes: (alarmes) {
          _prefsPriere['alarmes'] = alarmes.toJson();
          _enregistrerPrefsPriere();
        },
        surReglages: (reglages) {
          _prefsPriere['reglages'] = reglages.toJson();
          _enregistrerPrefsPriere();
        },
        moteurNotifications: ansar.MoteurNotificationLocale(),
        notificationsDatesActives: (_prefsPriere['notif_dates'] as bool?) ?? true,
        surNotificationsDates: (actives) {
          _prefsPriere['notif_dates'] = actives;
          _enregistrerPrefsPriere();
        },
        styleInitial: ansar.StyleEcranPriere.depuisNom(_prefsPriere['style'] as String?),
        surStyle: (style) {
          _prefsPriere['style'] = style.nomStocke;
          _enregistrerPrefsPriere();
        },
        moteurAlarme: ansar.MoteurAlarmeAdhan(texteBoutonArret: () => ansar.Textes(langue)('alarme_stop_bouton')),
        fournisseurPosition: ansar.fluxPositionGeolocator,
        cap: ansar.creerPiloteCapSensorsPlus().flux,
        surAlignement: ansar.vibrerAlignement,
      ),
    ));
  }

  Future<File> _fichierVues() async {
    final dossier = await getApplicationDocumentsDirectory();
    return File('${dossier.path}${Platform.pathSeparator}publications_vues.json');
  }

  /// Tire 1 ou 2 publications d'Al Ansâr pour l'accueil : une de chaque thème quand c'est possible, en évitant celles montrées
  /// récemment. En démonstration (fichier d'exemple), les fiches d'exemple, qui sont des brouillons, sont acceptées.
  Future<void> _chargerPublications() async {
    try {
      final annuaire = await ansar.DepotAnnuaire(baseUrl: '', assetPrefix: 'assets/al_ansar/').charger('TG', 'annuaire');
      if (annuaire == null || !mounted) return;
      var vues = <String>[];
      try {
        final f = await _fichierVues();
        if (await f.exists()) vues = (jsonDecode(await f.readAsString()) as List<dynamic>).whereType<String>().toList();
      } catch (_) {
        vues = <String>[];
      }
      final choisies = ansar.choisirPublications(
        annuaire.fiches,
        dejaVues: vues.toSet(),
        statuts: annuaire.demonstration ? <String>{'publie', 'brouillon'} : <String>{'publie'},
      );
      try {
        await (await _fichierVues()).writeAsString(jsonEncode(ansar.memoriserVues(vues, choisies)));
      } catch (_) {
        // Sans mémoire des publications vues, le tirage reste correct.
      }
      if (mounted) setState(() => _publications = choisies);
    } catch (e) {
      debugPrint('Publications de l\'accueil indisponibles ($e)');
    }
  }

  /// Le calendrier : mois hégirien ou grégorien, navigation libre dans le passé et le futur.
  void _ouvrirCalendrier(BuildContext contexte) {
    final langue = _langue;
    Navigator.of(contexte).push(MaterialPageRoute<void>(
      builder: (_) => ansar.EcranCalendrier(
        t: ansar.Textes(langue).call,
        langue: langue,
        ajustementFiqh: ansar.ReglagesPriere.depuisJson(_prefsPriere['reglages']).ajustementLunaireJours,
      ),
    ));
  }

  /// L'espace privé : le verrou d'abord (code, schéma ou empreinte, un verrou par compte), puis l'espace. Les données restent sur le
  /// téléphone ; « Code oublié ? » crée un espace vierge. Le contenu (inventaire, Zakat, succession) arrive au lot H2.
  void _ouvrirEspacePrive(BuildContext contexte) {
    final uid = _compte.compte?.id;
    final langue = _langue;
    final nav = Navigator.of(contexte);
    if (uid == null) return;
    compte.VerrouEspacePrive verrou;
    try {
      verrou = compte.VerrouEspacePrive(
        stockage: compte.StockageVerrouSecurise(uid: uid),
        // Lot H2 : effacer ici les données de l'espace privé quand le code est oublié.
        effacerDonnees: () async {},
      );
    } on ArgumentError {
      ScaffoldMessenger.of(contexte).showSnackBar(SnackBar(content: Text(TextesH1b(langue)('espace_indisponible'))));
      return;
    }
    nav.push(MaterialPageRoute<void>(
      builder: (ctxVerrou) => compte.EcranVerrou(
        verrou: verrou,
        textes: compte.TextesEspace(langue),
        biometrie: compte.BiometrieLocale(),
        surAnnuler: () => Navigator.of(ctxVerrou).pop(),
        surOuvert: () => Navigator.of(ctxVerrou).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => EcranEspacePrive(verrou: verrou, langue: langue)),
        ),
      ),
    ));
  }

  /// La section « Mon profil » de l'écran Mon compte : pays, devise, date de naissance, gardés sur le téléphone.
  Future<Widget> _sectionProfil(String uid) async {
    final catalogue = _catalogue ??= compte.CataloguePays.depuisJson(
      await rootBundle.loadString('assets/pays/pays.json'),
      await rootBundle.loadString('assets/pays/devises.json'),
    );
    final dossier = await getApplicationDocumentsDirectory();
    return compte.SectionProfilLocal(
      catalogue: catalogue,
      depot: compte.DepotProfilLocal(compte.StockageProfilFichier(dossier)),
      uid: uid,
      textes: compte.TextesEspace(_langue),
    );
  }

  /// Un libellé de module dans la langue choisie (clés accueil_mod_* des textes d'Al Ansâr).
  String _mod(String cle) => ansar.Textes(_langue)(cle);

  Future<void> _ouvrirConnexion(BuildContext contexte) => Navigator.of(contexte).push(MaterialPageRoute<bool>(
        builder: (_) => compte.EcranConnexion(gestionnaire: _compte, textes: compte.TextesCompte(_langue)),
      ));

  Future<void> _ouvrirCompte(BuildContext contexte) async {
    final nav = Navigator.of(contexte);
    final uid = _compte.compte?.id;
    Widget? profil;
    if (uid != null) {
      try {
        profil = await _sectionProfil(uid);
      } catch (e) {
        debugPrint('Section profil indisponible ($e)');
      }
    }
    if (!mounted) return;
    await nav.push(MaterialPageRoute<void>(
      builder: (_) => compte.EcranCompte(
        gestionnaire: _compte,
        textes: compte.TextesCompte(_langue),
        sections: profil == null ? const <Widget>[] : <Widget>[profil],
      ),
    ));
  }

  void _ouvrirCoran(BuildContext contexte) {
    Navigator.of(contexte).push(MaterialPageRoute<void>(
      builder: (_) => _EcranModule(
        construire: (cle, surProfondeur) => coran.ModuleCoran(
          navigatorKey: cle,
          config: coran.ConfigCoran(
            textes: coran.TextesCoran(_textes('coran'), _langue == 'ar'),
            etatBrut: _etatCoran,
            apparence: _apparence.value,
            surSauverEtat: _sauverEtatCoran,
            surProfondeur: surProfondeur,
          ),
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ui.ApparenceHayaati>(
      valueListenable: _apparence,
      builder: (context, apparence, _) => MaterialApp(
        navigatorKey: _nav,
        title: 'Hayaati Islam',
        debugShowCheckedModeBanner: false,
        theme: ui.themeHayaati(arabe: _langue == 'ar', apparence: apparence),
        home: Builder(builder: (contexte) => _accueil(contexte)),
      ),
    );
  }

  Widget _accueil(BuildContext contexte) {
    final dic = _dic;
    return Scaffold(
      appBar: ansar.barreHayaati(
        'Hayaati Islam',
        avecIcone: true,
        actions: [
          ListenableBuilder(
            listenable: _compte,
            builder: (context, _) {
              final connecte = _compte.etat == compte.EtatCompte.connecte;
              final textes = compte.TextesCompte(_langue);
              return IconButton(
                tooltip: connecte ? textes('compte_titre_compte') : textes('compte_titre_connexion'),
                icon: Icon(connecte ? Icons.account_circle : Icons.account_circle_outlined),
                onPressed: () => connecte ? _ouvrirCompte(contexte) : _ouvrirConnexion(contexte),
              );
            },
          ),
          IconButton(
            tooltip: 'Apparence',
            icon: const Icon(Icons.palette_outlined),
            onPressed: () => _ouvrirApparence(contexte),
          ),
          PopupMenuButton<String>(
            tooltip: 'Langue',
            icon: const Icon(Icons.language),
            onSelected: (code) => _charger(langue: code),
            itemBuilder: (_) => [
              for (final l in langues) CheckedPopupMenuItem<String>(value: l, checked: l == _langue, child: Text(l.toUpperCase())),
            ],
          ),
        ],
      ),
      body: _erreur != null
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Chargement impossible : $_erreur\n\nVérifiez que assets/locales contient fr.json, en.json, ar.json et ha.json '
                '(ils sont copiés par appliquer_lot_c.py).',
              ),
            )
          : dic == null
              ? const Center(child: CircularProgressIndicator())
              : AccueilHayaati(
                  t: ansar.Textes(_langue),
                  gestionnaire: _compte,
                  lieu: const ansar.LieuPriere(latitude: 10.86, longitude: 0.20, nom: 'Dapaong', decalageUtc: 0),
                  reglages: ansar.ReglagesPriere.depuisJson(_prefsPriere['reglages']),
                  surConnexion: () => _ouvrirConnexion(contexte),
                  surCompte: () => _ouvrirCompte(contexte),
                  surPriere: () => _ouvrirPriere(contexte),
                  publications: PublicationsAccueil(fiches: _publications, langue: _langue, surOuvrir: (id) => _ouvrirFicheDemandee(id)),
                  surEspacePrive: () => _ouvrirEspacePrive(contexte),
                  libelleEspacePrive: TextesH1b(_langue)('espace_tuile'),
                  raccourcis: [
                    _Tuile(icone: Icons.explore, titre: _mod('accueil_mod_alansar'), onTap: () => _ouvrirAlAnsar(contexte)),
                    _Tuile(icone: Icons.school, titre: _mod('accueil_mod_madrassa'), onTap: () => _ouvrirAlAnsar(contexte, ecranInitial: 'madrassa')),
                    _Tuile(icone: Icons.menu_book, titre: _mod('accueil_mod_coran'), onTap: () => _ouvrirCoran(contexte)),
                    _Tuile(icone: Icons.schedule, titre: _mod('accueil_mod_priere'), onTap: () => _ouvrirPriere(contexte)),
                    _Tuile(icone: Icons.calendar_month, titre: TextesH1b(_langue)('cal_tuile'), onTap: () => _ouvrirCalendrier(contexte)),
                    _Tuile(icone: Icons.link, titre: _mod('accueil_mod_lien'), onTap: () => _collerLien(contexte)),
                  ],
                ),
    );
  }
}

class _Tuile extends StatelessWidget {
  const _Tuile({required this.icone, required this.titre, required this.onTap});

  final IconData icone;
  final String titre;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        minVerticalPadding: 20,
        leading: Icon(icone, size: 32),
        title: Text(titre, style: Theme.of(context).textTheme.titleMedium),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

/// Écran qui héberge un module et lui laisse le bouton « retour » tant qu'il a des écrans empilés (comme le fait
/// l'hôte Python dans HAYAATI).
class _EcranModule extends StatefulWidget {
  const _EcranModule({required this.construire});

  final Widget Function(GlobalKey<NavigatorState> cle, ValueChanged<int> surProfondeur) construire;

  @override
  State<_EcranModule> createState() => _EcranModuleState();
}

class _EcranModuleState extends State<_EcranModule> {
  final GlobalKey<NavigatorState> _cle = GlobalKey<NavigatorState>();
  final ValueNotifier<int> _profondeur = ValueNotifier<int>(0);

  @override
  void dispose() {
    _profondeur.dispose();
    super.dispose();
  }

  void _surProfondeur(int n) {
    // Après la construction : le module signale sa profondeur pendant qu'il se met à jour.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _profondeur.value = n;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: _profondeur,
      builder: (context, profondeur, _) => PopScope(
        canPop: profondeur == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _cle.currentState?.maybePop();
        },
        child: Scaffold(body: SafeArea(child: widget.construire(_cle, _surProfondeur))),
      ),
    );
  }
}
