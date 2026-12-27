-- Projet Data Storage Systems · groupe 07 · École de langues
-- L6 · Exporte les inscriptions en JSON pour MongoDB. À lancer en SITE_SIEGE, après 15.
-- L'étudiant n'y est que par son identifiant, sans nom ni coordonnées (RGPD).

SET TERMOUT OFF ECHO OFF FEEDBACK OFF HEADING OFF PAGESIZE 0 LINESIZE 400 TRIMSPOOL ON ARRAYSIZE 5000 TAB OFF
SPOOL /tmp/inscriptions_g07.json
SELECT JSON_OBJECT('_id' VALUE I.ID_INSCRIPTION, 'id_campus' VALUE I.ID_CAMPUS, 'id_session' VALUE I.ID_SESSION,
                   'langue' VALUE L.NOM, 'id_demande' VALUE I.ID_DEMANDE, 'id_etudiant' VALUE D.ID_ETUDIANT,
                   'date_inscription' VALUE JSON_OBJECT('$date' VALUE
                       TO_CHAR(I.DATE_INSCRIPTION, 'YYYY-MM-DD"T"HH24:MI:SS"Z"')),
                   'nb_places' VALUE I.NB_PLACES, 'montant' VALUE I.MONTANT, 'statut' VALUE D.STATUT)
  FROM V_INSCRIPTION I
  JOIN V_DEMANDE D ON D.ID_DEMANDE = I.ID_DEMANDE
  JOIN V_SESSION S ON S.ID_SESSION = I.ID_SESSION
  JOIN LANGUE L ON L.ID_LANGUE = S.ID_LANGUE;
SPOOL OFF
SET TERMOUT ON FEEDBACK ON HEADING ON PAGESIZE 100
SELECT COUNT(*) AS INSCRIPTIONS_EXPORTEES FROM V_INSCRIPTION;
