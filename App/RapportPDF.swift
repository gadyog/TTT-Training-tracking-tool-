import AppKit
import CoreText
import Coeur

/// Rapport imprimable (A4) : chiffres, arborescence et sessions de chaque formation.
enum RapportPDF {
    static func creer(_ b: Bibliotheque, formation: UUID?) -> Data {
        let page = Mise()
        func ecrire(_ s: String, _ taille: CGFloat = 10, gras: Bool = false, gris: Bool = false, avant: CGFloat = 0) { page.paragraphe(s, taille, gras: gras, gris: gris, avant: avant) }
        /// Un titre garde son propre sens de lecture, même au milieu d'une ligne en arabe.
        func isole(_ s: String) -> String { Langue.courante.droiteAGauche && !s.isEmpty ? "\u{2068}" + s + "\u{2069}" : s }
        func court(_ s: String, _ n: Int) -> String { s.count > n ? String(s.prefix(n - 1)) + "…" : s }
        ecrire(L("rapport.suivi_formation", "Suivi de formation"), 20, gras: true); ecrire(L("rapport.learningtrack_ai_0", "LearningTrack AI, le {0}", isole(Date().court)), 10, gris: true)
        for f in b.formations where formation == nil || f.id == formation {
            let s = b.synthese(f.id)
            ecrire(isole(f.titre), 15, gras: true, avant: 18)
            ecrire([f.statut.libelle, isole(f.domaine), isole(f.niveau), b.tags(de: f.id).map { "#" + $0.nom }.joined(separator: " ")].filter { !$0.isEmpty }.joined(separator: ", "), gris: true)
            if !f.objectif.isEmpty { ecrire(L("rapport.objectif", "Objectif : ") + isole(f.objectif.replacingOccurrences(of: "\n", with: " ; "))) }
            ecrire(L("rapport.progression_0_temps_passe_1", "Progression {0}. Temps passé {1} en {2} sessions. Estimé {3}, reste {4}.", pourcent(s.progression), Duree.texte(s.temps), s.nbSessions, s.estimee > 0 ? Duree.texte(s.estimee) : L("rapport.non_defini", "non défini"), Duree.texte(s.restante)))
            ecrire(L("rapport.prevu_0_reel_1", "Prévu : {0}. Réel : {1}.", periode(f.debutPrevu, f.finPrevue), periode(f.debutReel ?? s.premiere, f.finReelle)))
            page.rangee(L("rapport.element_tstatut_tpasse_estime_tprogres", "Élément\tStatut\tPassé / estimé\tProgrès"), 9, gras: true, avant: 8)
            for e in b.descendants(f.id) {
                let x = b.synthese(e.id), k = b.chemin(e.id).count - 1
                page.rangee("\(isole(court(e.libelleComplet, max(24, 54 - k * 4))))\t\(e.statut.libelle)\t\(Duree.texte(x.temps))\(x.estimee > 0 ? " / " + Duree.texte(x.estimee) : "")\t\(pourcent(x.progression))", 9, gras: e.type.rang <= 2, retrait: CGFloat(min(k, 6)) * 12)
            }
            let l = b.sessionsTotales(f.id).filter { !$0.planifiee }
            if !l.isEmpty { ecrire(L("commun.sessions", "Sessions"), 11, gras: true, avant: 10) }
            for x in l { ecrire("\(x.debut.quand), \(Duree.texte(x.duree)) : \(isole(b.nom(formation: x.formationId, element: x.elementId)))" + (x.note.isEmpty ? "" : ". \(isole(x.note.replacingOccurrences(of: "\n", with: " ")))"), 9) }
        }
        return page.terminer()
    }
}

/// Mise en page ligne par ligne. En arabe, tout est placé depuis la droite : paragraphes, retraits et colonnes.
private final class Mise {
    private let donnees = NSMutableData(), g: CGContext?, droite = Langue.courante.droiteAGauche
    private let marge: CGFloat = 50, largeur: CGFloat = 495, haut: CGFloat = 792
    private var y: CGFloat = 0, n = 0

