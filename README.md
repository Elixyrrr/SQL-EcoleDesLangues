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

En SQL*Plus, par exemple :
```
docker exec -it oracle-bdd sqlplus club/club@localhost:1521/FREEPDB1
```
puis `@chemin/vers/01_schema.sql`, et ainsi de suite.

## Documents

- `docs/L1_modele.md` : règles de gestion, schéma entité-association, schéma relationnel
- `docs/L2_chargement_requetes.md` : traitement des défauts, valeurs de contrôle, requêtes et résultats
