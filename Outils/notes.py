#!/usr/bin/env python3
"""Écrit les notes d'une version, en anglais puis en français, à partir de CHANGELOG.md. Usage : notes.py 1.3.0"""
import pathlib, re, sys
v = sys.argv[1]
texte = (pathlib.Path(__file__).resolve().parent.parent / "CHANGELOG.md").read_text()
def partie(langue):
    bloc = re.search(rf"^## {langue}\n(.*?)(?=^## |\Z)", texte, re.S | re.M)
    g = bloc and re.search(rf"^### {re.escape(v)} \(.*?\)\n(.*?)(?=^### |\Z)", bloc[1], re.S | re.M)
    if not g: sys.exit(f"CHANGELOG.md : version {v} absente de la partie {langue}")
    return g[1].strip()
print(f"""## English

{partie("English")}

**Install** (macOS 14 or later, Apple Silicon Mac): download `LearningTrack-AI-{v}.dmg`, open it and drag the app onto **Applications**. The app is not notarised by Apple. If macOS blocks it: **System Settings > Privacy & Security > Open Anyway**.

## Français

{partie("Français")}

**Installer** (macOS 14 ou plus récent, Mac Apple Silicon) : téléchargez `LearningTrack-AI-{v}.dmg`, ouvrez-le et glissez l'application sur **Applications**. L'application n'est pas notariée par Apple. Si macOS la bloque : **Réglages Système > Confidentialité et sécurité > Ouvrir quand même**.""")
