# Journal de bord — groupe 07, École de langues

## 28/11/2026 — Analyse des données et premier schéma entité-association

### Défauts trouvés dans les CSV

Sur 21 544 étudiants, 47 619 sessions et 354 855 inscriptions.

| Défaut trouvé | Nombre | Traitement (décidé le 21/12) |
|---|---|---|
| Étudiants en double (même email, à la casse et aux espaces près) | 73 | fusion, avec trace dans `FUSION_ETUDIANT` |
| Étudiants sans email | 32 | acceptés, email vide |
| Inscriptions à une session inexistante | 220 | rejet tracé dans `REJET_INSCRIPTION` |
| Inscriptions après le début de la session | 97 | rejet tracé |
| Inscriptions avec un montant négatif | 80 | rejet tracé |
| Sessions en sur-réservation | 15 | conservées : elles sont comptées dans C7 |

### Décisions du premier schéma

| Décision | Raison |
|---|---|
| Une entité Demande entre Etudiant et Session | représenter l'inscription groupée (`id_groupe`) : 2 667 groupes de 2 à 4 sessions |
| Date portée par l'inscription, pas par la demande | dans 1 559 groupes, les dates diffèrent d'une ligne à l'autre |
| Ville de l'étudiant non reprise | toujours égale à celle de son campus |

## 30/11/2026 — Installation du kit

- Kit du cours installé. Le script de vérification confirme que Docker, Oracle et MySQL répondent.

## 21/12/2026 — Livrable 1 : corrections du schéma, schéma relationnel et script

### Dépôt Git

- Dépôt GitHub `Elixyrrr/SQL-EcoleDesLangues` créé et rendu public, pour que tout le groupe puisse le consulter sans attendre les identifiants GitHub de chacun.

### Décisions

| Décision | Raison |
|---|---|
| Niveau facultatif pour une session (0,1) | les CSV ne donnent pas le niveau |
| `id_inscription` comme clé d'Inscription | retrouver chaque ligne du CSV ; le couple (session, demande) reste unique |
| Capacité non contrôlée à la création des tables | un `CHECK` ne voit qu'une ligne ; contrôle prévu en L4 |

### Impasses

- **Niveau rattaché à une langue, et obligatoire pour une session.** Il aurait fallu inventer un niveau pour les 47 619 sessions. Abandonné : Niveau est indépendant de Langue, et facultatif.
- **Association ternaire entre Session, Langue et Niveau.** Une session sans niveau n'aurait pas pu avoir de langue. Remplacée par deux associations binaires : `porte sur` et `relève`.
- **Une seule inscription par étudiant et par session**, comme dans la base du club. Cette règle refuserait 155 inscriptions valides et confirmées. Abandonnée.

### Erreurs et corrections

| Erreur | Correction |
|---|---|
| `code_groupe` souligné comme identifiant dans le schéma entité-association | seul `id_demande` est identifiant : `code_groupe` est vide pour les inscriptions isolées |
| Clé étrangère de Niveau nommée `id_niveau`, comme sa clé primaire | renommée `id_prerequis` |
| Clés étrangères d'Inscription écrites sans # | # ajoutés |
| Bloc PL/SQL de suppression des tables trop compliqué | remplacé par `DROP TABLE IF EXISTS` |

### Tests du script `01_schema.sql`

Exécuté deux fois de suite sur une installation neuve d'Oracle : aucune erreur, 9 tables créées. Des opérations interdites ont ensuite été tentées, et toutes ont été refusées. Exemples de messages obtenus :

| Essai | Message d'Oracle |
|---|---|
| Deuxième siège | `ORA-00001: unique constraint (CLUB.UX_CAMPUS_SIEGE) violated` |
| Session de 50 minutes | `ORA-02290: check constraint (CLUB.CK_SESSION_DUREE) violated` |
| Inscription à une session inexistante | `ORA-02291: integrity constraint (CLUB.FK_INSCRIPTION_SESSION) violated - parent key not found` |
| Montant négatif | `ORA-02290: check constraint (CLUB.CK_INSCRIPTION_MONTANT) violated` |

### Aide de l'IA

- Règles de gestion rédigées avec l'aide de Claude (Anthropic), pour garder leur cohérence avec les données des CSV.

