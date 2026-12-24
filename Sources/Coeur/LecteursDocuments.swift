import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// Une ligne de document, avec les indices de structure que le format fournit.
public struct LigneSource: Codable, Hashable, Sendable {
    public var texte: String
    public var retrait: Int
    /// Niveau de titre donné par le document (Markdown, Word).
    public var titre: Int?
    public var puce: Bool
    /// Cellules, si la ligne vient d'un tableau.
    public var cellules: [String]?
    /// Document et page d'où vient la ligne (PDF).
    public var origine: Origine?
    /// Taille de caractère, quand le format la donne.
    public var corps: Double?
    public init(_ texte: String, retrait: Int = 0, titre: Int? = nil, puce: Bool = false, cellules: [String]? = nil) {
        self.texte = texte; self.retrait = retrait; self.titre = titre; self.puce = puce; self.cellules = cellules
    }
}

public enum Lecteurs {
    static let motifPuce = #"^(?:[-*+•◦▪●○■□–—►➢✓]|\[[ xX]\])\s+(.*)$"#

    /// Texte brut, Markdown ou texte collé.
    public static func texte(_ contenu: String, markdown: Bool = false) -> [LigneSource] {
        var lignes: [LigneSource] = [], code = false, entete = false
        let brutes = contenu.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        for (i, brute) in brutes.enumerated() {
            let l = brute.replacingOccurrences(of: "\t", with: "    ").replacingOccurrences(of: "\u{00A0}", with: " ")
            var t = l.trimmingCharacters(in: .whitespaces)
            if markdown {
                if t.hasPrefix("```") || t.hasPrefix("~~~") { code.toggle(); continue }
                if code { continue }
                if t == "---" { if i == 0 { entete = true } else { entete = false }; continue }
                if entete { continue }
            }
            guard !t.isEmpty else { continue }
            let retrait = l.prefix { $0 == " " }.count
            if t.hasPrefix("|"), t.filter({ $0 == "|" }).count >= 2 {
                let c = t.trimmingCharacters(in: CharacterSet(charactersIn: "|")).components(separatedBy: "|").map { nettoyer($0) }
                if c.allSatisfy({ $0.allSatisfy { "-: ".contains($0) } }) && c.contains(where: { $0.contains("-") }) { continue }
                lignes.append(LigneSource(c.joined(separator: " "), retrait: retrait, cellules: c)); continue
            }
            if let g = t.groupes(#"^(#{1,6})\s+(.+?)\s*#*$"#) {
                lignes.append(LigneSource(nettoyer(g[2]!), titre: g[1]!.count)); continue
            }
            var puce = false
            while let g = t.groupes(motifPuce) { t = g[1]!; puce = true }
            if markdown { t = nettoyer(t) }
            if !t.isEmpty { lignes.append(LigneSource(t, retrait: retrait, puce: puce)) }
        }
        return lignes
    }

