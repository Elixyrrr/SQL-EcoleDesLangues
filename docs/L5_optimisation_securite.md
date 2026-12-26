# L5 · Optimisation et sécurité — École de langues (groupe 07)

Scripts : `scripts/10_optimisation.sql`, `11_securite.sql`, `12_preuves.sql`.

## 1. Trois requêtes lentes

Volume : 354 458 inscriptions, 349 097 demandes, 47 619 sessions, 21 471 étudiants. Les blocs lus sont la colonne `Buffers` du plan réel.

| N° | Requête | Plan avant | Blocs | Optimisation | Plan après | Blocs |
|---|---|---|---|---|---|---|
| Q1 | Historique des inscriptions d'un étudiant | `TABLE ACCESS FULL` sur Demande | 1 379 | index `IX_DEMANDE_ETUDIANT` (id_etudiant) | `INDEX RANGE SCAN` | 147 |
| Q2 | Feuille d'appel d'une session | `TABLE ACCESS FULL` sur Inscription | 1 775 | index `IX_INSCRIPTION_SESSION_DEMANDE` (id_session, id_demande) | `INDEX RANGE SCAN` | 45 |
| Q3 | Inscriptions par heure le jour du pic | `TABLE ACCESS FULL` sur Inscription | 1 735 | index `IX_INSCRIPTION_DATE` (date_inscription) et condition réécrite | `INDEX RANGE SCAN` | 45 |

- **Q1 et Q2** : la table était lue en entier pour trouver 22 demandes ou 8 inscriptions. Oracle crée un index sur les clés primaires, pas sur les clés étrangères : il fallait les ajouter.
- **Q1** : les 147 blocs restants viennent surtout des jointures, avec quelques blocs par inscription.
- **Q3** : l'index seul ne suffit pas. Avec `TRUNC(date_inscription) = ...`, Oracle lit l'index en entier (`INDEX FAST FULL SCAN`, 952 blocs). Avec un intervalle (`>=` et `<`), il ne lit que la journée. La table n'est plus lue : l'index contient tout ce que la requête demande.

### Coût

Les trois index occupent 24 Mo, autant que les tables Inscription et Demande réunies, et chaque inscription doit aussi les mettre à jour. Nous les gardons parce que ces trois lectures servent tous les jours, et que les deux premiers portent sur des clés étrangères.

## 2. Vue matérialisée

`MV_CA_SITE_MOIS` précalcule le chiffre d'affaires, les places et le nombre d'inscriptions confirmées par site, langue et mois : 468 lignes.

| Chiffre d'affaires par site (C5) | Plan | Blocs |
|---|---|---|
| Avant | trois `HASH JOIN` sur les tables complètes | 3 370 |
| Après | `MAT_VIEW REWRITE ACCESS FULL` | 6 |

- **Réécriture** : la requête ne change pas. Oracle reconnaît que la vue contient la réponse et la lit à la place des tables.
- **Un index n'aiderait pas** : la requête lit presque toutes les inscriptions.
- **Fraîcheur** : la vue est rafraîchie à la demande, en 0,6 s environ. Après une écriture validée, elle est périmée : Oracle relit alors les tables (3 370 blocs). Le résultat reste juste, mais le gain disparaît jusqu'au rafraîchissement.
- **Usage** : un rafraîchissement chaque nuit suffit pour le pilotage. Un rafraîchissement à chaque COMMIT ralentirait les inscriptions, surtout au pic de septembre.

## 3. Sécurité

### Mécanismes

| Mécanisme | Mise en place |
|---|---|
| Rôles | `ROLE_G07_ACCUEIL`, `ROLE_G07_SITE`, `ROLE_G07_DPO` : le droit va au rôle, le rôle va au compte |
| Vue de restriction | `V_ETUDIANT_ACCUEIL` : identifiant, nom, prénom et campus ; ni email, ni téléphone, ni date d'inscription |
| Sécurité par ligne | un responsable de site ne voit que les étudiants de son campus ; le campus de chaque compte est dans `COMPTE_SITE`, et un compte qui n'y figure pas ne voit rien |
| Masquage | téléphone et email en partie cachés ; la donnée stockée ne change pas |
| Audit unifié | toute lecture de la table Etudiant est tracée : compte, heure, requête, refus compris |

### Ce que voit chaque compte

| Compte | Étudiants visibles | Coordonnées de l'étudiant 1 (Tours) | Étudiant 15 (Angers) | Ce qui est refusé |
|---|---|---|---|---|
| `CLUB` (propriétaire) | 21 471 | leo.bertrand1@example.org · 0682646346 | visible | |
| `G07_ACCUEIL` | 21 471, par la vue | aucune | visible, sans coordonnées | table Etudiant (`ORA-00942`) |
| `G07_TOURS` | 9 820, Tours seulement | l\*\*\*@example.org · 0682\*\*\*\*\*\* | invisible | modification (`ORA-41900`), journal d'audit (`ORA-00942`) |
| `G07_ANGERS` | 7 005, Angers seulement | invisible | m\*\*\*@example.org · 0616\*\*\*\*\*\* | |
| `G07_DPO` (délégué à la protection des données) | 21 471 | en clair | visible | modification (`ORA-41900`) |

`G07_TOURS` et `G07_ANGERS` lancent la même requête et ont le même rôle : seule la sécurité par ligne change le résultat.

### Extrait du journal d'audit

Lu par `G07_DPO`, seul des quatre comptes à y avoir accès :

| Compte | Code retour | Requête |
|---|---|---|
| G07_TOURS | 0 | `SELECT COUNT(*) AS NB_ANGERS FROM CLUB.ETUDIANT WHERE ID_CAMPUS = 4` |
| G07_ACCUEIL | 2004 | `SELECT EMAIL, TELEPHONE FROM CLUB.ETUDIANT WHERE ID_ETUDIANT = 1` |
| G07_DPO | 0 | `SELECT ID_ETUDIANT, NOM, EMAIL, TELEPHONE, ID_CAMPUS FROM CLUB.ETUDIANT ...` |

Un code différent de 0 est un refus ou une erreur : la tentative du compte d'accueil est tracée.

### Lien avec le RGPD

| Principe | Mécanisme |
|---|---|
| Minimisation (article 5) | vue de restriction, sécurité par ligne, masquage |
| Sécurité du traitement (article 32) | rôles, un compte par usage |
| Responsabilité (article 5) | journal d'audit |

### Limites

- Le masquage cache l'affichage, pas la recherche : `G07_TOURS` peut retrouver un étudiant de son site avec `WHERE TELEPHONE = '0682646346'`. Il complète les droits, il ne les remplace pas.
- Le journal garde le texte des requêtes, qui peut contenir des données personnelles : il faut aussi limiter sa durée de conservation.
- Les mots de passe des scripts sont des mots de passe de TP.
