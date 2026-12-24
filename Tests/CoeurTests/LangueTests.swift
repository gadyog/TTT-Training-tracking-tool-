import XCTest
@testable import Coeur

final class LangueTests: XCTestCase {
    private var racine: URL!
    private let livrees = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ressources/Langues", isDirectory: true)
    override func setUpWithError() throws {
        racine = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: racine.appendingPathComponent("livrees"), withIntermediateDirectories: true)
    }
    override func tearDown() { Langue.courante = .francais; try? FileManager.default.removeItem(at: racine) }

    private func ecrire(_ s: String, _ nom: String) throws { try Data(s.utf8).write(to: racine.appendingPathComponent(nom)) }
    private func lire(_ nom: String) throws -> String { try String(contentsOf: racine.appendingPathComponent(nom), encoding: .utf8) }
    private var essai: DossierLangues { DossierLangues(livrees: racine.appendingPathComponent("livrees"), dossier: racine.appendingPathComponent("Langues")) }

    func testLignesDuFichier() {
        let l = Langue(code: "xx", contenu: "\u{FEFF}# note\r\nlangue.nom = Essai\r\nlangue.sens = droite-gauche\na.b = un = deux\\nsuite\nc = \" bord \"\nvide =\nsans signe\na.b = encore\nr = {0} perdu", reference: ["r": "{0} et {1}"])
        XCTAssertEqual(l.nom, "Essai"); XCTAssertTrue(l.droiteAGauche)
        XCTAssertEqual(l.textes, ["a.b": "un = deux\nsuite", "c": " bord "])
        XCTAssertEqual(l.problemes.map(\.ligne), [7, 8, 9])
    }

    func testSecoursEtOrdreDesValeurs() {
        XCTAssertEqual(L("absente", "{0} sur {1} {accolade}", 2, "x{0}"), "2 sur x{0} {accolade}")
        Langue.courante = Langue(code: "xx", contenu: "langue.nom = X\nk = {1}, {0}")
        XCTAssertEqual(L("k", "{0} et {1}", "a", "b"), "b, a")
    }

    /// Les quatre fichiers livrés sont complets : mêmes variables, mêmes repères, aucune ligne ignorée.
    func testLanguesLivrees() throws {
        let d = DossierLangues(livrees: livrees, dossier: racine.appendingPathComponent("Langues"))
        try d.preparer()
        XCTAssertEqual(d.fournies, ["ar", "en", "es", "fr"])
        let l = d.disponibles(), fr = try XCTUnwrap(d.charger("fr"))
        XCTAssertGreaterThan(fr.textes.count, 1000)
        for x in l { XCTAssertEqual(Set(x.textes.keys), Set(fr.textes.keys), x.code); XCTAssertEqual(x.problemes, [], x.code) }
        XCTAssertEqual(l.filter(\.droiteAGauche).map(\.code), ["ar"])
    }

    func testDureesDansChaqueLangue() throws {
        let d = DossierLangues(livrees: livrees, dossier: racine.appendingPathComponent("Langues"))
        for code in d.fournies {
            Langue.courante = try XCTUnwrap(d.charger(code))
            for s in [300.0, 3600, 5400, 45000] { XCTAssertEqual(Duree.lire(Duree.texte(s)), s, "\(code) \(Duree.texte(s))") }
        }
        Langue.courante = try XCTUnwrap(d.charger("ar"))
        XCTAssertEqual(Duree.texte(5400), "1 س 30"); XCTAssertEqual(Duree.lire("٤٥ د"), 2700); XCTAssertEqual(Duree.lire("1 h 30"), 5400)
        XCTAssertEqual(L("commun.supprimer_0", "Supprimer « {0} » ?", "Python"), "هل تريد حذف «\u{2068}Python\u{2069}»؟")
    }

    func testMiseAJourGardeLesTextesModifies() throws {
        try ecrire("langue.nom = Français\na = A1\nb = B1\nretiree = R\n", "livrees/fr.txt")
        try essai.preparer()
        try ecrire("langue.nom = Français\na = Mon A\nb = B1\nretiree = R\nperso = P\n", "Langues/fr.txt")
        try essai.preparer()
        XCTAssertTrue(try lire("Langues/fr.txt").contains("a = Mon A"))
        try ecrire("langue.nom = Français\n## s\na = A2\nb = B2\nc = C2\n", "livrees/fr.txt")
        try essai.preparer()
        XCTAssertEqual(try lire("Langues/fr.txt"), "langue.nom = Français\n## s\na = Mon A\nb = B2\nc = C2\n\nperso = P\n")
        try essai.retablir()
        XCTAssertTrue(try lire("Langues/fr.txt").contains("a = A2"))
        let anciennes = try FileManager.default.contentsOfDirectory(atPath: racine.appendingPathComponent("Langues/Anciennes").path)
        XCTAssertEqual(anciennes.count, 1); XCTAssertTrue(try lire("Langues/Anciennes/" + anciennes[0]).contains("Mon A"))
    }

    func testModelePuisNouvelleLangue() throws {
        let d = DossierLangues(livrees: livrees, dossier: racine.appendingPathComponent("Langues"))
        try d.preparer()
        let modele = d.modele(depuis: "en")
        XCTAssertTrue(modele.contains("commun.annuler = Cancel"))
        try ecrire(modele, "de.txt")
        XCTAssertThrowsError(try d.examiner(racine.appendingPathComponent("de.txt")))          // nom à remplir
        try ecrire(modele.replacingOccurrences(of: "langue.nom = ", with: "langue.nom = Deutsch").replacingOccurrences(of: "langue.region = ", with: "langue.region = de_DE").replacingOccurrences(of: "commun.annuler = Cancel", with: "commun.annuler = Abbrechen").replacingOccurrences(of: "commun.ajouter = Add", with: "commun.ajouter = "), "de.txt")
        let a = try d.examiner(racine.appendingPathComponent("de.txt"))
        XCTAssertEqual(a.langue.problemes, []); XCTAssertEqual(a.traduits, a.total - 1); XCTAssertFalse(a.existe)
        try d.ajouter(a); try d.preparer()
        Langue.courante = try XCTUnwrap(d.charger("de"))
        XCTAssertEqual(L("commun.annuler", "Annuler"), "Abbrechen"); XCTAssertEqual(L("commun.ajouter", "Ajouter"), "Ajouter"); XCTAssertEqual(Langue.courante.region, "de_DE")
        XCTAssertEqual(d.parDefaut(["it-IT", "de-CH", "fr-FR"]), "de"); XCTAssertEqual(d.parDefaut(["ja"]), "fr")
        try ecrire("x", "Mon fichier.txt"); XCTAssertThrowsError(try d.examiner(racine.appendingPathComponent("Mon fichier.txt")))
        try ecrire("langue.nom = Autre\nx = y", "it.txt"); XCTAssertThrowsError(try d.examiner(racine.appendingPathComponent("it.txt")))
    }

    func testStructuresEspagnoleEtArabe() {
        let es = AnalyseurLocal.analyser(["Módulo 1: Bases", "Capítulo 1: Variables", "Capítulo 2: Listas"].map { LigneSource($0) })
        XCTAssertEqual(es.plat.map(\.noeud.type), [.module, .chapitre, .chapitre])
        let ar = AnalyseurLocal.analyser(["الوحدة 1: الأساسيات", "الفصل 1: المتغيرات", "الفصل 2: القوائم"].map { LigneSource($0) })
        XCTAssertEqual(ar.plat.map(\.noeud.type), [.module, .chapitre, .chapitre]); XCTAssertEqual(ar.plat.last?.noeud.titre, "القوائم")
    }
}

