-- Projet Data Storage Systems · groupe 07 · École de langues
-- L6 · Liens, vues globales, demande groupée répartie et C1 à C9 vus du siège.
-- À lancer en SITE_SIEGE, après 14. Pour relancer, repartir de 13.

SET SERVEROUTPUT ON
SET LINESIZE 160 PAGESIZE 100
COLUMN SITE FORMAT A12
COLUMN CATEGORIE FORMAT A12
COLUMN MOTIF_REJET FORMAT A22

-- Quatre liens, c'est aussi le maximum par session (open_links)
CREATE DATABASE LINK BORDEAUX_LINK CONNECT TO SITE_BORDEAUX IDENTIFIED BY "bordeaux" USING '//localhost:1521/FREEPDB1';
CREATE DATABASE LINK TOURS_LINK    CONNECT TO SITE_TOURS    IDENTIFIED BY "tours"    USING '//localhost:1521/FREEPDB1';
CREATE DATABASE LINK ANGERS_LINK   CONNECT TO SITE_ANGERS   IDENTIFIED BY "angers"   USING '//localhost:1521/FREEPDB1';
CREATE DATABASE LINK DONNEES_LINK  CONNECT TO SITE_DONNEES  IDENTIFIED BY "donnees"  USING '//localhost:1521/FREEPDB1';

CREATE TABLE CAMPUS AS SELECT * FROM CAMPUS@BORDEAUX_LINK;
ALTER TABLE CAMPUS ADD CONSTRAINT PK_CAMPUS PRIMARY KEY (ID_CAMPUS);
CREATE TABLE LANGUE AS SELECT * FROM LANGUE@BORDEAUX_LINK;
ALTER TABLE LANGUE ADD CONSTRAINT PK_LANGUE PRIMARY KEY (ID_LANGUE);

-- Avec le numéro du campus dans chaque branche, Oracle n'appelle pas les sites inutiles
CREATE VIEW V_SESSION AS
SELECT * FROM SESSION_COURS@BORDEAUX_LINK WHERE ID_CAMPUS = 2
UNION ALL
SELECT * FROM SESSION_COURS@TOURS_LINK    WHERE ID_CAMPUS = 3
UNION ALL
SELECT * FROM SESSION_COURS@ANGERS_LINK   WHERE ID_CAMPUS = 4;

CREATE VIEW V_INSCRIPTION AS
SELECT 2 AS ID_CAMPUS, I.* FROM INSCRIPTION@BORDEAUX_LINK I
UNION ALL
SELECT 3, I.* FROM INSCRIPTION@TOURS_LINK I
UNION ALL
SELECT 4, I.* FROM INSCRIPTION@ANGERS_LINK I;

-- On ne lit que la copie pilote, sinon une demande multi-sites sortirait plusieurs fois
CREATE VIEW V_DEMANDE AS
SELECT ID_DEMANDE, ID_ETUDIANT, CODE_GROUPE, STATUT FROM DEMANDE@BORDEAUX_LINK WHERE PILOTE = 'O'
UNION ALL
SELECT ID_DEMANDE, ID_ETUDIANT, CODE_GROUPE, STATUT FROM DEMANDE@TOURS_LINK    WHERE PILOTE = 'O'
UNION ALL
SELECT ID_DEMANDE, ID_ETUDIANT, CODE_GROUPE, STATUT FROM DEMANDE@ANGERS_LINK   WHERE PILOTE = 'O';

CREATE VIEW V_ETUDIANT AS
SELECT * FROM ETUDIANT_BASE@BORDEAUX_LINK WHERE ID_CAMPUS = 2
UNION ALL
SELECT * FROM ETUDIANT_BASE@TOURS_LINK    WHERE ID_CAMPUS = 3
UNION ALL
SELECT * FROM ETUDIANT_BASE@ANGERS_LINK   WHERE ID_CAMPUS = 4;

CREATE VIEW V_ETUDIANT_COMPLET AS
SELECT E.*, C.EMAIL, C.TELEPHONE
  FROM V_ETUDIANT E
  JOIN ETUDIANT_CONTACT@DONNEES_LINK C ON C.ID_ETUDIANT = E.ID_ETUDIANT;

