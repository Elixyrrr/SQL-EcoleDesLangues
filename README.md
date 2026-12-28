# SQL-EcoleDesLangues

Projet Data Storage Systems · groupe 07 · École de langues (Bordeaux, Tours, Angers).

## Exécuter les scripts

Prérequis : le kit du cours, avec le conteneur `oracle-bdd` démarré (`docker compose up -d` dans `1-oracle-mysql`).

1. Depuis la racine de ce dépôt, copier les CSV dans le conteneur :
   ```
   docker cp donnees/. oracle-bdd:/opt/oracle/donnees_g07
   ```
2. En **SYSTEM** (mot de passe `oracle`, service `FREEPDB1`) : `scripts/00_repertoire.sql`
3. En **club** (mot de passe `club`, service `FREEPDB1`), dans l'ordre :

| Script | Livrable | Rôle |
|---|---|---|
| `scripts/01_schema.sql` | L1 | création des tables et des contraintes |
| `scripts/02_chargement.sql` | L2 | chargement des CSV et traitement des défauts |
| `scripts/03_controles.sql` | L2 | valeurs de contrôle C1 à C9 |
| `scripts/04_requetes.sql` | L2 | dix requêtes métier |
| `scripts/05_normalisation.sql` | L3 | fichier à plat, dépendances fonctionnelles, décomposition sans perte |
| `scripts/06_denormalisation.sql` | L3 | compteur de places, triggers et mesures |
| `scripts/07_triggers.sql` | L4 | journal d'audit et contrôle de la date d'inscription |
| `scripts/08_package.sql` | L4 | package de la demande groupée, tout ou rien |
| `scripts/09_session1.sql`, `09_session2.sql` | L4 | anomalie de concurrence, à lancer dans deux connexions |
| `scripts/10_optimisation.sql` | L5 | trois requêtes avant et après, vue matérialisée |
| `scripts/11_securite.sql` | L5 | rôles, vue de restriction, sécurité par ligne, masquage, audit ; en **SYSTEM** |
| `scripts/12_preuves.sql` | L5 | ce que voit chaque compte ; le script change lui-même de connexion |
| `scripts/13_objet_relationnel.sql` | Bonus | types objet avec héritage et méthode redéfinie, utilisés dans des requêtes |

Pour recharger les données, reprendre à partir de `01_schema.sql` : relancer `02_chargement.sql` seul prend plusieurs minutes.
Si un plan d'exécution ne s'affiche pas après un rechargement (`ORA-01403` dans `06` ou `10`), relancer le script : le plan apparaît au second passage.

En SQL*Plus, par exemple :
```
docker exec -it oracle-bdd sqlplus club/club@localhost:1521/FREEPDB1
```
puis `@chemin/vers/01_schema.sql`, et ainsi de suite.

## Exécuter le L6

Les scripts 01 à 12 doivent déjà être passés. Utiliser SQL*Plus, car plusieurs scripts changent eux-mêmes de connexion.

1. Copier les scripts dans le conteneur :
   ```
   docker cp scripts/. oracle-bdd:/opt/oracle/scripts_g07
   ```
2. Lancer les scripts du tableau dans l'ordre, chacun avec son compte. Taper `exit` à la fin de chaque script. Pour le premier :
   ```
   docker exec -it oracle-bdd sqlplus system/oracle@//localhost:1521/FREEPDB1 "@/opt/oracle/scripts_g07/13_sites.sql"
   ```

| Script | Compte / mot de passe | Rôle |
|---|---|---|
| `scripts/13_sites.sql` | `system/oracle` | comptes et tables des cinq sites |
| `scripts/14_repartition.sql` | `club/club` | répartition des données, 0 ligne perdue ou en trop |
| `scripts/15_siege.sql` | `SITE_SIEGE/siege` | liens, vues globales, C1 à C9 identiques au L2 |
| `scripts/16_repliques.sql` | `SITE_DONNEES/donnees` | copie des trois campus |
| `scripts/17_panne_reprise.sql` | `SITE_SIEGE/siege` | panne de Tours, puis reprise |
| `scripts/18_export_mongodb.sql` | `SITE_SIEGE/siege` | export des 354 458 inscriptions en JSON |

