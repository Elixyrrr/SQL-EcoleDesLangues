# L3 · Normalisation — École de langues (groupe 07)

Scripts : `scripts/05_normalisation.sql`, `06_denormalisation.sql`.

## 1. Fichier des opérations à plat

`OPERATION_PLAT` contient une ligne par inscription valide, soit 354 458 lignes, avec l'étudiant et la session recopiés sur chaque ligne. Elle est construite depuis les CSV, sans passer par les tables du modèle.

OPERATION_PLAT (**id_inscription**, id_demande, code_groupe°, statut, date_inscription, nb_places, montant, id_etudiant, nom_etudiant, prenom_etudiant, email°, telephone°, date_inscription_etudiant, id_campus_etudiant, nom_campus_etudiant, ville_etudiant, id_session, libelle, langue, debut, duree_minutes, capacite, prix_unitaire, id_campus_session, nom_campus_session, ville_session)

`id_demande` est ajouté au fichier fourni, car `id_groupe` est vide pour une inscription isolée.

Extrait, pour la demande groupée G00001 :

| id_inscription | id_demande | statut | id_etudiant | nom | ville_etudiant | id_session | langue | ville_session | montant |
|---|---|---|---|---|---|---|---|---|---|
| 346738 | 346738 | CONFIRMEE | 8660 | Vincent | Tours | 45024 | espagnol | Angers | 153 |
| 346739 | 346738 | CONFIRMEE | 8660 | Vincent | Tours | 1946 | FLE | Bordeaux | 245 |

### Anomalies

| Anomalie | Exemple dans nos données |
|---|---|
| Insertion | le siège n'a ni étudiant ni session : il ne peut pas figurer dans le fichier |
| Mise à jour | un étudiant a jusqu'à 36 inscriptions : changer son téléphone oblige à modifier 36 lignes |
| Suppression | la session 13724 n'a qu'une inscription : la supprimer fait disparaître la session |

## 2. Dépendances fonctionnelles

| N° | Dépendance | Règle |
|---|---|---|
| DF1 | id_inscription → id_demande, id_session, date_inscription, nb_places, montant | R11, R14 |
| DF2 | id_demande, id_session → id_inscription | R9 |
| DF3 | id_demande → id_etudiant, code_groupe, statut | R8, R10 |
| DF4 | code_groupe → id_demande (si renseigné) | |
| DF5 | id_etudiant → nom, prenom, email, telephone, date_inscription_etudiant, id_campus_etudiant | R2 |
| DF6 | email → id_etudiant (si renseigné) | R3 |
| DF7 | id_session → libelle, debut, duree_minutes, capacite, prix_unitaire, langue, id_campus_session | R4, R5 |
| DF8 | id_campus → nom, ville | R1 |
| DF9 | nom du campus → id_campus | |

DF8 et DF9 valent pour le campus de l'étudiant et pour celui de la session. La ville de l'étudiant est toujours celle de son campus : nous l'adoptons comme règle.

Aucune de ces dépendances n'est contredite par les données.

### Dépendances écartées

| Dépendance | Raison |
|---|---|
| telephone → id_etudiant | 2 numéros sont partagés par deux étudiants |
| nom, prenom → id_etudiant | homonymes |
| id_etudiant, id_session → id_inscription | 175 couples ont plusieurs inscriptions |
| id_demande → date_inscription | 1 559 demandes groupées portent plusieurs dates |
| id_session, nb_places → montant | vraie dans nos données, mais ce n'est pas une règle : le montant garde le prix à la date d'inscription (R13), et le prix de la session peut changer |

### Clés

- id_inscription donne la demande et la session (DF1), puis l'étudiant (DF3), puis les campus (DF5, DF7, DF8) : c'est une clé, retenue comme clé primaire.
- (id_demande, id_session) donne id_inscription (DF2), donc toute la ligne : c'est l'autre clé candidate.

## 3. Décomposition

| Forme | Problème | Correction |
|---|---|---|
| 1NF | aucun : une seule valeur par case | |
| 2NF | id_demande seul donne l'étudiant et le statut (DF3), id_session seul donne la session (DF7) : ce sont des parties de la clé (id_demande, id_session) | on sort Demande, avec l'étudiant, et Session |
| 3NF | dans Demande, id_etudiant donne l'étudiant (DF5) ; dans Etudiant et dans Session, id_campus donne le campus (DF8) | on sort Etudiant et Campus |
| BCNF | aucun : toute partie gauche est une clé de sa table | |

