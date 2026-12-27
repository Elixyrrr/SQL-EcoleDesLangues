# L4 · PL/SQL et transactions — École de langues (groupe 07)

Scripts : `scripts/07_triggers.sql`, `08_package.sql`, `09_session1.sql`, `09_session2.sql`.

## 1. Triggers

| Trigger | Table | Rôle |
|---|---|---|
| `TRG_INSCRIPTION_AUDIT` | Inscription | journal d'audit des ajouts, modifications et suppressions |
| `TRG_DEMANDE_AUDIT` | Demande | même journal, pour les annulations : le statut est dans la demande |
| `TRG_INSCRIPTION_DATE` | Inscription | refuse une inscription après le début de la session (R12) |
| `TRG_INSCRIPTION_PLACES`, `TRG_DEMANDE_PLACES` | Inscription, Demande | compteur de places du L3 |

R12 compare deux tables : une contrainte CHECK ne peut pas la vérifier, d'où le trigger.

### Journal d'audit

`AUDIT_INSCRIPTION` garde l'utilisateur, la date, la table, l'opération et les valeurs. Une modification donne deux lignes, `UPDATE-ANCIEN` et `UPDATE-NOUVEAU`.

Extrait du test, sur la demande G00001 :

| Table | Opération | Demande | Statut | Session | Places | Montant |
|---|---|---|---|---|---|---|
| INSCRIPTION | INSERT | 346738 | | 44 | 1 | 585 |
| INSCRIPTION | UPDATE-ANCIEN | 346738 | | 44 | 1 | 585 |
| INSCRIPTION | UPDATE-NOUVEAU | 346738 | | 44 | 2 | 1 170 |
| INSCRIPTION | DELETE | 346738 | | 44 | 2 | 1 170 |
| DEMANDE | UPDATE-ANCIEN | 346738 | CONFIRMEE | | | |
| DEMANDE | UPDATE-NOUVEAU | 346738 | ANNULEE | | | |

Le journal ne contient ni nom ni email, seulement des identifiants. Il fait partie de la transaction : une opération annulée par ROLLBACK n'y laisse pas de trace.

## 2. Package `PKG_INSCRIPTION`

| Élément | Rôle |
|---|---|
| `PLACES_RESTANTES` | capacité moins places confirmées d'une session |
| `INSCRIRE_GROUPE` | inscrit un étudiant à 1 à 4 sessions, sur un ou plusieurs sites |

`INSCRIRE_GROUPE` reçoit l'étudiant et le nombre de places demandé pour chaque session.

1. Elle pose un point de sauvegarde, vérifie le nombre de sessions et l'étudiant, puis crée la demande.
2. Pour chaque session, elle verrouille la ligne (`SELECT ... FOR UPDATE`), vérifie les places restantes et ajoute l'inscription au prix du jour.
3. À la première erreur, elle revient au point de sauvegarde et renvoie l'erreur : rien n'est enregistré.

- **Tout ou rien** : le retour au point de sauvegarde annule la demande et toutes ses inscriptions, sans toucher au reste de la transaction de l'appelant. La procédure ne fait pas de COMMIT : c'est l'appelant qui décide.
- **Interblocage** : les sessions sont toujours verrouillées par identifiant croissant. Deux demandes sur les mêmes sessions s'attendent au lieu de se bloquer l'une l'autre.
- **Date** : elle vaut la date du jour par défaut. Les tests la fixent pour rester valables après la fin des sessions fournies.

### Tests

| Cas | Résultat |
|---|---|
| Sessions 44 (Tours), 393 (Angers) et 695 (Bordeaux) | acceptée |
| Sessions 44, 695 et 2474, cette dernière étant complète | refus `ORA-20005` ; aucune inscription ajoutée, 44 et 695 gardent leurs places |
| Cinq sessions | refus `ORA-20002` |
| Étudiant inexistant | refus `ORA-20003` |
| Session inexistante | refus `ORA-20004` |
| Session déjà commencée | refus `ORA-20001`, par `TRG_INSCRIPTION_DATE` |
| Zéro place | refus `ORA-02290`, par la contrainte CHECK |

## 3. Anomalie de concurrence

Deux étudiants veulent la dernière place d'une session au même moment. C'est la mise à jour perdue du cours : les deux transactions lisent, décident, puis écrivent.

### Sans verrou

| Temps | Session 1 | Session 2 |
|---|---|---|
| 0 s | lit 1 place restante | |
| 2 s | | lit 1 place restante |
| 10 s | inscrit l'étudiant 1, COMMIT | |
| 12 s | | inscrit l'étudiant 2, COMMIT |

Résultat : **2 places confirmées pour une capacité de 1**. Oracle est en READ COMMITTED par défaut : une lecture ne pose pas de verrou. La session 2 décide avec une valeur qui n'est plus vraie. Le compteur est juste, c'est la décision qui est fausse.

### Avec le package

| Temps | Session 1 | Session 2 |
|---|---|---|
| 0 s | `INSCRIRE_GROUPE` verrouille la session et inscrit l'étudiant 1 | |
| 5 s | | `INSCRIRE_GROUPE` attend le verrou |
| 10 s | COMMIT | lit 0 place restante : refus `ORA-20005` |

Résultat : **1 place confirmée pour une capacité de 1**. La demande de la session 2 portait aussi sur une session de Tours où il restait des places : elle n'y est pas inscrite non plus.

### Pourquoi un verrou

- Le verrou ne porte que sur les sessions demandées : les inscriptions aux autres sessions ne s'attendent pas.
- Avec SERIALIZABLE, la seconde transaction recevrait l'erreur `ORA-08177` et l'application devrait la rejouer. Au pic du 10 septembre, attendre est plus simple que rejouer.
- Limite : une insertion directe dans Inscription ne passe pas par le contrôle des places. L'application doit utiliser le package.