    init() {
        var cadre = CGRect(x: 0, y: 0, width: 595, height: 842)
        g = CGDataConsumer(data: donnees).flatMap { CGContext(consumer: $0, mediaBox: &cadre, nil) }
        nouvellePage()
    }

    private func nouvellePage() {
        if n > 0 { g?.endPDFPage() }
        n += 1; y = haut; g?.beginPDFPage(nil)
        dessiner(ligne(L("rapport.page_0", "Page {0}", n), 8, false, true), debut: 0, base: 28)
    }

    /// Couleurs fixes : le papier reste blanc, même en mode sombre. La marque invisible U+200F garde l'ordre de lecture arabe d'une ligne qui commence par une date.
    private func texte(_ s: String, _ taille: CGFloat, _ gras: Bool, _ gris: Bool) -> NSAttributedString {
        NSAttributedString(string: (droite ? "\u{200F}" : "") + s, attributes: [.font: NSFont.systemFont(ofSize: taille, weight: gras ? .semibold : .regular), .foregroundColor: gris ? NSColor(white: 0.4, alpha: 1) : NSColor.black])
    }
    private func ligne(_ s: String, _ taille: CGFloat, _ gras: Bool, _ gris: Bool) -> CTLine { CTLineCreateWithAttributedString(texte(s, taille, gras, gris)) }
    private func mesure(_ l: CTLine) -> CGFloat { CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(l)) }

    /// `debut` : distance depuis le bord où commence la lecture.
    private func dessiner(_ l: CTLine, debut: CGFloat, base: CGFloat) {
        guard let g else { return }
        g.textPosition = CGPoint(x: droite ? marge + largeur - debut - mesure(l) : marge + debut, y: base)
        CTLineDraw(l, g)
    }
    private func avancer(_ taille: CGFloat, avant: CGFloat = 0) {
        let h = taille * 1.2
        if y < haut { y -= avant }
        if y - h < marge { nouvellePage() }
        y -= h
    }

    func paragraphe(_ s: String, _ taille: CGFloat, gras: Bool, gris: Bool, avant: CGFloat) {
        let a = texte(s, taille, gras, gris), t = CTTypesetterCreateWithAttributedString(a); var debut = 0
        while debut < a.length {
            let nb = max(1, CTTypesetterSuggestLineBreak(t, debut, Double(largeur)))
            // Chaque ligne est recomposée seule, pour que sa première marque de sens s'applique aussi aux lignes suivantes.
            let m = NSMutableAttributedString(attributedString: a.attributedSubstring(from: NSRange(location: debut, length: nb)))
            if droite, debut > 0 { m.insert(texte("", taille, gras, gris), at: 0) }
            avancer(taille, avant: debut == 0 ? avant : 0)
            dessiner(CTLineCreateWithAttributedString(m), debut: 0, base: y + taille * 0.25); debut += nb
        }
        y -= 3
    }

    /// Quatre colonnes séparées par des tabulations : les deux premières calées au début, les deux autres à la fin.
    func rangee(_ s: String, _ taille: CGFloat, gras: Bool, avant: CGFloat = 0, retrait: CGFloat = 0) {
        avancer(taille, avant: avant)
        for (i, c) in s.components(separatedBy: "\t").prefix(4).enumerated() {
            let place: CGFloat = [280 - retrait, 80, 75, 50][i]; var l = ligne(c, taille, gras, false)
            if mesure(l) > place, let coupee = CTLineCreateTruncatedLine(l, Double(place), .end, ligne("…", taille, gras, false)) { l = coupee }
            dessiner(l, debut: [retrait, 285, 440 - mesure(l), 495 - mesure(l)][i], base: y + taille * 0.25)
        }
        y -= 3
    }

    func terminer() -> Data {
        guard let g else { return Data() }
        g.endPDFPage(); g.closePDF()
        return donnees as Data
    }
}
