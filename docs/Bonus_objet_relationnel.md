# Bonus · Objet-relationnel — École de langues (groupe 07)

Script : `scripts/21_objet_relationnel.sql` (compte club, après `02_chargement.sql`). Sortie : `sorties/21_objet_relationnel.log`.

## 1. Les types

| Type | Hérite de | Attributs | Méthodes |
|---|---|---|---|
| `T_OFFRE` (non instanciable, `NOT FINAL`) | | code, prix, minutes | `PRIX_PAR_HEURE()`, `DESCRIPTION()` |
| `T_OFFRE_SESSION` | `T_OFFRE` | langue, campus | redéfinit `DESCRIPTION()` |
| `T_OFFRE_GROUPEE` | `T_OFFRE` | nombre de campus, nombre de sessions | redéfinit `PRIX_PAR_HEURE()` et `DESCRIPTION()` |

- **Héritage** : une session et une demande groupée sont toutes deux des offres. `T_OFFRE` n'est jamais créé seul (`NOT INSTANTIABLE`).
- **Méthode redéfinie** : `PRIX_PAR_HEURE()` divise le prix par la durée en heures. Pour une demande groupée qui engage au moins 2 campus, elle applique une remise de 10 % : la règle commerciale du parcours multi-campus est rangée avec la donnée.

## 2. Le catalogue

`OFFRE_CATALOGUE` est une table objet de `T_OFFRE`. Grâce à la substituabilité, elle reçoit les deux sous-types :

- les **1 923 sessions** de septembre 2026 (rentrée) ;
- les **2 667 demandes groupées**, au prix catalogue de leurs sessions.

## 3. Requêtes

| N° | Ce que montre la requête | Opérateur objet |
|---|---|---|
| 1 | nombre d'offres par sous-type : 1 923 sessions, 2 667 demandes groupées | `VALUE(o) IS OF (ONLY ...)` |
| 2 | la même méthode donne une règle différente selon le sous-type | appel polymorphe `o.PRIX_PAR_HEURE()` |
| 3 | prix horaire moyen d'une demande groupée selon le nombre de campus | `TREAT(VALUE(o) AS T_OFFRE_GROUPEE)` |
| 4 | prix horaire moyen d'une session seule, par langue | `TREAT(VALUE(o) AS T_OFFRE_SESSION)` |

### Résultats

Appel polymorphe (requête 2) :

| Offre | Description | Prix | Minutes | Prix par heure |
|---|---|---|---|---|
| G00002 | demande groupée : 2 sessions sur 2 campus | 1 008 | 210 | 259,20 (remise appliquée) |
| G00005 | demande groupée : 3 sessions sur 3 campus | 1 180 | 285 | 223,58 (remise appliquée) |
| S40 | session de allemand (campus 4) | 377 | 120 | 188,50 |
| G00001 | demande groupée : 2 sessions sur 2 campus | 398 | 165 | 130,25 (remise appliquée) |

Prix horaire moyen des demandes groupées (requête 3) :

| Campus engagés | Demandes | Prix par heure moyen |
|---|---|---|
| 1 | 793 | 300,00 |
| 2 | 628 | 273,27 |
| 3 | 1 246 | 268,07 |

Une session seule de la rentrée coûte en moyenne entre 311,92 (chinois) et 340,91 (allemand) de l'heure. La demande sur plusieurs campus revient donc moins cher à l'heure, ce qui encourage le parcours multi-campus.

## 4. Pourquoi un type objet ici

- **Une seule requête pour deux sortes d'offres** : pas d'union de deux tables, ni de colonnes vides pour l'un ou l'autre cas.
- **La règle suit la donnée** : changer la remise ne demande que de modifier le corps de `T_OFFRE_GROUPEE`, sans toucher aux requêtes.
- **Limite** : le catalogue est une copie, construite à partir des tables relationnelles. Il faut le reconstruire (relancer le script) après un changement de prix.