final class RecommencerTests: XCTestCase {
    private let c = Calendar.francais
    private func jour(_ n: Int) -> Date { c.date(byAdding: .day, value: n, to: c.startOfDay(for: Date()))! }

    private func magasin() throws -> (Magasin, UUID, UUID) {
        let m = try Magasin(chemin: ":memory:")
        let f = try m.ajouter(ProgrammeImporte(titre: "Python", noeuds: [NoeudImport(type: .chapitre, titre: "Variables", duree: 7200)])); let id = m.biblio.descendants(f)[0].id
        var x = m.biblio.formation(f)!; x.debutPrevu = jour(-20); x.finPrevue = jour(-5); try m.enregistrer(x)
        try m.enregistrer(Session(formationId: f, elementId: id, debut: jour(-10), duree: 3600))
        try m.enregistrer(Session(formationId: f, elementId: id, debut: jour(2), duree: 1800, planifiee: true))
        var e = m.biblio.elements[id]!; e.statut = .terminee; e.progression = 1; e.commentaire = "ok"; e.debutPrevu = jour(-20); e.finPrevue = jour(-18)
        e.fiche.notes = "mes notes"; var t = Fiche.Tache(texte: "faire"); t.faite = true; e.fiche.taches = [t]
        try m.enregistrer(e)
        return (m, f, id)
    }