    /// Retire la mise en forme Markdown d'un titre.
    static func nettoyer(_ s: String) -> String {
        var t = s.replacingOccurrences(of: #"!?\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        t = t.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        for m in ["**", "__", "`"] { t = t.replacingOccurrences(of: m, with: "") }
        t = t.replacingOccurrences(of: #"(^|\s)[*_]([^*_]+)[*_](?=$|\s|[.,;:!?])"#, with: "$1$2", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespaces)
    }

    // MARK: Word
    public static func docx(_ data: Data) throws -> [LigneSource] {
        let zip = try ArchiveZip(data)
        guard let doc = try zip.lire("word/document.xml") else { throw ErreurImport(L("fichiers.fichier_document_word_docx", "Ce fichier n'est pas un document Word (.docx).")) }
        var niveaux: [String: Int] = [:], listes = Set<String>()
        if let styles = try zip.lire("word/styles.xml") {
            for s in try NoeudXML.lire(styles).tous("style") {
                guard let id = s.attributs["styleId"] else { continue }
                if let n = s.enfant("pPr")?.enfant("outlineLvl")?.attributs["val"].flatMap(Int.init), n < 9 { niveaux[id] = n + 1 }
                else if let g = s.enfant("name")?.attributs["val"]?.groupes(#"^(?:heading|titre)\s*(\d)$"#) { niveaux[id] = Int(g[1]!) }
                else if s.enfant("name")?.attributs["val"]?.lowercased() == "title" { niveaux[id] = 0 }
                if s.enfant("pPr")?.enfant("numPr") != nil { listes.insert(id) }
            }
        }
        var lignes: [LigneSource] = []
        func texte(_ p: NoeudXML) -> String {
            var t = ""
            func voir(_ n: NoeudXML) {
                switch n.nom {
                case "t": t += n.texte
                case "tab": if n.attributs.isEmpty { t += "\t" }
                case "br", "cr": t += "\n"
                case "del", "pPr", "instrText", "Fallback": return
                default: break
                }
                n.enfants.forEach(voir)
            }
            voir(p); return t
        }
        func paragraphe(_ p: NoeudXML) {
            let pr = p.enfant("pPr"), style = pr?.enfant("pStyle")?.attributs["val"]
            let niveau = pr?.enfant("outlineLvl")?.attributs["val"].flatMap(Int.init).flatMap { $0 < 9 ? $0 + 1 : nil } ?? style.flatMap { niveaux[$0] }
            let liste = pr?.enfant("numPr")
            let marge = pr?.enfant("ind").flatMap { ($0.attributs["left"] ?? $0.attributs["start"]).flatMap(Double.init) } ?? 0
            let numerote = liste.map { ($0.enfant("ilvl")?.attributs["val"].flatMap(Int.init) ?? 0) * 4 + 1 }
            for var l in Lecteurs.texte(texte(p)) {
                l.retrait += numerote ?? Int(marge / 180)
                if let niveau { l.titre = niveau } else if liste != nil || style.map(listes.contains) == true { l.puce = true }
                lignes.append(l)
            }
        }
        func parcourir(_ n: NoeudXML) {
            for e in n.enfants {
                if e.nom == "p" { paragraphe(e) }
                else if e.nom == "tbl" {
                    for r in e.enfants where r.nom == "tr" {
                        let c = r.enfants.filter { $0.nom == "tc" }.map { $0.tous("p").map(texte).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines) }
                        lignes.append(LigneSource(c.joined(separator: " "), cellules: c))
                    }
                } else if e.nom != "sectPr" { parcourir(e) }
            }
        }
        if let corps = try NoeudXML.lire(doc).tous("body").first { parcourir(corps) }
        return lignes
    }

    // MARK: Excel
    public static func xlsx(_ data: Data) throws -> [LigneSource] {
        let zip = try ArchiveZip(data)
        guard let classeur = try zip.lire("xl/workbook.xml") else { throw ErreurImport(L("fichiers.fichier_classeur_excel_xlsx", "Ce fichier n'est pas un classeur Excel (.xlsx).")) }
        func contenu(_ n: NoeudXML) -> String {        // sans les indications phonétiques
            n.enfants.map { $0.nom == "t" ? $0.texte : $0.nom == "r" ? contenu($0) : "" }.joined()
        }
        let partages = try zip.lire("xl/sharedStrings.xml").map { try NoeudXML.lire($0).tous("si").map(contenu) } ?? []
        var cibles: [String: String] = [:]
        if let r = try zip.lire("xl/_rels/workbook.xml.rels") {
            for x in try NoeudXML.lire(r).tous("Relationship") { if let i = x.attributs["Id"], let t = x.attributs["Target"] { cibles[i] = t.hasPrefix("/") ? String(t.dropFirst()) : "xl/" + t } }
        }
        var lignes: [LigneSource] = []
        for f in try NoeudXML.lire(classeur).tous("sheet") where f.attributs["state"] == nil || f.attributs["state"] == "visible" {
            guard let id = f.attributs["id"], let chemin = cibles[id], let xml = try zip.lire(chemin) else { continue }
            // Séparateur : chaque feuille a son propre en-tête de tableau.
            if !lignes.isEmpty { lignes.append(LigneSource("", cellules: [])) }
            for r in try NoeudXML.lire(xml).tous("row") {
                var cellules: [String] = []
                for c in r.enfants where c.nom == "c" {
                    let colonne = c.attributs["r"].map { $0.prefix { $0.isLetter }.unicodeScalars.reduce(0) { $0 * 26 + Int($1.value) - 64 } - 1 } ?? cellules.count
                    guard colonne >= 0, colonne < 200 else { continue }
                    while cellules.count <= colonne { cellules.append("") }
                    let v = c.enfant("v")?.texte ?? ""
                    switch c.attributs["t"] {
                    case "s": cellules[colonne] = Int(v).flatMap { partages.indices.contains($0) ? partages[$0] : nil } ?? ""
                    case "inlineStr": cellules[colonne] = c.enfant("is").map(contenu) ?? ""
                    case "e": break
                    default: cellules[colonne] = v
                    }
                    cellules[colonne] = cellules[colonne].trimmingCharacters(in: .whitespacesAndNewlines)
                }
                if cellules.contains(where: { !$0.isEmpty }) { lignes.append(LigneSource(cellules.filter { !$0.isEmpty }.joined(separator: " "), cellules: cellules)) }
            }
        }
        return lignes
    }
}

/// Arbre XML minimal, sans préfixes d'espace de noms.
final class NoeudXML: NSObject, XMLParserDelegate {
    let nom: String, attributs: [String: String]
    var texte = "", enfants: [NoeudXML] = []
    private var pile: [NoeudXML] = []
    init(_ nom: String, _ attributs: [String: String] = [:]) { self.nom = nom; self.attributs = attributs }

    static func lire(_ data: Data) throws -> NoeudXML {
        let racine = NoeudXML("racine"); racine.pile = [racine]
        let p = XMLParser(data: data); p.delegate = racine
        guard p.parse() else { throw ErreurImport(L("fichiers.contenu_document_illisible", "Le contenu du document est illisible.")) }
        racine.pile = []
        return racine
    }
    private static func court(_ s: String) -> String { s.components(separatedBy: ":").last ?? s }
    func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
        let n = NoeudXML(Self.court(e), Dictionary(a.map { (Self.court($0.key), $0.value) }, uniquingKeysWith: { x, _ in x }))
        pile.last?.enfants.append(n); pile.append(n)
    }
    func parser(_ parser: XMLParser, didEndElement: String, namespaceURI: String?, qualifiedName: String?) { pile.removeLast() }
    func parser(_ parser: XMLParser, foundCharacters s: String) { pile.last?.texte += s }

    func enfant(_ n: String) -> NoeudXML? { enfants.first { $0.nom == n } }
    func tous(_ n: String) -> [NoeudXML] { enfants.flatMap { ($0.nom == n ? [$0] : []) + $0.tous(n) } }
}
