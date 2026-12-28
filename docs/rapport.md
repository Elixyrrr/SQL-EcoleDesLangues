# Plateforme de données — École de langues (groupe 07)

Membres : Ilyes · Nicolas · Racim · Heriol

Siège : Paris. Sites : Bordeaux, Tours, Angers. Opération groupée : **demande groupée sur plusieurs campus** (tout ou rien). Pic : **rentrée de septembre**.
Moteurs : Oracle AI Database 26ai Free (kit du cours, compte `club`), MongoDB shardé (3 shards), Redis, Neo4j. Dépôt Git : https://github.com/Elixyrrr/SQL-EcoleDesLangues

## Valeurs de contrôle

Requêtes : `scripts/03_controles.sql` (annexe A). Les neuf valeurs ont aussi été calculées directement sur les CSV : elles concordent.

| N° | Mesure | Valeur |
|---|---|---|
| C1 | personnes distinctes | **21 471** (21 544 lignes − 73 doublons d'email ; les 32 lignes sans email comptent chacune pour une personne) |
| C2 | opérations non valides | **397** : session inexistante 220 · date après le début 97 · montant négatif 80 |
| C3 | opérations valides confirmées | **326 469** |
| C4 | jour avec le plus d'opérations valides | **10/09/2026 : 16 068** |
| C5 | chiffre d'affaires par site | Angers **39 082 945** · Bordeaux **27 333 192** · Tours **56 080 982** |
| C6 | personnes actives sur au moins deux sites | **12 356** |
| C7 | sessions en sur-réservation | **15** |
| C8 | demandes groupées engageant au moins deux sites | **1 874** |
| C9 | places confirmées par langue | allemand 52 705 · anglais 54 870 · chinois 54 681 · espagnol 54 579 · FLE 55 104 · italien 54 530 |

## L1 · Modèle

| Décision | Justification |
|---|---|
| Entité **Demande** entre Etudiant et Session ; association porteuse **INSCRIRE** (date, places, montant) | représenter l'opération groupée (`id_groupe`) : 2 667 groupes de 2 à 4 sessions |
| **Statut** porté par la demande, pas par l'inscription | R10 (tout ou rien) : garanti par la structure ; repéré en L3 (non 2NF) |
| Date portée par l'inscription | dans 1 559 groupes, les dates diffèrent d'une ligne à l'autre |
| Niveau facultatif et réflexive **PRECEDER** (prérequis) | les CSV ne donnent aucun niveau ; R16 ajoutée par le groupe |
| Un siège unique (index unique sur le rôle) | R1 |

16 règles de gestion (`docs/L1_modele.md`). Tests du script `01_schema.sql` : 9 tables, exécuté deux fois de suite sans erreur ; deuxième siège refusé (`ORA-00001`), session de 50 min (`ORA-02290`), session inexistante (`ORA-02291`), montant négatif (`ORA-02290`).

![Schéma entité-association](L1_schema_EA.png)

![Schéma relationnel](L1_schema_relationnel.png)

## L2 · Chargement et requêtes

| Décision | Mesure ou résultat |
|---|---|
| Tables externes Oracle, colonnes lues en texte, formats de conversion explicites | résultat identique avec des paramètres régionaux français ou par défaut |
| Doublons d'email : fusion vers le plus petit identifiant, trace dans `FUSION_ETUDIANT` | 73 fiches fusionnées, 21 471 étudiants |
| Opérations non valides : rejet tracé dans `REJET_INSCRIPTION` avec motif | 397 rejets, aucune ligne perdue |
| Sessions en sur-réservation conservées | 15 (C7) : valides selon la définition du sujet |
| Une demande par `id_groupe` et une par inscription isolée | 349 097 demandes, dont 2 667 groupées |
| Division R4 écrite par comptage | 3 619 étudiants, 0,07 s contre 1 min 34 s en double négation |

Les dix requêtes métier (`scripts/04_requetes.sql`) couvrent jointure externe, HAVING, sous-requête corrélée, division, fenêtrage et récursivité. Exemples : R1 Siège 0 · Bordeaux 4 646 · Tours 9 820 · Angers 7 005 ; R8 demandes groupées sur 1, 2 et 3 sites : 793 · 628 · 1 246 ; R10 niveaux A1 → C1.

## L3 · Normalisation et dénormalisation

| Décision | Mesure ou résultat |
|---|---|
| Fichier à plat `OPERATION_PLAT` construit depuis les CSV | 354 458 lignes ; anomalies : siège absent (insertion), 36 lignes par téléphone (mise à jour), session 13724 perdue (suppression) |
| 9 dépendances fonctionnelles, 5 écartées par les données | ex. `id_demande → date_inscription` fausse dans 1 559 demandes |
| Décomposition jusqu'en BCNF : Inscription, Demande, Etudiant, Session, Campus | sans perte : comparaison dans les deux sens, 0 écart |
| Dénormalisation : compteur `PLACES_CONFIRMEES` dans Session, maintenu par 2 triggers | places de 596 sessions de Tours : 3 360 → 375 blocs ; une session : 1 760 → 3 blocs |

Le compteur sert l'affichage des listes de sessions à la rentrée ; un index ne suffit pas pour une liste. Son coût : 2 000 annulations en 0,08 s au lieu de 0,01 s. La vue `V_ECART_PLACES` vérifie qu'il reste juste.

## L4 · PL/SQL et transactions

| Décision | Mesure ou résultat |
|---|---|
| Triggers d'audit sur Inscription et Demande, sans nom ni email | une modification donne deux lignes `UPDATE-ANCIEN` / `UPDATE-NOUVEAU` |
| Trigger `TRG_INSCRIPTION_DATE` pour R12 | refus `ORA-20001` ; un CHECK ne peut pas comparer deux tables |
| Package `PKG_INSCRIPTION.INSCRIRE_GROUPE` : point de sauvegarde, `FOR UPDATE` par identifiant croissant | demande 44 + 695 + 2474 (complète) : refus `ORA-20005`, aucune inscription gardée |
| Pas de COMMIT dans le package | l'appelant décide de la transaction |
| Anomalie de concurrence (mise à jour perdue) | sans verrou : **2 places pour une capacité de 1** ; avec le package : **1 pour 1** |

Le verrou ne porte que sur les sessions demandées. SERIALIZABLE donnerait `ORA-08177` et obligerait à rejouer : au pic, attendre est plus simple que rejouer.

## L5 · Optimisation et sécurité

| Décision | Avant | Après |
|---|---|---|
| Q1 historique d'un étudiant : index `IX_DEMANDE_ETUDIANT` | 1 379 blocs, `TABLE ACCESS FULL` | 147 blocs, `INDEX RANGE SCAN` |
| Q2 feuille d'appel : index (id_session, id_demande) | 1 775 blocs | 45 blocs |
| Q3 inscriptions du jour du pic : index sur la date et condition en intervalle | 1 735 blocs | 45 blocs |
| Vue matérialisée `MV_CA_SITE_MOIS` avec réécriture (C5) | 3 370 blocs | 6 blocs |

Les index sur clés étrangères manquaient : Oracle n'indexe que les clés primaires. `TRUNC(date)` empêchait l'usage de l'index. La vue est rafraîchie chaque nuit, car un rafraîchissement à chaque COMMIT ralentirait le pic.

| Compte | Ce qu'il voit |
|---|---|
| `G07_ACCUEIL` | 21 471 étudiants par une vue, sans coordonnées ; table refusée (`ORA-00942`) |
| `G07_TOURS` / `G07_ANGERS` | 9 820 / 7 005 étudiants de son campus (sécurité par ligne), email et téléphone masqués |
| `G07_DPO` | tout en clair, et le journal d'audit ; aucune modification (`ORA-41900`) |

L'audit unifié trace aussi les refus (code 2004 pour le compte d'accueil). Limite : le masquage cache l'affichage, pas la recherche par valeur.

