-- Projet Data Storage Systems · groupe 07 · École de langues
-- L2 · Accès aux CSV pour le compte club
-- À exécuter en SYSTEM sur FREEPDB1, après avoir copié le dossier donnees dans le conteneur
-- (voir README).

CREATE OR REPLACE DIRECTORY DONNEES_G07 AS '/opt/oracle/donnees_g07';
GRANT READ ON DIRECTORY DONNEES_G07 TO club;
