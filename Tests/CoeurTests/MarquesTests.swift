import XCTest
@testable import Coeur

/// Les mêmes cas que la version Linux (tests/test_marques.py) : les règles doivent rester identiques.
final class MarquesTests: XCTestCase {
    var m: Magasin!, f = UUID(), ids: [String: UUID] = [:]

    override func setUpWithError() throws {
        m = try Magasin(chemin: NSTemporaryDirectory() + UUID().uuidString + ".sqlite")
        func n(_ t: TypeElement, _ nom: String, _ dedans: [NoeudImport] = []) -> NoeudImport { NoeudImport(type: t, titre: nom, enfants: dedans) }
        var p = ProgrammeImporte(titre: "Cours")
        p.noeuds = [n(.module, "Module", [n(.chapitre, "Un"), n(.chapitre, "Deux")]), n(.chapitre, "Trois")]
        f = try m.ajouter(p)
        for e in m.biblio.descendants(f) { ids[e.titre] = e.id }
    }
    func sur(_ e: String) -> [String] { m.biblio.marques(de: ids[e]!).map(\.id) }

    func testPoserEtRetirerSansToucherAuSuivi() throws {
        let avant = m.biblio.elements
        try m.enregistrer(Marque(nom: "  À   refaire ", symbole: .revoir, couleur: "#0F8B8D"))
        let sienne = m.biblio.marquesPersonnelles[0]; XCTAssertEqual(sienne.nom, "À refaire")
        for x in [sienne.id, "nonApplicable", "important"] { try m.basculer(marque: x, sur: ids["Un"]!) }
        XCTAssertEqual(sur("Un"), ["important", "nonApplicable", sienne.id])
        XCTAssertEqual(m.biblio.marques("important", dans: f), [ids["Un"]!, ids["Module"]!])
        for x in [sienne.id, "nonApplicable"] { try m.basculer(marque: x, sur: ids["Un"]!) }
        XCTAssertEqual(m.biblio.marquesPosees(f).map(\.id), ["important"])
        XCTAssertEqual(m.biblio.elements, avant)
        XCTAssertThrowsError(try m.basculer(marque: "inconnue", sur: ids["Un"]!)); XCTAssertThrowsError(try m.basculer(marque: "important", sur: UUID()))
    }
    func testConfigurerSesMarques() throws {
        try m.enregistrer(Marque(nom: "Question", symbole: .question, couleur: "#7446C4")); try m.enregistrer(Marque(nom: "Idée", symbole: .idee, couleur: "#23864F"))
        var question = m.biblio.marquesPersonnelles[0]; let idee = m.biblio.marquesPersonnelles[1]
        try m.basculer(marque: "important", sur: ids["Deux"]!); try m.basculer(marque: idee.id, sur: ids["Deux"]!)
        question.nom = "QUESTION"; question.symbole = .etoile; try m.enregistrer(question)
        XCTAssertEqual(m.biblio.marquesPersonnelles.map(\.symbole), [.etoile, .idee])
        for nom in ["idée", "important", "  ", String(repeating: "x", count: 41)] { XCTAssertThrowsError(try m.enregistrer(Marque(nom: nom, symbole: .etoile, couleur: "#000000"))) }
        try m.supprimer(marque: idee.id); XCTAssertEqual(sur("Deux"), ["important"])
        XCTAssertThrowsError(try m.supprimer(marque: "important")); XCTAssertThrowsError(try m.supprimer(marque: idee.id))
        for k in 1..<Marque.maximum { try m.enregistrer(Marque(nom: "Marque \(k)", symbole: .etoile, couleur: "#000000")) }
        XCTAssertThrowsError(try m.enregistrer(Marque(nom: "Une de trop", symbole: .etoile, couleur: "#000000")))
    }
    func testLesMarquesSuiventLaCopieLaReunionEtLeRecommencement() throws {
        try m.basculer(marque: "important", sur: ids["Un"]!); try m.basculer(marque: "nonApplicable", sur: ids["Deux"]!)
        let copie = try XCTUnwrap(try m.dupliquer(f))
        XCTAssertEqual(m.biblio.descendants(copie).map { m.biblio.marques(de: $0.id).map(\.id) }, [[], ["important"], ["nonApplicable"], []])
        try m.recommencer(f); XCTAssertEqual(m.biblio.marquesPosees(f).count, 2)
        try m.fusionner(ids["Un"]!, dans: ids["Deux"]!); XCTAssertEqual(sur("Deux"), ["important", "nonApplicable"])
        try m.supprimer(element: ids["Deux"]!); XCTAssertEqual(m.biblio.marquesPosees(f), []); XCTAssertEqual(m.biblio.marquesPosees(copie).count, 2)
    }
    func testGardeesApresFermeture() throws {
        let chemin = NSTemporaryDirectory() + UUID().uuidString + ".sqlite"
        try m.basculer(marque: "important", sur: ids["Trois"]!); try m.sauvegarder(vers: chemin)
        XCTAssertEqual(try Magasin(chemin: chemin).biblio.marques(de: ids["Trois"]!).map(\.id), ["important"])
    }
}
