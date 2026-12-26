-- Projet Data Storage Systems · groupe 07 · École de langues
-- L5 · Rôles, vue de restriction, sécurité par ligne, masquage et audit unifié
-- À exécuter en SYSTEM sur FREEPDB1. Prérequis : 08_package.sql.
-- Relançable : supprime d'abord les comptes, rôles et politiques du projet.
-- Mots de passe de TP, pour un usage local uniquement.

BEGIN
    FOR P IN (SELECT POLICY_NAME FROM DBA_POLICIES WHERE OBJECT_OWNER = 'CLUB' AND OBJECT_NAME = 'ETUDIANT') LOOP
        DBMS_RLS.DROP_POLICY('CLUB', 'ETUDIANT', P.POLICY_NAME);
    END LOOP;
    FOR P IN (SELECT POLICY_NAME FROM REDACTION_POLICIES
               WHERE OBJECT_OWNER = 'CLUB' AND OBJECT_NAME = 'ETUDIANT') LOOP
        DBMS_REDACT.DROP_POLICY('CLUB', 'ETUDIANT', P.POLICY_NAME);
    END LOOP;
    FOR P IN (SELECT DISTINCT POLICY_NAME FROM AUDIT_UNIFIED_ENABLED_POLICIES
               WHERE POLICY_NAME = 'POL_G07_LECTURE_ETUDIANT') LOOP
        EXECUTE IMMEDIATE 'NOAUDIT POLICY ' || P.POLICY_NAME;
    END LOOP;
    FOR P IN (SELECT DISTINCT POLICY_NAME FROM AUDIT_UNIFIED_POLICIES
               WHERE POLICY_NAME = 'POL_G07_LECTURE_ETUDIANT') LOOP
        EXECUTE IMMEDIATE 'DROP AUDIT POLICY ' || P.POLICY_NAME;
    END LOOP;
    FOR U IN (SELECT USERNAME FROM DBA_USERS
               WHERE USERNAME IN ('G07_ACCUEIL', 'G07_TOURS', 'G07_ANGERS', 'G07_DPO')) LOOP
        EXECUTE IMMEDIATE 'DROP USER ' || U.USERNAME || ' CASCADE';
    END LOOP;
    FOR R IN (SELECT ROLE FROM DBA_ROLES
               WHERE ROLE IN ('ROLE_G07_ACCUEIL', 'ROLE_G07_SITE', 'ROLE_G07_DPO')) LOOP
        EXECUTE IMMEDIATE 'DROP ROLE ' || R.ROLE;
    END LOOP;
END;
/

-- Vue de restriction : sans email, téléphone ni date d'inscription
CREATE OR REPLACE VIEW CLUB.V_ETUDIANT_ACCUEIL AS
SELECT ID_ETUDIANT, NOM, PRENOM, ID_CAMPUS FROM CLUB.ETUDIANT;

-- Rôles : le droit va au rôle, le rôle va au compte
CREATE ROLE ROLE_G07_ACCUEIL;
GRANT SELECT ON CLUB.V_ETUDIANT_ACCUEIL TO ROLE_G07_ACCUEIL;

CREATE ROLE ROLE_G07_SITE;
GRANT SELECT ON CLUB.ETUDIANT TO ROLE_G07_SITE;

CREATE ROLE ROLE_G07_DPO;
GRANT SELECT ON CLUB.ETUDIANT TO ROLE_G07_DPO;
GRANT AUDIT_VIEWER TO ROLE_G07_DPO;

-- Comptes
CREATE USER G07_ACCUEIL IDENTIFIED BY "accueil";
GRANT CREATE SESSION, ROLE_G07_ACCUEIL TO G07_ACCUEIL;
CREATE USER G07_TOURS IDENTIFIED BY "tours";
GRANT CREATE SESSION, ROLE_G07_SITE TO G07_TOURS;
CREATE USER G07_ANGERS IDENTIFIED BY "angers";
GRANT CREATE SESSION, ROLE_G07_SITE TO G07_ANGERS;
CREATE USER G07_DPO IDENTIFIED BY "dpo";
GRANT CREATE SESSION, ROLE_G07_DPO TO G07_DPO;

