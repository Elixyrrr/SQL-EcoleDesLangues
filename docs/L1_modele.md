# L1 · Modèle — École de langues (groupe 07)

## 1. Règles de gestion

| N° | Règle |
|---|---|
| R1 | L'école a un siège et trois sites ; un campus est soit siège, soit site. |
| R2 | Un étudiant est rattaché à un seul campus ; un campus a 0 à N étudiants. |
| R3 | Deux étudiants ne partagent pas le même email, sans tenir compte des majuscules ni des espaces ; l'email peut manquer. |
| R4 | Une session a lieu sur un seul campus. |
| R5 | Une session porte sur une seule langue. |
| R6 | Une session dure 45, 60, 90 ou 120 minutes. |
| R7 | La capacité et le prix d'une session sont strictement positifs. |
| R8 | Une demande est passée par un seul étudiant. |
| R9 | Une demande porte sur 1 à 4 sessions différentes, sur un ou plusieurs campus. |
| R10 | Une demande groupée est « tout ou rien » : ses inscriptions ont toutes le même statut. |
| R11 | Une inscription concerne une session existante. |
| R12 | Une inscription est faite au plus tard au début de la session. |
| R13 | Le montant est positif ou nul ; il vaut places × prix à la date d'inscription. |
| R14 | Une inscription réserve au moins une place ; elle est confirmée ou annulée. |
| R15 | Les places confirmées d'une session ne dépassent pas sa capacité. |
| R16 | Un niveau a au plus un niveau prérequis, qui n'est jamais lui-même. |

R6 et le maximum de R9 sont constatés dans nos données ; nous les adoptons comme règles.
R16 est un ajout du groupe : les fichiers fournis ne contiennent pas de niveau.

## 2. Schéma entité-association

![Schéma entité-association de l'École de langues](L1_schema_EA.png)

| Association | Cardinalités | Remarque |
|---|---|---|
| RATTACHER | Etudiant 1,1 – Campus 0,N | |
| ACCUEILLIR | Session 1,1 – Campus 0,N | le siège n'accueille aucune session |
| PORTER_SUR | Session 1,1 – Langue 0,N | colonne `categorie` du CSV |
| RELEVER | Session 0,1 – Niveau 0,N | niveau inconnu pour les sessions fournies |
| PASSER | Demande 1,1 – Etudiant 0,N | le statut est porté par la demande (R10) |
| INSCRIRE | Demande 1,4 – Session 0,N | **porteuse** : date, places, montant |
| PRECEDER | Niveau 0,1 – Niveau 0,N | **réflexive** : « a pour prérequis » / « est prérequis de » |

## 3. Schéma relationnel

![Schéma relationnel de l'École de langues](L1_schema_relationnel.png)

Clé primaire en gras, clé étrangère précédée de #, colonne facultative suivie de °.

- Campus (**id_campus**, nom, ville, role)
- Session (**id_session**, libelle, debut, duree_minutes, capacite, prix_unitaire, #id_niveau°, #id_langue, #id_campus)
- Etudiant (**id_etudiant**, nom, prenom, email°, telephone°, date_inscription, #id_campus)
- Demande (**id_demande**, code_groupe°, statut, #id_etudiant)
- Niveau (**id_niveau**, code_niveau, #id_prerequis°)
- Langue (**id_langue**, nom)
- Inscription (**id_inscription**, #id_session, #id_demande, date_inscription, nb_places, montant)

Dans Inscription, le couple (id_session, id_demande) est unique : une demande ne contient pas deux fois la même session.
