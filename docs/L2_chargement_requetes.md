# L2 · Chargement et requêtes — École de langues (groupe 07)

Scripts : `scripts/00_repertoire.sql`, `02_chargement.sql`, `03_controles.sql`, `04_requetes.sql`.

## 1. Chargement

Les CSV sont lus par des tables externes Oracle (`EXT_CAMPUS`, `EXT_ETUDIANT`, `EXT_SESSION`, `EXT_INSCRIPTION`), puis insérés dans les tables du modèle. Toutes les colonnes sont lues en texte et converties avec un format explicite : le résultat ne dépend pas des paramètres régionaux du poste.

| Fichier | Lignes | Chargées | Écartées | Où sont les écartées |
|---|---|---|---|---|
| campus.csv | 4 | 4 | 0 | |
| etudiants.csv | 21 544 | 21 471 | 73 | `FUSION_ETUDIANT` |
| sessions.csv | 47 619 | 47 619 | 0 | |
| inscriptions.csv | 354 855 | 354 458 | 397 | `REJET_INSCRIPTION` |

Aucune ligne n'est perdue : chaque ligne écartée est conservée, avec son motif.

### Traitement des défauts

| Défaut | Nombre | Traitement |
|---|---|---|
| Étudiants en double : même email après mise en minuscules et suppression des espaces | 73 | correction : fusion vers la fiche de plus petit identifiant ; inscriptions rattachées à cette fiche. Les 73 fiches écartées sont exactement celles dont l'email contient des majuscules ou des espaces |
| Étudiants sans email | 32 | acceptés : chaque fiche compte pour une personne |
| Inscription à une session inexistante | 220 | rejet tracé, motif `SESSION_INEXISTANTE` |
| Montant négatif | 80 | rejet tracé, motif `MONTANT_NEGATIF` |
| Inscription après le début de la session | 97 | rejet tracé, motif `DATE_APRES_DEBUT` |
| Sessions en sur-réservation | 15 | conservées : les inscriptions sont valides selon la définition du sujet |

Aucune inscription ne cumule deux motifs.

### Opérations groupées

Une demande est créée par `id_groupe` (2 667) et une par inscription isolée, soit 349 097 demandes. Son identifiant est le plus petit `id_inscription` qu'elle contient. Neuf groupes portaient deux identifiants d'étudiant : ce sont des doublons, rattachés à la même fiche après fusion.

## 2. Valeurs de contrôle

| Valeur | Résultat |
|---|---|
| C1 · personnes distinctes | 21 471 |
| C2 · opérations non valides | 397 : 220 session inexistante, 97 date après le début, 80 montant négatif |
| C3 · opérations valides confirmées | 326 469 |
| C4 · jour avec le plus d'opérations valides | 10/09/2026 : 16 068 opérations |
| C5 · chiffre d'affaires par site | Angers 39 082 945 · Bordeaux 27 333 192 · Tours 56 080 982 |
| C6 · personnes ayant des opérations valides sur au moins deux sites | 12 356 |
| C7 · sessions en sur-réservation | 15 |
| C8 · opérations groupées engageant au moins deux sites | 1 874 |
| C9 · places confirmées par catégorie | allemand 52 705 · anglais 54 870 · chinois 54 681 · espagnol 54 579 · FLE 55 104 · italien 54 530 |

Requêtes : `scripts/03_controles.sql`, dans l'ordre C1 à C9.

## 3. Requêtes métier

| N° | Énoncé | Type exigé | Résultat |
|---|---|---|---|
| R1 | Nombre d'étudiants rattachés à chaque campus, siège compris | jointure externe | Siège 0 · Bordeaux 4 646 · Tours 9 820 · Angers 7 005 |
| R2 | Étudiants ayant annulé au moins trois inscriptions (les dix premiers) | HAVING | jusqu'à 8 annulations (étudiant 263) |
| R3 | Par campus, sessions de septembre 2026 plus chères que la moyenne de leur langue sur ce campus | sous-requête corrélée | Angers 303 · Bordeaux 205 · Tours 429 |
| R4 | Étudiants ayant une inscription confirmée sur chacun des trois sites | division | 3 619 |
| R5 | Inscriptions par jour du 1er au 15 septembre 2026, avec le cumul | fenêtrage | environ 330 par jour, 16 068 le 10/09 |
| R6 | Les trois sessions qui rapportent le plus sur chaque site | fenêtrage | 1res : Angers 8 985 · Bordeaux 9 328 · Tours 8 805 |
| R7 | Taux d'annulation par langue | | de 7,80 % (chinois) à 8,05 % (italien) |
| R8 | Demandes groupées selon le nombre de sites engagés | | 1 site : 793 · 2 sites : 628 · 3 sites : 1 246 |
| R9 | Taux de remplissage moyen des sessions de 2026, par site | | Angers 57,2 % · Bordeaux 58 % · Tours 56,9 % |
| R10 | Niveaux à valider, dans l'ordre, pour atteindre C1 | récursive | A1, A2, B1, B2, C1 |

### Choix à justifier

- **Division par comptage.** La version par double négation (`NOT EXISTS` imbriqués) donne le même résultat, 3 619, mais en 1 min 34 s, contre 0,07 s pour le comptage. Elle sera reprise en L5 comme requête lente à optimiser.
- **Pic de la rentrée.** R5 montre que le 10/09/2026 concentre 16 068 inscriptions, environ 50 fois un jour ordinaire. Ce chiffre servira pour la distribution (L6) et les ADR.
- **Statistiques.** Le chargement se termine par `DBMS_STATS.GATHER_SCHEMA_STATS`, pour que l'optimiseur connaisse le volume réel des tables. Les plans mesurés en L5 partiront de cet état.
