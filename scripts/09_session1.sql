-- Projet Data Storage Systems · groupe 07 · École de langues
-- L4 · Anomalie de concurrence, session 1 (compte club)
-- Prérequis : 08_package.sql.
-- À lancer en premier ; lancer 09_session2.sql dans une autre connexion moins de 5 secondes après.
-- Durée : 40 secondes. Les données de test sont supprimées à la fin.

SET SERVEROUTPUT ON

-- Nettoyage d'un essai interrompu
DELETE FROM INSCRIPTION WHERE ID_SESSION IN (999000, 999001);
DELETE FROM DEMANDE D
 WHERE ID_ETUDIANT IN (1, 2) AND NOT EXISTS (SELECT 1 FROM INSCRIPTION I WHERE I.ID_DEMANDE = D.ID_DEMANDE);
DELETE FROM SESSION_COURS WHERE ID_SESSION IN (999000, 999001);
COMMIT;

-- Sessions de test : 999001 (Bordeaux) a une seule place, 999000 (Tours) en a dix
INSERT INTO SESSION_COURS (ID_SESSION, LIBELLE, DEBUT, DUREE_MINUTES, CAPACITE, PRIX_UNITAIRE, ID_CAMPUS, ID_LANGUE)
SELECT 999000, 'Test concurrence Tours', SYSDATE + 30, 60, 10, 100, 3, MIN(ID_LANGUE) FROM LANGUE;
INSERT INTO SESSION_COURS (ID_SESSION, LIBELLE, DEBUT, DUREE_MINUTES, CAPACITE, PRIX_UNITAIRE, ID_CAMPUS, ID_LANGUE)
SELECT 999001, 'Test concurrence Bordeaux', SYSDATE + 30, 60, 1, 100, 2, MIN(ID_LANGUE) FROM LANGUE;
COMMIT;

-- Scénario 1 · Sans verrou : lire les places restantes, attendre, puis inscrire
DECLARE
    v_restantes  NUMBER;
    v_id_demande NUMBER;
BEGIN
    v_restantes := PKG_INSCRIPTION.PLACES_RESTANTES(999001);
    DBMS_OUTPUT.PUT_LINE('Session 1 lit ' || v_restantes || ' place restante');
    DBMS_SESSION.SLEEP(10);
    IF v_restantes >= 1 THEN
        INSERT INTO DEMANDE (ID_ETUDIANT) VALUES (1) RETURNING ID_DEMANDE INTO v_id_demande;
        INSERT INTO INSCRIPTION (ID_DEMANDE, ID_SESSION, NB_PLACES, MONTANT) VALUES (v_id_demande, 999001, 1, 100);
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Session 1 inscrit l''étudiant 1');
    END IF;
END;
/

-- Résultat : deux places confirmées pour une capacité de un
EXEC DBMS_SESSION.SLEEP(10);
SELECT ID_SESSION, CAPACITE, PLACES_CONFIRMEES FROM SESSION_COURS WHERE ID_SESSION IN (999000, 999001) ORDER BY ID_SESSION;

-- Remise à zéro
DELETE FROM INSCRIPTION WHERE ID_SESSION IN (999000, 999001);
DELETE FROM DEMANDE D
 WHERE ID_ETUDIANT IN (1, 2) AND NOT EXISTS (SELECT 1 FROM INSCRIPTION I WHERE I.ID_DEMANDE = D.ID_DEMANDE);
COMMIT;

-- Scénario 2 · Avec le package : la session est verrouillée jusqu'au COMMIT
DECLARE
    v_id_demande NUMBER;
BEGIN
    PKG_INSCRIPTION.INSCRIRE_GROUPE(1, PKG_INSCRIPTION.T_PLACES(999000 => 1, 999001 => 1), v_id_demande);
    DBMS_OUTPUT.PUT_LINE('Session 1 inscrit l''étudiant 1 sur les deux sites, sans valider');
    DBMS_SESSION.SLEEP(10);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Session 1 valide');
END;
/

-- Résultat : une seule place confirmée sur chaque session
EXEC DBMS_SESSION.SLEEP(8);
SELECT ID_SESSION, CAPACITE, PLACES_CONFIRMEES FROM SESSION_COURS WHERE ID_SESSION IN (999000, 999001) ORDER BY ID_SESSION;

-- Suppression des données de test
DELETE FROM INSCRIPTION WHERE ID_SESSION IN (999000, 999001);
DELETE FROM DEMANDE D
 WHERE ID_ETUDIANT IN (1, 2) AND NOT EXISTS (SELECT 1 FROM INSCRIPTION I WHERE I.ID_DEMANDE = D.ID_DEMANDE);
DELETE FROM SESSION_COURS WHERE ID_SESSION IN (999000, 999001);
COMMIT;
