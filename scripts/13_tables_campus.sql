-- L6 · Tables et package d'un campus, appelé par 13_sites.sql (ne pas lancer seul).
-- Paramètre : le numéro du campus (2 Bordeaux, 3 Tours, 4 Angers).

-- Petites tables presque jamais modifiées : on les copie sur chaque campus
CREATE TABLE CAMPUS (
    ID_CAMPUS  NUMBER(2)          NOT NULL,
    NOM        VARCHAR2(40 CHAR)  NOT NULL,
    VILLE      VARCHAR2(40 CHAR)  NOT NULL,
    ROLE       VARCHAR2(5 CHAR)   NOT NULL,
    CONSTRAINT PK_CAMPUS  PRIMARY KEY (ID_CAMPUS)
);
CREATE TABLE LANGUE (
    ID_LANGUE  NUMBER(3)          NOT NULL,
    NOM        VARCHAR2(30 CHAR)  NOT NULL,
    CONSTRAINT PK_LANGUE  PRIMARY KEY (ID_LANGUE)
);

-- Fragment mixte : l'identité seulement, et seulement les étudiants du campus
CREATE TABLE ETUDIANT_BASE (
    ID_ETUDIANT       NUMBER(6)          NOT NULL,
    NOM               VARCHAR2(40 CHAR)  NOT NULL,
    PRENOM            VARCHAR2(40 CHAR)  NOT NULL,
    DATE_INSCRIPTION  DATE               NOT NULL,
    ID_CAMPUS         NUMBER(2)          NOT NULL,
    CONSTRAINT PK_ETUDIANT         PRIMARY KEY (ID_ETUDIANT),
    CONSTRAINT FK_ETUDIANT_CAMPUS  FOREIGN KEY (ID_CAMPUS) REFERENCES CAMPUS (ID_CAMPUS),
    CONSTRAINT CK_ETUDIANT_SITE    CHECK (ID_CAMPUS = &1)
);

CREATE TABLE SESSION_COURS (
    ID_SESSION         NUMBER(6)          NOT NULL,
    LIBELLE            VARCHAR2(60 CHAR)  NOT NULL,
    DEBUT              DATE               NOT NULL,
    DUREE_MINUTES      NUMBER(3)          NOT NULL,
    CAPACITE           NUMBER(3)          NOT NULL,
    PRIX_UNITAIRE      NUMBER(8,2)        NOT NULL,
    ID_CAMPUS          NUMBER(2)          NOT NULL,
    ID_LANGUE          NUMBER(3)          NOT NULL,
    PLACES_CONFIRMEES  NUMBER(4)          DEFAULT 0 NOT NULL,
    CONSTRAINT PK_SESSION           PRIMARY KEY (ID_SESSION),
    CONSTRAINT FK_SESSION_CAMPUS    FOREIGN KEY (ID_CAMPUS) REFERENCES CAMPUS (ID_CAMPUS),
    CONSTRAINT FK_SESSION_LANGUE    FOREIGN KEY (ID_LANGUE) REFERENCES LANGUE (ID_LANGUE),
    CONSTRAINT CK_SESSION_SITE      CHECK (ID_CAMPUS = &1),
    CONSTRAINT CK_SESSION_CAPACITE  CHECK (CAPACITE > 0),
    CONSTRAINT CK_SESSION_PLACES    CHECK (PLACES_CONFIRMEES >= 0)
);

-- Une demande sur plusieurs campus est copiée sur chacun ; une seule copie a PILOTE = 'O'.
-- Pas de clé étrangère vers l'étudiant : il peut être rattaché à un autre campus.
CREATE TABLE DEMANDE (
    ID_DEMANDE   NUMBER(8)          NOT NULL,
    ID_ETUDIANT  NUMBER(6)          NOT NULL,
    CODE_GROUPE  VARCHAR2(6 CHAR),
    STATUT       VARCHAR2(10 CHAR)  NOT NULL,
    PILOTE       CHAR(1 CHAR)       NOT NULL,
    CONSTRAINT PK_DEMANDE         PRIMARY KEY (ID_DEMANDE),
    CONSTRAINT CK_DEMANDE_STATUT  CHECK (STATUT IN ('CONFIRMEE', 'ANNULEE')),
    CONSTRAINT CK_DEMANDE_PILOTE  CHECK (PILOTE IN ('O', 'N'))
);
CREATE INDEX IX_DEMANDE_ETUDIANT ON DEMANDE (ID_ETUDIANT);

-- L'inscription suit sa session (fragment dérivé)
CREATE TABLE INSCRIPTION (
    ID_INSCRIPTION    NUMBER(8)    NOT NULL,
    ID_DEMANDE        NUMBER(8)    NOT NULL,
    ID_SESSION        NUMBER(6)    NOT NULL,
    DATE_INSCRIPTION  DATE         NOT NULL,
    NB_PLACES         NUMBER(2)    NOT NULL,
    MONTANT           NUMBER(8,2)  NOT NULL,
    CONSTRAINT PK_INSCRIPTION          PRIMARY KEY (ID_INSCRIPTION),
    CONSTRAINT UQ_INSCRIPTION          UNIQUE (ID_DEMANDE, ID_SESSION),
    CONSTRAINT FK_INSCRIPTION_DEMANDE  FOREIGN KEY (ID_DEMANDE) REFERENCES DEMANDE (ID_DEMANDE),
    CONSTRAINT FK_INSCRIPTION_SESSION  FOREIGN KEY (ID_SESSION) REFERENCES SESSION_COURS (ID_SESSION),
    CONSTRAINT CK_INSCRIPTION_PLACES   CHECK (NB_PLACES >= 1),
    CONSTRAINT CK_INSCRIPTION_MONTANT  CHECK (MONTANT >= 0)
);
CREATE INDEX IX_INSCRIPTION_SESSION_DEMANDE ON INSCRIPTION (ID_SESSION, ID_DEMANDE);

