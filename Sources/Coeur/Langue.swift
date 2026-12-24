import Foundation

/// Texte de l'interface dans la langue choisie. Le français du code sert de secours :
/// une ligne absente ou abîmée dans un fichier de langue ne laisse jamais un trou à l'écran.
/// `{0}`, `{1}`… sont remplacés par les valeurs, dans l'ordre voulu par la traduction.
public func L(_ cle: String, _ francais: String, _ valeurs: Any...) -> String {
    Langue.remplir(Langue.courante.textes[cle] ?? francais, valeurs)
}

/// Une langue lue dans un fichier texte : une ligne par texte, `variable = traduction`.
public struct Langue: Sendable, Equatable {
    public struct Probleme: Sendable, Equatable { public var ligne: Int, message: String }

    public var code: String
    public var nom: String
    public var region: String
    public var droiteAGauche: Bool
    public var textes: [String: String]
    public var problemes: [Probleme] = []

    public static let francais = Langue(code: "fr", nom: "Français", region: "fr_FR", droiteAGauche: false, textes: [:])
    /// Choisie une fois, au lancement, avant le premier affichage : changer de langue relance l'application.
    nonisolated(unsafe) public static var courante = Langue.francais

    public var locale: Locale { Locale(identifier: region) }
    /// Consigne donnée aux IA pour la langue de leurs réponses.
    var consigne: String { code == "fr" ? "en français" : "dans cette langue : \(nom)" }

    static func remplir(_ modele: String, _ valeurs: [Any]) -> String {
        guard !valeurs.isEmpty else { return modele }
        var r = "", reste = Substring(modele)
        while let a = reste.firstIndex(of: "{") {
            r += reste[..<a]; reste = reste[a...]
            guard let b = reste.firstIndex(of: "}"), let n = Int(reste[reste.index(after: a)..<b]), valeurs.indices.contains(n) else { r += "{"; reste = reste.dropFirst(); continue }
            r += isoler("\(valeurs[n])"); reste = reste[reste.index(after: b)...]
        }
        return r + reste
    }
    /// Un titre en français dans une phrase arabe garde son propre sens de lecture.
    private static func isoler(_ s: String) -> String {
        courante.droiteAGauche && s.unicodeScalars.contains { $0.properties.isAlphabetic && $0.value < 0x590 } ? "\u{2068}\(s)\u{2069}" : s
    }

    /// `reference` : textes français livrés. Une ligne dont les `{n}` diffèrent est ignorée et signalée.
    public init(code: String, contenu: String, reference: [String: String] = [:]) {
        let (lignes, abimees) = Self.lire(contenu)
        var t: [String: String] = [:], p = abimees
        for l in lignes {
            if let r = reference[l.cle], Self.reperes(r) != Self.reperes(l.texte) {
                p.append(Probleme(ligne: l.numero, message: L("langues.reperes_differents", "« {0} » : gardez exactement les repères {1}", l.cle, Self.reperes(r).isEmpty ? "–" : Self.reperes(r).sorted().joined(separator: " "))))
            } else if t[l.cle] != nil {
                p.append(Probleme(ligne: l.numero, message: L("langues.variable_repetee", "« {0} » est écrite deux fois", l.cle)))
            } else if !l.texte.isEmpty { t[l.cle] = l.texte }
        }
        self.code = code; nom = t["langue.nom"] ?? ""; region = t["langue.region"] ?? code
        droiteAGauche = ["droite-gauche", "rtl"].contains(t["langue.sens"]?.lowercased() ?? "")
        textes = t.filter { !$0.key.hasPrefix("langue.") }; problemes = p.sorted { $0.ligne < $1.ligne }
    }
    init(code: String, nom: String, region: String, droiteAGauche: Bool, textes: [String: String]) {
        self.code = code; self.nom = nom; self.region = region; self.droiteAGauche = droiteAGauche; self.textes = textes
    }

