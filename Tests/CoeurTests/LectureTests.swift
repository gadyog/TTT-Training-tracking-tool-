import XCTest
@testable import Coeur

/// Les mêmes cas que la version Linux : les règles doivent rester identiques.
final class LectureTests: XCTestCase {
    var m: Magasin!, f = UUID(), ids: [String: UUID] = [:], docs: [String: UUID] = [:]

    /// Un module de deux chapitres dans « a », un chapitre dans « b », et un exercice sans page.
    override func setUpWithError() throws {
        m = try Magasin(chemin: NSTemporaryDirectory() + UUID().uuidString + ".sqlite")
        f = try preparer("Cours")
    }
    func preparer(_ titre: String) throws -> UUID {
        for (nom, pages) in [("a", 10), ("b", 4)] {
            let d = DocumentSource(nom: nom + ".pdf", taille: pages, controle: UInt32(m.biblio.documents.count + 1), pages: pages)
            try m.enregistrer(document: d, pages: []); docs[nom] = d.id
        }
        func n(_ t: TypeElement, _ nom: String, _ lieux: [(String, Int)] = [], _ dedans: [NoeudImport] = []) -> NoeudImport {
            var x = NoeudImport(type: t, titre: nom, enfants: dedans); x.origines = lieux.map { Origine(document: docs[$0.0]!, page: $0.1) }; return x
        }
        var p = ProgrammeImporte(titre: titre)
        p.noeuds = [n(.module, "Module", [], [n(.chapitre, "Un", [("a", 2)]), n(.chapitre, "Deux", [("a", 6), ("b", 3)])]), n(.chapitre, "Trois", [("b", 1)], [n(.exercice, "Exercice")])]
        let id = try m.ajouter(p, documents: [docs["a"]!, docs["b"]!])
        for e in m.biblio.descendants(id) { ids[e.titre] = e.id }
        return id
    }
    func lus() -> [String] {
        m.biblio.passages(f).map { p in "\(m.biblio.elements[p.elementId]!.titre) \(m.biblio.document(p.document)!.nom.prefix(1)) \(p.debut)-\(p.fin)" }
    }
    func position(_ e: String?, _ d: String, _ page: Int) -> PositionLecture { PositionLecture(formationId: f, elementId: e.map { ids[$0]! }, document: docs[d]!, page: page) }

    func testPagesDeChaqueElement() {
        // Le module n'a pas de page à lui : il commence avec son contenu et s'arrête avec le document.
        XCTAssertEqual(lus(), ["Module a 2-10", "Un a 2-5", "Deux a 6-10", "Trois b 1-4"])
    }
    func testRelierUnElementAUnePage() throws {
        try m.relier(ids["Exercice"]!, a: Origine(document: docs["b"]!, page: 4))
        XCTAssertEqual(lus().suffix(2), ["Trois b 1-4", "Exercice b 4-4"])
        // Deux éléments peuvent commencer sur la même page.
        try m.relier(ids["Un"]!, a: Origine(document: docs["a"]!, page: 6)); XCTAssertTrue(lus().contains("Un a 6-6"))
        XCTAssertThrowsError(try m.relier(ids["Un"]!, a: Origine(document: docs["b"]!, page: 5)))
        XCTAssertThrowsError(try m.relier(ids["Un"]!, a: Origine(document: UUID(), page: 1)))
    }
    func testReprendreOuOnSEstArrete() throws {
        XCTAssertNil(m.derniereLecture()); XCTAssertNil(m.lecture(f))
        try m.retenir(position("Un", "a", 3)); try m.retenir(position("Deux", "a", 7))
        XCTAssertEqual(m.lecture(f)?.elementId, ids["Deux"]); XCTAssertEqual(m.lecture(f)?.page, 7)
        XCTAssertThrowsError(try m.retenir(position("Un", "b", 9)))
        let deux = ids["Deux"]!, premiere = f
        let autre = try preparer("Autre"); f = autre; try m.retenir(position(nil, "b", 1))
        XCTAssertEqual(m.derniereLecture(), autre)
        try m.archiver(autre, true); XCTAssertEqual(m.derniereLecture(), premiere)
        try m.supprimer(element: deux)
        XCTAssertNil(m.lecture(premiere)?.elementId); XCTAssertEqual(m.lecture(premiere)?.page, 7)
        try m.supprimer(formation: premiere); XCTAssertNil(m.lecture(premiere)); XCTAssertNil(m.derniereLecture())
    }
    func testRecommencerOublieLaPage() throws {
        try m.retenir(position("Un", "a", 3)); let avant = lus()
        try m.recommencer(f); XCTAssertNil(m.lecture(f)); XCTAssertEqual(lus(), avant)
    }
}
