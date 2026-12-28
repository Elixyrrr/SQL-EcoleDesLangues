# Déclaration d'usage de l'IA · groupe 07 (École de langues)

## 1. Outils utilisés

| Membre | Outil |
|---|---|
| Ilyes | Claude (Anthropic) |
| Nicolas | Claude Code (Anthropic) |
| Racim | Claude Code (Anthropic) |
| Heriol | Claude Code (Anthropic) |

## 2. Pour quoi faire (Ilyes)

- **Règles de gestion (L1) :** aide à la rédaction, pour garder leur cohérence avec les données des CSV.
- **ADR-01 :** format de l'ADR (structure du modèle du cours) et sa version Word.
- **Journal de bord :** aide à la rédaction.

### Nicolas

- **Livrables 3 à 5 (`05_normalisation.sql` à `12_preuves.sql`, documents L3 à L5) :** écriture des scripts SQL et PL/SQL, et rédaction des documents.
- **Déplacement du statut dans DEMANDE :** adaptation des scripts `01` à `04` et des documents L1 et L2, et schémas du L1 en version Excalidraw.
- **Tests, mesures et débogage :** exécution des scripts sur Oracle, relevé des blocs lus et recherche de la cause des erreurs `ORA-`.
- **ADR-01 :** aide à la relecture, avec un nouveau calcul des chiffres du contexte à partir des CSV.
- **Journal de bord et cette partie de la déclaration :** rédaction, à partir de l'historique du projet.

### Racim

- **Livrable 6 (`13_sites.sql` à `20_mongodb_panne.js`, `L6_distribution.md`) :** écriture des scripts SQL, PL/SQL et MongoDB, et rédaction et mise en forme du document.
- **Tests et débogage :** automatisation des vérifications dans des conteneurs neufs et recherche de la cause des erreurs `ORA-`.
- **Rapport et ADR-03 :** aide à la rédaction et à la structuration, à partir des mesures du projet.
- **Fusion avec `main` et journal de bord :** aide à la résolution des conflits Git et à la rédaction du journal.
- **Ce que j'ai fait moi-même :** j'ai relancé les tests du L6 dans SQL Developer et en ligne de commande pour faire les captures.

## 3. Ce que j'ai gardé, ce que j'ai corrigé

- **Règles de gestion :** j'ai gardé les 16 règles, chacune vérifiée par rapport aux CSV du groupe. J'ai corrigé la place du statut, déplacé dans DEMANDE pour respecter R10 (voir le cas ci-dessous).
- **ADR-01 :** j'ai gardé la structure du modèle du cours et la version Word. L'ADR a été relue et validée par Nicolas avant d'être acceptée.
- **Journal de bord :** j'ai gardé la mise en forme par date et par rubrique. J'ai corrigé la date de la première entrée, remplacée par le 28/11, date réelle de mon analyse et de mon premier schéma, et j'ai fait retirer la section « Reste à faire ».

### Nicolas

- **Gardé :** le déplacement du statut dans DEMANDE et le compteur de places, que j'ai choisis parmi les options proposées par l'IA.
- **Corrigé :** j'ai demandé de suivre le style déjà présent dans le dépôt, pour les documents comme pour les commentaires des scripts.

### Racim

- **Gardé :** la répartition par campus et la clé de sharding campus + session, parce que les mesures les justifient (nombre de shards interrogés, répartition du jour du pic).
- **Corrigé :** les documents et les commentaires, trop longs et trop rigides dans la première version. La lecture partielle de MongoDB a été retirée, car elle ne fonctionnait pas pendant la panne.

## 4. Cas où l'IA s'est trompée

- **Statut placé dans INSCRIPTION au lieu de DEMANDE.** La règle R10 rattachait le statut à la demande, mais l'IA m'avait conseillé de le laisser dans INSCRIPTION. Détecté au L3, pendant l'analyse des dépendances faite par Nicolas avec Claude Code : la dépendance id_demande → statut montrait qu'INSCRIPTION n'était pas en 2NF. Nicolas a choisi de corriger le modèle. Corrigé en déplaçant le statut dans DEMANDE, sur le schéma entité-association et sur le schéma relationnel.
- **Triggers d'audit invalides (L4, Nicolas).** Le code écrit par l'IA utilisait `DELETING` et `INSERTING` à l'intérieur d'un `INSERT`, ce qu'Oracle refuse. Détecté à l'exécution du script (`ORA-04098`). Corrigé en calculant la valeur avant, dans une variable.
- **Mauvais étudiant témoin (L5, Nicolas).** L'IA avait présenté l'étudiant 9 comme un étudiant de Bordeaux, alors qu'il est de Tours. Détecté en lisant le résultat du script de preuves. Corrigé avec l'étudiant 4.
- **Demandes refusées au lieu d'attendre pendant la panne de Tours (L6, Racim).** Le code écrit par l'IA cherchait l'erreur `ORA-28000` (compte bloqué). Mais à travers une procédure distante, Oracle renvoie `ORA-04052`, et les demandes étaient refusées. Détecté en lançant le script de panne : elles n'arrivaient pas dans la file d'attente. Corrigé en cherchant l'erreur dans toute la pile.
- **Une hésitation inventée (L6, Racim).** Le document du L6 disait que le groupe avait « hésité » entre deux façons de ranger les inscriptions, ce que rien ne prouvait. Détecté à la relecture et remplacé par la mesure des inscriptions hors campus (6,5 %).

## Partie d'Heriol

- **Pour quoi faire :** j'ai utilisé Claude Code pour m'aider à écrire les scripts du livrable 7 (Redis et Neo4j) et du bonus objet-relationnel, à rédiger le rapport et à fusionner les branches.
- **Ce que j'ai gardé et corrigé :** j'ai relu et exécuté chaque script sur notre base ; les résultats du rapport viennent de ces exécutions. J'ai demandé de reprendre le modèle du groupe (tables, noms, compte `club`) plutôt qu'un autre schéma.
- **Cas où l'IA s'est trompée :** elle avait proposé d'importer le graphe Neo4j avec `MERGE` sur chaque relation. L'import dépassait 10 minutes ; je l'ai constaté à l'exécution, et nous sommes passés à une agrégation en Python suivie de `CREATE` (2 min 20 s).
