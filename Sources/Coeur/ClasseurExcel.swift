import Foundation

public enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { i in (0..<8).reduce(UInt32(i)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 } }
    public static func calculer(_ d: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        d.withUnsafeBytes { p in table.withUnsafeBufferPointer { t in for o in p { c = t[Int((c ^ UInt32(o)) & 0xFF)] ^ (c >> 8) } } }
        return c ^ 0xFFFF_FFFF
    }
}

/// Écriture d'un vrai fichier .xlsx, sans dépendance (archive ZIP non compressée).
public enum ClasseurExcel {
    public enum Cellule { case texte(String), nombre(Double), date(Date), heure(Date), pourcent(Double), vide }
    public struct Feuille {
        public var nom: String, entetes: [String], lignes: [[Cellule]], largeurs: [Double]
        public init(nom: String, entetes: [String], lignes: [[Cellule]], largeurs: [Double]) { self.nom = nom; self.entetes = entetes; self.lignes = lignes; self.largeurs = largeurs }
    }

    public static func ecrire(_ feuilles: [Feuille]) -> Data {
        let ns = "http://schemas.openxmlformats.org/", tete = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        var f: [(String, String)] = []
        f.append(("[Content_Types].xml", tete + "<Types xmlns=\"\(ns)package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/><Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/>" + feuilles.indices.map { "<Override PartName=\"/xl/worksheets/sheet\($0 + 1).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>" }.joined() + "</Types>"))
        f.append(("_rels/.rels", tete + "<Relationships xmlns=\"\(ns)package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"\(ns)officeDocument/2006/relationships/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>"))
        f.append(("xl/workbook.xml", tete + "<workbook xmlns=\"\(ns)spreadsheetml/2006/main\" xmlns:r=\"\(ns)officeDocument/2006/relationships\"><sheets>" + feuilles.enumerated().map { "<sheet name=\"\(xml($1.nom))\" sheetId=\"\($0 + 1)\" r:id=\"rId\($0 + 1)\"/>" }.joined() + "</sheets></workbook>"))
        f.append(("xl/_rels/workbook.xml.rels", tete + "<Relationships xmlns=\"\(ns)package/2006/relationships\">" + feuilles.indices.map { "<Relationship Id=\"rId\($0 + 1)\" Type=\"\(ns)officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\($0 + 1).xml\"/>" }.joined() + "<Relationship Id=\"rId\(feuilles.count + 1)\" Type=\"\(ns)officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/></Relationships>"))
        // Styles : 0 texte, 1 en-tête, 2 date, 3 heure, 4 nombre, 5 pourcentage
        f.append(("xl/styles.xml", tete + "<styleSheet xmlns=\"\(ns)spreadsheetml/2006/main\"><numFmts count=\"2\"><numFmt numFmtId=\"164\" formatCode=\"dd/mm/yyyy\"/><numFmt numFmtId=\"165\" formatCode=\"hh:mm\"/></numFmts><fonts count=\"2\"><font><sz val=\"11\"/><name val=\"Calibri\"/></font><font><b/><color rgb=\"FFFFFFFF\"/><sz val=\"11\"/><name val=\"Calibri\"/></font></fonts><fills count=\"3\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill><fill><patternFill patternType=\"solid\"><fgColor rgb=\"FF0F8B8D\"/></patternFill></fill></fills><borders count=\"1\"><border/></borders><cellStyleXfs count=\"1\"><xf/></cellStyleXfs><cellXfs count=\"6\"><xf/><xf fontId=\"1\" fillId=\"2\" applyFont=\"1\" applyFill=\"1\"/><xf numFmtId=\"164\" applyNumberFormat=\"1\"/><xf numFmtId=\"165\" applyNumberFormat=\"1\"/><xf numFmtId=\"2\" applyNumberFormat=\"1\"/><xf numFmtId=\"9\" applyNumberFormat=\"1\"/></cellXfs></styleSheet>"))
        for (i, x) in feuilles.enumerated() {
            var s = tete + "<worksheet xmlns=\"\(ns)spreadsheetml/2006/main\"><sheetViews><sheetView\(Langue.courante.droiteAGauche ? " rightToLeft=\"1\"" : "") workbookViewId=\"0\"><pane ySplit=\"1\" topLeftCell=\"A2\" activePane=\"bottomLeft\" state=\"frozen\"/></sheetView></sheetViews><cols>"
            for (c, l) in x.largeurs.enumerated() { s += "<col min=\"\(c + 1)\" max=\"\(c + 1)\" width=\"\(l)\" customWidth=\"1\"/>" }
            s += "</cols><sheetData>"
            for (r, ligne) in ([x.entetes.map { Cellule.texte($0) }] + x.lignes).enumerated() {
                s += "<row r=\"\(r + 1)\">"
                for (c, v) in ligne.enumerated() {
                    let ref = "r=\"\(colonne(c))\(r + 1)\""
                    switch v {
                    case .texte(let t): if !t.isEmpty { s += "<c \(ref) t=\"inlineStr\"\(r == 0 ? " s=\"1\"" : "")><is><t xml:space=\"preserve\">\(xml(String(t.prefix(32000))))</t></is></c>" }
                    case .nombre(let d): s += "<c \(ref) s=\"4\"><v>\(d)</v></c>"
                    case .pourcent(let d): s += "<c \(ref) s=\"5\"><v>\(d)</v></c>"
                    case .date(let d): s += "<c \(ref) s=\"2\"><v>\(serie(d).rounded(.down))</v></c>"
                    case .heure(let d): let n = serie(d); s += "<c \(ref) s=\"3\"><v>\(n - n.rounded(.down))</v></c>"
                    case .vide: break
                    }
                }
                s += "</row>"
            }
            let fin = "\(colonne(max(0, x.entetes.count - 1)))\(x.lignes.count + 1)"
            f.append(("xl/worksheets/sheet\(i + 1).xml", s + "</sheetData><autoFilter ref=\"A1:\(fin)\"/></worksheet>"))
        }
        return zip(f.map { ($0.0, Data($0.1.utf8)) })
    }
    private static func colonne(_ i: Int) -> String { (i >= 26 ? colonne(i / 26 - 1) : "") + String(UnicodeScalar(UInt8(65 + i % 26))) }
    /// Numéro de jour d'Excel, en heure locale.
    private static func serie(_ d: Date) -> Double { (d.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT(for: d))) / 86400 + 25569 }
    private static func xml(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.filter { $0.value >= 32 || $0 == "\n" || $0 == "\t" }))
            .replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
    static func zip(_ fichiers: [(String, Data)]) -> Data {
        func o(_ v: Int, _ n: Int) -> [UInt8] { (0..<n).map { UInt8(v >> (8 * $0) & 255) } }
        var corps = Data(), index = Data()
        for (nom, d) in fichiers {
            let n = Array(nom.utf8), commun = o(20, 2) + o(0x0800, 2) + o(0, 2) + o(0, 2) + o(0x21, 2) + o(Int(CRC32.calculer(d)), 4) + o(d.count, 4) + o(d.count, 4) + o(n.count, 2) + o(0, 2)
            index += o(0x0201_4b50, 4) + o(20, 2) + commun + o(0, 2) + o(0, 2) + o(0, 2) + o(0, 4) + o(corps.count, 4) + n
            corps += o(0x0403_4b50, 4) + commun + n; corps += d
        }
        return corps + index + Data(o(0x0605_4b50, 4) + o(0, 4) + o(fichiers.count, 2) + o(fichiers.count, 2) + o(index.count, 4) + o(corps.count, 4) + o(0, 2))
    }
}

