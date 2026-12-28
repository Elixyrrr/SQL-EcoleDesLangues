// Projet Data Storage Systems · groupe 07 · École de langues
// L6 · Compare trois clés de sharding sur nos inscriptions et garde la meilleure.
// À lancer dans mongos après l'import (voir README). Pour relancer, refaire l'import.

const base = db.getSiblingDB("ecole_g07");
const total = base.inscriptions_brut.countDocuments();
if (total === 0) throw new Error("Collection inscriptions_brut vide : faire d'abord l'import (voir README)");
print("Inscriptions importées : " + total);

const CAMPUS = [
  { id: 2, nom: "Bordeaux", shard: "shard1-rs" },
  { id: 3, nom: "Tours", shard: "shard2-rs" },
  { id: 4, nom: "Angers", shard: "shard3-rs" }
];

// Les zones d'abord : la collection est alors créée déjà découpée
function preparer(nom, cle, plages) {
  base[nom].drop();
  const espace = "ecole_g07." + nom;
  plages.forEach(p => {
    sh.addShardToZone(p.shard, p.zone);
    sh.updateZoneKeyRange(espace, p.min, p.max, p.zone);
  });
  sh.shardCollection(espace, cle);
}

// Clé 1 : campus puis session, une zone par campus
preparer("inscriptions", { id_campus: 1, id_session: 1 }, CAMPUS.map(c => ({
  shard: c.shard, zone: "ecole_" + c.nom,
  min: { id_campus: c.id, id_session: MinKey }, max: { id_campus: c.id + 1, id_session: MinKey }
})));

// Clé 2 : étudiant haché
preparer("essai_etudiant", { id_etudiant: "hashed" }, []);

// Clé 3 : date, en trois périodes de même taille
const bornes = [1, 2].map(i => base.inscriptions_brut.find({}, { date_inscription: 1 })
  .sort({ date_inscription: 1 }).skip(Math.floor(total * i / 3)).limit(1).allowDiskUse().next().date_inscription);
preparer("essai_date", { date_inscription: 1 }, [
  { shard: "shard1-rs", zone: "ecole_periode1", min: { date_inscription: MinKey }, max: { date_inscription: bornes[0] } },
  { shard: "shard2-rs", zone: "ecole_periode2", min: { date_inscription: bornes[0] }, max: { date_inscription: bornes[1] } },
  { shard: "shard3-rs", zone: "ecole_periode3", min: { date_inscription: bornes[1] }, max: { date_inscription: MaxKey } }
]);

const COLLECTIONS = ["inscriptions", "essai_etudiant", "essai_date"];
COLLECTIONS.forEach(nom => {
  const debut = Date.now();
  let lot = [];
  const vider = () => { if (lot.length) base[nom].insertMany(lot, { ordered: false }); lot = []; };
  base.inscriptions_brut.find().batchSize(10000).forEach(d => { lot.push(d); if (lot.length === 10000) vider(); });
  vider();
  print(nom + " : " + base[nom].countDocuments() + " documents en " + Math.round((Date.now() - debut) / 1000) + " s");
});
// Pour l'historique d'un étudiant, qui n'a pas la clé de sharding
base.inscriptions.createIndex({ id_etudiant: 1 });

// Répartition totale, puis le jour du pic
const PIC = { date_inscription: { $gte: ISODate("2026-09-10"), $lt: ISODate("2026-09-11") } };
const SHARDS = CAMPUS.map(c => c.shard);
function parShard(nom, filtre) {
  const plan = base[nom].find(filtre).explain("executionStats").executionStats.executionStages;
  const n = {};
  (plan.shards || []).forEach(s => { n[s.shardName] = s.nReturned; });
  return SHARDS.map(s => n[s] || 0);
}
const pourcent = v => {
  const somme = v.reduce((a, b) => a + b, 0);
  return v.map(x => x + " (" + (100 * x / somme).toFixed(1) + " %)").join(" | ");
};
print("\nRépartition : shard1 | shard2 | shard3");
COLLECTIONS.forEach(nom => {
  print(nom.padEnd(15) + " tout         : " + pourcent(parShard(nom, {})));
  print(nom.padEnd(15) + " 10/09/2026   : " + pourcent(parShard(nom, PIC)));
});

// Nombre de shards interrogés par nos requêtes courantes
const REQUETES = {
  "feuille d'appel (campus, session)": { id_campus: 3, id_session: 44 },
  "inscriptions d'un campus": { id_campus: 3 },
  "historique d'un étudiant": { id_etudiant: 263 },
  "inscriptions du jour du pic": PIC
};
print("\nShards interrogés, et documents lus pour les trouver");
Object.entries(REQUETES).forEach(([titre, filtre]) => {
  COLLECTIONS.forEach(nom => {
    const e = base[nom].find(filtre).explain("executionStats");
    const plan = e.queryPlanner.winningPlan;
    print(titre.padEnd(34) + nom.padEnd(15) + plan.stage.padEnd(13) + plan.shards.length + " shard(s), "
          + e.executionStats.totalDocsExamined + " lus, " + e.executionStats.nReturned + " rendus");
  });
});

// Doit redonner C5
print("\nChiffre d'affaires par campus (C5)");
base.inscriptions.aggregate([
  { $match: { statut: "CONFIRMEE" } },
  { $group: { _id: "$id_campus", ca: { $sum: "$montant" } } },
  { $sort: { _id: 1 } }
]).forEach(r => print(CAMPUS.find(c => c.id === r._id).nom + " : " + r.ca));

// L'équivalent de nos contraintes CHECK
base.runCommand({
  collMod: "inscriptions",
  validator: { $jsonSchema: {
    required: ["id_campus", "id_session", "id_etudiant", "date_inscription", "nb_places", "montant", "statut"],
    properties: {
      id_campus: { enum: [2, 3, 4] }, nb_places: { minimum: 1 }, montant: { minimum: 0 },
      date_inscription: { bsonType: "date" }, statut: { enum: ["CONFIRMEE", "ANNULEE"] }
    }
  } }
});

try {
  base.inscriptions.insertOne({ _id: -1, id_campus: 1, id_session: 1, id_etudiant: 1, date_inscription: new Date(),
                                nb_places: 1, montant: 10, statut: "CONFIRMEE" });
} catch (e) { print("\nInscription au siège (campus 1) refusée : " + e.message); }

// On ne garde que la collection retenue
base.essai_etudiant.drop();
base.essai_date.drop();
base.inscriptions_brut.drop();
print("\nClé retenue : { id_campus: 1, id_session: 1 }");
