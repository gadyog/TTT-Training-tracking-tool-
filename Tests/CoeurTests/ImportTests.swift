import XCTest
@testable import Coeur

let exemples = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Exemples")

final class ImportTests: XCTestCase {
    func arbre(_ p: ProgrammeImporte) -> [String] { p.plat.map { String(repeating: "  ", count: $0.niveau) + $0.noeud.type.rawValue + " " + $0.noeud.titre + ($0.noeud.doute == nil ? "" : " ?") + ($0.noeud.duree > 0 ? " [\(Duree.texte($0.noeud.duree))]" : "") } }
    func texte(_ s: String, md: Bool = false) -> ProgrammeImporte { AnalyseurLocal.analyser(Lecteurs.texte(s, markdown: md)) }

    let attendu = [
        "chapitre Python fondamental", "  sousChapitre Variables", "  sousChapitre Types de données", "  sousChapitre Conditions", "  sousChapitre Boucles", "  sousChapitre Fonctions",
        "  exercice Manipulation des variables", "  exercice Conditions", "  exercice Mini-projet Python",
        "chapitre Programmation orientée objet", "  sousChapitre Classes", "  sousChapitre Objets", "  sousChapitre Constructeurs", "  sousChapitre Héritage", "  sousChapitre Polymorphisme"]