public extension Bibliotheque {
    /// Classeur complet : formations, éléments, sessions et tags. Les durées sont en heures.
    func classeurExcel(formation: UUID? = nil) -> Data {
        func d(_ x: Date?) -> ClasseurExcel.Cellule { x.map { .date($0) } ?? .vide }
        func h(_ t: TimeInterval) -> ClasseurExcel.Cellule { .nombre((t / 3600 * 100).rounded() / 100) }
        func noms(_ id: UUID) -> ClasseurExcel.Cellule { .texte(tags(de: id).map { "#" + $0.nom }.joined(separator: " ")) }
        let l = formations.filter { formation == nil || $0.id == formation }, ids = Set(l.map(\.id))
        let s = realisees.filter { ids.contains($0.formationId) }
        return ClasseurExcel.ecrire([
            .init(nom: L("commun.formations", "Formations"), entetes: [L("commun.formation", "Formation"), L("commun.domaine", "Domaine"), L("commun.niveau", "Niveau"), L("commun.statut", "Statut"), L("commun.progression", "Progression"), L("excel.temps_passe_h", "Temps passé (h)"), L("excel.duree_estimee_h", "Durée estimée (h)"), L("excel.reste_h", "Reste (h)"), L("commun.sessions", "Sessions"), L("commun.debut_prevu", "Début prévu"), L("commun.fin_prevue", "Fin prévue"), L("commun.debut_reel", "Début réel"), L("commun.fin_reelle", "Fin réelle"), L("commun.derniere_activite", "Dernière activité"), L("commun.tags", "Tags")], lignes: l.map { f in
                let x = synthese(f.id)
                return [.texte(f.titre), .texte(f.domaine), .texte(f.niveau), .texte(f.statut.libelle), .pourcent(x.progression), h(x.temps), h(x.estimee), h(x.restante), .nombre(Double(x.nbSessions)), d(f.debutPrevu), d(f.finPrevue), d(f.debutReel ?? x.premiere), d(f.finReelle), d(x.derniere), noms(f.id)]
            }, largeurs: [40, 24, 16, 16, 12, 16, 17, 11, 10, 13, 13, 13, 13, 17, 30]),
            .init(nom: L("excel.elements", "Éléments"), entetes: [L("commun.formation", "Formation"), L("excel.chemin", "Chemin"), L("commun.titre", "Titre"), L("commun.type", "Type"), L("commun.statut", "Statut"), L("commun.progression", "Progression"), L("excel.temps_total_h", "Temps total (h)"), L("excel.temps_direct_h", "Temps direct (h)"), L("excel.duree_estimee_h", "Durée estimée (h)"), L("commun.sessions", "Sessions"), L("commun.debut_prevu", "Début prévu"), L("commun.fin_prevue", "Fin prévue"), L("commun.debut_reel", "Début réel"), L("commun.fin_reelle", "Fin réelle"), L("commun.derniere_activite", "Dernière activité"), L("commun.tags", "Tags"), L("commun.commentaire", "Commentaire")], lignes: l.flatMap { f in descendants(f.id).map { e in
                let x = synthese(e.id)
                return [.texte(f.titre), .texte(chemin(e.id).dropLast().map(\.titre).joined(separator: " > ")), .texte(e.titre), .texte(e.type.libelle), .texte(e.statut.libelle), .pourcent(x.progression), h(x.temps), h(x.tempsDirect), h(x.estimee), .nombre(Double(x.nbSessions)), d(e.debutPrevu), d(e.finPrevue), d(e.debutReel ?? x.premiere), d(e.finReelle), d(x.derniere), noms(e.id), .texte(e.commentaire)]
            } }, largeurs: [30, 40, 40, 18, 16, 12, 15, 16, 17, 10, 13, 13, 13, 13, 17, 26, 40]),
            .init(nom: L("commun.sessions", "Sessions"), entetes: [L("excel.date", "Date"), L("excel.heure", "Heure"), L("excel.duree_h", "Durée (h)"), L("commun.formation", "Formation"), L("commun.element", "Élément"), L("excel.chemin", "Chemin"), L("commun.note", "Note")], lignes: s.map { x in
                [.date(x.debut), .heure(x.debut), h(x.duree), .texte(self.formation(x.formationId)?.titre ?? ""), .texte(x.elementId.flatMap { elements[$0]?.titre } ?? ""), .texte(x.elementId.map { chemin($0).map(\.titre).joined(separator: " > ") } ?? ""), .texte(x.note)]
            }, largeurs: [13, 9, 11, 30, 40, 50, 50]),
            .init(nom: L("commun.tags", "Tags"), entetes: [L("commun.tag", "Tag"), L("excel.temps_h", "Temps (h)"), L("commun.formations", "Formations"), L("excel.elements", "Éléments")], lignes: tags.map { t in
                let c = cibles(tag: t.id); return [.texte("#" + t.nom), h(temps(tag: t.id)), .nombre(Double(c.formations.count)), .nombre(Double(c.elements.count))]
            }, largeurs: [28, 12, 12, 12]),
        ])
    }
}
