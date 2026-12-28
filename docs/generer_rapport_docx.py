"""Génère docs/Rapport_groupe07.docx à partir de rapport.md, des journaux de bord,
de declaration_IA.md et des captures. Usage : python -I docs/generer_rapport_docx.py"""
import os
import re

from docx import Document
from docx.enum.section import WD_ORIENT  # noqa: F401
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_BREAK
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor

ICI = os.path.dirname(os.path.abspath(__file__))


def etiquette(doc, texte):
    """Titre d'une capture, gardé sur la même page que l'image qui suit."""
    p = doc.add_paragraph()
    p.add_run(texte).bold = True
    p.paragraph_format.keep_with_next = True


def image(doc, chemin, largeur=16.5, hauteur_max=10.5):
    """Insère une image en limitant sa hauteur, pour éviter les fins de page vides."""
    from PIL import Image
    w, h = Image.open(chemin).size
    largeur = min(largeur, hauteur_max * w / h)
    doc.add_picture(chemin, width=Cm(largeur))


def ombrer(cellule, couleur):
    tcpr = cellule._tc.get_or_add_tcPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), couleur)
    tcpr.append(shd)


def texte_riche(par, texte, taille=None):
    for morceau in re.split(r"(\*\*[^*]+\*\*|`[^`]+`|\[[^\]]+\]\([^)]+\))", texte):
        if not morceau:
            continue
        if morceau.startswith("**"):
            r = par.add_run(morceau[2:-2])
            r.bold = True
        elif morceau.startswith("`"):
            r = par.add_run(morceau[1:-1])
            r.font.name = "Consolas"
            r.font.size = Pt(8.5)
        elif morceau.startswith("["):
            r = par.add_run(re.match(r"\[([^\]]+)\]", morceau).group(1))
        else:
            r = par.add_run(morceau)
        if taille and not morceau.startswith("`"):
            r.font.size = taille


def ajouter_md(doc, md, mcd=None):
    lignes = md.splitlines()
    i = 0
    while i < len(lignes):
        l = lignes[i]
        if l.startswith("```"):
            j = i + 1
            while not lignes[j].startswith("```"):
                j += 1
            if "mermaid" in l and mcd:
                doc.add_picture(mcd, width=Cm(16.5))
            i = j + 1
            continue
        if l.startswith("|"):
            bloc = []
            while i < len(lignes) and lignes[i].startswith("|"):
                bloc.append([c.strip() for c in lignes[i].strip().strip("|").split("|")])
                i += 1
            bloc = [r for r in bloc if not all(re.fullmatch(r":?-+:?", c) for c in r)]
            t = doc.add_table(rows=len(bloc), cols=len(bloc[0]))
            t.style = "Table Grid"
            t.alignment = WD_TABLE_ALIGNMENT.CENTER
            for ri, row in enumerate(bloc):
                for ci, val in enumerate(row[: len(bloc[0])]):
                    cel = t.cell(ri, ci)
                    cel.text = ""
                    texte_riche(cel.paragraphs[0], val, Pt(8))
                    if ri == 0:
                        ombrer(cel, "D9E2F3")
                        for r in cel.paragraphs[0].runs:
                            r.bold = True
            doc.add_paragraph()
            continue
        m = re.match(r"^!\[[^\]]*\]\(([^)]+)\)", l)
        if m:
            image(doc, os.path.join(ICI, m.group(1)), 15, 9)
            i += 1
            continue
        if l.startswith("#"):
            niveau = len(l) - len(l.lstrip("#"))
            doc.add_heading(l.lstrip("#").strip(), level=min(niveau, 3))
        elif l.strip() == "---":
            pass
        elif re.match(r"^\s*[-*] ", l):
            p = doc.add_paragraph(style="List Bullet" if not l.startswith("  ") else "List Bullet 2")
            texte_riche(p, re.sub(r"^\s*[-*] ", "", l))
        elif re.match(r"^\d+\. ", l):
            p = doc.add_paragraph(style="List Number")
            texte_riche(p, re.sub(r"^\d+\. ", "", l))
        elif l.startswith(">"):
            p = doc.add_paragraph()
            p.paragraph_format.left_indent = Cm(0.8)
            texte_riche(p, l.lstrip("> "))
            for r in p.runs:
                r.italic = True
        elif l.strip():
            texte_riche(doc.add_paragraph(), l)
        i += 1


