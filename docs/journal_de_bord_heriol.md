# Journal de bord — Heriol Valdo ZEUFACK FIEMO (groupe 07)

Ma part du projet : le livrable 7 (Redis et Neo4j), le bonus objet-relationnel et la fusion des branches dans `main`.

| Date | Étape | Décision, impasse ou erreur | Résolution |
|---|---|---|---|
| 27/12/2026 | Reprise | Clone du dépôt ; schéma du groupe chargé dans le compte `club` avec les scripts `00` à `02` | 354 458 inscriptions et 2 667 demandes groupées chargées. Les scripts ne suppriment que leurs propres tables : les tables des TP du cours restent intactes |
| 27/12/2026 | L7 choix | Quel besoin confier à chaque base NoSQL ? | Redis : les places restantes des sessions de la rentrée, car c'est le pic de septembre. Neo4j : recommander une langue ou un campus à partir des parcours des étudiants |
| 27/12/2026 | L7 données | Les CSV ne sont pas au format attendu par Redis et Neo4j | Script `nosql/preparer_donnees.py`, qui produit les fichiers d'import dans `nosql/generes/` (ignoré par git) |
| 27/12/2026 | L7 Redis | Une demande groupée réserve plusieurs sessions : il ne faut jamais en réserver une partie seulement | Script Lua atomique qui vérifie toutes les places avant de décrémenter, avec un TTL sur la réservation. Test de concurrence : 2 demandes acceptées et 18 refusées, sans surréservation. Débit mesuré : 13 800 à 19 800 réservations par seconde |
| 27/12/2026 | L7 Neo4j | Import avec `MERGE (p)-[:FREQUENTE]->(s)` : plus de 10 minutes, car chaque nœud Site a environ 20 000 relations | Agrégation en Python, puis `CREATE` : import complet en 2 minutes (21 471 personnes, 118 426 SUIT, 36 930 FREQUENTE) |
| 27/12/2026 | L7 Neo4j | Recommandation de langue vide pour la première personne testée | Une grande partie des personnes suit déjà toutes les langues. Test fait sur une personne qui suit 2 langues, avec en plus une recommandation de campus |
| 27/12/2026 | L7 rendu | Document `docs/L7_nosql.md`, sorties dans `sorties/`, README mis à jour | Pull request #2 |
| 27/12/2026 | Bonus choix | Où mettre de l'héritage qui ait un sens métier ? | Type abstrait `T_OFFRE` avec deux sous-types : une session de cours, et une demande groupée. `PRIX_PAR_HEURE()` est redéfinie pour la demande groupée, avec 10 % de remise dès 2 campus |
| 27/12/2026 | Bonus | Table objet `OFFRE_CATALOGUE` : 1 923 sessions de la rentrée et 2 667 demandes groupées. Requêtes avec `IS OF`, `TREAT` et un appel polymorphe | Exécution sans erreur ORA (`sorties/21_objet_relationnel.log`). Prix moyen par heure : 300,00 pour 1 campus, 273,27 pour 2, 268,07 pour 3. Pull request #3 |
| 27/12/2026 | Fusion | #2 fusionnée. #3 refusée par GitHub : conflit dans le README, où les deux branches ajoutaient une ligne aux mêmes endroits | `main` fusionnée dans `feat/bonus`, les deux lignes gardées, puis fusion de #3 |
| 28/12/2026 | Rapport | Rapport du groupe à partir des documents L1 à L7, du bonus et des journaux | `docs/rapport.md` et `docs/generer_rapport_docx.py`, qui produit `docs/Rapport_groupe07.docx` (corps de 6 pages) |
| 28/12/2026 | Intégration L6 | La branche L6 de Racim n'était pas fusionnée, et ses scripts `13_sites.sql`, `13_tables_campus.sql` prenaient le numéro du bonus `13_objet_relationnel.sql` | L6 fusionné (conflits du README et du `.gitignore` : les deux parties gardées) ; script du bonus renuméroté `21_objet_relationnel.sql` |

## Usage de l'IA

J'ai utilisé Claude Code (Anthropic) pour écrire les scripts du L7 et du bonus, et pour diagnostiquer les erreurs ci-dessus. J'ai relu et exécuté chaque script sur la base, et les résultats notés ici viennent de ces exécutions.
