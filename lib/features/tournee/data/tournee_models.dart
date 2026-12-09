// ignore_for_file: constant_identifier_names
/// Models of the commercial tours module (ms-tournee, `/api/v1/tournees`).
///
/// Field names follow the backend views one for one, so `fromJson` stays a
/// plain read. Every model can be written back with `toJson`, which is how the
/// day's programme is cached on the phone for offline use.
library;

double? _d(dynamic v) => v == null ? null : (v is num ? v.toDouble() : double.tryParse(v.toString()));
int _i(dynamic v, [int fallback = 0]) => v == null ? fallback : (v is num ? v.toInt() : int.tryParse(v.toString()) ?? fallback);
DateTime? _t(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();
String? _s(dynamic v) => v?.toString();

/// `yyyy-MM-dd` for the backend's LocalDate parameters (the phone's own day).
String isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

enum ProgrammeStatut { BROUILLON, PUBLIE, EN_COURS, CLOTURE, ANNULE }

enum EtapeStatut { A_FAIRE, EN_ROUTE, EN_COURS, TERMINEE, NON_REALISEE, REPORTEE, VALIDEE }

enum TypeActivite { VISITE_CLIENT, COMMANDE_CLIENT, REGLEMENT_CLIENT, LIVRAISON_CLIENT, PROSPECTION, AUTRE_REMARQUE }

T _enum<T extends Enum>(List<T> values, dynamic raw, T fallback) {
  final name = raw?.toString();
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

extension ProgrammeStatutLabel on ProgrammeStatut {
  String get label => switch (this) {
        ProgrammeStatut.BROUILLON => 'Brouillon',
        ProgrammeStatut.PUBLIE => 'À démarrer',
        ProgrammeStatut.EN_COURS => 'En cours',
        ProgrammeStatut.CLOTURE => 'Clôturée',
        ProgrammeStatut.ANNULE => 'Annulée',
      };
}

extension EtapeStatutLabel on EtapeStatut {
  String get label => switch (this) {
        EtapeStatut.A_FAIRE => 'À faire',
        EtapeStatut.EN_ROUTE => 'En route',
        EtapeStatut.EN_COURS => 'Sur place',
        EtapeStatut.TERMINEE => 'Terminée',
        EtapeStatut.NON_REALISEE => 'Non réalisée',
        EtapeStatut.REPORTEE => 'Reportée',
        EtapeStatut.VALIDEE => 'Validée',
      };

  /// Settled stops no longer block the closing of the day (RG-08).
  bool get isDone => this == EtapeStatut.TERMINEE ||
      this == EtapeStatut.NON_REALISEE ||
      this == EtapeStatut.REPORTEE ||
      this == EtapeStatut.VALIDEE;
}

extension TypeActiviteLabel on TypeActivite {
  String get label => switch (this) {
        TypeActivite.VISITE_CLIENT => 'Visite',
        TypeActivite.COMMANDE_CLIENT => 'Commande',
        TypeActivite.REGLEMENT_CLIENT => 'Règlement',
        TypeActivite.LIVRAISON_CLIENT => 'Livraison',
        TypeActivite.PROSPECTION => 'Prospection',
        TypeActivite.AUTRE_REMARQUE => 'Remarque',
      };
}

/// Closed lists from N-26, with their French labels.
class Referentiels {
  static const objetsVisite = {
    'COURTOISIE': 'Courtoisie',
    'RELANCE': 'Relance',
    'PRESENTATION_PRODUIT': 'Présentation produit',
    'RECLAMATION': 'Réclamation',
    'RECOUVREMENT': 'Recouvrement',
  };
  static const modesReglement = {
    'ESPECES': 'Espèces',
    'CHEQUE': 'Chèque',
    'TRAITE': 'Traite',
    'VIREMENT': 'Virement',
    'TPE': 'TPE',
  };
  static const potentiels = {'FAIBLE': 'Faible', 'MOYEN': 'Moyen', 'FORT': 'Fort'};
  static const interets = {'OUI': 'Oui', 'NON': 'Non', 'A_REVOIR': 'À revoir'};
  static const categoriesRemarque = {
    'CONCURRENCE': 'Concurrence',
    'PLV': 'PLV',
    'LITIGE': 'Litige',
    'LOGISTIQUE': 'Logistique',
    'AUTRE': 'Autre',
  };
  static const motifs = {
    'CLIENT_ABSENT': 'Client absent',
    'FERME': 'Fermé',
    'REFUS': 'Refus',
    'TEMPS_INSUFFISANT': 'Temps insuffisant',
    'PROBLEME_ACCES': "Problème d'accès",
    'AUTRE': 'Autre',
  };
  static const objectifs = {
    'VISITE': 'Visite',
    'RECOUVREMENT': 'Recouvrement',
    'LIVRAISON': 'Livraison',
    'PROSPECTION': 'Prospection',
    'PRESENTATION': 'Présentation produit',
    'RECLAMATION': 'Réclamation',
  };

  /// Payments above this amount need a photo of the proof (RG-09).
  static const seuilPieceReglement = 1000.0;
}

class PieceJointe {
  PieceJointe({required this.id, required this.type, required this.nomFichier, required this.url});

  final String id;
  final String type;
  final String nomFichier;
  final String url;

  factory PieceJointe.fromJson(Map<String, dynamic> j) => PieceJointe(
        id: j['id'].toString(),
        type: _s(j['type']) ?? 'PHOTO',
        nomFichier: _s(j['nomFichier']) ?? '',
        url: _s(j['url']) ?? '',
      );

  Map<String, dynamic> toJson() => {'id': id, 'type': type, 'nomFichier': nomFichier, 'url': url};
}

class Activite {
  Activite({
    required this.id,
    required this.etapeId,
    required this.type,
    this.commentaire,
    this.donnees = const {},
    this.montant,
    this.createdAt,
    this.pieces = const [],
    this.pending = false,
  });

  /// Server id, or a local id (`local-…`) while the creation waits in the outbox.
  final String id;
  final String etapeId;
  final TypeActivite type;
  final String? commentaire;
  final Map<String, dynamic> donnees;
  final double? montant;
  final DateTime? createdAt;
  final List<PieceJointe> pieces;

  /// Saved on the phone, not yet accepted by the backend.
  final bool pending;

  factory Activite.fromJson(Map<String, dynamic> j) => Activite(
        id: j['id'].toString(),
        etapeId: _s(j['etapeId']) ?? '',
        type: _enum(TypeActivite.values, j['type'], TypeActivite.AUTRE_REMARQUE),
        commentaire: _s(j['commentaire']),
        donnees: Map<String, dynamic>.from((j['donnees'] as Map?) ?? const {}),
        montant: _d(j['montant']),
        createdAt: _t(j['createdAt']),
        pieces: ((j['pieces'] as List?) ?? const [])
            .map((e) => PieceJointe.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        pending: j['pending'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'etapeId': etapeId,
        'type': type.name,
        'commentaire': commentaire,
        'donnees': donnees,
        'montant': montant,
        'createdAt': createdAt?.toUtc().toIso8601String(),
        'pieces': pieces.map((e) => e.toJson()).toList(),
        'pending': pending,
      };
}

class Etape {
  Etape({
    required this.id,
    required this.ordre,
    required this.cibleType,
    this.cibleId,
    required this.libelleCible,
    this.adresse,
    this.ville,
    this.latitude,
    this.longitude,
    this.objectif,
    this.consigne,
    this.heurePrevue,
    this.dureePrevueMinutes,
    required this.statut,
    this.motifNonRealisation,
    this.commentaireStatut,
    this.checkInAt,
    this.checkOutAt,
    this.horsZone = false,
    this.distanceCibleM,
    this.origine,
    this.activites = const [],
  });

  final String id;
  final int ordre;
  final String cibleType;
  final String? cibleId;
  final String libelleCible;
  final String? adresse;
  final String? ville;
  final double? latitude;
  final double? longitude;
  final String? objectif;
  final String? consigne;
  final String? heurePrevue;
  final int? dureePrevueMinutes;
  final EtapeStatut statut;
  final String? motifNonRealisation;
  final String? commentaireStatut;
  final DateTime? checkInAt;
  final DateTime? checkOutAt;
  final bool horsZone;
  final double? distanceCibleM;
  final String? origine;
  final List<Activite> activites;

  bool get hasPosition => latitude != null && longitude != null;
  bool get isClient => cibleType == 'CLIENT' || cibleType == 'SOUS_CLIENT';

  factory Etape.fromJson(Map<String, dynamic> j) => Etape(
        id: j['id'].toString(),
        ordre: _i(j['ordre'], 1),
        cibleType: _s(j['cibleType']) ?? 'POINT_LIBRE',
        cibleId: _s(j['cibleId']),
        libelleCible: _s(j['libelleCible']) ?? 'Étape',
        adresse: _s(j['adresse']),
        ville: _s(j['ville']),
        latitude: _d(j['latitude']),
        longitude: _d(j['longitude']),
        objectif: _s(j['objectif']),
        consigne: _s(j['consigne']),
        heurePrevue: _s(j['heurePrevue']),
        dureePrevueMinutes: j['dureePrevueMinutes'] == null ? null : _i(j['dureePrevueMinutes']),
        statut: _enum(EtapeStatut.values, j['statut'], EtapeStatut.A_FAIRE),
        motifNonRealisation: _s(j['motifNonRealisation']),
        commentaireStatut: _s(j['commentaireStatut']),
        checkInAt: _t(j['checkInAt']),
        checkOutAt: _t(j['checkOutAt']),
        horsZone: j['horsZone'] == true,
        distanceCibleM: _d(j['distanceCibleM']),
        origine: _s(j['origine']),
        activites: ((j['activites'] as List?) ?? const [])
            .map((e) => Activite.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'ordre': ordre,
        'cibleType': cibleType,
        'cibleId': cibleId,
        'libelleCible': libelleCible,
        'adresse': adresse,
        'ville': ville,
        'latitude': latitude,
        'longitude': longitude,
        'objectif': objectif,
        'consigne': consigne,
        'heurePrevue': heurePrevue,
        'dureePrevueMinutes': dureePrevueMinutes,
        'statut': statut.name,
        'motifNonRealisation': motifNonRealisation,
        'commentaireStatut': commentaireStatut,
        'checkInAt': checkInAt?.toUtc().toIso8601String(),
        'checkOutAt': checkOutAt?.toUtc().toIso8601String(),
        'horsZone': horsZone,
        'distanceCibleM': distanceCibleM,
        'origine': origine,
        'activites': activites.map((e) => e.toJson()).toList(),
      };

  Etape copyWith({
    EtapeStatut? statut,
    DateTime? checkInAt,
    DateTime? checkOutAt,
    String? motifNonRealisation,
    String? commentaireStatut,
    List<Activite>? activites,
    int? ordre,
  }) =>
      Etape.fromJson({
        ...toJson(),
        if (statut != null) 'statut': statut.name,
        if (checkInAt != null) 'checkInAt': checkInAt.toUtc().toIso8601String(),
        if (checkOutAt != null) 'checkOutAt': checkOutAt.toUtc().toIso8601String(),
        if (motifNonRealisation != null) 'motifNonRealisation': motifNonRealisation,
        if (commentaireStatut != null) 'commentaireStatut': commentaireStatut,
        if (activites != null) 'activites': activites.map((e) => e.toJson()).toList(),
        if (ordre != null) 'ordre': ordre,
      });
}

class Programme {
  Programme({
    required this.id,
    required this.date,
    this.libelle,
    required this.statut,
    this.consignes,
    this.autoriseReordonnancement = true,
    this.autoriseEtapesHorsProgramme = true,
    this.demarreLe,
    this.clotureLe,
    this.kmParcourus,
    this.dureeMinutes,
    this.remarqueFinJournee,
    this.nbEtapes = 0,
    this.nbEtapesTerminees = 0,
    this.progression = 0,
    this.etapes = const [],
  });

  final String id;
  final String date;
  final String? libelle;
  final ProgrammeStatut statut;
  final String? consignes;
  final bool autoriseReordonnancement;
  final bool autoriseEtapesHorsProgramme;
  final DateTime? demarreLe;
  final DateTime? clotureLe;
  final double? kmParcourus;
  final int? dureeMinutes;
  final String? remarqueFinJournee;
  final int nbEtapes;
  final int nbEtapesTerminees;
  final double progression;
  final List<Etape> etapes;

  bool get isOpen => statut == ProgrammeStatut.PUBLIE || statut == ProgrammeStatut.EN_COURS;
  bool get isToday => date == isoDay(DateTime.now());
  int get done => etapes.isEmpty ? nbEtapesTerminees : etapes.where((e) => e.statut.isDone).length;
  int get total => etapes.isEmpty ? nbEtapes : etapes.length;
  bool get allSettled => etapes.every((e) => e.statut.isDone);

  factory Programme.fromJson(Map<String, dynamic> j) {
    final etapes = ((j['etapes'] as List?) ?? const [])
        .map((e) => Etape.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList()
      ..sort((a, b) => a.ordre.compareTo(b.ordre));
    return Programme(
      id: j['id'].toString(),
      date: _s(j['date']) ?? isoDay(DateTime.now()),
      libelle: _s(j['libelle']),
      statut: _enum(ProgrammeStatut.values, j['statut'], ProgrammeStatut.PUBLIE),
      consignes: _s(j['consignes']),
      autoriseReordonnancement: j['autoriseReordonnancement'] != false,
      autoriseEtapesHorsProgramme: j['autoriseEtapesHorsProgramme'] != false,
      demarreLe: _t(j['demarreLe']),
      clotureLe: _t(j['clotureLe']),
      kmParcourus: _d(j['kmParcourus']),
      dureeMinutes: j['dureeMinutes'] == null ? null : _i(j['dureeMinutes']),
      remarqueFinJournee: _s(j['remarqueFinJournee']),
      nbEtapes: _i(j['nbEtapes']),
      nbEtapesTerminees: _i(j['nbEtapesTerminees']),
      progression: _d(j['progression']) ?? 0,
      etapes: etapes,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'libelle': libelle,
        'statut': statut.name,
        'consignes': consignes,
        'autoriseReordonnancement': autoriseReordonnancement,
        'autoriseEtapesHorsProgramme': autoriseEtapesHorsProgramme,
        'demarreLe': demarreLe?.toUtc().toIso8601String(),
        'clotureLe': clotureLe?.toUtc().toIso8601String(),
        'kmParcourus': kmParcourus,
        'dureeMinutes': dureeMinutes,
        'remarqueFinJournee': remarqueFinJournee,
        'nbEtapes': nbEtapes,
        'nbEtapesTerminees': nbEtapesTerminees,
        'progression': progression,
        'etapes': etapes.map((e) => e.toJson()).toList(),
      };

  Programme copyWith({ProgrammeStatut? statut, List<Etape>? etapes, DateTime? demarreLe}) => Programme.fromJson({
        ...toJson(),
        if (statut != null) 'statut': statut.name,
        if (etapes != null) 'etapes': etapes.map((e) => e.toJson()).toList(),
        if (demarreLe != null) 'demarreLe': demarreLe.toUtc().toIso8601String(),
      });

  Programme replaceEtape(Etape updated) =>
      copyWith(etapes: etapes.map((e) => e.id == updated.id ? updated : e).toList());
}
