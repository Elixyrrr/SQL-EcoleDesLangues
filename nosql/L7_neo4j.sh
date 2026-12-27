#!/usr/bin/env bash
# L7 · Neo4j : recommandation de langues et de campus (« les personnes qui suivent vos
# langues suivent aussi… »). Graphe sans donnée personnelle : (Personne {id})-[:SUIT {nb}]->(Langue),
# (Personne)-[:FREQUENTE]->(Site).
# Kit : cd C:\bdd-kit\3-nosql && docker compose --profile neo4j up -d
set -euo pipefail
cd "$(dirname "$0")"
export MSYS_NO_PATHCONV=1
C() { docker exec -i neo4j cypher-shell --format plain "$@"; }
until echo "RETURN 1;" | C >/dev/null 2>&1; do echo "... attente de Neo4j"; sleep 3; done

echo "MATCH (n) DETACH DELETE n;" | C
echo "== import"
time (C < generes/neo4j_import.cypher)
C <<'Q'
MATCH (p:Personne) WITH count(p) AS personnes
MATCH ()-[r:SUIT]->() WITH personnes, count(r) AS suit
MATCH ()-[f:FREQUENTE]->() RETURN personnes, suit, count(f) AS frequente;
Q
echo "== R0 : profil du graphe (combien de langues suit une personne ?)"
C <<'Q'
MATCH (p:Personne) WITH COUNT { (p)-[:SUIT]->() } AS nb_langues
RETURN nb_langues, count(*) AS personnes ORDER BY nb_langues;
Q
echo "== R1 : pour une personne qui ne suit que 2 langues : langues recommandées, puis campus recommandé à une personne mono-site"
C <<'Q'
MATCH (moi:Personne) WHERE COUNT { (moi)-[:SUIT]->() } = 2
WITH moi ORDER BY moi.id LIMIT 1
MATCH (moi)-[:SUIT]->(:Langue)<-[:SUIT]-(autre:Personne)-[s:SUIT]->(reco:Langue)
WHERE NOT (moi)-[:SUIT]->(reco)
RETURN moi.id AS personne, reco.nom AS langue_recommandee, count(DISTINCT autre) AS personnes_proches
ORDER BY personnes_proches DESC LIMIT 3;
Q
C <<'Q'
MATCH (moi:Personne) WHERE COUNT { (moi)-[:FREQUENTE]->() } = 1
WITH moi ORDER BY moi.id LIMIT 1
MATCH (moi)-[:SUIT]->(l:Langue)<-[:SUIT]-(autre:Personne)-[:FREQUENTE]->(site:Site)
WHERE NOT (moi)-[:FREQUENTE]->(site)
RETURN moi.id AS personne, site.nom AS campus_recommande, count(DISTINCT autre) AS personnes_proches
ORDER BY personnes_proches DESC LIMIT 2;
Q
echo "== R2 : quel campus proposer en complément d'un parcours ? (sites fréquentés ensemble)"
C <<'Q'
MATCH (a:Site)<-[:FREQUENTE]-(p:Personne)-[:FREQUENTE]->(b:Site)
WHERE a.nom < b.nom
RETURN a.nom AS site_a, b.nom AS site_b, count(p) AS personnes ORDER BY personnes DESC;
Q
echo "== R3 : paires de langues les plus suivies ensemble (offres groupées)"
C <<'Q'
MATCH (a:Langue)<-[:SUIT]-(p:Personne)-[:SUIT]->(b:Langue) WHERE a.nom < b.nom
RETURN a.nom AS langue_a, b.nom AS langue_b, count(p) AS personnes ORDER BY personnes DESC LIMIT 5;
Q
echo "== mesure : PROFILE d'une recommandation pour une personne qui suit 6 langues (pire cas : nœuds Langue très connectés)"
C <<'Q' | tail -6
PROFILE MATCH (moi:Personne {id: 482})-[:SUIT]->(l:Langue)<-[:SUIT]-(autre:Personne)-[:FREQUENTE]->(site:Site)
RETURN site.nom AS campus, count(DISTINCT autre) AS personnes_proches ORDER BY personnes_proches DESC;
Q
echo "== RGPD : effacement d'une personne (droit à l'effacement)"
C <<'Q'
MATCH (p:Personne {id: 21000}) DETACH DELETE p RETURN 'personne 21000 effacée' AS resultat;
MATCH (p:Personne {id: 21000}) RETURN count(p) AS reste;
Q
