# L6 · Distribution — École de langues (groupe 07)

Scripts : `scripts/13_sites.sql` à `18_export_mongodb.sql` pour Oracle, `19_mongodb_sharding.js` et `20_mongodb_panne.js` pour MongoDB.

## 1. Fragmentation

Nous simulons cinq sites avec cinq schémas Oracle : les trois campus, un site des données et le siège.

| Schéma | Contenu | Étudiants | Sessions | Demandes | Inscriptions |
|---|---|---|---|---|---|
| `SITE_BORDEAUX` | campus 2 | 4 646 | 10 486 | 77 968 | 78 676 (22,2 %) |
| `SITE_TOURS` | campus 3 | 9 820 | 21 963 | 161 893 | 162 669 (45,9 %) |
| `SITE_ANGERS` | campus 4 | 7 005 | 15 170 | 112 356 | 113 113 (31,9 %) |
| `SITE_DONNEES` | coordonnées, rejets, répliques | | | | |
| `SITE_SIEGE` | liens, vues globales, demandes en attente | | | | |
| Base d'origine | | 21 471 | 47 619 | 349 097 | 354 458 |

| Table | Fragmentation | Pourquoi |
|---|---|---|
| Session | horizontale, sur `id_campus` | chaque campus gère ses cours |
| Inscription | horizontale dérivée : elle suit sa session | le campus peut compter ses places seul |
| Demande | horizontale dérivée, avec copie | son statut sert sur chaque campus concerné |
| Etudiant | mixte : identité sur son campus, email et téléphone sur `SITE_DONNEES` | les coordonnées sont isolées (RGPD) |
| Campus, Langue | copiées partout | petites et presque jamais modifiées |

Les rejets vont sur `SITE_DONNEES`, car 220 d'entre eux n'ont pas de session, donc pas de campus. `Niveau` n'est pas répartie : aucune session du CSV n'a de niveau.

On pouvait ranger une inscription avec sa session ou avec son étudiant. 22 955 inscriptions (6,5 %) sont prises hors du campus de l'étudiant. En suivant l'étudiant, il faudrait interroger les autres campus pour savoir s'il reste une place, donc nous suivons la session.

Une demande peut engager plusieurs campus. Nous la copions sur chacun, ce qui ajoute seulement 3 120 lignes (0,9 %). Une seule copie est marquée `PILOTE = 'O'`, et c'est elle que lisent les vues du siège.

Ce découpage a deux inconvénients. Une clé étrangère ne peut pas viser un autre site, donc c'est la procédure du siège qui vérifie que l'étudiant existe. Et pour les 6,5 % d'inscriptions hors campus, la feuille d'appel doit passer par le siège, car le campus n'a pas le nom de l'étudiant.

Pour vérifier le découpage, `14_repartition.sql` compare la réunion des fragments aux tables d'origine, doublons compris : 0 ligne manquante et 0 ligne en trop pour Inscription, Demande et Etudiant. Ensuite, une contrainte `CHECK` empêche de ranger une session sur le mauvais campus (`ORA-02290`), et un campus ne peut pas lire les tables d'un autre (`ORA-00942`).

Le compte `club` reste en place pour les livrables L1 à L5. Dans un vrai déploiement, on le supprimerait après la répartition.

## 2. Vues globales du siège

Le siège interroge des vues (`V_SESSION`, `V_INSCRIPTION`, `V_DEMANDE`, `V_ETUDIANT`...) sans se soucier de l'endroit où sont les données. Nous avons recalculé C1 à C9 à travers ces vues : **les neuf valeurs sont les mêmes qu'au L2** (voir `L2_chargement_requetes.md`).

Quand la requête précise le campus, Oracle n'appelle que le bon site. On le voit dans la colonne `Starts` du plan, qui compte les appels :

| Requête sur `V_SESSION` | Bordeaux | Tours | Angers |
|---|---|---|---|
| `WHERE ID_CAMPUS = 3` | 0 | 1 | 0 |
| `WHERE PRIX_UNITAIRE > 590` | 1 | 1 | 1 |

### Demande groupée sur plusieurs campus

