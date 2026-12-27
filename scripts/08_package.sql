-- Projet Data Storage Systems · groupe 07 · École de langues
-- L4 · Package PKG_INSCRIPTION : demande groupée multi-sites, tout ou rien (compte club)
-- Prérequis : 07_triggers.sql.
-- Relançable : recrée la séquence et le package.

SET SERVEROUTPUT ON

-- Numéros des nouveaux groupes, après ceux des CSV
DROP SEQUENCE IF EXISTS SEQ_GROUPE;
DECLARE
    v_debut NUMBER;
BEGIN
    SELECT NVL(MAX(TO_NUMBER(SUBSTR(CODE_GROUPE, 2))), 0) + 1 INTO v_debut
      FROM (SELECT CODE_GROUPE FROM DEMANDE
            UNION ALL
            SELECT CODE_GROUPE FROM REJET_INSCRIPTION);
    EXECUTE IMMEDIATE 'CREATE SEQUENCE SEQ_GROUPE START WITH ' || v_debut;
END;
/

CREATE OR REPLACE PACKAGE PKG_INSCRIPTION AS
    E_NB_SESSIONS  CONSTANT PLS_INTEGER := -20002;
    E_ETUDIANT     CONSTANT PLS_INTEGER := -20003;
    E_SESSION      CONSTANT PLS_INTEGER := -20004;
    E_COMPLET      CONSTANT PLS_INTEGER := -20005;

    -- Places demandées par session : l'indice est l'identifiant de la session
    TYPE T_PLACES IS TABLE OF NUMBER INDEX BY PLS_INTEGER;

    FUNCTION  PLACES_RESTANTES (p_id_session IN NUMBER) RETURN NUMBER;
    PROCEDURE INSCRIRE_GROUPE (p_id_etudiant IN NUMBER, p_places IN T_PLACES, p_id_demande OUT NUMBER,
                               p_date IN DATE DEFAULT SYSDATE);
END PKG_INSCRIPTION;
/

CREATE OR REPLACE PACKAGE BODY PKG_INSCRIPTION AS
    FUNCTION PLACES_RESTANTES (p_id_session IN NUMBER) RETURN NUMBER IS
        v_restantes NUMBER;
    BEGIN
        SELECT CAPACITE - PLACES_CONFIRMEES INTO v_restantes
          FROM SESSION_COURS WHERE ID_SESSION = p_id_session;
        RETURN v_restantes;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(E_SESSION, 'Session ' || p_id_session || ' inexistante');
    END;

    -- Ne valide pas la transaction (pas de COMMIT) : c'est l'appelant qui décide.
    PROCEDURE INSCRIRE_GROUPE (p_id_etudiant IN NUMBER, p_places IN T_PLACES, p_id_demande OUT NUMBER,
                               p_date IN DATE DEFAULT SYSDATE) IS
        v_id_session PLS_INTEGER;
        v_nb         NUMBER;
        v_prix       SESSION_COURS.PRIX_UNITAIRE%TYPE;
        v_restantes  NUMBER;
        v_code       DEMANDE.CODE_GROUPE%TYPE;
    BEGIN
        SAVEPOINT avant_inscription;

        IF p_places.COUNT NOT BETWEEN 1 AND 4 THEN
            RAISE_APPLICATION_ERROR(E_NB_SESSIONS, 'Une demande porte sur 1 à 4 sessions, pas ' || p_places.COUNT);
        END IF;
        SELECT COUNT(*) INTO v_nb FROM ETUDIANT WHERE ID_ETUDIANT = p_id_etudiant;
        IF v_nb = 0 THEN
            RAISE_APPLICATION_ERROR(E_ETUDIANT, 'Étudiant ' || p_id_etudiant || ' inexistant');
        END IF;

        IF p_places.COUNT > 1 THEN
            v_code := 'G' || LPAD(SEQ_GROUPE.NEXTVAL, 5, '0');
        END IF;
        INSERT INTO DEMANDE (ID_ETUDIANT, CODE_GROUPE) VALUES (p_id_etudiant, v_code)
        RETURNING ID_DEMANDE INTO p_id_demande;

        -- Sessions parcourues par identifiant croissant : limite le risque d'interblocage
        v_id_session := p_places.FIRST;
        WHILE v_id_session IS NOT NULL LOOP
            -- Verrou sur la session : deux demandes simultanées ne peuvent pas prendre la même place
            BEGIN
                SELECT PRIX_UNITAIRE, CAPACITE - PLACES_CONFIRMEES INTO v_prix, v_restantes
                  FROM SESSION_COURS WHERE ID_SESSION = v_id_session
                   FOR UPDATE;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    RAISE_APPLICATION_ERROR(E_SESSION, 'Session ' || v_id_session || ' inexistante');
            END;
            IF v_restantes < p_places(v_id_session) THEN
                RAISE_APPLICATION_ERROR(E_COMPLET, 'Session ' || v_id_session || ' : '
                                                   || p_places(v_id_session) || ' place(s) demandée(s), '
                                                   || GREATEST(v_restantes, 0) || ' restante(s)');
            END IF;
            INSERT INTO INSCRIPTION (ID_DEMANDE, ID_SESSION, DATE_INSCRIPTION, NB_PLACES, MONTANT)
            VALUES (p_id_demande, v_id_session, p_date, p_places(v_id_session), v_prix * p_places(v_id_session));
            v_id_session := p_places.NEXT(v_id_session);
        END LOOP;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO avant_inscription;
            p_id_demande := NULL;
            RAISE;
    END;