## L6 · Distribution

| Décision | Mesure ou résultat |
|---|---|
| Un schéma par campus, plus `SITE_DONNEES` (coordonnées, rejets, répliques) et `SITE_SIEGE` (liens et vues globales) | inscriptions : Tours 162 669 (45,9 %) · Angers 113 113 (31,9 %) · Bordeaux 78 676 (22,2 %) ; 0 ligne manquante, 0 en trop (L6-1) |
| Inscription rangée avec sa **session**, pas avec son étudiant | 22 955 inscriptions (6,5 %) sont prises hors du campus de l'étudiant (L6-1bis) |
| Demande copiée sur chaque campus engagé, avec une copie pilote | 3 120 lignes en plus (0,9 %) |
| Vues globales au siège | C1 à C9 identiques au L2 ; `WHERE ID_CAMPUS = 3` n'appelle que Tours (L6-3, L6-4a, L6-4b) |
| Demande multi-campus validée en deux phases | session complète à Tours : `ORA-20005`, rien n'est gardé à Bordeaux ; COMMIT coupé avant la décision : 0 campus sur 2 ; après : 2 sur 2 (L6-5, L6-8) |
| Panne de Tours : lecture sur réplique, demandes en attente | la réplique annonce 3 places au lieu de 2 ; à la reprise, 1 demande acceptée et 1 refusée, écart ramené à 0 (L6-6a à L6-7b) |
| Clé de sharding `{ id_campus: 1, id_session: 1 }` | une requête de campus interroge 1 shard sur 3 (L6-9, L6-10) |