CREATE VIEW V_REJET AS SELECT * FROM REJET_INSCRIPTION@DONNEES_LINK;

-- Demandes reçues pendant la panne d'un campus
CREATE TABLE DEMANDE_ATTENTE (
    ID_ATTENTE   NUMBER(8)           GENERATED ALWAYS AS IDENTITY,
    ID_ETUDIANT  NUMBER(6)           NOT NULL,
    DATE_DEPOT   DATE                NOT NULL,
    ETAT         VARCHAR2(10 CHAR)   DEFAULT 'EN_ATTENTE' NOT NULL,
    MOTIF        VARCHAR2(200 CHAR),
    ID_DEMANDE   NUMBER(8),
    CONSTRAINT PK_ATTENTE       PRIMARY KEY (ID_ATTENTE),
    CONSTRAINT CK_ATTENTE_ETAT  CHECK (ETAT IN ('EN_ATTENTE', 'ACCEPTEE', 'REFUSEE'))
);
CREATE TABLE ATTENTE_SESSION (
    ID_ATTENTE  NUMBER(8)  NOT NULL,
    ID_CAMPUS   NUMBER(2)  NOT NULL,
    ID_SESSION  NUMBER(6)  NOT NULL,
    NB_PLACES   NUMBER(2)  NOT NULL,
    CONSTRAINT PK_ATTENTE_SESSION  PRIMARY KEY (ID_ATTENTE, ID_SESSION),
    CONSTRAINT FK_ATTENTE_SESSION  FOREIGN KEY (ID_ATTENTE) REFERENCES DEMANDE_ATTENTE (ID_ATTENTE)
);

-- Au-dessus des numéros des CSV
CREATE SEQUENCE SEQ_DEMANDE START WITH 1000000;
CREATE SEQUENCE SEQ_GROUPE START WITH 10000;

CREATE OR REPLACE PACKAGE PKG_SIEGE AS
    E_NB_SESSIONS  CONSTANT PLS_INTEGER := -20002;
    E_ETUDIANT     CONSTANT PLS_INTEGER := -20003;
    E_INJOIGNABLE  CONSTANT PLS_INTEGER := -20006;

    -- L'indice, calculé par CLE, contient le campus puis la session
    TYPE T_PLACES IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    FUNCTION CLE (p_id_campus IN NUMBER, p_id_session IN NUMBER) RETURN PLS_INTEGER DETERMINISTIC;

    -- Tout ou rien. Pas de COMMIT : c'est l'appelant qui décide.
    PROCEDURE INSCRIRE_GROUPE (p_id_etudiant IN NUMBER, p_places IN T_PLACES, p_id_demande OUT NUMBER,
                               p_date IN DATE DEFAULT SYSDATE);
    PROCEDURE ANNULER_DEMANDE (p_id_demande IN NUMBER);

    -- Inscrit, ou met en attente si un campus est en panne. Fait le COMMIT.
    PROCEDURE DEMANDER (p_id_etudiant IN NUMBER, p_places IN T_PLACES, p_date IN DATE DEFAULT SYSDATE);
    -- Rejoue les demandes en attente, dans l'ordre d'arrivée. Fait le COMMIT.
    PROCEDURE REJOUER_ATTENTE;

    -- Lit le campus, ou sa réplique s'il est en panne
    PROCEDURE AFFICHER_PLACES (p_id_campus IN NUMBER, p_id_session IN NUMBER);
END PKG_SIEGE;
/

