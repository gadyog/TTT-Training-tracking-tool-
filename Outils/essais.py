#!/usr/bin/env python3
"""Crée les PDF d'essai utilisés par `LearningTrackAI --verifier` (demande reportlab et pypdf)."""
import sys, pathlib
from reportlab.pdfgen import canvas
from reportlab.lib.pagesizes import A4
from pypdf import PdfReader, PdfWriter

d = pathlib.Path(sys.argv[1]); d.mkdir(parents=True, exist_ok=True)
CORPS = "Ce paragraphe explique la notion avec un exemple concret et quelques conseils pratiques."

def pdf(nom, pages):
    c = canvas.Canvas(str(d / nom), pagesize=A4)
    for page in pages:
        y = 780
        for l in page:
            gros = l.startswith("!")
            c.setFont("Helvetica-Bold" if gros else "Helvetica", 18 if gros else 11)
            c.drawString(60, y, l.lstrip("!")); y -= 30 if gros else 18
        c.showPage()
    c.save()

pdf("python.pdf", [
    ["!Formation Python", "Objectifs : écrire un premier programme", "!CHAPITRE 1 - PYTHON", CORPS, "1.1 Variables", CORPS, "Une variable est une étiquette posée sur une valeur."],
    ["1.2 Boucles", CORPS, "Exercice 1 : Compter les mots (30 min)", CORPS],
    ["!CHAPITRE 2 - FICHIERS", CORPS, "2.1 Lire un fichier", CORPS, "TP 1 : Analyser un journal", CORPS]])
pdf("poo.pdf", [
    ["!Module II : Programmation orientée objet", CORPS, "1. Classes et objets", CORPS, "2. Héritage", CORPS],
    ["Travaux pratiques : Modéliser une banque", CORPS, "Évaluation : Quiz sur les classes", CORPS]])
pdf("ml.pdf", [
    ["!Partie 3 - Machine Learning", CORPS, "3.1 Régression linéaire", CORPS, "3.2 Classification", CORPS],
    ["Projet : Prédire le prix d'un logement", CORPS]])
pdf("python-suite.pdf", [
    ["!CHAPITRE 1 - PYTHON", CORPS, "1.2 Boucles", CORPS, "1.3 Fonctions", CORPS],
    ["!CHAPITRE 3 - TESTS", CORPS, "3.1 Écrire un test", CORPS, "Exercice 2 : Tester une fonction", CORPS]])
pdf("gros.pdf", [[f"!Chapitre {p // 4 + 1} : Sujet numéro {p // 4 + 1}" if p % 4 == 0 else f"{p // 4 + 1}.{p % 4} Notion {p}"] + [CORPS] * 30 for p in range(400)])

w = PdfWriter(clone_from=PdfReader(str(d / "ml.pdf"))); w.encrypt("secret"); w.write(str(d / "protege.pdf"))
b = (d / "poo.pdf").read_bytes(); (d / "abime.pdf").write_bytes(b[:60] + b"\0" * 400)
(d / "faux.pdf").write_text("ceci n'est pas un PDF")