`PKG_SIEGE.INSCRIRE_GROUPE` demande à chaque campus concerné de verrouiller la session, de vérifier la date et les places, puis d'inscrire. Le COMMIT du siège valide tout d'un coup, avec une validation en deux phases.

| Test | Résultat |
|---|---|
| Une session dans chaque campus | acceptée partout |
| Même demande avec la session 16405 de Tours, complète | refus `ORA-20005`, aucune inscription ajoutée, même à Bordeaux |
| COMMIT coupé avant la décision | `ORA-02050`, puis Oracle annule sur les deux campus |
| COMMIT coupé après la décision | `ORA-02059`, mais la demande est bien sur les deux campus |

Dans aucun cas une demande ne reste enregistrée sur un campus et pas sur l'autre.

## 3. Panne de Tours et reprise

Nous avons choisi de couper Tours, notre plus gros campus, en bloquant son compte comme dans le lab. Pour continuer à lire ses données, `SITE_DONNEES` garde une réplique des sessions, demandes et inscriptions de chaque campus. Ces répliques sont des vues matérialisées : elles pèsent 33 Mo en tout, et mettre à jour celles de Tours prend entre 0,2 et 0,4 s.

| Moment | Action | Résultat |
|---|---|---|
| Avant | une inscription à la session 44 | il reste 2 places |
| Panne | places de la session 44 | la réplique répond 3 : elle a une inscription de retard |
| Panne | vue `V_SESSION` | échec `ORA-28000` |
| Panne | chiffre d'affaires par campus | disponible grâce aux répliques |
| Panne | inscription à Angers | acceptée |
| Panne | demande Bordeaux + Tours | mise en attente, sans prendre de place à Bordeaux |
| Panne | demande pour la session 16405, complète | mise en attente |
| Reprise | demandes en attente rejouées dans l'ordre | la première est acceptée, la seconde refusée (`ORA-20005`) |
| Reprise | écart entre Tours et sa réplique | 1 session, 2 demandes, 2 inscriptions |
| Après mise à jour | même écart | 0 |

La ligne importante est celle où la réplique annonce 3 places alors qu'il en reste 2. Si on acceptait des inscriptions à partir de la réplique, on créerait des sur-réservations. Nous préférons donc faire attendre les demandes qui touchent le campus en panne.

Du coup, il n'y a pas de conflit à résoudre à la reprise, puisque personne n'écrit dans la réplique. La règle du « dernier écrivain gagne » vue dans le lab aurait pu effacer une inscription.

Il reste des limites. Nous mettons les répliques à jour à la main ; en production, il faudrait une tâche planifiée, et le retard possible serait celui de son intervalle. Si `SITE_DONNEES` tombe, plus aucune inscription ne passe, car c'est là qu'on vérifie l'étudiant. Et comme nos cinq sites sont dans la même base, nos temps ne tiennent pas compte du réseau.

## 4. Collection MongoDB shardée

Nous exportons les 354 458 inscriptions vers une collection `inscriptions`, avec un shard par campus : Bordeaux sur `shard1`, Tours sur `shard2`, Angers sur `shard3`.

Nous avons chargé les mêmes données avec trois clés différentes, pour comparer leur répartition au total et le 10/09/2026, le jour du pic (16 068 inscriptions).

| Clé | Tous les documents (shard1 · 2 · 3) | Jour du pic |
|---|---|---|
| `{ id_campus: 1, id_session: 1 }` | 22,2 % · 45,9 % · 31,9 % | 22,1 % · 46,5 % · 31,4 % |
| `{ id_etudiant: "hashed" }` | 33,5 % · 32,3 % · 34,2 % | 33,4 % · 33,0 % · 33,7 % |
| `{ date_inscription: 1 }` | 33,3 % · 33,3 % · 33,3 % | 0 % · 0 % · **100 %** |

Nombre de shards interrogés selon la clé :

| Requête | campus + session | étudiant | date |
|---|---|---|---|
| Feuille d'appel d'une session | 1 | 3 | 3 |
| Inscriptions d'un campus | 1 | 3 | 3 |
| Historique d'un étudiant | 3 | 1 | 3 |
| Inscriptions du jour du pic | 3 | 3 | 1 |