-- Tout passe par du SQL dynamique : sinon le package serait inutilisable dès qu'un campus tombe
CREATE OR REPLACE PACKAGE BODY PKG_SIEGE AS
    FUNCTION CLE (p_id_campus IN NUMBER, p_id_session IN NUMBER) RETURN PLS_INTEGER DETERMINISTIC IS
    BEGIN
        RETURN p_id_campus * 1000000 + p_id_session;
    END;

    FUNCTION NOM_CAMPUS (p_id_campus IN NUMBER) RETURN VARCHAR2 IS
        v_ville CAMPUS.VILLE%TYPE;
    BEGIN
        SELECT UPPER(VILLE) INTO v_ville FROM CAMPUS WHERE ID_CAMPUS = p_id_campus AND ROLE = 'SITE';
        RETURN v_ville;
    END;

    -- On cherche dans toute la pile d'erreurs : quand on appelle une procédure distante,
    -- ORA-28000 (compte bloqué) est caché derrière ORA-04052.
    FUNCTION EST_UNE_PANNE RETURN BOOLEAN IS
    BEGIN
        RETURN REGEXP_LIKE(DBMS_UTILITY.FORMAT_ERROR_STACK,
                           'ORA-(28000|01017|01045|01034|01089|02068|03113|03114|03135|'
                           || '12154|12170|12514|12528|12541|12543|12545)');
    END;

    PROCEDURE INSCRIRE_GROUPE (p_id_etudiant IN NUMBER, p_places IN T_PLACES, p_id_demande OUT NUMBER,
                               p_date IN DATE DEFAULT SYSDATE) IS
        v_cle    PLS_INTEGER;
        v_campus NUMBER;
        v_code   VARCHAR2(6 CHAR);
        v_nb     NUMBER;
    BEGIN
        SAVEPOINT avant_inscription;
        IF p_places.COUNT NOT BETWEEN 1 AND 4 THEN
            RAISE_APPLICATION_ERROR(E_NB_SESSIONS, 'Une demande porte sur 1 à 4 sessions, pas ' || p_places.COUNT);
        END IF;
        -- Le site des données connaît tous les étudiants, quel que soit leur campus
        EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM ETUDIANT_CONTACT@DONNEES_LINK WHERE ID_ETUDIANT = :1'
           INTO v_nb USING p_id_etudiant;
        IF v_nb = 0 THEN
            RAISE_APPLICATION_ERROR(E_ETUDIANT, 'Étudiant ' || p_id_etudiant || ' inexistant');
        END IF;

        p_id_demande := SEQ_DEMANDE.NEXTVAL;
        IF p_places.COUNT > 1 THEN
            v_code := 'G' || SEQ_GROUPE.NEXTVAL;
        END IF;
        -- Toujours dans le même ordre (campus, puis session) pour éviter les interblocages.
        -- Le premier campus a la copie pilote.
        v_cle := p_places.FIRST;
        WHILE v_cle IS NOT NULL LOOP
            v_campus := TRUNC(v_cle / 1000000);
            BEGIN
                EXECUTE IMMEDIATE 'BEGIN PKG_CAMPUS.INSCRIRE@' || NOM_CAMPUS(v_campus)
                                  || '_LINK(:1, :2, :3, :4, :5, :6, :7); END;'
                  USING p_id_demande, p_id_etudiant, v_code,
                        CASE WHEN v_campus = TRUNC(p_places.FIRST / 1000000) THEN 'O' ELSE 'N' END,
                        MOD(v_cle, 1000000), p_places(v_cle), p_date;
            EXCEPTION
                WHEN OTHERS THEN
                    IF EST_UNE_PANNE THEN
                        RAISE_APPLICATION_ERROR(E_INJOIGNABLE, 'Campus ' || NOM_CAMPUS(v_campus) || ' injoignable');
                    END IF;
                    RAISE;
            END;
            v_cle := p_places.NEXT(v_cle);
        END LOOP;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO avant_inscription;
            p_id_demande := NULL;
            RAISE;
    END;

    -- Le statut est copié sur chaque campus : on les met tous à jour dans la même transaction
    PROCEDURE ANNULER_DEMANDE (p_id_demande IN NUMBER) IS
    BEGIN
        SAVEPOINT avant_annulation;
        FOR C IN (SELECT ID_CAMPUS FROM CAMPUS WHERE ROLE = 'SITE' ORDER BY ID_CAMPUS) LOOP
            EXECUTE IMMEDIATE 'BEGIN PKG_CAMPUS.ANNULER@' || NOM_CAMPUS(C.ID_CAMPUS) || '_LINK(:1); END;'
              USING p_id_demande;
        END LOOP;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO avant_annulation;
            RAISE;
    END;

    -- Première ligne de l'erreur, sans la pile d'appels
    FUNCTION MESSAGE RETURN VARCHAR2 IS
    BEGIN
        RETURN SUBSTR(REGEXP_SUBSTR(SQLERRM, '^[^' || CHR(10) || ']+'), 1, 200);
    END;

    PROCEDURE DEMANDER (p_id_etudiant IN NUMBER, p_places IN T_PLACES, p_date IN DATE DEFAULT SYSDATE) IS
        v_id_demande NUMBER;
        v_id_attente NUMBER;
        v_cle        PLS_INTEGER;
    BEGIN
        INSCRIRE_GROUPE(p_id_etudiant, p_places, v_id_demande, p_date);
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Demande ' || v_id_demande || ' acceptée');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = E_INJOIGNABLE THEN
                DBMS_OUTPUT.PUT(MESSAGE || ' : ');
                INSERT INTO DEMANDE_ATTENTE (ID_ETUDIANT, DATE_DEPOT) VALUES (p_id_etudiant, p_date)
                RETURNING ID_ATTENTE INTO v_id_attente;
                v_cle := p_places.FIRST;
                WHILE v_cle IS NOT NULL LOOP
                    INSERT INTO ATTENTE_SESSION (ID_ATTENTE, ID_CAMPUS, ID_SESSION, NB_PLACES)
                    VALUES (v_id_attente, TRUNC(v_cle / 1000000), MOD(v_cle, 1000000), p_places(v_cle));
                    v_cle := p_places.NEXT(v_cle);
                END LOOP;
                COMMIT;
                DBMS_OUTPUT.PUT_LINE('mise en attente n° ' || v_id_attente);
            ELSE
                DBMS_OUTPUT.PUT_LINE('Refus : ' || MESSAGE);
            END IF;
    END;

    PROCEDURE REJOUER_ATTENTE IS
        v_places     T_PLACES;
        v_id_demande NUMBER;
        v_motif      VARCHAR2(200 CHAR);
        v_code       NUMBER;
    BEGIN
        FOR A IN (SELECT ID_ATTENTE, ID_ETUDIANT, DATE_DEPOT FROM DEMANDE_ATTENTE
                   WHERE ETAT = 'EN_ATTENTE' ORDER BY ID_ATTENTE) LOOP
            v_places.DELETE;
            FOR S IN (SELECT * FROM ATTENTE_SESSION WHERE ID_ATTENTE = A.ID_ATTENTE) LOOP
                v_places(CLE(S.ID_CAMPUS, S.ID_SESSION)) := S.NB_PLACES;
            END LOOP;
            BEGIN
                INSCRIRE_GROUPE(A.ID_ETUDIANT, v_places, v_id_demande, A.DATE_DEPOT);
                -- Même COMMIT que l'inscription : une demande ne peut pas être rejouée deux fois
                UPDATE DEMANDE_ATTENTE SET ETAT = 'ACCEPTEE', ID_DEMANDE = v_id_demande
                 WHERE ID_ATTENTE = A.ID_ATTENTE;
            EXCEPTION
                WHEN OTHERS THEN
                    v_motif := MESSAGE;
                    v_code := SQLCODE;
                    -- Si le campus est encore en panne, la demande reste en attente
                    IF v_code <> E_INJOIGNABLE THEN
                        UPDATE DEMANDE_ATTENTE SET ETAT = 'REFUSEE', MOTIF = v_motif
                         WHERE ID_ATTENTE = A.ID_ATTENTE;
                    END IF;
            END;
            COMMIT;
        END LOOP;
    END;

    PROCEDURE AFFICHER_PLACES (p_id_campus IN NUMBER, p_id_session IN NUMBER) IS
        v_restantes NUMBER;
        v_nom       VARCHAR2(40 CHAR) := NOM_CAMPUS(p_id_campus);
    BEGIN
        EXECUTE IMMEDIATE 'SELECT CAPACITE - PLACES_CONFIRMEES FROM SESSION_COURS@' || v_nom
                          || '_LINK WHERE ID_SESSION = :1' INTO v_restantes USING p_id_session;
        DBMS_OUTPUT.PUT_LINE('Session ' || p_id_session || ' : ' || v_restantes || ' place(s), lu sur ' || v_nom);
    EXCEPTION
        WHEN OTHERS THEN
            IF NOT EST_UNE_PANNE THEN
                RAISE;
            END IF;
            DBMS_OUTPUT.PUT_LINE(v_nom || ' injoignable : ' || MESSAGE);
            EXECUTE IMMEDIATE 'SELECT CAPACITE - PLACES_CONFIRMEES FROM R_SESSION_' || v_nom
                              || '@DONNEES_LINK WHERE ID_SESSION = :1' INTO v_restantes USING p_id_session;
            DBMS_OUTPUT.PUT_LINE('Session ' || p_id_session || ' : ' || v_restantes
                                 || ' place(s), lu sur la réplique');
    END;