**Fragmentation.** L'inscription suit sa session pour que chaque campus compte ses places seul. En suivant l'étudiant, il aurait fallu interroger les autres campus avant chaque inscription. L'étudiant est coupé en deux : son nom reste sur son campus, son email et son téléphone vont sur `SITE_DONNEES`. En contrepartie, une clé étrangère ne peut pas viser un autre site : c'est la procédure du siège qui vérifie que l'étudiant existe.

**Panne.** Nous avons bloqué Tours, le plus gros campus. Bordeaux et Angers continuent d'inscrire, et le chiffre d'affaires reste lisible sur les répliques. Mais nous n'acceptons pas d'inscription à partir d'une réplique : avec 3 places affichées pour 2 réelles, nous aurions créé des sur-réservations. Les demandes qui touchent Tours attendent donc son retour. Limite : les répliques sont rafraîchies à la main, il faudrait une tâche planifiée en production.

**Clé de sharding.** Trois clés testées sur les 354 458 inscriptions :

| Clé | Répartition totale | Jour du pic (10/09/2026) | Shards interrogés pour un campus |
|---|---|---|---|
| **campus + session** | 22,2 · 45,9 · 31,9 % | 22,1 · 46,5 · 31,4 % | **1** |
| étudiant haché | 33,5 · 32,3 · 34,2 % | 33,4 · 33,0 · 33,7 % | 3 |
| date | 33,3 · 33,3 · 33,3 % | 0 · 0 · **100 %** | 3 |

La date envoie tout le pic sur un seul shard. L'étudiant haché est mieux équilibré, mais il mélange les campus. Nous gardons campus + session : les données restent sur leur site, et la panne du shard de Tours ne gêne ni Bordeaux ni Angers. Le prix à payer : le shard de Tours porte 2,1 fois plus de documents que celui de Bordeaux, et l'historique d'un étudiant interroge les trois shards.

**CAP et PACELC.** Le classement dépend de l'opération, pas du moteur :

| Opération | CAP | PACELC | Observé |
|---|---|---|---|
| Demande groupée | CP | PC/EC | un campus en panne la bloque |
| Places restantes | AP | PA/EC | la réplique répond pendant la panne, avec du retard |
| Chiffre d'affaires sur répliques | AP | PA/EL | toujours disponible, parfois en retard |
| Vues globales du siège | CP | PC/EC | `ORA-28000` plutôt qu'un résultat incomplet |
| MongoDB shardé | CP | PC/EC | les requêtes sur Tours échouent, sans réponse partielle |

Pour réserver, il faut la bonne valeur ; pour consulter, un léger retard est acceptable.

Scripts `13_sites.sql` à `20_mongodb_panne.js`, détail dans `docs/L6_distribution.md`. Les numéros entre parenthèses renvoient aux captures en annexe.

## L7 · NoSQL

| Moteur | Besoin | Mesure ou résultat |
|---|---|---|
| Redis | réserver des places au pic sans attendre le verrou Oracle | 1 923 sessions de septembre, 1,95 Mo ; 20 clients sur 2 places : **2 acceptés, 18 refusés** ; demande avec une session pleine : aucune place retirée ; **13 800 réservations/s**, médiane 2,1 ms |
| Neo4j | recommander une langue ou un campus | 21 471 personnes, 118 426 SUIT, 36 930 FREQUENTE ; campus proposé à la personne 1 : Angers ; paire de sites la plus fréquente : Angers-Tours 7 487 |

La réservation est un script Lua exécuté d'un bloc : tout ou rien, et le panier expire seul après 10 minutes. Oracle reste juge : un refus du package rend la place dans Redis. Les moteurs ne reçoivent que des identifiants, aucun nom, email ni téléphone. La recommandation de langue sert peu (60 % des personnes suivent déjà les 6 langues) ; celle de campus alimente les demandes multi-sites. Import Neo4j : 2 min 20 s en `CREATE` agrégé, contre plus de 10 min en `MERGE`.

## Bonus · Objet-relationnel