END PKG_INSCRIPTION;
/

-- Test 1 : demande acceptée sur trois sites (44 à Tours, 393 à Angers, 695 à Bordeaux)
DECLARE
    v_places     PKG_INSCRIPTION.T_PLACES;
    v_id_demande NUMBER;
BEGIN
    v_places(695) := 1;
    v_places(44)  := 1;
    v_places(393) := 2;
    PKG_INSCRIPTION.INSCRIRE_GROUPE(1, v_places, v_id_demande, DATE '2026-09-10');
    FOR I IN (SELECT I.ID_SESSION, C.VILLE, I.NB_PLACES, I.MONTANT,
                     PKG_INSCRIPTION.PLACES_RESTANTES(I.ID_SESSION) AS RESTANTES
                FROM INSCRIPTION I
                JOIN SESSION_COURS S ON S.ID_SESSION = I.ID_SESSION
                JOIN CAMPUS C ON C.ID_CAMPUS = S.ID_CAMPUS
               WHERE I.ID_DEMANDE = v_id_demande
               ORDER BY I.ID_SESSION) LOOP
        DBMS_OUTPUT.PUT_LINE('Session ' || I.ID_SESSION || ' (' || I.VILLE || ') : ' || I.NB_PLACES
                             || ' place(s), ' || I.MONTANT || ' euros, reste ' || I.RESTANTES);
    END LOOP;
END;
/
ROLLBACK;

-- Test 2 : la session 2474 est complète, les sessions 44 et 695 ne sont pas réservées non plus
DECLARE
    v_places     PKG_INSCRIPTION.T_PLACES;
    v_id_demande NUMBER;
    v_avant      NUMBER;
    v_apres      NUMBER;
BEGIN
    v_places(44)   := 1;
    v_places(695)  := 1;
    v_places(2474) := 1;
    SELECT COUNT(*) INTO v_avant FROM INSCRIPTION;
    BEGIN
        PKG_INSCRIPTION.INSCRIRE_GROUPE(1, v_places, v_id_demande, DATE '2026-09-10');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Refus : ' || SQLERRM);
    END;
    SELECT COUNT(*) INTO v_apres FROM INSCRIPTION;
    DBMS_OUTPUT.PUT_LINE('Inscriptions ajoutées : ' || (v_apres - v_avant)
                         || ', places restantes sur 44 : ' || PKG_INSCRIPTION.PLACES_RESTANTES(44)
                         || ', sur 695 : ' || PKG_INSCRIPTION.PLACES_RESTANTES(695));
END;
/
ROLLBACK;

-- Test 3 : les autres refus
DECLARE
    PROCEDURE ESSAYER (p_cas IN VARCHAR2, p_id_etudiant IN NUMBER, p_places IN PKG_INSCRIPTION.T_PLACES,
                       p_date IN DATE) IS
        v_id_demande NUMBER;
    BEGIN
        PKG_INSCRIPTION.INSCRIRE_GROUPE(p_id_etudiant, p_places, v_id_demande, p_date);
        DBMS_OUTPUT.PUT_LINE(p_cas || ' : acceptée');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE(p_cas || ' : ' || SQLERRM);
    END;
BEGIN
    ESSAYER('Cinq sessions', 1, PKG_INSCRIPTION.T_PLACES(44 => 1, 308 => 1, 393 => 1, 695 => 1, 716 => 1),
            DATE '2026-09-10');
    ESSAYER('Étudiant inconnu', 999999, PKG_INSCRIPTION.T_PLACES(44 => 1), DATE '2026-09-10');
    ESSAYER('Session inconnue', 1, PKG_INSCRIPTION.T_PLACES(44 => 1, 999999 => 1), DATE '2026-09-10');
    ESSAYER('Session commencée', 1, PKG_INSCRIPTION.T_PLACES(44 => 1, 695 => 1), DATE '2026-09-29');
    ESSAYER('Zéro place', 1, PKG_INSCRIPTION.T_PLACES(44 => 1, 695 => 0), DATE '2026-09-10');
END;
/
ROLLBACK;

-- Contrôle : le compteur est resté juste (0 attendu)
SELECT COUNT(*) AS NB_ECARTS FROM V_ECART_PLACES;
