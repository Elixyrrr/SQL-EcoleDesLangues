"""Prépare les fichiers des moteurs NoSQL à partir des CSV du groupe 07.

Mêmes règles que le chargement Oracle (L2) : seules les opérations VALIDES sont exportées
(session existante, montant >= 0, date <= début de la session).
Minimisation : aucun nom, prénom, email ni téléphone ; l'étudiant n'est qu'un identifiant
de personne (doublons d'adresse fusionnés).

Sorties (dossier nosql/generes/) :
  inscriptions.json   un document par opération (réservé au livrable 6, MongoDB)
  neo4j_*.csv         nœuds et relations pour Neo4j (L7, recommandation)
  redis_sessions.txt  commandes Redis (L7, places restantes pendant la rentrée)

Usage : python -I nosql/preparer_donnees.py donnees
"""
import csv
import json
import os
import sys
from collections import defaultdict

src = sys.argv[1]
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "generes")
os.makedirs(out, exist_ok=True)


def lire(nom):
    with open(os.path.join(src, nom), encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


campus = {r["id_campus"]: r for r in lire("campus.csv")}
sessions = {r["id_session"]: r for r in lire("sessions.csv")}
etudiants = lire("etudiants.csv")

# personne = adresse normalisée ; la ligne principale est celle de plus petit id
principal, vu = {}, {}
for e in sorted(etudiants, key=lambda r: int(r["id_etudiant"])):
    cle = e["email"].lower().replace(" ", "")
    if cle and cle in vu:
        principal[e["id_etudiant"]] = vu[cle]
    else:
        principal[e["id_etudiant"]] = int(e["id_etudiant"])
        if cle:
            vu[cle] = int(e["id_etudiant"])
site_etu = {e["id_etudiant"]: campus[e["id_campus"]]["ville"] for e in etudiants}

valides = []
for r in lire("inscriptions.csv"):
    s = sessions.get(r["id_session"])
    if s is None or float(r["montant"]) < 0 or r["date_inscription"] > s["debut"]:
        continue
    valides.append((r, s))

with open(os.path.join(out, "inscriptions.json"), "w", encoding="utf-8") as f:
    for r, s in valides:
        doc = {
            "_id": int(r["id_inscription"]),
            "site": campus[s["id_campus"]]["ville"],
            "id_personne": principal[r["id_etudiant"]],
            "site_rattachement": site_etu[r["id_etudiant"]],
            "date": {"$date": r["date_inscription"].replace(" ", "T") + "Z"},
            "statut": r["statut"],
            "nb_places": int(r["nb_places"]),
            "montant": float(r["montant"]),
            "session": {
                "id": int(s["id_session"]),
                "categorie": s["categorie"],
                "debut": {"$date": s["debut"].replace(" ", "T") + "Z"},
                "duree_minutes": int(s["duree_minutes"]),
            },
        }
        if r["id_groupe"]:
            doc["id_groupe"] = r["id_groupe"]
        f.write(json.dumps(doc, ensure_ascii=False) + "\n")

# ---------------- Neo4j : (Personne)-[:SUIT]->(Langue), (Personne)-[:INSCRIT]->(Site)
suit = defaultdict(int)
for r, s in valides:
    if r["statut"] == "CONFIRMEE":
        suit[(principal[r["id_etudiant"]], s["categorie"], campus[s["id_campus"]]["ville"])] += 1
personnes = sorted({p for p, _, _ in suit})
with open(os.path.join(out, "neo4j_personnes.csv"), "w", encoding="utf-8", newline="") as f:
    w = csv.writer(f)
    w.writerow(["id_personne"])
    w.writerows([p] for p in personnes)
with open(os.path.join(out, "neo4j_suit.csv"), "w", encoding="utf-8", newline="") as f:
    w = csv.writer(f)
    w.writerow(["id_personne", "langue", "site", "nb"])
    for (p, l, v), n in sorted(suit.items()):
        w.writerow([p, l, v, n])

# Cypher par lots de 5000 (le dossier d'import du conteneur Neo4j du kit est en lecture seule)
lignes = sorted(suit.items())
with open(os.path.join(out, "neo4j_import.cypher"), "w", encoding="utf-8", newline="\n") as f:
    f.write("CREATE CONSTRAINT personne_id IF NOT EXISTS FOR (p:Personne) REQUIRE p.id IS UNIQUE;\n")
    f.write("CREATE CONSTRAINT langue_nom IF NOT EXISTS FOR (l:Langue) REQUIRE l.nom IS UNIQUE;\n")
    f.write("CREATE CONSTRAINT site_nom IF NOT EXISTS FOR (s:Site) REQUIRE s.nom IS UNIQUE;\n")
    # Agrégation faite ici : chaque relation est créée une seule fois (CREATE, pas MERGE),
    # sinon MERGE relit les ~20 000 relations du nœud Site à chaque ligne (import en 10+ min).
    suit_pl = defaultdict(int)
    freq = set()
    for (p, l, v), n in lignes:
        suit_pl[(p, l)] += n
        freq.add((p, v))
    f.write("UNWIND ['FLE','allemand','anglais','chinois','espagnol','italien'] AS l CREATE (:Langue {nom:l});\n")
    f.write("UNWIND ['Bordeaux','Tours','Angers'] AS s CREATE (:Site {nom:s});\n")
    for i in range(0, len(personnes), 5000):
        f.write("UNWIND [" + ",".join(str(p) for p in personnes[i:i + 5000]) + "] AS p CREATE (:Personne {id:p});\n")
    sl = sorted(suit_pl.items())
    for i in range(0, len(sl), 5000):
        lot = ",".join('[%d,"%s",%d]' % (p, l, n) for (p, l), n in sl[i:i + 5000])
        f.write("UNWIND [" + lot + "] AS r MATCH (p:Personne {id:r[0]}), (l:Langue {nom:r[1]}) "
                "CREATE (p)-[:SUIT {nb:r[2]}]->(l);\n")
    fl = sorted(freq)
    for i in range(0, len(fl), 5000):
        lot = ",".join('[%d,"%s"]' % pv for pv in fl[i:i + 5000])
        f.write("UNWIND [" + lot + "] AS r MATCH (p:Personne {id:r[0]}), (s:Site {nom:r[1]}) "
                "CREATE (p)-[:FREQUENTE]->(s);\n")

# ---------------- Redis : places restantes des sessions de la rentrée 2026 (septembre)
places = defaultdict(int)
for r, s in valides:
    if r["statut"] == "CONFIRMEE":
        places[r["id_session"]] += int(r["nb_places"])
with open(os.path.join(out, "redis_sessions.txt"), "w", encoding="utf-8", newline="\n") as f:
    n = 0
    for sid, s in sessions.items():
        if s["debut"].startswith("2026-09"):
            reste = int(s["capacite"]) - places[sid]
            f.write(f"SET places:{sid} {reste}\n")
            f.write(f"HSET session:{sid} site {campus[s['id_campus']]['ville']} "
                    f"categorie {s['categorie']} capacite {s['capacite']} debut {s['debut'][:10]}\n")
            n += 1
print(f"{len(valides)} opérations valides exportées, {len(personnes)} personnes, "
      f"{len(suit)} relations SUIT, {n} sessions de septembre 2026 pour Redis")