    func testRemetLeSuiviAZeroEtGardeLeReste() throws {
        let (m, f, id) = try magasin(), autre = try m.ajouter(ProgrammeImporte(titre: "Autre", noeuds: [NoeudImport(type: .chapitre, titre: "Un")]))
        try m.enregistrer(Session(formationId: autre, elementId: nil, debut: jour(-1), duree: 600))
        try m.enregistrer(chrono: Chrono(formationId: f, elementId: id))
        XCTAssertTrue(m.aRecommencer(f))
        try m.recommencer(f)
        let e = m.biblio.elements[id]!, x = m.biblio.formation(f)!, s = m.biblio.sessionsTotales(f)
        XCTAssertEqual(e.statut, .nonCommencee); XCTAssertEqual(e.progression, 0); XCTAssertEqual(e.commentaire, ""); XCTAssertNil(e.debutReel); XCTAssertNil(e.finReelle)
        XCTAssertEqual(e.titre, "Variables"); XCTAssertEqual(e.dureeEstimee, 7200); XCTAssertEqual(e.fiche.notes, "mes notes"); XCTAssertEqual(e.fiche.taches.map(\.faite), [false])
        XCTAssertEqual(x.statut, .nonCommencee); XCTAssertNil(x.debutReel)
        // Le plan commençait il y a 20 jours : il repart aujourd'hui, session planifiée comprise.
        XCTAssertEqual(x.debutPrevu, jour(0)); XCTAssertEqual(x.finPrevue, jour(15)); XCTAssertEqual(e.finPrevue, jour(2))
        XCTAssertEqual(s.map(\.planifiee), [true]); XCTAssertEqual(s[0].debut, jour(22))
        XCTAssertNil(m.chrono); XCTAssertEqual(m.biblio.synthese(f).temps, 0); XCTAssertFalse(m.aRecommencer(f))
        XCTAssertEqual(m.biblio.synthese(autre).temps, 600)
    }

    func testChoixDesDatesEtDesNotes() throws {
        var (m, f, id) = try magasin(); var o = Magasin.Recommencement(); o.dates = .garder; o.decocherTaches = false
        try m.recommencer(f, o)
        XCTAssertEqual(m.biblio.formation(f)!.debutPrevu, jour(-20)); XCTAssertEqual(m.biblio.sessionsTotales(f).map(\.debut), [jour(2)]); XCTAssertEqual(m.biblio.elements[id]!.fiche.taches.map(\.faite), [true])
        (m, f, id) = try magasin(); o.dates = .effacer; o.effacerNotes = true
        try m.recommencer(f, o)
        XCTAssertNil(m.biblio.formation(f)!.debutPrevu); XCTAssertNil(m.biblio.elements[id]!.finPrevue); XCTAssertTrue(m.biblio.sessionsTotales(f).isEmpty); XCTAssertEqual(m.biblio.elements[id]!.fiche.notes, "")
    }

    /// Le fichier écrit avant la remise à zéro redonne la formation et ses sessions.
    func testLeSuiviPrecedentSeReimporte() throws {
        let (m, f, _) = try magasin(), avant = try m.exporter(f)
        try m.recommencer(f)
        guard case .export(let x) = try LecteurJSON.lire(avant) else { return XCTFail() }
        let n = try m.reimporter(x)
        XCTAssertEqual(m.biblio.synthese(n).temps, 3600); XCTAssertEqual(m.biblio.synthese(f).temps, 0)
    }
}