Erreurs normales (refus et pannes testés exprès) : `ORA-02290` et `ORA-00942` dans 14, `ORA-20005` dans 15, `ORA-28000`, `ORA-20005`, `ORA-20006`, `ORA-02050` et `ORA-02059` dans 17.

`13_tables_campus.sql` et `14_fin_chargement.sql` sont appelés par les autres : ne pas les lancer seuls. Pour tout relancer, repartir de `13_sites.sql`.

3. Démarrer le cluster MongoDB du kit (`docker compose up -d`, puis `docker compose run --rm init` dans `2-mongodb-cluster`), puis importer les données et comparer les clés de sharding :
   ```
   docker cp oracle-bdd:/tmp/inscriptions_g07.json .
   docker cp inscriptions_g07.json mongos:/tmp/inscriptions_g07.json
   docker cp scripts/19_mongodb_sharding.js mongos:/tmp/
   docker cp scripts/20_mongodb_panne.js mongos:/tmp/
   docker exec mongos mongoimport --db ecole_g07 --collection inscriptions_brut --drop --file /tmp/inscriptions_g07.json
   docker exec mongos mongosh --quiet /tmp/19_mongodb_sharding.js
   ```
4. Arrêter le shard de Tours, puis le redémarrer. Au premier passage, Tours échoue et les autres campus répondent ; au second, tout répond. Attendre une dizaine de secondes après `docker start` :
   ```
   docker stop shard2a
   docker exec mongos mongosh --quiet /tmp/20_mongodb_panne.js
   docker start shard2a
   docker exec mongos mongosh --quiet /tmp/20_mongodb_panne.js
   ```

## Livrable 7 : NoSQL (Redis et Neo4j)

Prérequis : `docker compose --profile redis --profile neo4j up -d` dans `3-nosql` du kit. Depuis la racine du dépôt, avec Git Bash :

```
python -I nosql/preparer_donnees.py donnees
bash nosql/L7_redis.sh > sorties/L7_redis.log
bash nosql/L7_neo4j.sh > sorties/L7_neo4j.log
```

| Script | Rôle |
|---|---|
| `nosql/preparer_donnees.py` | opérations valides, sans donnée personnelle, mises en forme pour chaque moteur |
| `nosql/L7_redis.sh` | places de la rentrée, réservation tout ou rien en Lua, paniers expirant seuls, débit |
| `nosql/L7_neo4j.sh` | graphe personnes-langues-sites, recommandations, effacement d'une personne |

## Documents

- `docs/L1_modele.md` : règles de gestion, schéma entité-association, schéma relationnel
- `docs/L2_chargement_requetes.md` : traitement des défauts, valeurs de contrôle, requêtes et résultats
- `docs/L3_normalisation.md` : fichier à plat, dépendances fonctionnelles, décomposition, dénormalisation
- `docs/L4_plsql_transactions.md` : triggers, package, anomalie de concurrence
- `docs/L5_optimisation_securite.md` : plans avant et après, vue matérialisée, droits de chaque compte
- `docs/L6_distribution.md` : fragmentation, vues globales, panne et reprise, sharding MongoDB, CAP et PACELC
- `docs/L7_nosql.md` : Redis et Neo4j, modèles, mesures, limites
- `docs/Bonus_objet_relationnel.md` : types, héritage, méthode redéfinie, résultats

## Usage de l'IA

Claude Code (Anthropic) a été utilisé pour :

- le livrable 3 : scripts `05_normalisation.sql` et `06_denormalisation.sql`, document `L3_normalisation.md` ;
- le livrable 4 : scripts `07` à `09`, document `L4_plsql_transactions.md` ;
- le livrable 5 : scripts `10` à `12`, document `L5_optimisation_securite.md` ;
- le livrable 6 : scripts `13_sites.sql` à `20_mongodb_panne.js`, `.gitattributes`, document `L6_distribution.md` ;
- le livrable 7 : dossier `nosql/`, document `L7_nosql.md` ;
- le bonus : script `13_objet_relationnel.sql`, document `Bonus_objet_relationnel.md` ;
- le déplacement du statut dans `DEMANDE` : scripts `01` à `04`, documents L1 et L2 ;
- les schémas Excalidraw du L1.

Le groupe a choisi de déplacer le statut et de retenir le compteur de places comme dénormalisation.
