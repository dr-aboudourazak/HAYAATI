/// Les textes que l'hôte ajoute à l'accueil (calendrier, espace privé, publications), en fr, en, ar et ha. Arabe et haoussa : propositions à relire.
const Map<String, Map<String, String>> _textes = <String, Map<String, String>>{
  'fr': <String, String>{
    'cal_tuile': 'Calendrier',
    'espace_tuile': 'Mon espace privé',
    'espace_indisponible': "L'espace privé n'est pas disponible pour ce compte.",
    'pub_titre': 'À découvrir',
    'pub_hadj': 'Hadj et Omra',
    'pub_apprendre': 'Apprendre',
    'pub_voir': 'Voir la fiche',
    'espace_titre': 'Mon espace privé',
    'espace_verrouiller': 'Verrouiller',
    'espace_ouvert': "Votre espace est ouvert. Il se referme tout seul après 2 minutes sans geste, ou quand vous quittez l'application.",
    'espace_bientot': 'Bientôt dans votre espace privé',
    'espace_inventaire': 'Inventaire : patrimoine, famille, testament',
    'espace_devoirs': 'Devoirs : Zakat et succession',
  },
  'en': <String, String>{
    'cal_tuile': 'Calendar',
    'espace_tuile': 'My private space',
    'espace_indisponible': 'The private space is not available for this account.',
    'pub_titre': 'To discover',
    'pub_hadj': 'Hajj and Umrah',
    'pub_apprendre': 'Learn',
    'pub_voir': 'View details',
    'espace_titre': 'My private space',
    'espace_verrouiller': 'Lock',
    'espace_ouvert': 'Your space is open. It locks itself after 2 minutes without activity, or when you leave the app.',
    'espace_bientot': 'Coming soon in your private space',
    'espace_inventaire': 'Inventory: assets, family, will',
    'espace_devoirs': 'Duties: Zakat and inheritance',
  },
  'ar': <String, String>{
    'cal_tuile': 'التقويم',
    'espace_tuile': 'مساحتي الخاصة',
    'espace_indisponible': 'المساحة الخاصة غير متاحة لهذا الحساب.',
    'pub_titre': 'للاكتشاف',
    'pub_hadj': 'الحج والعمرة',
    'pub_apprendre': 'التعلّم',
    'pub_voir': 'عرض التفاصيل',
    'espace_titre': 'مساحتي الخاصة',
    'espace_verrouiller': 'قفل',
    'espace_ouvert': 'مساحتك مفتوحة. تُقفل تلقائيًا بعد دقيقتين دون نشاط، أو عند مغادرة التطبيق.',
    'espace_bientot': 'قريبًا في مساحتك الخاصة',
    'espace_inventaire': 'الجرد: الممتلكات والأسرة والوصية',
    'espace_devoirs': 'الواجبات: الزكاة والميراث',
  },
  'ha': <String, String>{
    'cal_tuile': 'Kalanda',
    'espace_tuile': 'Sashina na sirri',
    'espace_indisponible': 'Sashi na sirri bai samu ga wannan asusun ba.',
    'pub_titre': 'Don ganowa',
    'pub_hadj': 'Hajji da Umra',
    'pub_apprendre': 'Koyo',
    'pub_voir': 'Duba cikakken bayani',
    'espace_titre': 'Sashina na sirri',
    'espace_verrouiller': 'Kulle',
    'espace_ouvert': 'Sashinka a buɗe yake. Yana kullewa da kansa bayan mintuna 2 ba tare da aiki ba, ko idan ka fita daga manhajar.',
    'espace_bientot': 'Nan ba da jimawa ba a sashinka na sirri',
    'espace_inventaire': 'Kididdiga: dukiya, iyali, wasiyya',
    'espace_devoirs': 'Wajibai: Zakka da gado',
  },
};

class TextesH1b {
  const TextesH1b(this.langue);

  final String langue;

  String call(String cle) => (_textes[langue] ?? _textes['fr']!)[cle] ?? _textes['fr']![cle] ?? cle;
}
