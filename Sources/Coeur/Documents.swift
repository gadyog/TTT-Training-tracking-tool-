import Foundation

/// Endroit précis d'un document : c'est la seule forme de référence documentaire de l'application.
public struct Origine: Codable, Hashable, Sendable {
    public var document: UUID
    /// Page du document d'origine, à partir de 1.
    public var page: Int
    public init(document: UUID, page: Int) { self.document = document; self.page = page }
}

/// Document PDF rangé dans la bibliothèque, sous `Documents/<id>/<nom>`.
public struct DocumentSource: Codable, Hashable, Identifiable, Sendable {
    /// Morceau d'un document fusionné : les pages d'un original, dans l'ordre.
    public struct Troncon: Codable, Hashable, Sendable {
        public var document: UUID, nom: String, pages: Int
        public init(document: UUID, nom: String, pages: Int) { self.document = document; self.nom = nom; self.pages = pages }
    }
    public var id = UUID()
    public var nom: String
    public var taille: Int
    public var controle: UInt32
    public var pages: Int
    public var ajouteLe = Date()
    /// Présent si le document vient d'une fusion.
    public var composition: [Troncon]?
    public var estFusion: Bool { composition != nil }
    public init(nom: String, taille: Int, controle: UInt32, pages: Int, composition: [Troncon]? = nil) {
        self.nom = nom; self.taille = taille; self.controle = controle; self.pages = pages; self.composition = composition
    }
    /// Même contenu, quel que soit le nom du fichier.
    public func identique(a d: DocumentSource) -> Bool { controle == d.controle && taille == d.taille }

    // MARK: Correspondance entre document fusionné et originaux
    public func pageFusionnee(_ o: Origine) -> Int? {
        var debut = 0
        for t in composition ?? [] {
            if t.document == o.document { return (1...max(1, t.pages)).contains(o.page) ? debut + o.page : nil }
            debut += t.pages
        }
        return nil
    }
    public func origine(pageFusionnee p: Int) -> Origine? {
        var debut = 0
        for t in composition ?? [] {
            if p > debut, p <= debut + t.pages { return Origine(document: t.document, page: p - debut) }
            debut += t.pages
        }
        return nil
    }
}

/// Texte d'une page, gardé pour l'analyse, la reprise et les réponses de l'IA.
public struct PageTexte: Codable, Hashable, Sendable {
    public var origine: Origine
    public var lignes: [LigneSource]
    public init(origine: Origine, lignes: [LigneSource]) { self.origine = origine; self.lignes = lignes }
    public var texte: String { lignes.map(\.texte).joined(separator: "\n") }
}

/// Lien entre un élément de formation et l'endroit d'où il vient.
public struct SourceElement: Codable, Hashable, Sendable {
    public var elementId: UUID
    public var origine: Origine
    /// Ligne d'origine, mot pour mot.
    public var texte: String
}

/// Trace d'un import ou d'une mise à jour, conservée avec la formation.
public struct EntreeHistorique: Codable, Identifiable, Sendable {
    public var id = UUID()
    public var formationId: UUID
    public var date = Date()
    public var action: String
    public var resume: String
    public var modifications: [Modification]
    /// Structure détectée avant toute modification : rien n'est perdu.
    public var avant: ProgrammeImporte?
    public init(formationId: UUID, action: String, resume: String, modifications: [Modification] = [], avant: ProgrammeImporte? = nil) {
        self.formationId = formationId; self.action = action; self.resume = resume; self.modifications = modifications; self.avant = avant
    }
}
