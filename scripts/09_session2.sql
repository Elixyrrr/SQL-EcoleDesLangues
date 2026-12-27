-- Projet Data Storage Systems · groupe 07 · École de langues
-- L4 · Anomalie de concurrence, session 2 (compte club)
-- À lancer dans une autre connexion, moins de 5 secondes après 09_session1.sql.

SET SERVEROUTPUT ON

-- Scénario 1 · Sans verrou : même lecture que la session 1, avant son COMMIT
DECLARE
    v_restantes  NUMBER;
    v_id_demande NUMBER;
BEGIN
    v_restantes := PKG_INSCRIPTION.PLACES_RESTANTES(999001);
    DBMS_OUTPUT.PUT_LINE('Session 2 lit ' || v_restantes || ' place restante');
    DBMS_SESSION.SLEEP(10);
    IF v_restantes >= 1 THEN
        INSERT INTO DEMANDE (ID_ETUDIANT) VALUES (2) RETURNING ID_DEMANDE INTO v_id_demande;
        INSERT INTO INSCRIPTION (ID_DEMANDE, ID_SESSION, NB_PLACES, MONTANT) VALUES (v_id_demande, 999001, 1, 100);
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Session 2 inscrit l''étudiant 2');
    END IF;
END;
/

-- Attente de la remise à zéro par la session 1
EXEC DBMS_SESSION.SLEEP(13);

-- Scénario 2 · Avec le package : la session 2 attend le COMMIT de la session 1, puis elle est refusée
DECLARE
    v_id_demande NUMBER;
    v_debut      NUMBER := DBMS_UTILITY.GET_TIME;
BEGIN
    PKG_INSCRIPTION.INSCRIRE_GROUPE(2, PKG_INSCRIPTION.T_PLACES(999000 => 1, 999001 => 1), v_id_demande);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Session 2 inscrit l''étudiant 2');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Session 2 attend ' || ROUND((DBMS_UTILITY.GET_TIME - v_debut) / 100) || ' s, puis refus : '
                             || SQLERRM);
        ROLLBACK;
END;
/
