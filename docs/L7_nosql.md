# L7 · NoSQL — École de langues (groupe 07)

Scripts : `nosql/preparer_donnees.py`, `nosql/L7_redis.sh`, `nosql/L7_neo4j.sh`. Sorties : `sorties/L7_redis.log`, `sorties/L7_neo4j.log`.

Deux moteurs, chacun pour un besoin réel de la plateforme. Oracle reste la base de référence.

## 1. Données envoyées aux moteurs

`preparer_donnees.py` relit les CSV avec les mêmes règles que `02_chargement.sql` : seules les opérations valides sont gardées (354 458), et les doublons d'adresse sont fusionnés en une personne (21 471).

- **Minimisation** : aucun nom, prénom, email ni téléphone ne sort d'Oracle. Les moteurs ne reçoivent que des identifiants de personne et de session.
- **Fichiers générés** dans `nosql/generes/` (non versionnés : on les reconstruit à chaque lancement).

## 2. Redis : les places pendant la rentrée

### Besoin

Le pic de septembre concentre les inscriptions : 16 068 le 10/09/2026 (C4), 25 692 sur le mois contre environ 14 500 les autres mois. Dans Oracle, le package verrouille la ligne de chaque session (`SELECT ... FOR UPDATE`, L4) : deux demandes sur la même session s'attendent. Redis affiche et réserve les places en mémoire ; Oracle enregistre ensuite l'inscription confirmée.

### Modèle

| Clé | Type | Contenu |
|---|---|---|
| `places:<id_session>` | chaîne (compteur) | places restantes = capacité − places confirmées |
| `session:<id_session>` | hash | site, langue, capacité, date de début |
| `panier:<client>` | chaîne avec durée de vie | sessions réservées, gardées 10 minutes (`EX 600`) |

Seules les 1 923 sessions de septembre 2026 sont chargées : 3 846 clés, 1,95 Mo.

### Réservation tout ou rien

Un script Lua réserve une demande groupée sur plusieurs sessions. Redis l'exécute d'un bloc, sans qu'aucune autre commande ne s'intercale :

1. il vérifie que chaque session a au moins une place ; sinon il refuse et ne touche à rien ;
2. il retire une place à chaque session ;
3. il crée le panier, qui expire seul au bout de 10 minutes.

### Mesures

| Test | Résultat |
|---|---|
| 20 clients en même temps sur une session à 2 places | **2 acceptés, 18 refusés**, 0 place restante, aucune sur-réservation |
| Demande sur 3 sessions dont une pleine | refusée (`-1`), **aucune place retirée** sur les deux autres |
| Panier | durée de vie restante 581 s après création, puis suppression automatique |
| Débit (`redis-benchmark`, 100 000 réservations, 50 clients) | **13 800 réservations/s**, médiane 2,1 ms |

Le débit varie selon la charge de la machine : un premier passage avait donné 19 800 réservations/s.

### Limites

- **Deux sources pour les places** : Oracle reste juge. Si le package refuse l'inscription (sur-réservation), la place réservée dans Redis est rendue. Le compteur est reconstruit depuis Oracle chaque nuit et au redémarrage.
- **Panne de Redis** : les paniers en cours sont perdus, pas les inscriptions confirmées, qui sont dans Oracle.
- **Sécurité** : le kit fonctionne sans mot de passe. En production : ACL, TLS, et une instance par site.

## 3. Neo4j : recommander une langue ou un campus

### Besoin

Proposer à un étudiant une langue ou un campus de plus, pour construire une demande groupée sur plusieurs sites. En SQL, « les personnes qui suivent les mêmes langues que moi suivent aussi… » demande plusieurs auto-jointures sur des centaines de milliers de lignes ; dans un graphe, c'est un parcours de deux relations.

### Modèle

- **Nœuds** : `Personne {id}` (21 471), `Langue {nom}` (6), `Site {nom}` (3).
- **Relations** : `(Personne)-[:SUIT {nb}]->(Langue)` (118 426, `nb` = inscriptions confirmées), `(Personne)-[:FREQUENTE]->(Site)` (36 930).

Import : 2 min 20 s. Les relations sont agrégées en Python puis créées par `CREATE`. Un premier essai avec `MERGE` sur chaque relation dépassait 10 minutes, car chaque nœud Site porte environ 20 000 relations.

### Requêtes et résultats

| N° | Question | Résultat |
|---|---|---|
| R0 | Combien de langues suit une personne ? | 6 langues : 12 985 personnes · 5 : 6 792 · 4 : 1 486 · 3 : 196 · 2 : 12 |
| R1 | Langues à proposer à une personne qui n'en suit que 2 (personne 1475) | anglais, chinois, italien |
| R1 bis | Campus à proposer à une personne qui ne fréquente qu'un site (personne 1) | Angers (12 067 personnes proches), puis Bordeaux |
| R2 | Sites fréquentés ensemble | Angers-Tours 7 487 · Bordeaux-Tours 6 293 · Angers-Bordeaux 5 298 |
| R3 | Langues suivies ensemble | anglais-chinois 18 242 · FLE-anglais 18 224 · anglais-espagnol 18 209 |

### Ce que montrent les mesures

- **La recommandation de langue sert peu** : 60 % des personnes suivent déjà les 6 langues. Elle ne vise que les 1 694 personnes qui en suivent 4 ou moins.
- **La recommandation de campus est plus utile** : elle alimente les demandes groupées multi-sites, et la paire Angers-Tours est la plus fréquente.
- **Coût** : pour une personne qui suit les 6 langues, la requête fait 1,6 million d'accès (`DbHits`) en 1,2 s, car chaque nœud Langue relie presque tout le monde. Pour une recommandation à la volée, il faudrait précalculer les scores chaque nuit.

### Droit à l'effacement

`MATCH (p:Personne {id: 21000}) DETACH DELETE p` supprime la personne et toutes ses relations ; la vérification renvoie 0. Comme le graphe ne contient qu'un identifiant, l'effacer suffit.

## 4. Pourquoi ces deux moteurs

| Moteur | Besoin | Ce qu'Oracle fait moins bien |
|---|---|---|
| Redis | réserver des places au pic, sans attente | le verrou `FOR UPDATE` fait patienter les demandes sur une même session |
| Neo4j | recommander par proximité entre personnes | auto-jointures coûteuses ; parcours de relations naturel dans un graphe |

MongoDB est réservé au livrable 6 (collection shardée).