def main():
    doc = Document()
    sec = doc.sections[0]
    sec.top_margin = sec.bottom_margin = Cm(1.8)
    sec.left_margin = sec.right_margin = Cm(1.8)
    st = doc.styles["Normal"]
    st.font.name = "Calibri"
    st.font.size = Pt(10)
    st.paragraph_format.space_after = Pt(3)
    for n, t in (("Heading 1", 15), ("Heading 2", 12.5), ("Heading 3", 11)):
        doc.styles[n].font.size = Pt(t)
        doc.styles[n].font.color.rgb = RGBColor(0x1F, 0x3A, 0x68)

    rapport = open(os.path.join(ICI, "rapport.md"), encoding="utf-8").read()
    corps, _, _ = rapport.partition("## Annexes")
    ajouter_md(doc, corps)

    doc.add_paragraph().add_run().add_break(WD_BREAK.PAGE)
    doc.add_heading("Annexes", level=1)
    doc.add_heading("A. Valeurs de contrôle : requêtes et résultats", level=2)
    doc.add_paragraph("Chaque capture montre la requête de scripts/03_controles.sql, son résultat et "
                      "le nom de la connexion BDD-club (SQL Developer, conteneur oracle-bdd du kit).")
    for c in range(1, 10):
        etiquette(doc, f"C{c}")
        image(doc, os.path.join(ICI, "captures", f"C{c}.png"))
    doc.add_heading("B. Captures des requêtes des livrables", level=2)
    doc.add_paragraph("Requêtes et résultats exécutés sur notre base. Les sorties complètes sont dans le "
                      "dossier sorties/ du dépôt https://github.com/Elixyrrr/SQL-EcoleDesLangues.")
    doc.add_heading("L2 · Requêtes métier R1 à R10 (scripts/04_requetes.sql, connexion BDD-club)", level=3)
    for r in range(1, 11):
        etiquette(doc, f"R{r}")
        image(doc, os.path.join(ICI, "captures", f"R{r}.png"))
    for titre, images in (
        ("L6 · Fragmentation et vues globales (scripts 14 et 15)", ["L6-1", "L6-1bis", "L6-2", "L6-3", "L6-4a", "L6-4b"]),
        ("L6 · Demande groupée et COMMIT coupé (scripts 15 et 17)", ["L6-5", "L6-8"]),
        ("L6 · Panne de Tours et reprise (script 17)", ["L6-6a", "L6-6b1", "L6-6b2", "L6-7a", "L6-7b"]),
        ("L6 · MongoDB : clés de sharding et panne d'un shard (scripts 19 et 20)", ["L6-9", "L6-10"]),
        ("Bonus · Objet-relationnel (scripts/21_objet_relationnel.sql)", ["BONUS_1", "BONUS_2"]),
        ("L7 · Redis : réservation tout ou rien et débit (nosql/L7_redis.sh)", ["L7_REDIS"]),
        ("L7 · Neo4j : recommandations et effacement (nosql/L7_neo4j.sh)", ["L7_NEO4J_1", "L7_NEO4J_2"]),
    ):
        doc.add_heading(titre, level=3)
        for im in images:
            image(doc, os.path.join(ICI, "captures", im + ".png"))
    lettre = "C"
    for f in sorted(x for x in os.listdir(ICI) if x.startswith("journal_de_bord")):
        doc.add_paragraph().add_run().add_break(WD_BREAK.PAGE)
        qui = f[len("journal_de_bord_"):-3].capitalize()
        texte = open(os.path.join(ICI, f), encoding="utf-8").read().split("\n", 1)[1]
        ajouter_md(doc, f"## {lettre}. Journal de bord ({qui})\n" + texte.replace("\n## ", "\n### "))
        lettre = chr(ord(lettre) + 1)
    doc.add_paragraph().add_run().add_break(WD_BREAK.PAGE)
    texte = open(os.path.join(ICI, "declaration_IA.md"), encoding="utf-8").read().split("\n", 1)[1]
    ajouter_md(doc, f"## {lettre}. Déclaration d'usage de l'IA\n" + texte.replace("\n## ", "\n### "))

    sortie = os.path.join(ICI, "Rapport_groupe07.docx")
    doc.save(sortie)
    print("écrit :", sortie)


main()
