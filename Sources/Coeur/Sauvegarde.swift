import Foundation

/// Sauvegarde complète : un dossier qui réunit la base, les pièces jointes et un manifeste de contrôle.
public enum Sauvegarde {
    public static let suffixe = "learningtrack"
    public struct Manifeste: Codable, Sendable {
        public struct Fichier: Codable, Sendable { public var chemin: String, taille: Int, controle: UInt32 }
        public var format = 1
        public var creeLe = Date()
        public var formations: Int
        public var elements: Int
        public var sessions: Int
        public var fichiers: [Fichier]
    }
    private static let fm = FileManager.default

    /// Écrit à côté, vérifie, puis met en place : une sauvegarde visible est toujours une sauvegarde complète.
    @discardableResult
    public static func creer(_ m: Magasin, pieces: URL, documents: URL? = nil, vers cible: URL) throws -> Manifeste {
        let essai = cible.deletingLastPathComponent().appendingPathComponent(".encours-" + UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: essai) }
        try fm.createDirectory(at: essai, withIntermediateDirectories: true)
        try m.controlerIntegrite()
        try m.sauvegarder(vers: essai.appendingPathComponent("donnees.sqlite").path)
        if fm.fileExists(atPath: pieces.path) { try fm.copyItem(at: pieces, to: essai.appendingPathComponent("Pieces")) }
        if let documents, fm.fileExists(atPath: documents.path) { try fm.copyItem(at: documents, to: essai.appendingPathComponent("Documents")) }
        let b = m.biblio
        let x = Manifeste(formations: b.formations.count, elements: b.elements.count, sessions: b.sessions.count, fichiers: try inventaire(essai))
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]
        try e.encode(x).write(to: essai.appendingPathComponent("manifeste.json"))
        try verifier(essai)
        guard !fm.fileExists(atPath: cible.path) else { throw ErreurBase(message: L("sauvegarde.sauvegarde_porte_deja_nom", "une sauvegarde porte déjà ce nom.")) }
        try fm.moveItem(at: essai, to: cible)
        return x
    }

    /// Relit chaque fichier et ouvre une copie de la base. Lève une erreur au moindre écart.
    @discardableResult
    public static func verifier(_ s: URL) throws -> Manifeste {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        guard let brut = try? Data(contentsOf: s.appendingPathComponent("manifeste.json")), let m = try? d.decode(Manifeste.self, from: brut) else { throw ErreurBase(message: L("sauvegarde.dossier_sauvegarde_learningtrack_ai", "ce dossier n'est pas une sauvegarde de LearningTrack AI.")) }
        let vus = Dictionary(uniqueKeysWithValues: try inventaire(s).map { ($0.chemin, $0) })
        guard m.fichiers.contains(where: { $0.chemin == "donnees.sqlite" }) else { throw ErreurBase(message: L("sauvegarde.base_absente_sauvegarde", "la base est absente de la sauvegarde.")) }
        for f in m.fichiers {
            guard let v = vus[f.chemin] else { throw ErreurBase(message: L("sauvegarde.fichier_manquant_sauvegarde_0", "fichier manquant dans la sauvegarde : {0}", f.chemin)) }
            guard v.taille == f.taille, v.controle == f.controle else { throw ErreurBase(message: L("sauvegarde.fichier_abime_sauvegarde_0", "fichier abîmé dans la sauvegarde : {0}", f.chemin)) }
        }
        let copie = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
        defer { for x in ["", "-wal", "-shm"] { try? fm.removeItem(atPath: copie.path + x) } }
        try fm.copyItem(at: s.appendingPathComponent("donnees.sqlite"), to: copie)
        let base = try Magasin(chemin: copie.path)
        try base.controlerIntegrite()
        guard base.biblio.formations.count == m.formations, base.biblio.elements.count == m.elements, base.biblio.sessions.count == m.sessions else { throw ErreurBase(message: L("sauvegarde.contenu_correspond_manifeste", "le contenu ne correspond pas au manifeste.")) }
        return m
    }

    /// Remplace les données. À appeler base fermée. En cas d'échec, les données d'origine sont remises en place.
    public static func restaurer(_ s: URL, base: URL, pieces: URL, documents: URL? = nil) throws {
        try verifier(s)
        let retrait = base.deletingLastPathComponent().appendingPathComponent(".avant-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: retrait, withIntermediateDirectories: true)
        let actuels = ["", "-wal", "-shm"].map { URL(fileURLWithPath: base.path + $0) } + [pieces] + (documents.map { [$0] } ?? [])
        var deplaces: [(URL, URL)] = []
        do {
            for a in actuels where fm.fileExists(atPath: a.path) { let r = retrait.appendingPathComponent(a.lastPathComponent); try fm.moveItem(at: a, to: r); deplaces.append((a, r)) }
            try fm.copyItem(at: s.appendingPathComponent("donnees.sqlite"), to: base)
            let p = s.appendingPathComponent("Pieces")
            if fm.fileExists(atPath: p.path) { try fm.copyItem(at: p, to: pieces) }
            let d = s.appendingPathComponent("Documents")
            if let documents, fm.fileExists(atPath: d.path) { try fm.copyItem(at: d, to: documents) }
        } catch {
            for (a, r) in deplaces { try? fm.removeItem(at: a); try? fm.moveItem(at: r, to: a) }
            throw error
        }
        try? fm.removeItem(at: retrait)
    }

    private static func inventaire(_ d: URL) throws -> [Manifeste.Fichier] {
        // Chemins relatifs calculés par composants : /var et /private/var désignent le même dossier sur macOS.
        func voir(_ u: URL, _ prefixe: String) throws -> [Manifeste.Fichier] {
            try fm.contentsOfDirectory(atPath: u.path).sorted().flatMap { nom -> [Manifeste.Fichier] in
                if prefixe.isEmpty && nom == "manifeste.json" || nom == ".DS_Store" { return [] }
                let x = u.appendingPathComponent(nom); var dossier: ObjCBool = false
                fm.fileExists(atPath: x.path, isDirectory: &dossier)
                if dossier.boolValue { return try voir(x, prefixe + nom + "/") }
                let c = try Data(contentsOf: x, options: .mappedIfSafe)
                return [.init(chemin: prefixe + nom, taille: c.count, controle: CRC32.calculer(c))]
            }
        }
        return try voir(d, "")
    }
}