END PKG_SIEGE;
/
SHOW ERRORS

-- Mêmes contrôles qu'au L2, mais à travers les liens : les valeurs doivent être identiques
-- C1
SELECT COUNT(*) AS C1_PERSONNES FROM V_ETUDIANT;
-- C2
SELECT CASE WHEN GROUPING(MOTIF) = 1 THEN 'TOTAL' ELSE MOTIF END AS MOTIF_REJET, COUNT(*) AS C2_NON_VALIDES
  FROM V_REJET GROUP BY ROLLUP (MOTIF) ORDER BY GROUPING(MOTIF), MOTIF;
-- C3
SELECT COUNT(*) AS C3_VALIDES_CONFIRMEES
  FROM V_INSCRIPTION I JOIN V_DEMANDE D ON D.ID_DEMANDE = I.ID_DEMANDE
 WHERE D.STATUT = 'CONFIRMEE';
-- C4
SELECT TO_CHAR(TRUNC(DATE_INSCRIPTION), 'YYYY-MM-DD') AS C4_JOUR, COUNT(*) AS NB_OPERATIONS
  FROM V_INSCRIPTION GROUP BY TRUNC(DATE_INSCRIPTION)
 ORDER BY NB_OPERATIONS DESC FETCH FIRST 1 ROWS WITH TIES;
