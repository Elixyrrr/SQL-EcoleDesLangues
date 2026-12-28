// Projet Data Storage Systems · groupe 07 · École de langues
// L6 · À lancer dans mongos avec shard2a (Tours) arrêté, puis une fois redémarré (voir README).

const base = db.getSiblingDB("ecole_g07");
function essayer(titre, action) {
  const debut = Date.now();
  let resultat;
  try { resultat = action(); } catch (e) { resultat = "ÉCHEC " + (e.codeName || e.message); }
  print(titre.padEnd(48) + resultat + " (" + ((Date.now() - debut) / 1000).toFixed(1) + " s)");
}
const compter = filtre => {
  const curseur = base.inscriptions.find(filtre, { _id: 1 }).batchSize(100000).maxTimeMS(8000);
  return curseur.toArray().length + " inscriptions";
};
essayer("Bordeaux, clé dans la requête", () => compter({ id_campus: 2 }));
essayer("Angers, clé dans la requête", () => compter({ id_campus: 4 }));
essayer("Tours, clé dans la requête", () => compter({ id_campus: 3 }));
essayer("Étudiant 263, tous les shards", () => compter({ id_etudiant: 263 }));