| Décision | Mesure ou résultat |
|---|---|
| Type abstrait `T_OFFRE` (`NOT INSTANTIABLE`, `NOT FINAL`) et sous-types `T_OFFRE_SESSION`, `T_OFFRE_GROUPEE` | table objet `OFFRE_CATALOGUE` : 1 923 sessions et 2 667 demandes groupées |
| `PRIX_PAR_HEURE()` redéfinie : 10 % de remise dès 2 campus | prix horaire moyen : 300,00 (1 campus) · 273,27 (2) · 268,07 (3) ; session seule : 311,92 à 340,91 |

Une seule requête traite les deux sortes d'offres (`IS OF`, `TREAT`, appel polymorphe), et la règle commerciale reste avec la donnée.

## ADR

### ADR-01 · Demande groupée « tout ou rien » dans Oracle

**Statut** : accepté le 27/12/2026, relu et validé par Nicolas. La version complète au format du cours est le document Word d'Ilyes ; en voici l'essentiel.

**1. Contexte.** 2 667 demandes groupées de 2 à 4 sessions, dont 1 874 sur au moins deux sites (C8). Au pic du 10/09/2026 : 16 068 inscriptions sur 5 656 sessions, au plus 11 par session et 4 dans la même seconde. Une demande ne doit jamais être enregistrée en partie, ni créer de sur-réservation.

**2. Options.** A. Une inscription par session, sans lien entre elles. B. Package PL/SQL avec point de sauvegarde et `FOR UPDATE`. C. Isolation SERIALIZABLE avec rejeu. D. Contrôle dans l'application.

**3. Critères.**