-- C5
SELECT C.VILLE AS SITE, SUM(I.MONTANT) AS C5_CHIFFRE_AFFAIRES
  FROM V_INSCRIPTION I
  JOIN V_DEMANDE D ON D.ID_DEMANDE = I.ID_DEMANDE
  JOIN CAMPUS C ON C.ID_CAMPUS = I.ID_CAMPUS
 WHERE D.STATUT = 'CONFIRMEE'
 GROUP BY C.VILLE ORDER BY C.VILLE;
-- C6
SELECT COUNT(*) AS C6_PERSONNES_MULTI_SITES
  FROM (SELECT D.ID_ETUDIANT
          FROM V_INSCRIPTION I JOIN V_DEMANDE D ON D.ID_DEMANDE = I.ID_DEMANDE
         GROUP BY D.ID_ETUDIANT HAVING COUNT(DISTINCT I.ID_CAMPUS) >= 2);
-- C7
SELECT COUNT(*) AS C7_SESSIONS_SURRESERVEES
  FROM (SELECT S.ID_SESSION
          FROM V_INSCRIPTION I
          JOIN V_DEMANDE D ON D.ID_DEMANDE = I.ID_DEMANDE
          JOIN V_SESSION S ON S.ID_SESSION = I.ID_SESSION
         WHERE D.STATUT = 'CONFIRMEE'
         GROUP BY S.ID_SESSION, S.CAPACITE HAVING SUM(I.NB_PLACES) > S.CAPACITE);
-- C8
SELECT COUNT(*) AS C8_GROUPES_MULTI_SITES
  FROM (SELECT D.CODE_GROUPE
          FROM V_DEMANDE D JOIN V_INSCRIPTION I ON I.ID_DEMANDE = D.ID_DEMANDE
         WHERE D.CODE_GROUPE IS NOT NULL
         GROUP BY D.CODE_GROUPE HAVING COUNT(DISTINCT I.ID_CAMPUS) >= 2);
-- C9
SELECT L.NOM AS CATEGORIE, SUM(I.NB_PLACES) AS C9_PLACES_CONFIRMEES
  FROM V_INSCRIPTION I
  JOIN V_DEMANDE D ON D.ID_DEMANDE = I.ID_DEMANDE
  JOIN V_SESSION S ON S.ID_SESSION = I.ID_SESSION
  JOIN LANGUE L ON L.ID_LANGUE = S.ID_LANGUE
 WHERE D.STATUT = 'CONFIRMEE'
 GROUP BY L.NOM ORDER BY L.NOM;