## 22/12/2026 — Livrable 2 : chargement et requêtes

### Décisions

| Décision | Raison |
|---|---|
| Lecture des CSV par des tables externes Oracle, colonnes lues en texte | tout le chargement reste en SQL ; les conversions sont explicites |
| Formats de conversion fixés (`TO_DATE`, `TO_NUMBER` avec `NLS_NUMERIC_CHARACTERS`) | le résultat ne dépend pas des paramètres régionaux du poste |
| Inscriptions non valides gardées dans `REJET_INSCRIPTION`, avec leur motif | aucune ligne des CSV n'est perdue ; C2 se calcule sur cette table |
| Division (R4) écrite par comptage plutôt que par double négation | même résultat (3 619), mais 0,07 s contre 1 min 34 s |
| Statistiques calculées à la fin du chargement (`DBMS_STATS`) | l'optimiseur connaît le volume réel des tables |

### Erreurs et corrections

| Erreur | Correction |
|---|---|
| `ORA-01722: impossible de convertir une valeur de chaîne contenant '3' en un nombre : MONTANT`, sur `309.00`, avec le format `S999999D99` | format `999999D99`, qui accepte les montants avec ou sans signe |
| `ORA-00979: NVL(NVL("REJET_INSCRIPTION"."MOTIF",'TOTAL'),'TOTAL') : doit apparaître dans la clause GROUP BY ou être utilisé dans une fonction d'agrégation`, sur la requête C2 | l'alias `MOTIF` portait le nom de la colonne : renommé `MOTIF_REJET`, total obtenu par `GROUPING(MOTIF)` |

### Vérifications

- Chaîne complète rejouée sur une installation neuve d'Oracle, avec des paramètres régionaux français puis par défaut : aucune erreur.
- C1 à C9 identiques à un calcul indépendant fait directement sur les CSV.

## 27/12/2026 — Schémas du L1, captures et ADR-01

### Décisions

| Décision | Raison |
|---|---|
| Statut déplacé de l'inscription vers la demande, sur les deux schémas du L1 | choix fait par Nicolas en L3 (26/12) : la dépendance id_demande → statut montrait qu'Inscription n'était pas en 2NF ; aucun groupe n'a de statuts différents |
| Statut non intégré à la clé primaire de Demande | id_demande suffit à identifier une demande |
| ADR-01 sur l'inscription groupée « tout ou rien » | décision centrale du sujet, appuyée sur C8 et sur les tests du L4 |

### Travail réalisé

- Scripts de L3 à L5 rejoués sur une installation neuve d'Oracle : aucune erreur, hormis les refus volontaires des tests ; C1 à C9 inchangées.
- Captures des valeurs de contrôle C1 à C9 dans SQL Developer, connexion `BDD-club` : les neuf valeurs sont exactes.
- ADR-01 rédigée, relue et validée par Nicolas le 27/12 (statut « accepté ») ; la contrainte imposée reste à compléter quand l'enseignante l'aura donnée.

### Mesures pour l'ADR-01

- Le scénario de concurrence du L4, rejoué en isolation SERIALIZABLE : la seconde session est refusée par `ORA-08177: can't serialize access for this transaction`. Il reste 1 place confirmée pour une capacité de 1, mais la demande serait perdue sans rejeu.
- Un parcours de 3 sessions par le package prend 0,3 ms (200 appels en 0,06 s).
- Jour du pic (10/09/2026) : 16 068 inscriptions sur 5 656 sessions, 11 au plus par session, 4 au plus dans la même seconde.

### Aide de l'IA

- Format de l'ADR-01 (structure du modèle du cours) et sa version Word créés avec l'aide de Claude (Anthropic).
- Rédaction de ce journal de bord faite avec l'aide de Claude (Anthropic).

### Dépôt Git

- Collaborateurs ajoutés dès que leur identifiant GitHub a été transmis : Nicolas (Kotaorie) le 26/12, Racim (RacimZennadi) et Heriol (heriol-valdo) le 27/12.

### Impasses

- Un bonus objet-relationnel et une version du L6 ont été préparés, puis retirés : d'autres membres du groupe les avaient déjà faits.