| Critère | A | **B package + verrou** | C SERIALIZABLE | D application |
|---|---|---|---|---|
| Cohérence | −− (demande partielle) | ++ (tout ou rien, 0 sur-réservation) | + (refus `ORA-08177`) | − (dépend de chaque client) |
| Disponibilité | + | + (attente limitée aux sessions demandées) | − (demande perdue sans rejeu) | + |
| Latence | ++ | + (0,3 ms pour 3 sessions) | + | + |
| Volumétrie | + | + | + | + |
| Coût | ++ | + (un package) | − (logique de rejeu) | − |
| Sécurité | − | ++ (seul point d'entrée) | + | − |

**4. Mesures.** Sans verrou : 2 places pour une capacité de 1 (L4). Avec le package : 1 pour 1, et la seconde demande refusée en entier. SERIALIZABLE : `ORA-08177`. 200 appels pour une demande de 3 sessions : 0,06 s.

**5. Décision.** Option B : la demande est enregistrée dans Oracle par `PKG_INSCRIPTION.INSCRIRE_GROUPE`, et le statut est porté par la demande.

**6. Conséquences et risques.** Deux demandes sur la même session s'attendent. Une insertion directe dans Inscription contourne le contrôle : l'application doit passer par le package. Seuil de révision : si l'attente au pic dépasse une seconde, passer à l'ADR-02.

**7. RGPD.** Données : identifiant de l'étudiant, montants. Minimisation : le journal d'audit ne garde que des identifiants. Conservation : 3 ans après la dernière session. Effacement : la demande et ses inscriptions suivent l'étudiant, sur chaque campus et dans les répliques. Localisation : France.

### ADR-02 · Places de la rentrée dans Redis, devant Oracle

**Statut** : accepté le 27/12/2026.

**1. Contexte.** 25 692 inscriptions en septembre contre environ 14 500 les autres mois, 16 068 le 10/09 (C4). Le package verrouille chaque session demandée : dans le test du L4, la seconde demande attend la fin de la première. Il faut afficher et réserver des places sans attente, Oracle restant la référence.

**2. Options.** A. Oracle seul avec `FOR UPDATE` (existant). B. Verrou optimiste (colonne version et nouvelle tentative). C. Redis : compteur par session et script Lua, Oracle confirme ensuite. D. MongoDB : `$inc` conditionnel.

**3. Critères.**

| Critère | A Oracle | B optimiste | **C Redis + Lua** | D MongoDB |
|---|---|---|---|---|
| Cohérence | ++ (0 sur-réservation mesurée) | + (nouvelles tentatives) | + (Lua atomique ; Oracle reste juge) | + |
| Disponibilité | − (attente sur le verrou) | + | + (reconstruit depuis Oracle) | + |
| Latence | − | + | ++ (médiane 2,1 ms) | + |
| Volumétrie | ++ | ++ | ++ (1,95 Mo) | ++ |
| Coût | ++ | + | + (un conteneur) | + |
| Sécurité | ++ | ++ | − (sans mot de passe dans le kit) | + |

**4. Mesures** (`sorties/L7_redis.log`). 20 clients sur 2 places : 2 acceptés, 18 refusés. Demande de 3 sessions dont une pleine : aucune place retirée. 13 800 réservations par seconde avec 50 clients (19 800 lors d'un premier passage).

**5. Décision.** Option C : Redis réserve toutes les sessions de la demande d'un bloc, puis `PKG_INSCRIPTION` confirme dans Oracle. Le verrou Oracle n'est tenu que le temps de l'écriture.

**6. Conséquences et risques.** Deux sources pour les places : Oracle reste juge, un refus rend la place, et le compteur est reconstruit chaque nuit et au redémarrage. Une panne de Redis perd les paniers en cours, pas les inscriptions confirmées. Seuil de révision : si le pic reste sous 1 000 inscriptions par heure, l'option A suffit.

**7. RGPD.** Données : identifiants de panier et de session, aucun nom ni contact. Conservation : 10 minutes (durée de vie du panier). Effacement : automatique à l'expiration, sans persistance disque en production. Localisation : une instance par site, en France.

### ADR-03 · Répartir les inscriptions sur les shards par campus et session

**Statut** : proposé le 28/12/2026 par Racim, à valider par le groupe.

**1. Contexte.** La collection MongoDB contient 354 458 inscriptions : 162 669 à Tours (45,9 %), 113 113 à Angers, 78 676 à Bordeaux. Le jour du pic, le 10/09/2026, en concentre 16 068 (C4). Les campus lisent surtout la feuille d'appel d'une session et leurs propres inscriptions. Il faut une clé qui garde ces lectures sur un seul shard et qui limite l'effet d'une panne.

**2. Options.** A. `{ id_campus: 1, id_session: 1 }`, avec une zone par campus. B. `{ id_etudiant: "hashed" }`. C. `{ date_inscription: 1 }`, en trois périodes de même taille.

**3. Critères.**

| Critère | **A campus + session** | B étudiant haché | C date |
|---|---|---|---|
| Cohérence | + (primaire de chaque shard) | + | + |
| Disponibilité | ++ (Tours en panne : Bordeaux et Angers répondent) | − (chaque campus est réparti sur les trois shards) | − (idem) |
| Latence | ++ (feuille d'appel : 1 shard, 6 documents lus) | − (3 shards, 354 458 lus) | − (3 shards, 354 458 lus) |
| Volumétrie | − (Tours : 2,1 fois Bordeaux) | ++ (32,3 à 34,2 % par shard) | −− (100 % du pic sur un shard) |
| Coût | + (trois zones à gérer) | ++ | − (périodes à redécouper) |
| Sécurité | + (données d'un campus sur son shard ; ni compte ni TLS dans le kit) | − (campus mélangés) | − (campus mélangés) |

**4. Mesures** (`19_mongodb_sharding.js`, `20_mongodb_panne.js`, captures L6-9 et L6-10). Répartition des trois clés : tableau du L6. Historique d'un étudiant : 3 shards avec A, 1 seul avec B, 26 documents lus dans les deux cas. Shard de Tours arrêté, avec la clé A : 78 676 inscriptions lues à Bordeaux et 113 113 à Angers ; Tours échoue après 8 s (`MaxTimeMSExpired`).

**5. Décision.** Nous choisissons A, parce que les lectures courantes d'un campus restent sur un shard et que la panne d'un site ne bloque pas les autres. La session complète la clé, car `id_campus` seul n'a que 3 valeurs et les documents de Tours formeraient un bloc impossible à découper.

**6. Conséquences et risques.** Les shards sont déséquilibrés et l'historique d'un étudiant interroge les trois : il échoue donc si un seul est en panne. Dans le kit, un shard n'a qu'un nœud ; il en faudrait trois pour que Tours reste disponible. Seuil de révision : si Tours dépasse 60 % des inscriptions, nous ajoutons un second shard à sa zone, sans changer de clé. Si l'historique d'un étudiant devient la lecture principale, nous reprendrons l'option B.

**7. RGPD.** Données : identifiant de l'étudiant, sessions, dates et montants ; ni nom, ni email, ni téléphone. Minimisation : un shard ne contient que les inscriptions de son campus ; le siège les voit toutes. Conservation : 3 ans après la dernière session, comme dans l'ADR-01, par une purge planifiée qui reste à écrire. Effacement : supprimer par `id_etudiant` sur les trois shards, mais aussi dans Oracle (campus, `SITE_DONNEES`, répliques), dans les sauvegardes et dans le fichier d'export `inscriptions_g07.json`. Localisation : France, un shard par campus ; dans le kit, tout est sur la même machine.

## Annexes
