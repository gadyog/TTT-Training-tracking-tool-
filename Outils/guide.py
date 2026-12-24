#!/usr/bin/env python3
"""Crée Docs/guide.html à partir de « Docs/Guide utilisateur.md ». Les schémas Mermaid simples deviennent des blocs HTML.
Le PDF s'obtient ensuite avec un navigateur : voir README, « Refaire le guide »."""
import html, pathlib, re
R = pathlib.Path(__file__).resolve().parent.parent
src = (R / "Docs/Guide utilisateur.md").read_text().split("\n")

CSS = """@page{size:A4;margin:16mm}*{box-sizing:border-box;-webkit-print-color-adjust:exact;print-color-adjust:exact}
body{font:10.5pt/1.5 -apple-system,Helvetica,Arial;color:#182424;margin:0}
h1{font-size:24pt;color:#0b6163;margin:0 0 12pt}h2{font-size:15pt;color:#0b6163;margin:20pt 0 6pt;break-after:avoid}h3{font-size:12pt;margin:14pt 0 4pt;break-after:avoid}
p{margin:6pt 0}ul,ol{margin:6pt 0;padding-left:18pt}li{margin:2pt 0;break-inside:avoid}
table{border-collapse:collapse;width:100%;margin:8pt 0}td,th{border:1px solid #c9d8d8;padding:5pt 7pt;text-align:left;vertical-align:top}th{background:#e2f3f3}table,tr,figure,.m{break-inside:avoid}thead{break-after:avoid}
figure{margin:10pt 0;text-align:center}img{max-width:100%;max-height:84mm;border:1px solid #c9d8d8;border-radius:6pt}figcaption{font-size:9pt;color:#5a6b6b;margin-top:3pt}
code{font-size:9.5pt;background:#eef4f4;padding:1pt 3pt;border-radius:3pt}
.m{margin:10pt 0}.f{display:flex;align-items:stretch;gap:0}.b{flex:1;border:1px solid #0e7f82;background:#e8f5f5;border-radius:6pt;padding:6pt 5pt;text-align:center;font-size:9pt;line-height:1.35;display:flex;align-items:center;justify-content:center}
.a{align-self:center;color:#4a5b5b;padding:0 3pt;font-size:10pt}.b.fort{background:#0e7f82;color:#fff}.n{flex-direction:column}.t{align-self:center;text-align:center;color:#4a5b5b;font-size:8.5pt;line-height:1.5;padding:0 6pt;white-space:nowrap}"""

def boite(t, c=""): return f'<div class="b {c}"><span>{t}</span></div>'
FL = '<div class="a">→</div>'
def chaine(l): return '<div class="f">' + FL.join(boite(x) for x in l) + "</div>"
def schema(code):
    if "Session\"]" in code:
        return '<div class="f"><div style="flex:1.6;display:flex;flex-direction:column;gap:5pt">' + boite("Chronomètre : <b>Démarrer</b>, Pause, Arrêter") + boite("Saisie : <b>Cmd+T</b>, date passée possible") + "</div>" + FL + FL.join(boite(x) for x in ["Temps de l'exercice", "Temps du chapitre", "Temps de la formation"]) + "</div>"
    if "Import validé" in code:
        return '<div class="f">' + boite("<b>Bibliothèque seulement</b><br>consultable, ne compte pas") + '<div class="t">Activer le suivi →<br>← Retirer du suivi</div>' + boite("<b>Suivi activé</b><br>temps, calendrier, statistiques", "fort") + "</div>"
    # Chaîne simple : les boîtes dans l'ordre d'apparition.
    noeuds = [x.replace("<br/>", "<br>") for x in re.findall(r'\["(.*?)"\]', code)]
    if len(noeuds) == 8: return chaine(noeuds[:4]) + '<div style="height:5pt"></div>' + chaine(noeuds[4:])
    return chaine(noeuds)

def ligne(t):
    t = html.escape(t, quote=False)
    t = re.sub(r"`(.+?)`", r"<code>\1</code>", t)
    return re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", t)
r, i = [], 0
while i < len(src):
    l = src[i]
    if l.startswith("```mermaid"):
        j = src.index("```", i + 1); r.append('<div class="m">' + schema("\n".join(src[i + 1:j])) + "</div>"); i = j
    elif g := re.match(r"(#+) (.*)", l): r.append(f"<h{len(g[1])}>{ligne(g[2])}</h{len(g[1])}>")
    elif g := re.match(r"!\[(.*)\]\((.*)\)", l):
        assert (R / "Docs" / g[2]).exists(), g[2]
        r.append(f'<figure><img src="{g[2]}" alt="{html.escape(g[1])}"><figcaption>{ligne(g[1])}</figcaption></figure>')
    elif l.startswith("|"):
        t = []
        while i < len(src) and src[i].startswith("|"): t.append([ligne(c.strip()) for c in src[i].strip("|").split("|")]); i += 1
        i -= 1
        r.append("<table><thead><tr>" + "".join(f"<th>{c}</th>" for c in t[0]) + "</tr></thead><tbody>" + "".join("<tr>" + "".join(f"<td>{c}</td>" for c in x) + "</tr>" for x in t[2:]) + "</tbody></table>")
    elif re.match(r"(- |\d+\. )", l):
        b, motif = ("ul", r"- ") if l.startswith("- ") else ("ol", r"\d+\. "); t = []
        while i < len(src) and re.match(motif, src[i]): t.append("<li>" + ligne(re.sub("^" + motif, "", src[i])) + "</li>"); i += 1
        i -= 1; r.append(f"<{b}>" + "".join(t) + f"</{b}>")
    elif l.strip(): r.append(f"<p>{ligne(l)}</p>")
    i += 1
(R / "Docs/guide.html").write_text(f'<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8"><title>LearningTrack AI 1.3 : guide utilisateur</title><style>{CSS}</style></head><body>\n' + "\n".join(r) + "\n</body></html>\n")
print("Docs/guide.html")
