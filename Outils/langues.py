#!/usr/bin/env python3
"""Fichiers de langue de LearningTrack AI.

    python3 Outils/langues.py            régénère fr.txt depuis les L("variable", "Texte") du code,
                                         puis contrôle les autres langues (code de sortie 1 si incomplet)
    python3 Outils/langues.py manque es  affiche les lignes à traduire pour une langue
"""
import pathlib
import re
import sys

RACINE = pathlib.Path(__file__).resolve().parent.parent
LANGUES = RACINE / "Ressources" / "Langues"
APPEL = re.compile(r'\bL\(\s*"([\w.]+)",\s*"((?:[^"\\]|\\.)*)"')
ENTETE = """# LearningTrack AI, fichier de langue.
# Une ligne par texte : la variable, le signe =, puis la traduction.
# Gardez {0}, {1}… (un nom ou un nombre y sera placé) et \\n (retour à la ligne).
# Après une modification : Paramètres > Général > Appliquer mes modifications.
"""


def decoder(s):
    return re.sub(r"\\(.)", lambda m: {"n": "\n", "t": "\t"}.get(m[1], m[1]), s)


def ligne(cle, texte):
    t = texte.replace("\\", "\\\\").replace("\n", "\\n").replace("\t", "\\t")
    if t.startswith((" ", '"')) or t.endswith(" "):
        t = f'"{t}"'
    return f"{cle} = {t}"


def lire(chemin):
    r = {}
    for l in chemin.read_text(encoding="utf-8").splitlines():
        if l.strip() and not l.lstrip().startswith("#"):
            cle, _, texte = l.partition("=")
            texte = texte.strip()
            if len(texte) >= 2 and texte[0] == texte[-1] == '"':
                texte = texte[1:-1]
            r[cle.strip()] = decoder(texte)
    return r


def du_code():
    r = {}
    for f in sorted([*RACINE.glob("App/*.swift"), *RACINE.glob("Sources/Coeur/*.swift")]):
        for cle, brut in APPEL.findall(f.read_text(encoding="utf-8")):
            if r.setdefault(cle, decoder(brut)) != decoder(brut):
                sys.exit(f"{f.name} : la variable {cle} a deux textes différents")
    return r


def ecrire(code, meta, textes, ordre):
    sections = {}
    for cle in ordre:
        if cle in textes:
            sections.setdefault(cle.split(".")[0], []).append(cle)
    s = ENTETE + "\n" + "\n".join(ligne(f"langue.{k}", v) for k, v in meta.items()) + "\n"
    for nom in sorted(sections):
        s += f"\n## {nom}\n" + "\n".join(ligne(c, textes[c]) for c in sorted(sections[nom])) + "\n"
    (LANGUES / f"{code}.txt").write_text(s, encoding="utf-8")


def reperes(s):
    return sorted(set(re.findall(r"\{\d+\}", s)))


def main():
    code = du_code()
    ecrire("fr", {"nom": "Français", "region": "fr_FR", "sens": "gauche-droite"}, code, code)
    if len(sys.argv) == 3 and sys.argv[1] == "manque":
        chemin = LANGUES / f"{sys.argv[2]}.txt"
        deja = lire(chemin) if chemin.exists() else {}
        print("\n".join(ligne(c, t) for c, t in sorted(code.items()) if c not in deja))
        return
    defauts = 0
    for f in sorted(LANGUES.glob("*.txt")):
        t = lire(f)
        fautes = [f"manque {c}" for c in code if c not in t] + [f"inutile {c}" for c in t if c not in code and not c.startswith("langue.")]
        fautes += [f"repères {c}" for c in code if c in t and reperes(t[c]) != reperes(code[c])]
        fautes += [f"espaces {c}" for c in code if c in t and (code[c][:1] == " ") != (t[c][:1] == " ") or c in t and (code[c][-1:] == " ") != (t[c][-1:] == " ")]
        print(f"{f.name} : {len(t)} lignes, {len(fautes)} défaut(s)")
        for x in fautes[:40]:
            print("   ", x)
        defauts += len(fautes)
    sys.exit(1 if defauts else 0)


if __name__ == "__main__":
    main()
