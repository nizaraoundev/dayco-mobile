# Fiche de tournée — Conception détaillée

> Document compagnon de [FICHE_DE_TOURNEE.md](FICHE_DE_TOURNEE.md) (cahier des charges).
> Celui-ci répond à quatre questions : **ce qui existe déjà en API**, **ce qu'il faut préparer**,
> **le modèle UML**, et **le parcours clic par clic** pour l'admin et pour le commercial.
>
> **Date** : 2026-12-05 · **Version** : 0.1 · **Base API** : `https://www.stdp-dayco.com`

## Sommaire

- [Partie A — Ce qui existe déjà (API disponibles)](#partie-a--ce-qui-existe-déjà-api-disponibles)
- [Partie B — Ce qu'il faut préparer (API à créer)](#partie-b--ce-quil-faut-préparer-api-à-créer)
- [Partie C — Conception UML](#partie-c--conception-uml)
- [Partie D — Workflows](#partie-d--workflows)
- [Partie E — Parcours clic par clic — Administrateur](#partie-e--parcours-clic-par-clic--administrateur)
- [Partie F — Parcours clic par clic — Commercial](#partie-f--parcours-clic-par-clic--commercial)
- [Partie G — Matrice écran / action / API](#partie-g--matrice-écran--action--api)

---

# Partie A — Ce qui existe déjà (API disponibles)

Toutes ces routes sont **en production** et déjà consommées par l'application mobile.
Convention commune : `Authorization: Bearer <access_token>`, `Content-Type: application/json`,
timeouts 15 s (`EnvProd.connectTimeout` / `receiveTimeout`).

## A.1 Authentification & utilisateurs — **réutilisé tel quel**

| # | Verbe | Chemin | Renvoie | Usage dans la fiche de tournée |
|---|---|---|---|---|
| 1 | `POST` | `/api/v1/auth/login` | `accessToken`, `refreshToken`, `userId`, `email`, `raisonSociale`, `userType`, `roles[]`, `codeClient` | **Identité et rôles** : distingue `COMMERCIAL` / `SUPERVISEUR` / `ADMIN` et conditionne l'affichage du programme |
| 2 | `GET` | `/api/v1/user/{userId}` *(fallback `/api/v1/users/{userId}`)* | `nom`, `prenom`, `telephone`, `roles[]`, `regions[]`, `actif` | **Régions du commercial** : périmètre de planification côté admin |

→ **Rien à ajouter.** Les rôles et les régions existent déjà dans la charge de login.
Seule décision : nommer les rôles `ROLE_SUPERVISEUR` / `ROLE_COMMERCIAL` si ce n'est pas déjà le cas.

## A.2 Clients & sous-clients — **réutilisé tel quel**

| # | Verbe | Chemin | Usage dans la fiche de tournée |
|---|---|---|---|
| 3 | `GET` | `/api/v1/clients/my-clients` | Portefeuille du commercial connecté → source des étapes ajoutées hors programme |
| 4 | `GET` | `/api/v1/clients/commercial/{commercialId}/clients` | **Côté admin** : liste des clients à glisser dans un programme |
| 5 | `GET` | `/api/v1/clients/{clientId}` | Fiche client affichée dans la fiche d'étape |
| 6 | `POST` | `/api/v1/auth/register/client` | **Prospection → client** : conversion d'un prospect en client |
| 7 | `PUT` / `PATCH` | `/api/v1/clients/{clientId}` | Mise à jour depuis le terrain |
| 8 | `POST` | `/api/v1/sub-clients` | Création d'un point de vente rattaché |
| 9 | `GET` | `/api/v1/sub-clients/parent/{parentClientId}` | Étapes de type `SOUS_CLIENT` |
| 10 | `GET` | `/api/v1/sub-clients/commercial/{commercialId}` | Portefeuille sous-clients |
| 11 | `PATCH` | `/api/v1/sub-clients/{id}` · `DELETE` idem · `GET` idem | Gestion des sous-clients |

→ **Rien à ajouter.** La cible d'une étape est **toujours** un `clientId` ou `subClientId` existant,
ou un prospect libre non encore créé.

## A.3 Commandes — **réutilisé tel quel, avec un champ à ajouter**

| # | Verbe | Chemin | Usage dans la fiche de tournée |
|---|---|---|---|
| 12 | `POST` | `/api/v1/commandes` | **Activité « Commande client »** : la commande est créée par cette route, pas par une route de tournée. En-têtes spécifiques déjà en place : `X-User-Id` (client), `X-Client-Raison-Sociale` |
| 13 | `GET` | `/api/v1/commandes/mes-commandes?page=&size=` | Historique commercial, récapitulatif de fin de journée |
| 14 | `GET` | `/api/v1/commandes/{id}` | Détail rattaché à l'activité |
| 15 | `POST` | `/api/v1/commandes/{id}/valider` | Validation |
| 16 | `POST` | `/api/v1/commandes/{id}/annuler` | Annulation (motif obligatoire) |
| 17 | `PATCH` | `/api/v1/commandes/{id}/statut` | Changement de statut |
| 18 | `GET` | `/api/v1/commandes/admin/type` · `/admin/statut` | Comptages pour le tableau de bord |

**Charge de création existante** (reprise à l'identique par le mobile) :

```json
{ "type": "COMMANDE",
  "lignes": [ { "produitId", "referenceProduit", "designationProduit",
                "quantite", "prixUnitaireHT", "tauxTVA", "remiseLignePourcentage" } ],
  "adresseLivraison", "villeLivraison", "codePostalLivraison",
  "commentaire", "referenceClient", "dateLivraisonSouhaitee" }
```

> ⚠️ **Seule évolution demandée sur une API existante** : accepter deux champs optionnels
> `etapeId` et `programmeId` dans le `POST /api/v1/commandes`, afin que la commande sache de quelle
> visite elle est née. À défaut, le rattachement se fait uniquement dans le sens
> activité → commande (`donnees.commandeId`), ce qui suffit au mobile mais prive le back-office du
> rapprochement inverse. **Coût backend : 2 colonnes + 2 champs DTO.**

## A.4 Stock — **réutilisé en lecture**

| # | Verbe | Chemin | Usage |
|---|---|---|---|
| 19 | `GET` | `/api/v1/stocks/admin/all?page=&size=` | Disponibilité consultée pendant la visite |
| 20 | `GET` | `/api/v1/stocks/produit/{referenceOrId}` | Vérification d'une référence devant le client |
| 21 | `GET` | `/api/v1/stocks/admin/stats` | Tableau de bord |
| 22 | `GET` | `/api/v1/stocks/admin/alertes/page` | Alertes |
| 23 | `GET` | `/api/v1/stocks/admin/produit/{id}/reservations-en-attente` | Réservations |

→ **Rien à ajouter.**

## A.5 Fichiers & images — **réutilisé tel quel**

| # | Verbe | Chemin | Usage |
|---|---|---|---|
| 24 | `POST` | `/api/v1/files/{entityType}/{entityId}/image` *(fallback `/api/v1/files/upload/{entityType}/{entityId}/image`)* | Upload `multipart/form-data` |
| 25 | `GET` | `/api/v1/files/download/{chemin}` | Téléchargement authentifié |

→ **Réutilisable pour les pièces jointes de la tournée**, à condition d'accepter les
`entityType` = `tournees` / `activites`. Si ce n'est pas générique, prévoir la route dédiée
**N-18** (Partie B).

## A.6 Récapitulatif de l'existant

| Domaine | Endpoints disponibles | Suffisant pour la fiche de tournée ? |
|---|---|---|
| Authentification, rôles, régions | 2 | ✅ oui |
| Clients / sous-clients | 9 | ✅ oui |
| Commandes | 7 | ⚠️ oui, + 2 champs optionnels souhaités |
| Stock | 5 | ✅ oui |
| Fichiers | 2 | ⚠️ oui si `entityType` générique |
| **Programme / tournée / activités** | **0** | ❌ **tout est à créer** |

---

# Partie B — Ce qu'il faut préparer (API à créer)

**Rien n'existe** pour la tournée : ni programme, ni étape, ni activité. Les 23 routes ci-dessous
sont le périmètre à développer côté backend. Elles suivent les conventions déjà en place
(`/api/v1`, Bearer, pagination `page`/`size`, enveloppe `{ content, totalElements, … }`).

**Priorités** : `P0` = indispensable au MVP · `P1` = nécessaire à la mise en production ·
`P2` = confort / v2.

## B.1 Routes commercial (exécution de la tournée)

| # | Prio | Verbe | Chemin | Entrée | Sortie | Règles |
|---|---|---|---|---|---|---|
| N-01 | P0 | `GET` | `/api/v1/tournees/mon-programme?date=YYYY-MM-DD` | — | `Programme` complet, étapes + activités imbriquées | 404 si aucun programme `PUBLIE` ; ne renvoie **jamais** un `BROUILLON` (RG-02) |
| N-02 | P1 | `GET` | `/api/v1/tournees/mes-programmes?from=&to=&page=&size=` | — | page de `ProgrammeResume` | Historique 30 j minimum |
| N-03 | P0 | `POST` | `/api/v1/tournees/etapes/{etapeId}/check-in` | `{ latitude, longitude, precisionM, horodatageClient, idempotencyKey }` | `Etape` à jour | Calcule `horsZone` (seuil 300 m) ; 409 si déjà fait ; passe le programme en `EN_COURS` au 1er check-in |
| N-04 | P0 | `POST` | `/api/v1/tournees/etapes/{etapeId}/check-out` | idem | `Etape` à jour | 409 si pas de check-in |
| N-05 | P0 | `PATCH` | `/api/v1/tournees/etapes/{etapeId}/statut` | `{ statut, motif?, commentaire?, reporteeVersDate? }` | `Etape` à jour | 422 si `TERMINEE` sans activité (RG-05) ; motif obligatoire si `NON_REALISEE`/`REPORTEE` |
| N-06 | P0 | `POST` | `/api/v1/tournees/etapes/{etapeId}/activites` | `{ type, commentaire, donnees, latitude, longitude, idempotencyKey }` | `Activite` créée | Valide `donnees` selon `type` ; 422 si RG-09 (règlement > seuil sans pièce) |
| N-07 | P1 | `PUT` | `/api/v1/tournees/activites/{activiteId}` | idem | `Activite` | 409 si programme clôturé ou activité d'un autre jour (RG-06) |
| N-08 | P1 | `DELETE` | `/api/v1/tournees/activites/{activiteId}` | — | `204` | Suppression **logique** (`supprimeeLe`), jamais physique |
| N-09 | P0 | `POST` | `/api/v1/tournees/activites/{activiteId}/pieces` | `multipart/form-data` : `file`, `type` | `PieceJointe` | ≤ 5 Mo ; types `PHOTO`, `SIGNATURE`, `DOCUMENT` |
| N-10 | P0 | `POST` | `/api/v1/tournees/{programmeId}/cloturer` | `{ remarqueFinJournee?, kmParcourus?, idempotencyKey }` | `Programme` clôturé + totaux | 422 si une étape est `EN_COURS` ou `A_FAIRE` sans motif (RG-08) |
| N-11 | P1 | `POST` | `/api/v1/tournees/{programmeId}/etapes` | `{ cibleType, cibleId?, libelleCible, adresse, latitude, longitude, objectif? }` | `Etape` créée, `origine = COMMERCIAL` | 403 si `autoriseEtapesHorsProgramme = false` |
| N-12 | P2 | `PATCH` | `/api/v1/tournees/{programmeId}/ordre` | `{ ordres: [{ etapeId, ordre }] }` | `Programme` | 403 si `autoriseReordonnancement = false` ; conserve `ordreInitial` |

## B.2 Routes admin / superviseur (planification & suivi)

| # | Prio | Verbe | Chemin | Entrée | Sortie | Règles |
|---|---|---|---|---|---|---|
| N-13 | P0 | `POST` | `/api/v1/tournees/admin/programmes` | `{ commercialId, date, libelle?, consignes?, etapes[], options }` | `Programme` en `BROUILLON` | 409 si un programme non annulé existe déjà (RG-01) ; 403 hors région du superviseur |
| N-14 | P0 | `PUT` | `/api/v1/tournees/admin/programmes/{id}` | idem | `Programme` | Interdit de modifier une étape déjà commencée |
| N-15 | P0 | `POST` | `/api/v1/tournees/admin/programmes/{id}/publier` | — | `Programme` en `PUBLIE` | Déclenche la notification ; 422 si 0 étape |
| N-16 | P0 | `GET` | `/api/v1/tournees/admin/programmes?date=&commercialId=&region=&statut=&page=&size=` | — | page de `ProgrammeResume` | Filtré par région du superviseur |
| N-17 | P0 | `GET` | `/api/v1/tournees/admin/programmes/{id}` | — | `Programme` complet + pièces | Lecture des fiches |
| N-18 | P1 | `GET` | `/api/v1/tournees/admin/suivi?date=&region=` | — | `[{ commercialId, nom, progression, dernierCheckIn, alertes[] }]` | Écran de suivi du jour |
| N-19 | P1 | `POST` | `/api/v1/tournees/admin/programmes/{id}/dupliquer` | `{ date, commercialId? }` | nouveau `Programme` en `BROUILLON` | Le gain de temps n° 1 pour l'admin |
| N-20 | P1 | `DELETE` | `/api/v1/tournees/admin/programmes/{id}` | — | `204` | Seulement `BROUILLON` ou `PUBLIE` sans aucun check-in |
| N-21 | P1 | `POST` | `/api/v1/tournees/admin/programmes/{id}/rouvrir` | `{ motif }` | `Programme` en `EN_COURS` | Seul moyen de corriger après clôture (RG-08) |
| N-22 | P1 | `GET` | `/api/v1/tournees/admin/activites?from=&to=&type=&commercialId=&clientId=&page=&size=` | — | page d'`ActiviteDetail` (+ client, commercial, étape) | Base des exports et du reporting |
| N-23 | P2 | `GET` | `/api/v1/tournees/admin/stats?from=&to=&commercialId=&region=` | — | KPI agrégés (§10 du CDC) | Tableaux de bord |
| N-24 | P2 | `POST` | `/api/v1/tournees/admin/modeles` · `GET` idem · `POST /{id}/appliquer` | `{ libelle, etapes[] }` / `{ commercialId, date }` | `Modele` / `Programme` | Tournées récurrentes |
| N-25 | P2 | `POST` | `/api/v1/tournees/admin/etapes/{etapeId}/valider` | `{ commentaire? }` | `Etape` en `VALIDEE` | Contrôle a posteriori |

## B.3 Routes transverses

| # | Prio | Verbe | Chemin | Rôle |
|---|---|---|---|---|
| N-26 | P1 | `GET` | `/api/v1/tournees/referentiels` | Renvoie les listes fermées (motifs de non-réalisation, modes de règlement, objectifs d'étape, catégories de remarque, seuils `distanceHorsZoneM` et `seuilPieceReglement`) — évite de figer les enums dans l'app et permet de les faire évoluer sans publier une version mobile |

## B.4 Évolutions demandées sur l'existant

| Réf. | Route existante | Évolution | Coût estimé |
|---|---|---|---|
| E-01 | `POST /api/v1/commandes` | Accepter `etapeId` et `programmeId` optionnels, les persister, les renvoyer dans le détail | Faible (2 colonnes) |
| E-02 | `POST /api/v1/files/{entityType}/{entityId}/image` | Autoriser `entityType = activites` | Faible (liste blanche) — sinon N-09 fait office de route dédiée |
| E-03 | `GET /api/v1/clients/commercial/{id}/clients` | Ajouter `derniereVisiteLe` et `frequenceVisiteJours` dans la réponse | Faible — permet au planificateur de signaler les clients hors fréquence |
| E-04 | `GET /api/v1/user/{userId}` | Exposer la liste des commerciaux d'une région : `GET /api/v1/users?role=COMMERCIAL&region=` | Moyen — nécessaire au planificateur admin |

## B.5 Récapitulatif de l'effort backend

| Bloc | Routes | Priorité |
|---|---|---|
| Commercial — exécution | 12 (N-01 → N-12) | 7 en P0 |
| Admin — planification & suivi | 13 (N-13 → N-25) | 5 en P0 |
| Transverse | 1 (N-26) | P1 |
| Évolutions sur l'existant | 4 (E-01 → E-04) | 1 bloquante (E-04) |
| **Total** | **26 routes + 4 évolutions** | **12 routes en P0 pour un MVP** |

**MVP backend minimal (12 routes)** : N-01, N-03, N-04, N-05, N-06, N-09, N-10, N-13, N-14,
N-15, N-16, N-17. Avec ces douze routes, la boucle complète fonctionne : l'admin planifie et publie,
le commercial exécute et clôture, l'admin relit.

---

# Partie C — Conception UML

## C.1 Diagramme de classes

```
┌───────────────────────────────┐
│          Utilisateur          │   (existe déjà : /api/v1/user/{id})
├───────────────────────────────┤
│ + id : String                 │
│ + nom, prenom : String        │
│ + email, telephone : String   │
│ + roles : List<String>        │
│ + regions : List<String>      │
│ + actif : bool                │
└───────────────────────────────┘
       │ 1                                        ┌──────────────────────────┐
       │                                          │        Modele            │  (P2)
       │ affecte / exécute                        ├──────────────────────────┤
       │ 0..*                                     │ + id, libelle            │
┌──────▼────────────────────────────────┐  0..1   │ + region                 │
│             Programme                 │◄────────┤ + etapesType : JSON      │
├───────────────────────────────────────┤ issu de └──────────────────────────┘
│ + id : String                         │
│ + commercialId : String  ──────┐      │
│ + commercialNom : String       │ FK   │
│ + date : Date                  │      │
│ + libelle : String?            │      │
│ + statut : ProgrammeStatut     │      │
│ + consignes : String?          │      │
│ + autoriseReordonnancement     │      │
│ + autoriseEtapesHorsProgramme  │      │
│ + creePar : String             │      │
│ + publieLe, clotureLe : DateTime?     │
│ + remarqueFinJournee : String?        │
│ + kmParcourus : double?               │
│ + dureeMinutes : int?                 │
│ + version : int                       │
│ + createdAt, updatedAt : DateTime     │
│ + syncStatus : SyncStatus             │
├───────────────────────────────────────┤
│ + progression() : Progression         │
│ + totaux() : Totaux                   │
│ + peutEtreCloture() : bool            │
└───────────────┬───────────────────────┘
                │ 1
                │  « composition »  (supprimer le programme supprime ses étapes)
                │ 1..*
┌───────────────▼───────────────────────┐          ┌──────────────────────────┐
│                Etape                  │          │     Client (existant)    │
├───────────────────────────────────────┤  0..1    ├──────────────────────────┤
│ + id : String                         │─────────►│ + id, raisonSociale      │
│ + programmeId : String           FK   │  cible   │ + adresse, lat, lng      │
│ + ordre : int                         │          │ + encours, frequence     │
│ + ordreInitial : int                  │          └──────────────────────────┘
│ + cibleType : CibleType               │                      ▲ 0..1
│ + cibleId : String?              FK   │                      │ cible
│ + libelleCible : String               │          ┌───────────┴──────────────┐
│ + adresse, ville, region : String     │          │   SousClient (existant)  │
│ + latitude, longitude : double        │          └──────────────────────────┘
│ + objectif : ObjectifEtape?           │
│ + consigne : String?                  │
│ + heurePrevue : Time?                 │
│ + dureePrevueMinutes : int?           │
│ + statut : EtapeStatut                │
│ + motifNonRealisation : Motif?        │
│ + commentaireStatut : String?         │
│ + checkInAt : DateTime?               │
│ + checkInLat, checkInLng : double?    │
│ + checkInPrecisionM : double?         │
│ + checkOutAt : DateTime?              │
│ + checkOutLat, checkOutLng : double?  │
│ + horsZone : bool                     │
│ + distanceCibleM : double?            │
│ + origine : OrigineEtape              │
│ + reporteeVersDate : Date?            │
│ + syncStatus : SyncStatus             │
├───────────────────────────────────────┤
│ + dureeReelle() : Duration?           │
│ + peutTerminer() : bool               │
│ + nbActivitesParType() : Map          │
└───────────────┬───────────────────────┘
                │ 1
                │  « composition »
                │ 0..*
┌───────────────▼───────────────────────┐
│               Activite                │
├───────────────────────────────────────┤
│ + id : String                         │
│ + etapeId : String               FK   │
│ + type : TypeActivite                 │
│ + commentaire : String?               │
│ + donnees : JSON  ◄── typé par `type` │
│ + latitude, longitude : double?       │
│ + auteurId : String              FK   │
│ + createdAt, updatedAt : DateTime     │
│ + supprimeeLe : DateTime?             │
│ + syncStatus : SyncStatus             │
├───────────────────────────────────────┤
│ + libelle() : String                  │
│ + montant() : double?                 │
│ + estValide() : bool                  │
└───────┬───────────────────────┬───────┘
        │ 1                     │ 0..1
        │ « composition »       │ référence (pas de composition)
        │ 0..*                  │
┌───────▼──────────────┐   ┌────▼─────────────────────────┐
│     PieceJointe      │   │    Commande (existante)      │
├──────────────────────┤   ├──────────────────────────────┤
│ + id : String        │   │ + id, numeroCommande         │
│ + activiteId : String│   │ + statut, montantTTC         │
│ + type : TypePiece   │   │ + lignes[]                   │
│ + cheminLocal : Str? │   │ + etapeId? (E-01)            │
│ + url : String?      │   └──────────────────────────────┘
│ + tailleOctets : int │
│ + mimeType : String  │
│ + syncStatus         │
└──────────────────────┘

                 « spécialisation logique de `donnees` selon `type` »
   ┌──────────────────┬──────────────────┬──────────────────┬──────────────────┐
   │ DonneesVisite    │ DonneesCommande  │ DonneesReglement │ DonneesLivraison │
   ├──────────────────┼──────────────────┼──────────────────┼──────────────────┤
   │ objet            │ commandeId       │ montant          │ numeroBL         │
   │ interlocuteur    │ referenceCommande│ devise           │ commandeId?      │
   │ fonction         │ montantHT        │ mode             │ conforme         │
   │ satisfaction 1-5 │ nbLignes         │ numeroPiece?     │ ecarts[]         │
   │ suiteADonner     │ modeLivraison    │ banque?          │ receptionnaire   │
   │ suiteLe?         │                  │ dateEcheance?    │                  │
   └──────────────────┴──────────────────┴──────────────────┴──────────────────┘
   ┌──────────────────────────────────────┬──────────────────────────────────┐
   │ DonneesProspection                   │ DonneesAutreRemarque             │
   ├──────────────────────────────────────┼──────────────────────────────────┤
   │ raisonSociale, contact, telephone    │ categorie                        │
   │ adresse, latitude, longitude         │ texte                            │
   │ marques[], potentiel, concurrent?    │                                  │
   │ interet, clientCreeId?               │                                  │
   └──────────────────────────────────────┴──────────────────────────────────┘
```

**Cardinalités à retenir**

| Relation | Cardinalité | Nature |
|---|---|---|
| Utilisateur → Programme | 1 → 0..* | un commercial, plusieurs journées |
| Programme → Etape | 1 → 1..* | composition (cascade) |
| Etape → Activite | 1 → 0..* | composition (cascade) |
| Activite → PieceJointe | 1 → 0..* | composition (cascade) |
| Etape → Client / SousClient | 0..1 | référence (jamais de cascade) |
| Activite → Commande | 0..1 | référence |
| Modele → Programme | 0..1 → 0..* | instanciation |

## C.2 Énumérations

| Énumération | Valeurs | Remarque |
|---|---|---|
| `ProgrammeStatut` | `BROUILLON`, `PUBLIE`, `EN_COURS`, `CLOTURE`, `ANNULE` | `BROUILLON` invisible du commercial |
| `EtapeStatut` | `A_FAIRE`, `EN_ROUTE`, `EN_COURS`, `TERMINEE`, `NON_REALISEE`, `REPORTEE`, `VALIDEE` | `VALIDEE` posé par l'admin seulement |
| `CibleType` | `CLIENT`, `SOUS_CLIENT`, `PROSPECT`, `POINT_LIBRE` | |
| `ObjectifEtape` | `VISITE`, `RECOUVREMENT`, `LIVRAISON`, `PROSPECTION`, `PRESENTATION`, `RECLAMATION` | intention de l'admin, ≠ activité réalisée |
| `MotifNonRealisation` | `CLIENT_ABSENT`, `FERME`, `REFUS`, `TEMPS_INSUFFISANT`, `PROBLEME_ACCES`, `AUTRE` | `AUTRE` → commentaire obligatoire |
| `OrigineEtape` | `ADMIN`, `COMMERCIAL`, `MODELE` | |
| `TypeActivite` | `VISITE_CLIENT`, `COMMANDE_CLIENT`, `REGLEMENT_CLIENT`, `LIVRAISON_CLIENT`, `PROSPECTION`, `AUTRE_REMARQUE` | **les 6 du mail** |
| `ObjetVisite` | `COURTOISIE`, `RELANCE`, `PRESENTATION_PRODUIT`, `RECLAMATION`, `RECOUVREMENT` | |
| `ModeReglement` | `ESPECES`, `CHEQUE`, `TRAITE`, `VIREMENT`, `TPE` | |
| `PotentielProspect` | `FAIBLE`, `MOYEN`, `FORT` | |
| `InteretProspect` | `OUI`, `NON`, `A_REVOIR` | |
| `CategorieRemarque` | `CONCURRENCE`, `PLV`, `LITIGE`, `LOGISTIQUE`, `AUTRE` | |
| `TypePiece` | `PHOTO`, `SIGNATURE`, `DOCUMENT` | |
| `SyncStatus` *(existant)* | `synced`, `pending`, `inProgress`, `failed`, `conflict` | déjà dans `sync_model.dart` |

## C.3 Tables backend (SQL)

```sql
-- =========================  PROGRAMME  =========================
CREATE TABLE tournee_programme (
  id                              VARCHAR(36)  PRIMARY KEY,
  commercial_id                   VARCHAR(36)  NOT NULL,
  date_tournee                    DATE         NOT NULL,
  libelle                         VARCHAR(160),
  statut                          VARCHAR(16)  NOT NULL DEFAULT 'BROUILLON',
  consignes                       TEXT,
  autorise_reordonnancement       BOOLEAN      NOT NULL DEFAULT TRUE,
  autorise_etapes_hors_programme  BOOLEAN      NOT NULL DEFAULT TRUE,
  modele_id                       VARCHAR(36),
  cree_par                        VARCHAR(36)  NOT NULL,
  publie_le                       TIMESTAMP,
  cloture_le                      TIMESTAMP,
  remarque_fin_journee            TEXT,
  km_parcourus                    DECIMAL(10,2),
  duree_minutes                   INT,
  version                         INT          NOT NULL DEFAULT 1,
  created_at                      TIMESTAMP    NOT NULL,
  updated_at                      TIMESTAMP    NOT NULL,
  CONSTRAINT fk_prg_commercial FOREIGN KEY (commercial_id) REFERENCES users(id),
  -- RG-01 : un seul programme non annulé par (commercial, date)
  CONSTRAINT uq_prg_commercial_date UNIQUE (commercial_id, date_tournee, statut)
);
CREATE INDEX idx_prg_date        ON tournee_programme (date_tournee, statut);
CREATE INDEX idx_prg_commercial  ON tournee_programme (commercial_id, date_tournee);

-- ===========================  ETAPE  ===========================
CREATE TABLE tournee_etape (
  id                      VARCHAR(36)  PRIMARY KEY,
  programme_id            VARCHAR(36)  NOT NULL,
  ordre                   INT          NOT NULL,
  ordre_initial           INT          NOT NULL,
  cible_type              VARCHAR(16)  NOT NULL,
  cible_id                VARCHAR(36),
  libelle_cible           VARCHAR(255) NOT NULL,
  adresse                 VARCHAR(255),
  ville                   VARCHAR(120),
  region                  VARCHAR(120),
  latitude                DECIMAL(10,7) NOT NULL,
  longitude               DECIMAL(10,7) NOT NULL,
  objectif                VARCHAR(24),
  consigne                TEXT,
  heure_prevue            TIME,
  duree_prevue_minutes    INT,
  statut                  VARCHAR(16)  NOT NULL DEFAULT 'A_FAIRE',
  motif_non_realisation   VARCHAR(24),
  commentaire_statut      TEXT,
  check_in_at             TIMESTAMP,
  check_in_lat            DECIMAL(10,7),
  check_in_lng            DECIMAL(10,7),
  check_in_precision_m    DECIMAL(8,2),
  check_out_at            TIMESTAMP,
  check_out_lat           DECIMAL(10,7),
  check_out_lng           DECIMAL(10,7),
  hors_zone               BOOLEAN      NOT NULL DEFAULT FALSE,
  distance_cible_m        DECIMAL(10,2),
  origine                 VARCHAR(16)  NOT NULL DEFAULT 'ADMIN',
  reportee_vers_date      DATE,
  created_at              TIMESTAMP    NOT NULL,
  updated_at              TIMESTAMP    NOT NULL,
  CONSTRAINT fk_etp_programme FOREIGN KEY (programme_id)
    REFERENCES tournee_programme(id) ON DELETE CASCADE
);
CREATE INDEX idx_etp_programme ON tournee_etape (programme_id, ordre);
CREATE INDEX idx_etp_cible     ON tournee_etape (cible_type, cible_id);
CREATE INDEX idx_etp_statut    ON tournee_etape (statut);

-- =========================  ACTIVITE  ==========================
CREATE TABLE tournee_activite (
  id              VARCHAR(36)  PRIMARY KEY,
  etape_id        VARCHAR(36)  NOT NULL,
  type            VARCHAR(24)  NOT NULL,
  commentaire     TEXT,
  donnees         JSON         NOT NULL,
  latitude        DECIMAL(10,7),
  longitude       DECIMAL(10,7),
  auteur_id       VARCHAR(36)  NOT NULL,
  commande_id     VARCHAR(36),          -- dénormalisé depuis donnees, pour les jointures
  montant         DECIMAL(14,3),        -- dénormalisé (règlement / commande) pour les KPI
  idempotency_key VARCHAR(64),
  created_at      TIMESTAMP    NOT NULL,
  updated_at      TIMESTAMP    NOT NULL,
  supprimee_le    TIMESTAMP,
  CONSTRAINT fk_act_etape FOREIGN KEY (etape_id)
    REFERENCES tournee_etape(id) ON DELETE CASCADE,
  CONSTRAINT uq_act_idem UNIQUE (idempotency_key)
);
CREATE INDEX idx_act_etape ON tournee_activite (etape_id);
CREATE INDEX idx_act_type  ON tournee_activite (type, created_at);

-- =======================  PIECE JOINTE  ========================
CREATE TABLE tournee_piece_jointe (
  id             VARCHAR(36)  PRIMARY KEY,
  activite_id    VARCHAR(36)  NOT NULL,
  type           VARCHAR(16)  NOT NULL,
  chemin         VARCHAR(500) NOT NULL,
  mime_type      VARCHAR(80),
  taille_octets  BIGINT,
  created_at     TIMESTAMP    NOT NULL,
  CONSTRAINT fk_pj_activite FOREIGN KEY (activite_id)
    REFERENCES tournee_activite(id) ON DELETE CASCADE
);

-- ====================  JOURNAL D'AUDIT  ========================
CREATE TABLE tournee_audit (
  id           BIGSERIAL PRIMARY KEY,
  entite       VARCHAR(24) NOT NULL,   -- PROGRAMME | ETAPE | ACTIVITE
  entite_id    VARCHAR(36) NOT NULL,
  action       VARCHAR(16) NOT NULL,   -- CREATE | UPDATE | DELETE | STATUT
  auteur_id    VARCHAR(36) NOT NULL,
  avant        JSON,
  apres        JSON,
  horodatage   TIMESTAMP   NOT NULL
);
CREATE INDEX idx_audit_entite ON tournee_audit (entite, entite_id);

-- ======================  MODELE (P2)  ==========================
CREATE TABLE tournee_modele (
  id          VARCHAR(36) PRIMARY KEY,
  libelle     VARCHAR(160) NOT NULL,
  region      VARCHAR(120),
  etapes_type JSON NOT NULL,
  cree_par    VARCHAR(36) NOT NULL,
  created_at  TIMESTAMP NOT NULL
);
```

> **Note sur `uq_prg_commercial_date`** : la contrainte telle qu'écrite autorise un `BROUILLON`
> et un `PUBLIE` le même jour. Si le besoin est « un seul programme quel que soit son statut »,
> remplacer par un index partiel : `CREATE UNIQUE INDEX … WHERE statut <> 'ANNULE'`.

## C.4 Tables mobile (SQLite — migration v2 → v3)

Mêmes colonnes, conventions du projet : `TEXT` pour les dates ISO-8601, `INTEGER` pour les booléens,
`TEXT` pour le JSON, colonne `syncStatus` sur chaque table (comme `clients`, `orders`, `visits`).

```sql
CREATE TABLE programmes (
  id TEXT PRIMARY KEY, commercialId TEXT NOT NULL, commercialNom TEXT,
  date TEXT NOT NULL, libelle TEXT, statut TEXT NOT NULL DEFAULT 'PUBLIE',
  consignes TEXT, autoriseReordonnancement INTEGER DEFAULT 1,
  autoriseEtapesHorsProgramme INTEGER DEFAULT 1,
  publieLe TEXT, clotureLe TEXT, remarqueFinJournee TEXT,
  kmParcourus REAL, dureeMinutes INTEGER, version INTEGER DEFAULT 1,
  cacheLe TEXT NOT NULL,                      -- pour la purge à 7 jours (RG-14)
  createdAt TEXT NOT NULL, updatedAt TEXT NOT NULL,
  syncStatus TEXT DEFAULT 'synced'
);
CREATE UNIQUE INDEX idx_programmes_date ON programmes (commercialId, date);

CREATE TABLE etapes (
  id TEXT PRIMARY KEY, programmeId TEXT NOT NULL,
  ordre INTEGER NOT NULL, ordreInitial INTEGER NOT NULL,
  cibleType TEXT NOT NULL, cibleId TEXT, libelleCible TEXT NOT NULL,
  adresse TEXT, ville TEXT, region TEXT,
  latitude REAL NOT NULL, longitude REAL NOT NULL,
  objectif TEXT, consigne TEXT, heurePrevue TEXT, dureePrevueMinutes INTEGER,
  statut TEXT NOT NULL DEFAULT 'A_FAIRE',
  motifNonRealisation TEXT, commentaireStatut TEXT,
  checkInAt TEXT, checkInLat REAL, checkInLng REAL, checkInPrecisionM REAL,
  checkOutAt TEXT, checkOutLat REAL, checkOutLng REAL,
  horsZone INTEGER DEFAULT 0, distanceCibleM REAL,
  origine TEXT DEFAULT 'ADMIN', reporteeVersDate TEXT,
  createdAt TEXT NOT NULL, updatedAt TEXT NOT NULL,
  syncStatus TEXT DEFAULT 'synced',
  FOREIGN KEY (programmeId) REFERENCES programmes (id) ON DELETE CASCADE
);
CREATE INDEX idx_etapes_programme ON etapes (programmeId, ordre);

CREATE TABLE activites (
  id TEXT PRIMARY KEY, etapeId TEXT NOT NULL, type TEXT NOT NULL,
  commentaire TEXT, donnees TEXT NOT NULL,          -- JSON
  latitude REAL, longitude REAL, auteurId TEXT,
  commandeId TEXT, montant REAL, idempotencyKey TEXT,
  brouillon INTEGER DEFAULT 0,                      -- saisie en cours, non validée
  createdAt TEXT NOT NULL, updatedAt TEXT NOT NULL, supprimeeLe TEXT,
  syncStatus TEXT DEFAULT 'pending',
  FOREIGN KEY (etapeId) REFERENCES etapes (id) ON DELETE CASCADE
);
CREATE INDEX idx_activites_etape ON activites (etapeId);

CREATE TABLE pieces_jointes (
  id TEXT PRIMARY KEY, activiteId TEXT NOT NULL, type TEXT NOT NULL,
  cheminLocal TEXT, url TEXT, mimeType TEXT, tailleOctets INTEGER,
  createdAt TEXT NOT NULL, syncStatus TEXT DEFAULT 'pending',
  FOREIGN KEY (activiteId) REFERENCES activites (id) ON DELETE CASCADE
);
```

## C.5 Correspondance modèle ↔ fichiers Dart

| Classe UML | Fichier à créer |
|---|---|
| `Programme`, `ProgrammeStatut`, `Progression`, `Totaux` | `lib/features/commercial/data/models/programme_model.dart` |
| `Etape`, `EtapeStatut`, `CibleType`, `ObjectifEtape`, `MotifNonRealisation`, `OrigineEtape` | `.../models/etape_model.dart` |
| `Activite`, `TypeActivite`, les 6 `Donnees*` | `.../models/activite_model.dart` |
| `PieceJointe`, `TypePiece` | `.../models/piece_jointe_model.dart` |
| Accès réseau (N-01 → N-12) | `.../services/tournee_service.dart` |
| Accès SQLite | `.../services/tournee_local_store.dart` |
| Arbitrage local/réseau + file de sync | `.../services/tournee_repository.dart` |

---

# Partie D — Workflows

## D.1 Workflow global (vue d'ensemble)

```
  ADMIN / SUPERVISEUR                 BACKEND                      COMMERCIAL
  ────────────────────                ───────                      ──────────
  1. Choisit commercial + date
  2. Ajoute les étapes        ──N-13──►  Programme BROUILLON
  3. Règle objectifs/consignes ──N-14──►  (invisible du commercial)
  4. Publie                   ──N-15──►  Programme PUBLIE ──notification──► 5. Reçoit l'alerte
                                                                            6. Ouvre la carte
                                            N-01  ◄──────────────────────── 7. Charge le programme
                                                                            8. Panneau gauche + marqueurs
                                         Programme EN_COURS ◄──N-03───────── 9. Check-in étape 1
                                         Activités créées   ◄──N-06───────── 10. Saisit 1..n activités
                                         Etape TERMINEE     ◄──N-05───────── 11. Termine l'étape
                                                      ⟲ boucle 9→11 pour chaque étape
                                         Programme CLOTURE  ◄──N-10───────── 12. Clôture la journée
  13. Suit l'avancement       ──N-18──►  (temps quasi réel)
  14. Lit les fiches          ──N-17──►
  15. Valide / rouvre / exporte ─N-25/N-21/N-22►
```

## D.2 Workflow détaillé — planification (admin)

```
                       ┌─────────────────────────────┐
                       │  Écran « Planification »    │
                       └──────────────┬──────────────┘
                                      │
              ┌───────────────────────┼───────────────────────┐
              ▼                       ▼                       ▼
     « Nouveau programme »   « Dupliquer »  (N-19)   « Appliquer modèle » (N-24)
              │                       │                       │
              └───────────────────────┴───────────────────────┘
                                      ▼
                       ┌─────────────────────────────┐
                       │  Programme BROUILLON        │
                       │  (éditable librement)       │
                       └──────────────┬──────────────┘
                                      │ ajout d'étapes : 3 sources
            ┌─────────────────────────┼─────────────────────────┐
            ▼                         ▼                         ▼
   portefeuille client        carte (clic sur pin)      recherche par nom
   (A.2 n° 4 + E-03)                                    /api/v1/clients
            └─────────────────────────┴─────────────────────────┘
                                      ▼
                       pour chaque étape : objectif, consigne,
                       heure prévue, durée, ordre (glisser-déposer)
                                      ▼
                   ┌──────────────────┴──────────────────┐
                   ▼                                     ▼
          « Enregistrer »  (N-14)              « Publier »  (N-15)
          reste BROUILLON                      → PUBLIE + notification
                                                      │
                                      ┌───────────────┴───────────────┐
                                      ▼                               ▼
                       aucun check-in encore :            1er check-in reçu :
                       modification/suppression           seules les étapes
                       encore possibles (N-14/N-20)       non commencées sont
                                                          modifiables
```

## D.3 Workflow détaillé — exécution (commercial)

```
   Ouverture de l'app
          │
          ▼
   N-01 GET mon-programme ──── 404 / hors-ligne sans cache ──► « Aucun programme »
          │                                                     + bouton Réessayer
          │ 200
          ▼
   Carte + panneau gauche ouvert (n étapes, 0/n réalisées)
          │
          ├──► clic ligne / marqueur ──► fiche d'étape (palier replié)
          │                                      │
          │                                      ├──► « Itinéraire »  → Google Maps + statut EN_ROUTE
          │                                      ├──► « Appeler »     → composeur
          │                                      └──► « Check-in »    → N-03
          │                                                   │
          │                                                   ▼
          │                                        statut EN_COURS, chrono lancé,
          │                                        grille des 6 activités déverrouillée
          │                                                   │
          │           ┌───────────────────────────────────────┼───────────────────────┐
          │           ▼              ▼            ▼           ▼           ▼           ▼
          │      Visite client  Commande   Règlement   Livraison   Prospection   Autre
          │        (form)      (écran      (form)      (form +     (form +      remarque
          │                    commande     N-06       signature)  création      (form)
          │                    existant)                           client)
          │           └───────────────────────────────────────┬───────────────────────┘
          │                                                   ▼
          │                                        activité listée sur la fiche
          │                                        (⟲ autant que nécessaire)
          │                                                   │
          │                              ┌────────────────────┼────────────────────┐
          │                              ▼                    ▼                    ▼
          │                      « Terminer »          « Non réalisée »      « Reporter »
          │                      N-05 TERMINEE         N-05 + motif          N-05 + date
          │                      (≥ 1 activité)        (obligatoire)         (obligatoire)
          │                              └────────────────────┴────────────────────┘
          │                                                   ▼
          └──────────────── étape suivante ◄──────── compteur mis à jour (k/n)
                                   │
                                   ▼  toutes les étapes traitées
                       « Clôturer la journée » → récapitulatif → N-10 → CLOTURE
                                   ▼
                       fiches en lecture seule, file de sync vidée
```

## D.4 Workflow hors-ligne

```
   Saisie du commercial
          │
          ▼
   Écriture SQLite immédiate (syncStatus = pending)  ──► l'UI affiche la donnée tout de suite
          │
          ▼
   Insertion dans la file (SyncService)
          │
          ├── priorité 10 : étape hors programme, prospect créé
          ├── priorité 50 : check-in/out, statut, activité, clôture
          └── priorité 90 : photos, signatures
          │
          ▼
   Réseau disponible ?
          │ non ──► attente, pastille « n élément(s) en attente »
          │ oui
          ▼
   Envoi avec idempotencyKey
          │
          ├── 2xx ─────────► l'élément quitte la file, id local remplacé par l'id serveur (RG-12)
          ├── 5xx / timeout ► réessai avec attente croissante (max 5 tentatives)
          └── 4xx ─────────► élément parqué + affiché au commercial dans « éléments en échec »
```

## D.5 Matrice des transitions autorisées

| Statut actuel \ Action | Check-in | Activité | Terminer | Non réalisée | Reporter | Modifier (admin) |
|---|---|---|---|---|---|---|
| `A_FAIRE` | ✅ | ❌ | ❌ | ✅ | ✅ | ✅ |
| `EN_ROUTE` | ✅ | ❌ | ❌ | ✅ | ✅ | ✅ |
| `EN_COURS` | ❌ (409) | ✅ | ✅ si ≥1 activité | ✅ | ✅ | ⚠️ lecture seule |
| `TERMINEE` | ❌ | ✅ même jour | — | ❌ | ❌ | ✅ (valider) |
| `NON_REALISEE` | ✅ (reprise) | ❌ | ❌ | — | ✅ | ✅ |
| `REPORTEE` | ❌ | ❌ | ❌ | ❌ | — | ✅ |
| `VALIDEE` | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ |
| *programme* `CLOTURE` | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ après N-21 |

---

# Partie E — Parcours clic par clic — Administrateur

> Écrans du back-office web. Chaque étape indique **ce qui est cliqué**, **ce qui se passe**,
> **ce qui devient possible**, et **l'API appelée**.

## E.1 Accès

| # | Clic | Résultat | Actions possibles ensuite | API |
|---|---|---|---|---|
| E1.1 | Connexion | Session ouverte, rôles chargés | Si `ROLE_ADMIN`/`ROLE_SUPERVISEUR` : le menu **Tournées** apparaît | `POST /api/v1/auth/login` |
| E1.2 | Menu **Tournées → Planification** | Grille semaine : lignes = commerciaux de ses régions, colonnes = 7 jours. Chaque cellule montre une pastille (statut + nombre d'étapes) | Changer de semaine · filtrer par région · cliquer une cellule | `N-16` + `E-04` |

## E.2 Créer un programme

| # | Clic | Résultat | Actions possibles ensuite | API |
|---|---|---|---|---|
| E2.1 | Cellule **vide** (commercial × date) | Panneau latéral : « Créer le programme du 08/12 pour Jihed B. » avec 3 choix | **Partir de zéro** · **Dupliquer un programme existant** · **Appliquer un modèle** | — |
| E2.2 | **Partir de zéro** | Programme `BROUILLON` créé, éditeur ouvert, liste d'étapes vide | Ajouter des étapes | `N-13` |
| E2.3 | **Dupliquer** → choix du programme source | Les étapes du source sont recopiées, statuts remis à `A_FAIRE`, `origine = ADMIN` | Ajuster les étapes | `N-19` |
| E2.4 | **Appliquer un modèle** → choix du modèle | Étapes du modèle instanciées, `origine = MODELE` | Ajuster les étapes | `N-24` |
| E2.5 | Cellule **déjà occupée** | Ouvre le programme existant dans son état (`BROUILLON`, `PUBLIE`, `EN_COURS`, `CLOTURE`) | Selon le statut : éditer, publier, suivre ou lire | `N-17` |

## E.3 Composer les étapes

| # | Clic | Résultat | Actions possibles ensuite | API |
|---|---|---|---|---|
| E3.1 | Onglet **Portefeuille** (colonne de droite) | Liste des clients du commercial, avec *dernière visite*, *fréquence*, badge rouge « hors fréquence » | Trier par ancienneté de visite · rechercher · filtrer par ville | `A.2 n° 4` + `E-03` |
| E3.2 | **+** sur une ligne client (ou glisser-déposer dans la liste) | Le client devient une étape, placée en fin de liste, numérotée automatiquement, position GPS reprise de la fiche client | Configurer l'étape (E3.5) · en ajouter d'autres | local (persisté au E4.1) |
| E3.3 | Onglet **Carte** → clic sur un pin client | Même effet que E3.2, utile pour composer géographiquement | Idem | idem |
| E3.4 | **+ Point libre** → clic sur la carte | Étape `POINT_LIBRE` : libellé à saisir, pas de `cibleId` (zone de prospection, salon, dépôt) | Nommer le point · configurer | idem |
| E3.5 | Clic sur une **étape de la liste** | Formulaire d'étape : *objectif* (6 valeurs), *consigne* (texte libre, lu par le commercial), *heure prévue*, *durée prévue* | Enregistrer · supprimer l'étape · la déplacer | idem |
| E3.6 | **Glisser-déposer** une étape | Réordonne, `ordre` recalculé, `ordreInitial` figé à la première publication | Continuer · publier | idem |
| E3.7 | Icône **🗑** sur une étape | Suppression (confirmation si le programme est déjà publié) | — | `N-14` |
| E3.8 | Bouton **Optimiser l'ordre** *(P2)* | Réordonne par proximité géographique depuis le point de départ | Accepter · annuler | local |

## E.4 Régler et publier

| # | Clic | Résultat | Actions possibles ensuite | API |
|---|---|---|---|---|
| E4.1 | **Enregistrer** | Programme sauvegardé en `BROUILLON` — **toujours invisible du commercial** | Reprendre plus tard · publier · supprimer | `N-13` / `N-14` |
| E4.2 | Champ **Consignes du jour** | Message affiché en tête du panneau du commercial | — | idem |
| E4.3 | Interrupteur **Autoriser le réordonnancement** | Le commercial pourra réorganiser ses étapes | — | idem |
| E4.4 | Interrupteur **Autoriser les étapes hors programme** | Le commercial pourra s'ajouter des arrêts | — | idem |
| E4.5 | **Publier** | Contrôle : ≥ 1 étape, sinon 422. Passage en `PUBLIE`, notification au commercial, la cellule de la grille passe au vert | Modifier les étapes non commencées · annuler (si aucun check-in) | `N-15` |
| E4.6 | **Supprimer le programme** | Autorisé seulement si `BROUILLON` ou `PUBLIE` sans aucun check-in ; sinon le bouton est désactivé avec l'explication | — | `N-20` |

## E.5 Suivre la journée

| # | Clic | Résultat | Actions possibles ensuite | API |
|---|---|---|---|---|
| E5.1 | Menu **Tournées → Suivi du jour** | Tableau : un commercial par ligne, barre de progression, heure du dernier check-in, pastilles d'alerte | Rafraîchir · filtrer par région · ouvrir un programme | `N-18` |
| E5.2 | Clic sur une **ligne commercial** | Détail : la liste de ses étapes avec statuts, et la carte de ses points de check-in | Ouvrir une étape · appeler le commercial | `N-17` |
| E5.3 | Clic sur une **étape** | Fiche d'étape : horodatages, distance au client, `horsZone`, toutes les activités avec leurs `donnees` et leurs pièces jointes | Ouvrir une pièce jointe · valider l'étape · commenter | `N-17` |
| E5.4 | Clic sur une **pièce jointe** | Aperçu (photo du chèque, BL émargé, signature) | Télécharger | `A.5 n° 25` |
| E5.5 | Badge **⚠ Hors zone** | Explication : distance mesurée, précision GPS, commentaire du commercial | Valider quand même · demander une justification | — |
| E5.6 | Badge **⚠ Aucune étape commencée** | Alerte déclenchée si rien à 11 h | Appeler le commercial | — |
| E5.7 | Bouton **Valider l'étape** *(P2)* | Statut `VALIDEE`, contrôle a posteriori tracé | — | `N-25` |

## E.6 Exploiter et corriger

| # | Clic | Résultat | Actions possibles ensuite | API |
|---|---|---|---|---|
| E6.1 | Menu **Tournées → Activités** | Liste de toutes les activités, filtres : période, type, commercial, client | Filtrer · exporter · ouvrir une fiche | `N-22` |
| E6.2 | Filtre **type = Règlement client** | Tous les encaissements déclarés : montant, mode, n° de pièce, photo | Export comptable · rapprochement | `N-22` |
| E6.3 | Filtre **type = Livraison client** + *non conforme* | Toutes les livraisons avec écarts, par référence | Traiter les litiges | `N-22` |
| E6.4 | Filtre **type = Prospection** | Prospects remontés du terrain, convertis ou non | Convertir en client · affecter à un commercial | `N-22` + `A.2 n° 6` |
| E6.5 | **Exporter CSV / Excel** | Fichier de la sélection courante | — | `N-22` (`Accept: text/csv`) |
| E6.6 | **Rouvrir la journée** sur un programme `CLOTURE` | Motif obligatoire, retour en `EN_COURS`, le commercial peut à nouveau saisir, action tracée | Avertir le commercial | `N-21` |
| E6.7 | Menu **Tournées → Statistiques** | KPI par commercial/région/période (§10 du CDC) | Changer la période · exporter | `N-23` |
| E6.8 | Menu **Tournées → Modèles** | Liste des tournées types | Créer · modifier · appliquer à une date | `N-24` |

---

# Partie F — Parcours clic par clic — Commercial

## F.1 Ouverture

| # | Clic / événement | Résultat | Actions possibles ensuite | API |
|---|---|---|---|---|
| F1.1 | Connexion | Carte commerciale, chargement du programme du jour | — | `login` + `N-01` |
| F1.2 | *(programme reçu)* | **Panneau gauche ouvert** : date, compteur `0/9`, barre de progression, consignes du jour, 9 lignes d'étapes. Sur la carte : 9 marqueurs numérotés + tracé de l'itinéraire | Tout ce qui suit | `N-01` |
| F1.3 | *(aucun programme)* | Panneau replié, message « Aucun programme pour aujourd'hui » | **Réessayer** · travailler normalement (clients, stock, commandes) · s'ajouter une étape | `N-01` |
| F1.4 | *(hors-ligne avec cache)* | Programme affiché + bandeau « Hors-ligne — programme du 05/12 à 07:12 » | Tout, en local | SQLite |
| F1.5 | Notification « Votre programme est disponible » | Ouvre directement la carte avec le panneau ouvert | — | `N-01` |

## F.2 Le panneau gauche

| # | Clic | Résultat | Actions possibles ensuite |
|---|---|---|---|
| F2.1 | **Chevron ◀** / glissé vers la gauche | Panneau replié en onglet vertical de 44 dp affichant `4/9` ; la carte occupe tout l'écran. État mémorisé | Rouvrir à tout moment |
| F2.2 | **Onglet vertical ▶** | Panneau rouvert à sa largeur normale | — |
| F2.3 | **Une ligne d'étape** | La caméra se centre sur l'étape, le marqueur est sélectionné, la **fiche d'étape** s'ouvre (palier replié) | Tout F.3 |
| F2.4 | **Chip de filtre** (*À faire / En cours / Terminées / Problème*) | La liste se restreint ; les marqueurs des étapes masquées s'estompent | Cumuler · revenir à *Toutes* |
| F2.5 | **Sélecteur de date** (si l'admin publie à l'avance) | Charge le programme d'un autre jour (J-7 → J+7). Un jour futur est en **lecture seule** | Revenir à aujourd'hui |
| F2.6 | **Glisser-déposer** une ligne | Réordonne — seulement si l'admin l'a autorisé, sinon un message l'explique | Enregistrer l'ordre (`N-12`) |
| F2.7 | **+ Ajouter une étape** | Choix : *depuis mes clients* · *depuis la carte* · *nouveau prospect* | Voir F.8 |
| F2.8 | **Pastille de synchronisation** | Détail de la file : éléments en attente, en échec, dernière synchro réussie | **Synchroniser maintenant** · voir le motif d'un échec |
| F2.9 | **Compteur `4/9`** | Ouvre l'écran **Ma tournée** (vue liste plein écran + récapitulatif) | Clôturer la journée · consulter l'historique |

## F.3 La fiche d'étape

| # | Clic | Résultat | Actions possibles ensuite | API |
|---|---|---|---|---|
| F3.1 | *(ouverture)* — palier **replié** | Nom du client, adresse, **distance et temps estimé**, statut, objectif fixé par l'admin | Glisser vers le haut · *Itinéraire* · *Appeler* · *Check-in* | — |
| F3.2 | **Glisser vers le haut** — palier **moyen** | Consigne de l'admin, chronomètre, **grille des 6 activités**, liste des activités déjà saisies | Saisir une activité · voir l'historique client | — |
| F3.3 | **Glisser encore** — palier **plein** | Historique client : dernière visite, encours, dernières commandes, notes et rappels existants | Ajouter une note · créer un rappel · passer une commande | `A.2 n° 5` |
| F3.4 | **Itinéraire** | Ouvre Google Maps / Waze en navigation ; l'étape passe `EN_ROUTE` (visible côté admin) | Revenir dans l'app · faire le check-in | `N-05` |
| F3.5 | **Appeler** | Composeur avec le numéro du client | — | — |
| F3.6 | **Check-in** | Position capturée, étape `EN_COURS`, chronomètre lancé, **grille des activités déverrouillée**. Si > 300 m du client : bandeau « Vous semblez loin du client » + champ de justification, **sans blocage** | Saisir des activités · terminer · signaler non réalisée | `N-03` |
| F3.7 | **Check-in** sans réseau | Identique, marqué *en attente de synchronisation* | Tout continue | SQLite + file |

## F.4 Les six activités — détail de chaque formulaire

### F4.1 — Visite client

| # | Clic | Résultat | Champs / actions |
|---|---|---|---|
| a | Carte **Visite client** de la grille | Formulaire plein écran | *Objet* (liste : courtoisie, relance, présentation produit, réclamation, recouvrement) · *Interlocuteur* · *Fonction* · *Satisfaction* 1-5 étoiles · *Commentaire* · *Photos* · interrupteur **Suite à donner** |
| b | **Suite à donner** = oui | Un sélecteur de date apparaît | Choisir la date du rappel |
| c | **Enregistrer** | Activité créée, chip « Visite » ajouté à la fiche. Si *suite à donner* : un rappel local est programmé (réutilise `ClientReminder`) | Ajouter une autre activité · terminer l'étape |
| d | **Retour** sans enregistrer | Brouillon conservé : la réouverture repart là où le commercial s'est arrêté | Reprendre · abandonner explicitement |

### F4.2 — Commande client

| # | Clic | Résultat | Champs / actions |
|---|---|---|---|
| a | Carte **Commande client** | **L'écran de commande existant** s'ouvre, client déjà sélectionné | Rechercher un produit · vérifier le stock · fixer quantité, prix, remise |
| b | **Valider la commande** | `POST /api/v1/commandes` avec `X-User-Id` du client ; au retour, une activité `COMMANDE_CLIENT` est créée automatiquement avec `commandeId`, montant HT, nombre de lignes, mode de livraison | Revenir à la fiche d'étape |
| c | *(retour à la fiche)* | Chip « Commande 1 250,500 TND » ajouté ; le total commandé du jour augmente | Ajouter un règlement · terminer |
| d | **Abandonner la commande** | Aucune activité créée | — |

### F4.3 — Règlement client

| # | Clic | Résultat | Champs / actions |
|---|---|---|---|
| a | Carte **Règlement client** | Formulaire | *Montant* (clavier numérique) · *Devise* · *Mode* (espèces, chèque, traite, virement, TPE) · *N° de pièce* · *Banque* · *Date d'échéance* · *Commentaire* · **Photo du chèque/reçu** |
| b | Mode = **Chèque / Traite** | *N° de pièce*, *banque* et *échéance* deviennent obligatoires | Remplir |
| c | Montant **> seuil** (défaut 1 000 TND) | La pièce jointe devient obligatoire (RG-09) : l'enregistrement est refusé sans photo, avec le motif affiché | Prendre la photo |
| d | **Enregistrer** | Activité créée, chip « Règlement 1 500,000 TND · Chèque », total encaissé du jour mis à jour. L'écran rappelle qu'il s'agit d'une **déclaration** à rapprocher, pas d'une écriture comptable | Continuer |

### F4.4 — Livraison client

| # | Clic | Résultat | Champs / actions |
|---|---|---|---|
| a | Carte **Livraison client** | Formulaire | *N° de BL* · *Commande liée* (liste des commandes du client) · interrupteur **Conforme** · *Réceptionnaire* · *Commentaire* |
| b | **Conforme** = non | Tableau des écarts | **+ Ajouter un écart** : référence, quantité attendue, quantité reçue |
| c | **Signature** | Zone de signature au doigt | *Effacer* · *Valider* → image rattachée en pièce jointe `SIGNATURE` |
| d | **Photo du BL** | Appareil ou galerie, compression automatique | Reprendre |
| e | **Enregistrer** | Activité créée, chip « Livraison BL-2026-00871 · 2 écarts » | Continuer |

### F4.5 — Prospection

| # | Clic | Résultat | Champs / actions |
|---|---|---|---|
| a | Carte **Prospection** | Formulaire | *Raison sociale* · *Contact* · *Téléphone* · *Adresse* · **Position** (préremplie, ajustable sur la carte) · *Marques travaillées* · *Potentiel* (faible/moyen/fort) · *Concurrent en place* · *Intérêt* (oui/non/à revoir) · photos de la façade |
| b | **Ajuster la position** | Mode de sélection sur la carte déjà en place (`isPickingLocationFromMap`) | Confirmer le point |
| c | **Enregistrer** | Activité créée, chip « Prospection — fort potentiel » | Créer la fiche client · continuer |
| d | **Créer la fiche client** | Le formulaire client existant s'ouvre **prérempli** (mode prospect), position reprise | Compléter · enregistrer |
| e | **Enregistrer le client** | Client créé (`POST /api/v1/auth/register/client`), `clientCreeId` rattaché à l'activité. Hors-ligne : part en file priorité `creation`, l'id local est remplacé à la synchronisation | Le prospect est désormais un client visitable |

### F4.6 — Autres remarques

| # | Clic | Résultat | Champs / actions |
|---|---|---|---|
| a | Carte **Autres remarques** | Formulaire court | *Catégorie* (concurrence, affichage/PLV, litige, logistique, autre) · *Texte* · *Photos* |
| b | **Enregistrer** | Activité créée, chip « Remarque — concurrence » | Continuer |

> **Dans tous les cas** : position capturée à l'enregistrement, écriture SQLite immédiate, ajout à la
> file de synchronisation, et l'activité apparaît sur la fiche d'étape **avant** tout aller-retour
> réseau. Les photos partent en dernière priorité.

## F.5 Terminer une étape

| # | Clic | Résultat | Actions possibles ensuite | API |
|---|---|---|---|---|
| F5.1 | **Terminer l'étape** avec ≥ 1 activité | Check-out horodaté et géolocalisé, étape `TERMINEE`, compteur `5/9`, la fiche se ferme, la carte propose l'étape suivante | Lancer l'itinéraire vers l'étape suivante | `N-04` + `N-05` |
| F5.2 | **Terminer l'étape** sans activité | Refusé : « Enregistrez au moins une activité, ou indiquez pourquoi la visite n'a pas eu lieu » | Saisir une activité · déclarer non réalisée | — |
| F5.3 | **Non réalisée** | Choix d'un motif : client absent, fermé, refus, temps insuffisant, problème d'accès, autre | Choisir · annuler | `N-05` |
| F5.4 | Motif = **Autre** | Commentaire obligatoire | Saisir | `N-05` |
| F5.5 | **Reporter** | Sélecteur de date (J+1 par défaut) ; l'étape passe `REPORTEE` et une demande de replanification remonte à l'admin | Confirmer | `N-05` |
| F5.6 | **Rouvrir une étape terminée** (même jour, avant clôture) | Ajout d'une activité oubliée possible | Corriger · supprimer une activité | `N-06` / `N-07` / `N-08` |

## F.6 S'ajouter une étape hors programme

| # | Clic | Résultat | Actions possibles ensuite | API |
|---|---|---|---|---|
| F6.1 | **+ Ajouter une étape** → *Depuis mes clients* | Liste du portefeuille avec recherche | Sélectionner un client | `A.2 n° 3` |
| F6.2 | **+ Ajouter une étape** → *Depuis la carte* | Mode sélection : appui long sur un pin ou sur un point libre | Confirmer | — |
| F6.3 | **+ Ajouter une étape** → *Nouveau prospect* | Crée directement une étape `PROSPECT` et ouvre le formulaire de prospection | Saisir | `N-11` |
| F6.4 | *(après ajout)* | L'étape est ajoutée en fin de programme, `origine = COMMERCIAL`, distinguée visuellement, et visible du superviseur | Check-in · saisir · terminer | `N-11` |
| F6.5 | *(ajout refusé)* | Si l'admin a désactivé l'option : message explicatif, le bouton reste visible mais inactif | — | `403` |

## F.7 Clôturer la journée

| # | Clic | Résultat | Actions possibles ensuite | API |
|---|---|---|---|---|
| F7.1 | Compteur du panneau → **Ma tournée** | Vue liste plein écran : étapes groupées par statut, KPI du jour | Clôturer · consulter l'historique | — |
| F7.2 | **Clôturer la journée** | Contrôle : aucune étape `EN_COURS`, aucune `A_FAIRE` sans motif | Corriger ce qui bloque | — |
| F7.3 | *(contrôle échoué)* | Liste précise de ce qui manque, chaque ligne cliquable pour y aller directement | Terminer l'étape · déclarer non réalisée | — |
| F7.4 | *(contrôle réussi)* | **Récapitulatif** : 8/9 étapes réalisées, 11 activités (3 visites, 2 commandes, 2 règlements, 1 livraison, 2 prospections, 1 remarque), 12 850,500 TND commandés, 3 200,000 TND encaissés, 42 km, 7 h 20 | Ajouter une remarque de fin de journée · confirmer · annuler | — |
| F7.5 | **Confirmer la clôture** | Programme `CLOTURE`, fiches en lecture seule, file de synchronisation poussée | Consulter l'historique | `N-10` |
| F7.6 | *(clôture hors-ligne)* | Acceptée localement, envoyée au retour du réseau ; si le serveur refuse (422), la journée redevient modifiable avec le motif affiché | Corriger | file |
| F7.7 | **Historique** | 30 derniers jours en lecture seule : programmes, étapes, activités, pièces jointes | Consulter | `N-02` |

## F.8 Ce que le commercial ne peut jamais faire

| Interdit | Pourquoi | Ce qu'il peut faire à la place |
|---|---|---|
| Supprimer une étape posée par l'admin | Le programme est une affectation (RG-03) | La déclarer *non réalisée* ou *reportée* avec un motif |
| Voir le programme d'un collègue | Cloisonnement serveur | — |
| Modifier une activité après clôture | Traçabilité (RG-06, RG-08) | Demander la réouverture au superviseur (`N-21`) |
| Antidater un check-in | Intégrité des horodatages | Justifier par un commentaire |
| Voir un programme `BROUILLON` | Non publié (RG-02) | Attendre la publication |
| Réordonner si l'admin l'a interdit | Choix de l'admin (`autoriseReordonnancement`) | Suivre l'ordre donné |

---

# Partie G — Matrice écran / action / API

| Écran | Action utilisateur | API appelée | Existe ? |
|---|---|---|---|
| Login | Se connecter | `POST /api/v1/auth/login` | ✅ existe |
| Carte commerciale | Charger le programme du jour | `GET /api/v1/tournees/mon-programme` | ❌ **N-01** |
| Panneau programme | Changer de date | `GET /api/v1/tournees/mon-programme?date=` | ❌ **N-01** |
| Panneau programme | Réordonner les étapes | `PATCH /api/v1/tournees/{id}/ordre` | ❌ **N-12** |
| Panneau programme | Ajouter une étape | `POST /api/v1/tournees/{id}/etapes` | ❌ **N-11** |
| Panneau programme | Lister ses clients | `GET /api/v1/clients/my-clients` | ✅ existe |
| Fiche d'étape | Voir la fiche client | `GET /api/v1/clients/{id}` | ✅ existe |
| Fiche d'étape | Lancer l'itinéraire (`EN_ROUTE`) | `PATCH …/etapes/{id}/statut` | ❌ **N-05** |
| Fiche d'étape | Check-in | `POST …/etapes/{id}/check-in` | ❌ **N-03** |
| Fiche d'étape | Check-out | `POST …/etapes/{id}/check-out` | ❌ **N-04** |
| Fiche d'étape | Terminer / non réalisée / reporter | `PATCH …/etapes/{id}/statut` | ❌ **N-05** |
| Activité — visite | Enregistrer | `POST …/etapes/{id}/activites` | ❌ **N-06** |
| Activité — commande | Créer la commande | `POST /api/v1/commandes` | ✅ existe (+ **E-01**) |
| Activité — commande | Enregistrer l'activité | `POST …/etapes/{id}/activites` | ❌ **N-06** |
| Activité — commande | Vérifier le stock | `GET /api/v1/stocks/produit/{ref}` | ✅ existe |
| Activité — règlement | Enregistrer | `POST …/etapes/{id}/activites` | ❌ **N-06** |
| Activité — règlement | Joindre la photo du chèque | `POST …/activites/{id}/pieces` | ❌ **N-09** |
| Activité — livraison | Commandes du client | `GET /api/v1/commandes/mes-commandes` | ✅ existe |
| Activité — livraison | Joindre BL + signature | `POST …/activites/{id}/pieces` | ❌ **N-09** |
| Activité — prospection | Enregistrer | `POST …/etapes/{id}/activites` | ❌ **N-06** |
| Activité — prospection | Créer le client | `POST /api/v1/auth/register/client` | ✅ existe |
| Activité — toutes | Modifier / supprimer | `PUT` / `DELETE …/activites/{id}` | ❌ **N-07 / N-08** |
| Ma tournée | Clôturer la journée | `POST /api/v1/tournees/{id}/cloturer` | ❌ **N-10** |
| Ma tournée | Historique 30 jours | `GET /api/v1/tournees/mes-programmes` | ❌ **N-02** |
| Toute saisie | Listes fermées et seuils | `GET /api/v1/tournees/referentiels` | ❌ **N-26** |
| Admin — planification | Grille de la semaine | `GET …/admin/programmes?date=` | ❌ **N-16** |
| Admin — planification | Commerciaux d'une région | `GET /api/v1/users?role=&region=` | ⚠️ **E-04** |
| Admin — planification | Portefeuille d'un commercial | `GET /api/v1/clients/commercial/{id}/clients` | ✅ existe (+ **E-03**) |
| Admin — éditeur | Créer / modifier | `POST` / `PUT …/admin/programmes` | ❌ **N-13 / N-14** |
| Admin — éditeur | Publier | `POST …/admin/programmes/{id}/publier` | ❌ **N-15** |
| Admin — éditeur | Dupliquer | `POST …/admin/programmes/{id}/dupliquer` | ❌ **N-19** |
| Admin — éditeur | Supprimer | `DELETE …/admin/programmes/{id}` | ❌ **N-20** |
| Admin — suivi | Suivi du jour | `GET …/admin/suivi?date=` | ❌ **N-18** |
| Admin — suivi | Ouvrir un programme | `GET …/admin/programmes/{id}` | ❌ **N-17** |
| Admin — suivi | Ouvrir une pièce jointe | `GET /api/v1/files/download/{chemin}` | ✅ existe |
| Admin — suivi | Valider une étape | `POST …/admin/etapes/{id}/valider` | ❌ **N-25** |
| Admin — suivi | Rouvrir une journée | `POST …/admin/programmes/{id}/rouvrir` | ❌ **N-21** |
| Admin — activités | Lister / exporter | `GET …/admin/activites` | ❌ **N-22** |
| Admin — statistiques | KPI | `GET …/admin/stats` | ❌ **N-23** |
| Admin — modèles | Gérer / appliquer | `…/admin/modeles` | ❌ **N-24** |

**Lecture de la matrice** : 11 actions s'appuient sur des API **existantes**, 2 demandent une
**petite évolution** de l'existant, **26 routes sont à créer** — dont 12 seulement pour un MVP
fonctionnel de bout en bout.