-- Site de chaque compte ; sans campus, le compte voit tous les sites
DROP TABLE IF EXISTS CLUB.COMPTE_SITE PURGE;
CREATE TABLE CLUB.COMPTE_SITE (
    COMPTE     VARCHAR2(128)  NOT NULL,
    ID_CAMPUS  NUMBER(2),
    CONSTRAINT PK_COMPTE_SITE         PRIMARY KEY (COMPTE),
    CONSTRAINT FK_COMPTE_SITE_CAMPUS  FOREIGN KEY (ID_CAMPUS) REFERENCES CLUB.CAMPUS (ID_CAMPUS)
);
INSERT INTO CLUB.COMPTE_SITE (COMPTE, ID_CAMPUS) VALUES ('CLUB', NULL);
INSERT INTO CLUB.COMPTE_SITE (COMPTE, ID_CAMPUS) VALUES ('G07_ACCUEIL', NULL);
INSERT INTO CLUB.COMPTE_SITE (COMPTE, ID_CAMPUS) VALUES ('G07_DPO', NULL);
INSERT INTO CLUB.COMPTE_SITE (COMPTE, ID_CAMPUS) VALUES ('G07_TOURS', 3);
INSERT INTO CLUB.COMPTE_SITE (COMPTE, ID_CAMPUS) VALUES ('G07_ANGERS', 4);
COMMIT;

-- Sécurité par ligne : la condition est ajoutée à toute requête sur ETUDIANT.
-- Un compte absent de COMPTE_SITE ne voit aucune ligne.
CREATE OR REPLACE FUNCTION CLUB.F_ETUDIANT_PAR_SITE (p_schema IN VARCHAR2, p_objet IN VARCHAR2) RETURN VARCHAR2 IS
    v_id_campus CLUB.COMPTE_SITE.ID_CAMPUS%TYPE;
BEGIN
    SELECT ID_CAMPUS INTO v_id_campus
      FROM CLUB.COMPTE_SITE
     WHERE COMPTE = SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF v_id_campus IS NULL THEN
        RETURN NULL;
    END IF;
    RETURN 'ID_CAMPUS = ' || v_id_campus;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN '1 = 0';
END;
/

BEGIN
    DBMS_RLS.ADD_POLICY(object_schema => 'CLUB', object_name => 'ETUDIANT', policy_name => 'P_ETUDIANT_SITE',
                        function_schema => 'CLUB', policy_function => 'F_ETUDIANT_PAR_SITE',
                        statement_types => 'SELECT, INSERT, UPDATE, DELETE', update_check => TRUE);
END;
/

-- Masquage : téléphone et email en partie cachés, sauf pour CLUB et le délégué à la protection des données
BEGIN
    DBMS_REDACT.ADD_POLICY(object_schema => 'CLUB', object_name => 'ETUDIANT', policy_name => 'R_ETUDIANT_CONTACT',
        column_name => 'TELEPHONE', function_type => DBMS_REDACT.REGEXP,
        regexp_pattern => '[0-9]', regexp_replace_string => '*', regexp_position => 5,
        regexp_occurrence => 0, regexp_match_parameter => 'c',
        expression => 'SYS_CONTEXT(''USERENV'', ''SESSION_USER'') NOT IN (''CLUB'', ''G07_DPO'')');
    DBMS_REDACT.ALTER_POLICY(object_schema => 'CLUB', object_name => 'ETUDIANT', policy_name => 'R_ETUDIANT_CONTACT',
        action => DBMS_REDACT.ADD_COLUMN,
        column_name => 'EMAIL', function_type => DBMS_REDACT.REGEXP,
        regexp_pattern => '^(.)[^@]*@', regexp_replace_string => '\1***@', regexp_position => 1,
        regexp_occurrence => 1, regexp_match_parameter => 'c');
END;
/

-- Audit unifié : qui a lu les étudiants, quand, avec quelle requête, refus compris
CREATE AUDIT POLICY POL_G07_LECTURE_ETUDIANT ACTIONS SELECT ON CLUB.ETUDIANT;
AUDIT POLICY POL_G07_LECTURE_ETUDIANT;

-- Vérification : droits donnés aux rôles
SELECT GRANTEE, PRIVILEGE, TABLE_NAME
  FROM DBA_TAB_PRIVS
 WHERE GRANTEE LIKE 'ROLE\_G07\_%' ESCAPE '\'
 ORDER BY GRANTEE, TABLE_NAME;