    // MARK: Format du fichier
    struct Ligne { var numero: Int, cle: String, texte: String }
    static func lire(_ contenu: String) -> ([Ligne], [Probleme]) {
        var r: [Ligne] = [], p: [Probleme] = []
        let tout = contenu.replacingOccurrences(of: "\u{FEFF}", with: "").replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        for (i, brut) in tout.components(separatedBy: "\n").enumerated() {
            let l = brut.trimmingCharacters(in: .whitespaces)
            if l.isEmpty || l.hasPrefix("#") { continue }
            guard let e = l.firstIndex(of: "="), e != l.startIndex else { p.append(Probleme(ligne: i + 1, message: L("langues.ligne_sans_egal", "il manque « variable = traduction »"))); continue }
            r.append(Ligne(numero: i + 1, cle: l[..<e].trimmingCharacters(in: .whitespaces), texte: decoder(l[l.index(after: e)...].trimmingCharacters(in: .whitespaces))))
        }
        return (r, p)
    }
    private static func decoder(_ s: String) -> String {
        var t = Substring(s)
        if t.count >= 2, t.hasPrefix("\""), t.hasSuffix("\"") { t = t.dropFirst().dropLast() }
        var r = "", echappe = false
        for c in t {
            if echappe { r += c == "n" ? "\n" : c == "t" ? "\t" : String(c); echappe = false }
            else if c == "\\" { echappe = true } else { r.append(c) }
        }
        return r
    }
    static func ecrire(_ cle: String, _ texte: String) -> String {
        var t = texte.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\n", with: "\\n").replacingOccurrences(of: "\t", with: "\\t")
        if t.hasPrefix(" ") || t.hasSuffix(" ") || t.hasPrefix("\"") { t = "\"\(t)\"" }
        return "\(cle) = \(t)"
    }
    static func reperes(_ s: String) -> Set<String> {
        var r = Set<String>(), reste = Substring(s)
        while let g = reste.range(of: #"\{\d+\}"#, options: .regularExpression) { r.insert(String(reste[g])); reste = reste[g.upperBound...] }
        return r
    }
}

/// Dossier des langues, ouvert à l'utilisateur dans le Finder : `fr.txt`, `en.txt`, `es.txt`, `ar.txt` et celles qu'il ajoute.
public struct DossierLangues: Sendable {
    public let livrees: URL, dossier: URL
    public init(livrees: URL, dossier: URL) { self.livrees = livrees; self.dossier = dossier }

