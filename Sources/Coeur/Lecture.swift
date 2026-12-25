import Foundation

/// Les pages d'un élément, contenu compris.
public struct PagesElement: Hashable, Sendable {
    public var elementId: UUID, document: UUID, debut: Int, fin: Int
}

/// La dernière page ouverte d'une formation.
public struct PositionLecture: Codable, Hashable, Sendable {
    public var formationId: UUID, elementId: UUID?, document: UUID, page: Int, luLe = Date()
    public init(formationId: UUID, elementId: UUID?, document: UUID, page: Int) {
        self.formationId = formationId; self.elementId = elementId; self.document = document; self.page = page
    }
}

extension Bibliotheque {
    /// Les originaux d'une formation, dans l'ordre. Un PDF fusionné répète leurs pages : les éléments renvoient aux originaux.
    public func documentsALire(_ formation: UUID) -> [DocumentSource] { documents(de: formation).filter { !$0.estFusion } }

    /// Dans l'ordre de la formation. Un élément va de sa première page à celle qui précède le suivant.
    /// Sans page à lui, il commence avec son contenu. Un élément sans aucune page n'a pas de passage.
    public func passages(_ formation: UUID) -> [PagesElement] {
        let docs = documentsALire(formation), rang = Dictionary(uniqueKeysWithValues: docs.enumerated().map { ($1.id, $0) })
        let ordre = descendants(formation)
        let premieres: [(rang: Int, page: Int)?] = ordre.map { e in
            sources(de: e.id).compactMap { s in rang[s.origine.document].map { (rang: $0, page: s.origine.page) } }.min { ($0.rang, $0.page) < ($1.rang, $1.page) }
        }
        return ordre.indices.compactMap { k in
            let apres = k + 1 + descendants(ordre[k].id).count
            guard let depart = premieres[k] ?? premieres[(k + 1)..<apres].compactMap({ $0 }).min(by: { ($0.rang, $0.page) < ($1.rang, $1.page) }) else { return nil }
            let d = docs[depart.rang]
            let suivante = premieres[apres...].compactMap { $0 }.filter { $0.rang == depart.rang && $0.page >= depart.page }.map(\.page).min()
            return PagesElement(elementId: ordre[k].id, document: d.id, debut: depart.page, fin: max(depart.page, suivante.map { $0 - 1 } ?? d.pages))
        }
    }
}

extension Magasin {
    private static let cleLectures = "lectures"
    private var lectures: [PositionLecture] { lireEtat(Self.cleLectures, [PositionLecture].self) ?? [] }

    /// Où la lecture s'est arrêtée, si le document est toujours dans la formation.
    public func lecture(_ formation: UUID) -> PositionLecture? {
        guard var p = lectures.first(where: { $0.formationId == formation }), let d = biblio.documentsALire(formation).first(where: { $0.id == p.document }), p.page <= d.pages else { return nil }
        if let e = p.elementId, biblio.elements[e]?.formationId != formation { p.elementId = nil }
        return p
    }
    /// La formation suivie lue en dernier.
    public func derniereLecture() -> UUID? {
        let suivies = Set(biblio.enSuivi.map(\.id))
        return lectures.filter { suivies.contains($0.formationId) }.max { $0.luLe < $1.luLe }?.formationId
    }
    public func retenir(_ p: PositionLecture) throws {
        try controler(p)
        try ecrireEtat(Self.cleLectures, lectures.filter { $0.formationId != p.formationId && biblio.formation($0.formationId) != nil } + [p])
    }
    public func oublierLecture(_ formation: UUID) throws {
        let l = lectures
        if l.contains(where: { $0.formationId == formation }) { try ecrireEtat(Self.cleLectures, l.filter { $0.formationId != formation }) }
    }
    /// L'élément commence à cette page. Elle remplace celles qu'il avait.
    public func relier(_ element: UUID, a o: Origine) throws {
        guard let e = biblio.elements[element] else { throw ErreurBase(message: L("donnees.element_introuvable", "élément introuvable.")) }
        try controler(PositionLecture(formationId: e.formationId, elementId: element, document: o.document, page: o.page))
        try remplacerSources(element, par: o, texte: e.titre)
    }
    private func controler(_ p: PositionLecture) throws {
        guard let d = biblio.documentsALire(p.formationId).first(where: { $0.id == p.document }), (1...max(1, d.pages)).contains(p.page) else {
            throw ErreurBase(message: L("donnees.page_introuvable", "cette page n'est pas dans les documents de la formation."))
        }
    }
}