La date paraît idéale au total, mais tout le pic de septembre tombe sur un seul shard. L'étudiant haché est la clé la mieux équilibrée. Son défaut est de mélanger les campus sur les trois shards : les données ne restent plus sur leur site, et la panne d'un shard gênerait tout le monde.

Nous gardons donc **`{ id_campus: 1, id_session: 1 }`**. Chaque inscription reste sur son site et les requêtes quotidiennes d'un campus n'interrogent qu'un shard. Nous avons ajouté la session parce que `id_campus` n'a que 3 valeurs : seul, il aurait bloqué les 162 669 documents de Tours en un morceau impossible à couper.

En contrepartie, le shard de Tours porte 2,1 fois plus de documents que celui de Bordeaux. Si Tours dépasse 60 % des inscriptions ou si son shard sature, on pourra ajouter un second shard à sa zone sans changer de clé. L'historique d'un étudiant interroge les trois shards, mais un index limite la lecture à ses 26 inscriptions.

Le chiffre d'affaires par campus calculé dans MongoDB redonne bien C5.

### Panne d'un shard

Avec le shard de Tours arrêté, Bordeaux et Angers répondent normalement (78 676 et 113 113 inscriptions). Les requêtes sur Tours et l'historique d'un étudiant échouent au bout de 8 s, le délai que nous avons fixé (`MaxTimeMSExpired`). Tout revient après le redémarrage.

Dans le kit, chaque shard n'a qu'un nœud. Avec trois nœuds, un autre prendrait le relais et Tours resterait disponible.

## 5. CAP et PACELC

PACELC se lit en deux temps : en cas de panne (P), on garde la disponibilité (A) ou la cohérence (C) ; le reste du temps (E), on privilégie la latence (L) ou la cohérence (C).

| Opération | CAP | PACELC | Ce que nous avons observé |
|---|---|---|---|
| Demande groupée répartie | CP | PC/EC | un campus en panne bloque la demande ; sinon le COMMIT attend tous les campus |
| Places restantes, avec bascule | AP | PA/EC | en panne, une réponse en retard ; sinon la valeur du campus |
| Chiffre d'affaires sur les répliques | AP | PA/EL | toujours disponible, sans appeler les campus, mais parfois en retard |
| Vues globales du siège | CP | PC/EC | `ORA-28000` plutôt qu'un résultat incomplet |
| Collection MongoDB | CP | PC/EC | les requêtes sur Tours échouent, sans réponse partielle |

Le classement change donc selon l'opération, même à l'intérieur d'Oracle. Pour réserver une place, nous voulons la bonne valeur. Pour consulter, un léger retard est acceptable.

## 6. RGPD

Les emails et téléphones sont seulement sur `SITE_DONNEES`, et un campus ne connaît que le nom de ses propres étudiants. Les répliques et MongoDB ne contiennent que l'identifiant de l'étudiant.

Cet identifiant reste une donnée personnelle. Pour effacer un étudiant, il faut passer par son campus, `SITE_DONNEES`, ses demandes sur chaque campus, les répliques et MongoDB. Il faut aussi supprimer le fichier `inscriptions_g07.json` après l'import.

## 7. Problèmes rencontrés

| Erreur | Cause | Solution |
|---|---|---|
| `ORA-01400` et `ORA-01722` dans `02_chargement.sql` | Git pour Windows ajoute des fins de ligne CRLF aux CSV | un fichier `.gitattributes` qui impose LF |
| `ORA-28081` en copiant les coordonnées | le masquage du L5 interdit `INSERT ... SELECT` sur ces colonnes | copie par variables PL/SQL |
| `ORA-04052` au lieu de `ORA-28000` pendant la panne | Oracle cache l'erreur de connexion quand on appelle une procédure distante : les demandes étaient refusées au lieu d'attendre | chercher dans toute la pile d'erreurs |
| `ORA-01940` en relançant `13_sites.sql` | des liens étaient encore connectés | le script ferme ces sessions d'abord |
| `ORA-01031` au test de coupure du COMMIT | il faut `FORCE ANY TRANSACTION` sur chaque site | droit donné pour le test, puis retiré |
