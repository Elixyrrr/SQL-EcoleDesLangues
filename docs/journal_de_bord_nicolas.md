# Journal de bord — Nicolas (groupe 07)

Ma part du projet : les livrables 3 (normalisation), 4 (PL/SQL et transactions) et 5 (optimisation et sécurité), à partir du modèle et du chargement d'Ilyes.

## 26/12/2026 — Livrable 3 : normalisation

### Décisions

| Décision | Raison |
|---|---|
| Statut déplacé d'Inscription vers Demande | avec R10, il dépend de la demande seule : Inscription n'était pas en 2NF. L'analyse des dépendances avec Claude Code l'a montré, j'ai choisi de corriger le modèle plutôt que d'assouplir R10 |
| Compteur `PLACES_CONFIRMEES` comme dénormalisation, tenu par deux triggers | les places restantes sont lues très souvent à la rentrée. Pour les 596 sessions de Tours du 10 au 30/09 : environ 3 360 blocs sans compteur, 375 avec |
| Fichier à plat construit depuis les CSV, pas depuis nos tables | sinon la preuve de la décomposition sans perte tournerait en rond |

### Impasses et erreurs

| Problème | Résolution |
|---|---|
| Pour une seule session, un simple index suffit presque (32 blocs, contre 3 avec le compteur) | compteur gardé pour les listes de sessions, où l'index n'est pas utilisé ; la limite est écrite dans le document |
| Relancer `02_chargement.sql` seul dépassait 200 s : la clé étrangère vers la session n'a pas d'index | repartir de `01_schema.sql`, noté dans le README |
| `ORA-01403` à la place de quatre plans d'exécution, après un rechargement | cause comprise au L5 : la première exécution après la recréation des tables ne garde pas le curseur. Relancer le script suffit |

### Vérifications

- Décomposition : 354 458 lignes à plat et autant après jointure, 0 perdue, 0 inventée.
- C1 à C9 et R1 à R10 inchangées après le déplacement du statut.
- Compteur : 0 écart avec la somme réelle, après annulation, ajout, modification et suppression.

## 26/12/2026 — Livrable 4 : PL/SQL et transactions

### Décisions

| Décision | Raison |
|---|---|
| Un journal d'audit commun à Inscription et Demande | le statut est dans la demande : sans elle, les annulations ne seraient pas tracées |
| R12 vérifiée par un trigger | la règle compare deux tables, un `CHECK` ne peut pas le faire |
| Verrou `SELECT ... FOR UPDATE` sur chaque session, par identifiant croissant | deux demandes ne prennent pas la même place, et le risque d'interblocage est limité |
| Pas de `COMMIT` dans le package | c'est l'appelant qui décide ; en cas d'erreur, retour au point de sauvegarde |

### Erreurs et corrections

| Erreur | Correction |
|---|---|
| Triggers d'audit invalides (`ORA-04098`) : `DELETING` et `INSERTING` utilisés dans un `INSERT` | valeur calculée avant, dans une variable PL/SQL |
| Tests liés à la date du jour : les sessions s'arrêtent au 31/12/2026 | date passée en paramètre, fixe dans les tests |

### Vérifications

- Sans verrou, deux sessions inscrivent chacune un étudiant : 2 places confirmées pour une capacité de 1. Avec le package, la seconde attend 5 s puis elle est refusée (`ORA-20005`).
- Une demande sur trois sessions, dont une complète, est refusée en entier.

## 26/12/2026 — Livrable 5 : optimisation et sécurité

### Décisions

| Décision | Raison |
|---|---|
| Index sur les clés étrangères de Demande et d'Inscription | historique d'un étudiant : 1 379 blocs, puis 147 ; feuille d'appel : 1 775, puis 45 |
| Vue matérialisée plutôt que partitionnement | le chiffre d'affaires par site passe de 3 370 à 6 blocs, sans changer la requête |
| Sécurité par ligne, masquage et audit unifié | la consigne en demandait un ; les trois se complètent |
| Un compte absent de `COMPTE_SITE` ne voit aucun étudiant | un oubli de configuration ne doit pas ouvrir l'accès |

### Impasses et erreurs

| Problème | Résolution |
|---|---|
| Inscriptions du jour du pic : l'index seul lit encore 952 blocs, à cause de `TRUNC` sur la colonne | condition réécrite en intervalle : 45 blocs |
| Étudiant témoin de Bordeaux qui était en fait de Tours | remplacé par l'étudiant 4 dans `12_preuves.sql` |
| Le masquage n'empêche pas de retrouver un étudiant en filtrant sur son vrai numéro | limite testée et écrite dans le document |

### Vérifications

- Chaîne complète rejouée depuis `01_schema.sql` : seuls les refus volontaires des tests et l'affichage de plans décrit au L3 restent, et C1 à C9 sont inchangées.
- `G07_TOURS` voit 9 820 étudiants et `G07_ANGERS` 7 005, avec la même requête.

## 27/12/2026 — Relecture de l'ADR-01

- ADR-01 d'Ilyes relue avec l'aide de Claude Code, puis validée : pas d'erreur majeure. Les chiffres du contexte, recalculés sur les CSV, sont exacts.
- Point relevé, non bloquant : `FUSION_ETUDIANT` garde aussi des emails, à compter dans les copies à effacer (RGPD).

## Usage de l'IA

J'ai utilisé Claude Code (Anthropic) pour écrire et tester les scripts des livrables 3 à 5, trouver la cause des erreurs ci-dessus, rédiger les documents et ce journal, et relire l'ADR-01. J'ai choisi le déplacement du statut et le compteur de places parmi les options proposées.
