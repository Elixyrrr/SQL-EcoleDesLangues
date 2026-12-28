# Journal de bord — Racim Zennadi (groupe 07)

J'ai d'abord travaillé avec l'équipe sur le socle commun : comprendre les données et discuter des choix d'architecture de départ. Ilyes et Nicolas ont ensuite écrit les livrables 1 à 5, et j'ai pris en charge le livrable 6, la distribution avec Oracle et MongoDB.

## Démarrage en équipe

Cette phase correspond aux livrables 1 à 5 : le modèle, le chargement des données, la normalisation, les triggers et le package, puis l'optimisation et la sécurité.

Le L6 dépend directement de ces choix. Il répartit les tables du L1, doit retrouver les valeurs C1 à C9 du L2, reprend la règle « tout ou rien » du L4 et doit tenir compte de la sécurité du L5.

## 27/12/2026 — Livrable 6

Je suis parti de la branche `feat/livrable5`, avec les scripts des livrables 1 à 5 rejoués sur une installation neuve d'Oracle.

### Répartir les données

Le kit n'a qu'une base Oracle. J'ai donc simulé les sites avec cinq schémas reliés par des liens : les trois campus, un site des données et le siège.

Il fallait ensuite choisir où ranger une inscription : avec sa session ou avec son étudiant ? Une requête qui compare le campus de l'étudiant à celui de la session donne 22 955 inscriptions hors campus (6,5 %). En suivant l'étudiant, un campus ne pourrait plus compter ses places seul. J'ai donc rangé l'inscription avec sa session.

Une demande peut engager plusieurs campus, alors je la copie sur chacun. Ça n'ajoute que 3 120 lignes (0,9 %).

Pour le RGPD, les emails et les téléphones restent uniquement sur `SITE_DONNEES`. En les copiant, je suis tombé sur `ORA-28081` : le masquage du L5 interdit `INSERT ... SELECT` sur ces colonnes. Je suis passé par des variables PL/SQL.

Autre surprise, `ORA-01940` en relançant `13_sites.sql`, parce que des liens étaient encore connectés. Le script ferme maintenant ces sessions avant de recréer les comptes.

### Couper Tours

Pendant la panne, une réplique permet de continuer à lire les données de Tours. Mais elle annonçait 3 places alors qu'il en restait 2. Accepter des inscriptions à partir de cette copie aurait créé des sur-réservations. J'ai donc choisi de mettre les demandes en attente et de les rejouer au retour de Tours.

Au premier essai, ça ne marchait pas : les demandes étaient refusées au lieu d'attendre. Le code cherchait `ORA-28000` (compte bloqué), mais Oracle renvoyait `ORA-04052`. Ce message est trompeur : quand on appelle une procédure distante, la vraie erreur, `ORA-28000`, est plus bas dans la pile. J'ai corrigé en cherchant dans toute la pile, pas seulement dans la première erreur.

J'ai aussi voulu voir ce qui se passe si on coupe un COMMIT entre deux campus. Le test a d'abord échoué avec `ORA-01031` : il faut le droit `FORCE ANY TRANSACTION` sur chaque site. Le script le donne pour le test, puis le retire.

### Trouver la bonne clé de sharding

J'ai chargé les mêmes inscriptions avec trois clés différentes pour les comparer.

La date paraissait idéale, avec 33,3 % des documents sur chaque shard. Mais en regardant le jour du pic, je me suis rendu compte que les 16 068 inscriptions du 10/09/2026 tombaient toutes sur le même shard. J'ai abandonné cette clé.

L'étudiant haché donnait la répartition la mieux équilibrée, même le jour du pic. Le problème, c'est qu'il mélange les campus sur les trois shards. Abandonné aussi.

J'ai donc gardé `{ id_campus: 1, id_session: 1 }`. Les shards sont moins équilibrés, mais chaque inscription reste sur son site et les requêtes d'un campus n'interrogent qu'un shard.

Dernière impasse, la panne d'un shard. J'ai d'abord essayé la lecture partielle (`allowPartialResults`) pour obtenir au moins les données des shards encore en marche, mais la requête échouait encore après 40 s. Je l'ai retirée et j'ai fixé un délai : les requêtes sur Tours échouent au bout de 8 s, et les autres campus répondent normalement.

### Vérifier

J'ai rejoué L1 à L6 dans des conteneurs neufs. Il ne restait que les refus et les pannes provoqués exprès. Les valeurs C1 à C9 calculées depuis le siège sont identiques à celles du L2, et la comparaison des fragments avec les tables d'origine donne 0 ligne manquante et 0 ligne en trop.

## 28/12/2026 — Vérification de l'ensemble

J'ai rejoué L1 à L6 et le bonus ensemble dans des conteneurs neufs, pour vérifier que mes scripts fonctionnent avec ceux du groupe : 34 contrôles réussis, aucune erreur inattendue. Je n'ai pas relancé le L7.

J'ai ensuite relancé les tests du L6 dans SQL Developer et en ligne de commande pour faire les captures. Les résultats sont les mêmes que dans le document du L6.

### Rédiger l'ADR-03

Le rapport avait déjà une ADR sur la demande groupée (ADR-01) et une sur Redis (ADR-02), mais aucune sur la distribution. L'ADR-03 porte donc sur la clé de sharding, avec les trois clés comparées la veille et les mesures de la panne d'un shard.

Elle garde campus + session et note ce que ce choix coûte : des shards déséquilibrés, et un historique d'étudiant qui interroge les trois shards. Elle fixe aussi un seuil : si Tours dépasse 60 % des inscriptions, on ajoute un second shard à sa zone. L'ADR est au statut « proposé », en attendant la validation du groupe.

## Usage de l'IA

J'ai utilisé Claude Code (Anthropic) pour écrire et tester les scripts du L6, chercher la cause des erreurs, et rédiger le document du L6, l'ADR-03 et ce journal. Le détail est dans `docs/declaration_IA.md`.