-- Le dernier chiffre est celui du campus : deux campus ne créent jamais le même numéro
CREATE SEQUENCE SEQ_INSCRIPTION START WITH 100000&1 INCREMENT BY 10;

-- Droits donnés le temps du chargement, retirés à la fin de 14_repartition.sql
GRANT SELECT, INSERT ON CAMPUS TO CLUB;
GRANT SELECT, INSERT ON LANGUE TO CLUB;
GRANT SELECT, INSERT ON ETUDIANT_BASE TO CLUB;
GRANT SELECT, INSERT ON SESSION_COURS TO CLUB;
GRANT SELECT, INSERT ON DEMANDE TO CLUB;
GRANT SELECT, INSERT ON INSCRIPTION TO CLUB;

-- Le campus contrôle lui-même ses places. Pas de COMMIT ici : c'est le siège qui valide.
CREATE OR REPLACE PACKAGE PKG_CAMPUS AS
    PROCEDURE INSCRIRE (p_id_demande IN NUMBER, p_id_etudiant IN NUMBER, p_code_groupe IN VARCHAR2,
                        p_pilote IN VARCHAR2, p_id_session IN NUMBER, p_nb_places IN NUMBER, p_date IN DATE);
    PROCEDURE ANNULER (p_id_demande IN NUMBER);
END PKG_CAMPUS;
/

CREATE OR REPLACE PACKAGE BODY PKG_CAMPUS AS
    PROCEDURE INSCRIRE (p_id_demande IN NUMBER, p_id_etudiant IN NUMBER, p_code_groupe IN VARCHAR2,
                        p_pilote IN VARCHAR2, p_id_session IN NUMBER, p_nb_places IN NUMBER, p_date IN DATE) IS
        v_session SESSION_COURS%ROWTYPE;
    BEGIN
        BEGIN
            SELECT * INTO v_session FROM SESSION_COURS WHERE ID_SESSION = p_id_session FOR UPDATE;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20004, 'Session ' || p_id_session || ' inexistante sur ce campus');
        END;
        IF p_date > v_session.DEBUT THEN
            RAISE_APPLICATION_ERROR(-20001, 'Session ' || p_id_session || ' déjà commencée');
        END IF;
        IF v_session.CAPACITE - v_session.PLACES_CONFIRMEES < p_nb_places THEN
            RAISE_APPLICATION_ERROR(-20005, 'Session ' || p_id_session || ' : ' || p_nb_places
                || ' place(s) demandée(s), '
                || GREATEST(v_session.CAPACITE - v_session.PLACES_CONFIRMEES, 0) || ' restante(s)');
        END IF;
        -- Si la demande a déjà une session sur ce campus, elle y est déjà copiée
        INSERT INTO DEMANDE (ID_DEMANDE, ID_ETUDIANT, CODE_GROUPE, STATUT, PILOTE)
        SELECT p_id_demande, p_id_etudiant, p_code_groupe, 'CONFIRMEE', p_pilote FROM DUAL
         WHERE NOT EXISTS (SELECT 1 FROM DEMANDE WHERE ID_DEMANDE = p_id_demande);
        INSERT INTO INSCRIPTION (ID_INSCRIPTION, ID_DEMANDE, ID_SESSION, DATE_INSCRIPTION, NB_PLACES, MONTANT)
        VALUES (SEQ_INSCRIPTION.NEXTVAL, p_id_demande, p_id_session, p_date, p_nb_places,
                p_nb_places * v_session.PRIX_UNITAIRE);
        UPDATE SESSION_COURS SET PLACES_CONFIRMEES = PLACES_CONFIRMEES + p_nb_places
         WHERE ID_SESSION = p_id_session;
    END;

    -- Ne fait rien si la demande n'est pas sur ce campus ou est déjà annulée
    PROCEDURE ANNULER (p_id_demande IN NUMBER) IS
    BEGIN
        UPDATE DEMANDE SET STATUT = 'ANNULEE' WHERE ID_DEMANDE = p_id_demande AND STATUT = 'CONFIRMEE';
        IF SQL%ROWCOUNT = 1 THEN
            FOR I IN (SELECT ID_SESSION, NB_PLACES FROM INSCRIPTION
                       WHERE ID_DEMANDE = p_id_demande ORDER BY ID_SESSION) LOOP
                UPDATE SESSION_COURS SET PLACES_CONFIRMEES = PLACES_CONFIRMEES - I.NB_PLACES
                 WHERE ID_SESSION = I.ID_SESSION;
            END LOOP;
        END IF;
    END;
END PKG_CAMPUS;
/
SHOW ERRORS