-- La demande G00001 : cette requête passe par les quatre liens
COLUMN NOM FORMAT A12
COLUMN EMAIL FORMAT A34
COLUMN VILLE FORMAT A10
SELECT D.CODE_GROUPE, E.NOM, E.EMAIL, C.VILLE, S.ID_SESSION, I.MONTANT
  FROM V_DEMANDE D
  JOIN V_ETUDIANT_COMPLET E ON E.ID_ETUDIANT = D.ID_ETUDIANT
  JOIN V_INSCRIPTION I ON I.ID_DEMANDE = D.ID_DEMANDE
  JOIN V_SESSION S ON S.ID_SESSION = I.ID_SESSION
  JOIN CAMPUS C ON C.ID_CAMPUS = S.ID_CAMPUS
 WHERE D.CODE_GROUPE = 'G00001'
 ORDER BY S.ID_SESSION;

-- Colonne Starts : 0 veut dire que le site n'a pas été appelé
SET SERVEROUTPUT OFF
SELECT /*+ GATHER_PLAN_STATISTICS */ COUNT(*) AS SESSIONS_TOURS FROM V_SESSION WHERE ID_CAMPUS = 3;
SELECT PLAN_TABLE_OUTPUT FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE +REMOTE'));
SELECT /*+ GATHER_PLAN_STATISTICS */ COUNT(*) AS SESSIONS_CHERES FROM V_SESSION WHERE PRIX_UNITAIRE > 590;
SELECT PLAN_TABLE_OUTPUT FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE +REMOTE'));
SET SERVEROUTPUT ON

-- Test 1 : une demande sur trois campus, acceptée
DECLARE
    v_places     PKG_SIEGE.T_PLACES;
    v_id_demande NUMBER;
BEGIN
    v_places(PKG_SIEGE.CLE(2, 695)) := 1;
    v_places(PKG_SIEGE.CLE(3, 44))  := 1;
    v_places(PKG_SIEGE.CLE(4, 393)) := 2;
    PKG_SIEGE.INSCRIRE_GROUPE(1, v_places, v_id_demande, DATE '2026-09-10');
    FOR I IN (SELECT ID_CAMPUS, ID_INSCRIPTION, ID_SESSION, NB_PLACES, MONTANT
                FROM V_INSCRIPTION WHERE ID_DEMANDE = v_id_demande ORDER BY ID_CAMPUS) LOOP
        DBMS_OUTPUT.PUT_LINE('Campus ' || I.ID_CAMPUS || ', inscription ' || I.ID_INSCRIPTION || ', session '
                             || I.ID_SESSION || ' : ' || I.NB_PLACES || ' place(s), ' || I.MONTANT || ' euros');
    END LOOP;
END;
/
ROLLBACK;

-- Test 2 : la session 16405 de Tours est complète, donc Bordeaux ne garde rien non plus (ORA-20005)
DECLARE
    v_places     PKG_SIEGE.T_PLACES;
    v_id_demande NUMBER;
    v_avant      NUMBER;
    v_apres      NUMBER;
BEGIN
    v_places(PKG_SIEGE.CLE(2, 695))  := 1;
    v_places(PKG_SIEGE.CLE(3, 44))   := 1;
    v_places(PKG_SIEGE.CLE(3, 16405)) := 1;
    SELECT COUNT(*) INTO v_avant FROM V_INSCRIPTION;
    BEGIN
        PKG_SIEGE.INSCRIRE_GROUPE(1, v_places, v_id_demande, DATE '2026-09-10');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Refus : ' || REGEXP_SUBSTR(SQLERRM, '^[^' || CHR(10) || ']+'));
    END;
    SELECT COUNT(*) INTO v_apres FROM V_INSCRIPTION;
    DBMS_OUTPUT.PUT_LINE('Inscriptions ajoutées sur les trois campus : ' || (v_apres - v_avant));
END;
/
ROLLBACK;
