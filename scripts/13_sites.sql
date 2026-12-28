-- Projet Data Storage Systems · groupe 07 · École de langues
-- L6 · Crée les comptes et les tables des cinq sites. À lancer en SYSTEM, après 08_package.sql.
-- Relançable : supprime d'abord les comptes SITE_*, sans toucher à club. Mots de passe de TP.

SET VERIFY OFF

-- Oracle refuse de supprimer un compte connecté (ORA-01940), même par un simple lien :
-- on ferme ses sessions, puis on réessaie pendant 20 secondes au plus.
DECLARE
    PROCEDURE SUPPRIMER (p_compte IN VARCHAR2) IS
    BEGIN
        EXECUTE IMMEDIATE 'ALTER USER ' || p_compte || ' ACCOUNT LOCK';
        FOR I IN 1 .. 20 LOOP
            FOR S IN (SELECT SID, SERIAL# AS SERIE FROM V$SESSION WHERE USERNAME = p_compte) LOOP
                BEGIN
                    EXECUTE IMMEDIATE 'ALTER SYSTEM KILL SESSION ''' || S.SID || ',' || S.SERIE || ''' IMMEDIATE';
                EXCEPTION
                    WHEN OTHERS THEN NULL;  -- session déjà terminée
                END;
            END LOOP;
            BEGIN
                EXECUTE IMMEDIATE 'DROP USER ' || p_compte || ' CASCADE';
                RETURN;
            EXCEPTION
                WHEN OTHERS THEN
                    IF SQLCODE <> -1940 OR I = 20 THEN
                        RAISE;
                    END IF;
                    DBMS_SESSION.SLEEP(1);
            END;
        END LOOP;
    END;
BEGIN
    FOR U IN (SELECT USERNAME FROM DBA_USERS
               WHERE USERNAME IN ('SITE_SIEGE', 'SITE_DONNEES', 'SITE_BORDEAUX', 'SITE_TOURS', 'SITE_ANGERS')) LOOP
        SUPPRIMER(U.USERNAME);
    END LOOP;
END;
/

CREATE USER SITE_BORDEAUX IDENTIFIED BY "bordeaux" QUOTA UNLIMITED ON USERS;
CREATE USER SITE_TOURS    IDENTIFIED BY "tours"    QUOTA UNLIMITED ON USERS;
CREATE USER SITE_ANGERS   IDENTIFIED BY "angers"   QUOTA UNLIMITED ON USERS;
GRANT CREATE SESSION, CREATE TABLE, CREATE SEQUENCE, CREATE PROCEDURE TO SITE_BORDEAUX, SITE_TOURS, SITE_ANGERS;

CREATE USER SITE_DONNEES IDENTIFIED BY "donnees" QUOTA UNLIMITED ON USERS;
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE PROCEDURE, CREATE DATABASE LINK,
      CREATE MATERIALIZED VIEW TO SITE_DONNEES;

-- Le siège n'a aucune donnée de campus : des liens, des vues et une file d'attente
CREATE USER SITE_SIEGE IDENTIFIED BY "siege" QUOTA UNLIMITED ON USERS;
GRANT CREATE SESSION, CREATE TABLE, CREATE SEQUENCE, CREATE PROCEDURE, CREATE VIEW, CREATE DATABASE LINK TO SITE_SIEGE;
-- Pour lire les plans d'exécution, comme club
GRANT SELECT_CATALOG_ROLE TO SITE_SIEGE;

CONNECT SITE_BORDEAUX/bordeaux@//localhost:1521/FREEPDB1
@@13_tables_campus.sql 2
CONNECT SITE_TOURS/tours@//localhost:1521/FREEPDB1
@@13_tables_campus.sql 3
CONNECT SITE_ANGERS/angers@//localhost:1521/FREEPDB1
@@13_tables_campus.sql 4

CONNECT SITE_DONNEES/donnees@//localhost:1521/FREEPDB1

-- Les coordonnées sont séparées de l'identité (fragment vertical)
CREATE TABLE ETUDIANT_CONTACT (
    ID_ETUDIANT  NUMBER(6)          NOT NULL,
    EMAIL        VARCHAR2(80 CHAR),
    TELEPHONE    VARCHAR2(20 CHAR),
    CONSTRAINT PK_CONTACT        PRIMARY KEY (ID_ETUDIANT),
    CONSTRAINT UQ_CONTACT_EMAIL  UNIQUE (EMAIL),
    CONSTRAINT CK_CONTACT_EMAIL  CHECK (EMAIL = LOWER(REPLACE(EMAIL, ' ')))
);

-- 220 rejets n'ont pas de session, donc pas de campus : on les garde ici
CREATE TABLE REJET_INSCRIPTION (
    ID_INSCRIPTION  NUMBER(8)          NOT NULL,
    MOTIF           VARCHAR2(20 CHAR)  NOT NULL,
    CONSTRAINT PK_REJET  PRIMARY KEY (ID_INSCRIPTION)
);
GRANT SELECT, INSERT ON ETUDIANT_CONTACT TO CLUB;
GRANT SELECT, INSERT ON REJET_INSCRIPTION TO CLUB;

CONNECT system/oracle@//localhost:1521/FREEPDB1
COLUMN OWNER FORMAT A15
COLUMN TABLES FORMAT A100
SELECT OWNER, LISTAGG(TABLE_NAME, ', ') WITHIN GROUP (ORDER BY TABLE_NAME) AS TABLES
  FROM DBA_TABLES
 WHERE OWNER LIKE 'SITE\_%' ESCAPE '\' AND TABLE_NAME NOT LIKE '%$\_%' ESCAPE '\'
 GROUP BY OWNER
 ORDER BY OWNER;