    /// Copie des derniers fichiers livrés : elle distingue ce que l'utilisateur a changé de ce qu'une mise à jour a changé.
    private var origine: URL { dossier.appendingPathComponent(".origine", isDirectory: true) }
    private static func texte(_ u: URL) -> String? { (try? Data(contentsOf: u)).flatMap { String(data: $0, encoding: .utf8) } }
    private static func codes(_ d: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: d.path)) ?? []).filter { $0.hasSuffix(".txt") && !$0.hasPrefix(".") }.map { String($0.dropLast(4)) }.sorted()
    }
    private func fichier(_ code: String, dans d: URL) -> URL { d.appendingPathComponent(code + ".txt") }
    public func fichier(_ code: String) -> URL { fichier(code, dans: dossier) }
    /// Langue choisie dans les réglages ; nil tant que l'utilisateur n'a rien choisi.
    public var choix: String? { Self.texte(dossier.appendingPathComponent(".choix"))?.trimmingCharacters(in: .whitespacesAndNewlines) }
    public func choisir(_ code: String) throws { try Data(code.utf8).write(to: dossier.appendingPathComponent(".choix"), options: .atomic) }
    /// Langues fournies avec l'application.
    public var fournies: [String] { Self.codes(livrees) }
    var reference: [String: String] { Self.dictionnaire(Self.texte(fichier("fr", dans: livrees)) ?? "") }
    private static func dictionnaire(_ contenu: String) -> [String: String] {
        Dictionary(Langue.lire(contenu).0.map { ($0.cle, $0.texte) }, uniquingKeysWith: { a, _ in a })
    }

    /// Met les fichiers à disposition. Les lignes modifiées par l'utilisateur sont gardées ; les autres suivent la version livrée.
    public func preparer() throws {
        try FileManager.default.createDirectory(at: origine, withIntermediateDirectories: true)
        for code in fournies {
            guard let livre = Self.texte(fichier(code, dans: livrees)) else { continue }
            let memoire = fichier(code, dans: origine), cible = fichier(code), avant = Self.texte(memoire)
            if FileManager.default.fileExists(atPath: cible.path) {
                if avant == livre { continue }
                // Fichier illisible (autre encodage) : il reste tel quel, la langue livrée prendra le relais.
                guard let actuel = Self.texte(cible) else { continue }
                try Data(Self.fusionner(livre: livre, avant: avant, actuel: actuel).utf8).write(to: cible, options: .atomic)
            } else { try Data(livre.utf8).write(to: cible, options: .atomic) }
            try Data(livre.utf8).write(to: memoire, options: .atomic)
        }
    }
    static func fusionner(livre: String, avant: String?, actuel: String) -> String {
        let ancien = avant.map(dictionnaire) ?? [:], voulu = dictionnaire(actuel)
        var vues = Set<String>()
        var lignes = livre.components(separatedBy: "\n").map { brut -> String in
            guard let l = Langue.lire(brut).0.first else { return brut }
            vues.insert(l.cle)
            guard let v = voulu[l.cle], v != ancien[l.cle], v != l.texte else { return brut }
            return Langue.ecrire(l.cle, v)
        }
        let ajouts = Langue.lire(actuel).0.filter { !vues.contains($0.cle) && ancien[$0.cle] == nil }
        if !ajouts.isEmpty { lignes += ajouts.map { Langue.ecrire($0.cle, $0.texte) } + [""] }
        return lignes.joined(separator: "\n")
    }

    public func disponibles() -> [Langue] {
        Set(Self.codes(dossier) + fournies).compactMap(charger).sorted { $0.nom.localizedStandardCompare($1.nom) == .orderedAscending }
    }
    /// Textes de l'utilisateur, complétés par ceux livrés pour cette langue ; le français du code comble le reste.
    public func charger(_ code: String) -> Langue? {
        let reference = self.reference
        let livree = Self.texte(fichier(code, dans: livrees)).map { Langue(code: code, contenu: $0, reference: reference) }
        guard let t = Self.texte(fichier(code)) else {
            guard var l = livree else { return nil }
            if FileManager.default.fileExists(atPath: fichier(code).path) { l.problemes = [.init(ligne: 1, message: Self.encodage)] }
            return l
        }
        var l = Langue(code: code, contenu: t, reference: reference)
        if let livree {
            l.textes.merge(livree.textes) { a, _ in a }
            if l.nom.isEmpty { l.nom = livree.nom }
        }
        return l.nom.isEmpty ? nil : l
    }
    private static var encodage: String { L("langues.encodage", "fichier illisible : enregistrez-le en UTF-8") }

    /// Première langue du Mac qui a un fichier, sinon le français.
    public func parDefaut(_ preferees: [String]) -> String {
        let connus = Set(Self.codes(dossier) + fournies)
        return preferees.lazy.compactMap { p in [p.lowercased(), String(p.lowercased().prefix { $0 != "-" && $0 != "_" })].first(where: connus.contains) }.first ?? "fr"
    }

    /// Fichier à traduire pour ajouter une langue, rempli avec les textes de la langue de départ.
    public func modele(depuis code: String) -> String {
        let base = charger(code) ?? .francais
        let entete = L("langues.entete_modele", "Modèle de traduction de LearningTrack AI, rempli en {0}.\n\n1. Renommez ce fichier avec le code de la langue : de.txt pour l'allemand, it.txt pour l'italien.\n2. Remplissez les trois lignes « langue. » ci-dessous.\n3. Traduisez seulement ce qui suit le signe =. Ne changez pas la variable placée devant.\n4. Gardez les repères {1}, {2}… : l'application y met un nom ou un nombre. Leur ordre est libre.\n5. Gardez \\n (retour à la ligne) et les guillemets qui protègent un espace au début ou à la fin.\n6. Enregistrez en texte brut UTF-8, puis Paramètres > Général > Ajouter une langue.\n\nUne ligne effacée ou laissée vide s'affichera en français.", base.nom, "{0}", "{1}")
        var r = entete.components(separatedBy: "\n").map { $0.isEmpty ? "#" : "# " + $0 }
        r += ["", "langue.nom = ", "# " + L("langues.aide_region", "Dates et nombres : de_DE, it_IT, pt_BR…"), "langue.region = ", "# " + L("langues.aide_sens", "gauche-droite ou droite-gauche (arabe, hébreu…)"), "langue.sens = gauche-droite"]
        for brut in (Self.texte(fichier("fr", dans: livrees)) ?? "").components(separatedBy: "\n") {
            if let l = Langue.lire(brut).0.first {
                if !l.cle.hasPrefix("langue.") { r.append(Langue.ecrire(l.cle, base.textes[l.cle] ?? l.texte)) }
            } else if brut.hasPrefix("## ") { r += ["", brut] }
        }
        return r.joined(separator: "\n") + "\n"
    }

    public struct Ajout: Sendable { public var langue: Langue, traduits: Int, total: Int, contenu: Data, existe: Bool }
    /// Contrôle un fichier avant de l'ajouter ; rien n'est écrit.
    public func examiner(_ u: URL) throws -> Ajout {
        let code = u.deletingPathExtension().lastPathComponent.lowercased()
        guard code.range(of: #"^[a-z]{2,3}([-_][a-z0-9]{2,8})*$"#, options: .regularExpression) != nil else { throw ErreurImport(L("langues.nom_fichier", "Donnez au fichier le code de la langue : de.txt pour l'allemand, it.txt pour l'italien.")) }
        let d = try Data(contentsOf: u)
        guard let t = String(data: d, encoding: .utf8) else { throw ErreurImport(Self.encodage) }
        let reference = self.reference.filter { !$0.key.hasPrefix("langue.") }, l = Langue(code: code, contenu: t, reference: reference)
        guard !l.nom.isEmpty else { throw ErreurImport(L("langues.nom_manquant", "Remplissez la ligne « langue.nom » : c'est le nom affiché dans le choix des langues.")) }
        let traduits = l.textes.keys.filter { reference[$0] != nil }.count
        guard traduits > 0 else { throw ErreurImport(L("langues.aucune_variable", "Aucune variable de LearningTrack AI dans ce fichier. Partez du modèle exporté par l'application.")) }
        return Ajout(langue: l, traduits: traduits, total: reference.count, contenu: d, existe: FileManager.default.fileExists(atPath: fichier(code).path))
    }
    public func ajouter(_ a: Ajout) throws {
        try ranger([a.langue.code])
        try a.contenu.write(to: fichier(a.langue.code), options: .atomic)
    }
    /// Remet les textes livrés. Les fichiers remplacés sont gardés dans « Anciennes ».
    public func retablir() throws {
        try ranger(fournies)
        for code in fournies { try? FileManager.default.removeItem(at: fichier(code, dans: origine)) }
        try preparer()
    }
    private func ranger(_ codes: [String]) throws {
        let fm = FileManager.default, d = dossier.appendingPathComponent("Anciennes", isDirectory: true)
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH-mm-ss"
        for code in codes where fm.fileExists(atPath: fichier(code).path) {
            if let a = Self.texte(fichier(code)), a == Self.texte(fichier(code, dans: livrees)) { try fm.removeItem(at: fichier(code)); continue }
            try fm.createDirectory(at: d, withIntermediateDirectories: true)
            try fm.moveItem(at: fichier(code), to: d.appendingPathComponent("\(code) \(f.string(from: Date())) \(UUID().uuidString.prefix(4)).txt"))
        }
    }
}