Après la 2NF :

- Inscription (**id_inscription**, #id_demande, #id_session, date_inscription, nb_places, montant)
- Demande (**id_demande**, code_groupe°, statut, id_etudiant, nom, prenom, email°, telephone°, date_inscription, id_campus, nom_campus, ville)
- Session (**id_session**, libelle, langue, debut, duree_minutes, capacite, prix_unitaire, id_campus, nom_campus, ville)

Après la 3NF, déjà en BCNF :

| Table | Clés | Dépendances |
|---|---|---|
| Inscription (**id_inscription**, #id_demande, #id_session, date_inscription, nb_places, montant) | id_inscription ; (id_demande, id_session) | DF1, DF2 |
| Demande (**id_demande**, code_groupe°, statut, #id_etudiant) | id_demande ; code_groupe si renseigné | DF3, DF4 |
| Etudiant (**id_etudiant**, nom, prenom, email°, telephone°, date_inscription, #id_campus) | id_etudiant ; email si renseigné | DF5, DF6 |
| Session (**id_session**, libelle, langue, debut, duree_minutes, capacite, prix_unitaire, #id_campus) | id_session | DF7 |
| Campus (**id_campus**, nom, ville) | id_campus ; nom | DF8, DF9 |

Chaque dépendance se vérifie dans une seule table : aucune n'est perdue. Chaque découpage se fait sur la clé de la table sortie : la décomposition est sans perte. Le script le contrôle en comparant, dans les deux sens, le fichier à plat et la jointure des tables.

### Comparaison avec le modèle du L1

- Le statut était dans Inscription. Avec R10, il dépend de la demande seule : Inscription n'était pas en 2NF. Il est maintenant dans Demande, et R10 est garantie par la structure.
- Langue a sa propre table, avec un identifiant : c'est un choix de modèle, pas une exigence de la BCNF.
- Niveau et le rôle du campus ne figurent pas dans le fichier à plat ; leurs tables sont aussi en BCNF.

## 4. Dénormalisation : compteur de places

Nous ajoutons `PLACES_CONFIRMEES` dans Session : la somme des places de ses inscriptions confirmées.

- **Besoin** : les places restantes sont lues à chaque consultation d'une session et avant chaque inscription, surtout à la rentrée (16 068 inscriptions le 10/09/2026). Sans compteur, il faut relire les inscriptions de la session et le statut de leurs demandes.
- **Redondance** : la valeur se calcule à partir d'Inscription et de Demande. La somme peut donc être refaite à tout moment.
- **Maintien** : deux triggers. `TRG_INSCRIPTION_PLACES` suit les ajouts, modifications et suppressions d'inscriptions ; `TRG_DEMANDE_PLACES` suit les annulations et les reconfirmations. L'application ne modifie jamais la colonne directement.
- **Coût** : chaque inscription modifie aussi la ligne de sa session. Deux inscriptions simultanées à la même session s'attendent. 2 000 annulations prennent environ 0,08 s avec le trigger, contre 0,01 s sans.
- **Contrôle** : la vue `V_ECART_PLACES` liste les sessions dont le compteur est faux ; elle doit être vide.

### Gain mesuré

Blocs lus, relevés par `06_denormalisation.sql` (à quelques blocs près selon le chargement) :

| Lecture des places restantes | Sans compteur | Avec un index sur la session | Avec le compteur |
|---|---|---|---|
| une session | 1 760 | 32 | 3 |
| les 596 sessions de Tours du 10 au 30/09/2026 | 3 360 | 3 360 | 375 |

Pour une seule session, un index suffit presque. Pour une liste de sessions, il n'est pas utilisé : le compteur lit neuf fois moins de blocs. C'est l'affichage des listes à la rentrée qui justifie la dénormalisation.

La capacité n'est pas imposée par une contrainte sur le compteur : 15 sessions sont déjà en sur-réservation.

Le montant d'une inscription n'est pas une dénormalisation : il garde le prix à la date d'inscription.