    func testExempleDuCahierDesCharges() throws {
        let s = try String(contentsOf: exemples.appendingPathComponent("exemple.txt"), encoding: .utf8)
        let p = texte(s)
        XCTAssertEqual(p.titre, "Intelligence artificielle"); XCTAssertEqual(arbre(p), attendu); XCTAssertEqual(p.ignorees, [])
        // Un PDF perd les retraits : même résultat attendu.
        XCTAssertEqual(arbre(texte(s.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n"))), attendu)
    }
    func testSommairePuisCorpsSansDoublon() {
        let p = texte("""
        Chapitre 1 : Bases ............ 3
        1.1 Variables ....... 4
        Chapitre 2 : Objets ........... 9
        Chapitre 1 : Bases
        Le chapitre 1 explique les variables et ce qu'elles contiennent.
        1.1 Variables
        Chapitre 3 montrera comment les protéger.
        1.2 Boucles
        Chapitre 2 : Objets
        2.1 Classes
        """)
        XCTAssertEqual(arbre(p), ["chapitre Bases", "  sousChapitre Variables", "  sousChapitre Boucles", "chapitre Objets", "  sousChapitre Classes"])
        XCTAssertEqual(p.ignorees.count, 2)
    }
    func testModulesDureesEtActivites() {
        let p = texte("""
        Module 1 : Socle
        Chapitre 1 : Git (2 h)
        1.1 Branches - 45 min
        1.1.1 Fusion
        TP 1 : Créer un dépôt
        Quiz : Vérifier ses acquis
        Module 2 : Suite
        Chapitre 2 : API
        Projet : Mon API (1h30)
        """)
        XCTAssertEqual(arbre(p), ["module Socle", "  chapitre Git [2 h]", "    sousChapitre Branches [45 min]", "      lecon Fusion", "    travauxPratiques Créer un dépôt", "    evaluation Vérifier ses acquis", "module Suite", "  chapitre API", "    projet Mon API [1 h 30]"])
    }
    func testAmbiguSignale() {
        XCTAssertTrue(texte("1. Préparer\n2. Construire\n3. Livrer").doutes.count == 3)
        let p = texte("Python\n    Variables\n    Boucles\nObjet\n    Classes")
        XCTAssertEqual(arbre(p), ["chapitre Python ?", "  sousChapitre Variables ?", "  sousChapitre Boucles ?", "chapitre Objet ?", "  sousChapitre Classes ?"])
        XCTAssertEqual(texte("Chapitre 1 : A\nChapitre 1 : B").doutes.count, 1)
        XCTAssertEqual(texte("Chapitre 1 : A\n3.1 Perdu").doutes.count, 1)
        // De la prose ne devient jamais un chapitre.
        let prose = texte("Bonjour à tous\nVoici un courrier sans programme.\nMerci")
        XCTAssertEqual(prose.nombre, 0); XCTAssertEqual(prose.ignorees.count, 3)
    }
    func testMarkdown() {
        let p = texte("""
        ---
        auteur: moi
        ---
        # Ma formation
        ## 1. Les bases (3 h)
        ### Variables
        Un paragraphe de texte ordinaire, qui explique des choses sans être un titre du tout.
        ```
        # commentaire
        ```
        ### Exercice : **Calculer** une charge
        ## 2. La suite
        - [ ] Relire
        """, md: true)
        XCTAssertEqual(p.titre, "Ma formation")
        XCTAssertEqual(arbre(p), ["chapitre Les bases [3 h]", "  sousChapitre Variables", "  exercice Calculer une charge", "chapitre La suite", "  sousChapitre Relire ?"])
    }
    func testTableauMarkdown() {
        let p = texte("| N° | Chapitre | Durée |\n|---|---|---|\n| 00A | Python | 4 h |\n| 01 | Objet | 1h30 |", md: true)
        XCTAssertEqual(arbre(p), ["chapitre Python [4 h]", "chapitre Objet [1 h 30]"])
    }
    func testWord() throws {
        let p = AnalyseurLocal.analyser(try Lecteurs.docx(Data(contentsOf: exemples.appendingPathComponent("exemple.docx"))))
        XCTAssertEqual(arbre(p), ["module Bases", "  chapitre Lire des données [2 h]", "    sousChapitre Moyenne ?", "  chapitre Graphiques", "    travauxPratiques Premier graphique", "module Décider", "  chapitre Tests"])
    }
    func testExcel() throws {
        let p = AnalyseurLocal.analyser(try Lecteurs.xlsx(Data(contentsOf: exemples.appendingPathComponent("exemple.xlsx"))))
        XCTAssertEqual(arbre(p), ["module Bases", "  chapitre Variables", "    lecon Types [45 min]", "    lecon Texte", "      exercice Convertir un prix [30 min]", "  chapitre Boucles", "    lecon For [1 h]", "module Objet", "  chapitre Classes"])
    }
    func testFichierAbime() {
        XCTAssertThrowsError(try Lecteurs.docx(Data("pas un zip".utf8)))
        XCTAssertThrowsError(try Inflate.decompresser([0xFF, 0x00, 0x12], limite: 100))
        var d = try! Data(contentsOf: exemples.appendingPathComponent("exemple.docx")); d.removeSubrange(200..<900)
        XCTAssertThrowsError(try Lecteurs.docx(d))
    }
    func testFormationFournie() throws {
        let u = exemples.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ressources/formation-ai-delivery-lead.json")
        guard case .programme(let p) = try LecteurJSON.lire(Data(contentsOf: u)) else { return XCTFail() }
        XCTAssertEqual(p.noeuds.count, 5); XCTAssertEqual(p.plat.filter { $0.noeud.type == .chapitre }.count, 17)
        XCTAssertEqual(p.plat.filter { $0.noeud.type == .chapitre }.reduce(0) { $0 + $1.noeud.duree }, 88.5 * 3600)
    }
    func testObjectifsTagsEtDoublons() async throws {
        let p = try await AnalyseurLocal().analyser(Lecteurs.texte("Formation : IA\nObjectifs :\n- Lire du code\n- Piloter\nChapitre 1 : Python\n1.1 Listes\n1.2 Listes\nChapitre 2 : Python\nExercice 1 : Tri"))
        XCTAssertEqual(p.objectif, "Lire du code\nPiloter"); XCTAssertEqual(p.doutes.count, 2)
        XCTAssertEqual(p.tags, ["Python", "IntelligenceArtificielle"]); XCTAssertEqual(p.plat.last?.noeud.tags, ["Exercice"])
        XCTAssertEqual(Suggestions.tags(pour: "L'art du dessin, safe"), [])
    }
    func testControleIA() throws {
        let source = Lecteurs.texte("Chapitre 1 : Python")
        let p = try ControleIA.lire(reponse: "Voici : {\"titre\":\"X\",\"enfants\":[{\"type\":\"chapitre\",\"titre\":\"Python\"},{\"type\":\"chapitre\",\"titre\":\"Rust\"}]}", source: source)
        XCTAssertEqual(p.doutes.map(\.titre), ["Rust"])
    }
    func testCorrections() {
        var p = texte("Chapitre 1 : A\n1.1 B\n1.2 C\nChapitre 2 : D")
        func id(_ t: String) -> UUID { p.plat.first { $0.noeud.titre == t }!.noeud.id }
        p.imbriquer(id("C")); XCTAssertEqual(p.plat.map(\.niveau), [0, 1, 2, 0])
        p.desimbriquer(id("C")); XCTAssertEqual(p.plat.map(\.niveau), [0, 1, 1, 0])
        p.monter(id("C")); XCTAssertEqual(p.plat.map(\.noeud.titre), ["A", "C", "B", "D"])
        p.fusionnerAvecPrecedent(id("B")); XCTAssertEqual(p.plat.map(\.noeud.titre), ["A", "C / B", "D"])
        p.deplacer(id("D"), dans: id("A")); XCTAssertEqual(p.noeuds.count, 1)
        p.deplacer(id("A"), dans: id("D")); XCTAssertEqual(p.nombre, 3)    // pas de cycle
        p.supprimer(id("A"), garderEnfants: true); XCTAssertEqual(p.noeuds.count, 2)
    }
    func testDurees() {
        for (t, m) in [("1 h 30", 90.0), ("1h30", 90), ("45 min", 45), ("2 heures", 120), ("1,5 h", 90), ("1:30", 90), ("90", 90)] { XCTAssertEqual(Duree.lire(t), m * 60, t) }
        XCTAssertNil(Duree.lire("2 jours")); XCTAssertNil(Duree.lire("abc"))
        XCTAssertEqual(Duree.texte(4.25 * 3600), "4 h 15"); XCTAssertEqual(Duree.texte(3900), "1 h 05"); XCTAssertEqual(Duree.horloge(3661), "01:01:01")
    }
}
