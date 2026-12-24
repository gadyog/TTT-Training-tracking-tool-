import XCTest
@testable import Coeur

final class MagasinTests: XCTestCase {
    var chemin = "", m: Magasin!
    override func setUpWithError() throws { chemin = NSTemporaryDirectory() + UUID().uuidString + ".sqlite"; m = try Magasin(chemin: chemin) }
    func jour(_ j: Int, _ mois: Int = 1, _ an: Int = 2027, h: Int = 10) -> Date { Calendar.francais.date(from: DateComponents(year: an, month: mois, day: j, hour: h))! }

    /// Formation > Python fondamental > (Les variables, Exercice)
    func semer() throws -> (f: UUID, ch: UUID, sc: UUID, ex: UUID) {
        let f = Formation(titre: "IA"); try m.enregistrer(f)
        let ch = Element(formationId: f.id, type: .chapitre, titre: "Python fondamental"); try m.enregistrer(ch)
        let sc = Element(formationId: f.id, parentId: ch.id, type: .sousChapitre, titre: "Les variables"); try m.enregistrer(sc)
        let ex = Element(formationId: f.id, parentId: ch.id, type: .exercice, titre: "Exercice 1"); try m.enregistrer(ex)
        return (f.id, ch.id, sc.id, ex.id)
    }

    func testExempleDesTroisSessions() throws {
        let s = try semer()
        for (d, min, n) in [(5, 90.0, "Lecture et compréhension."), (6, 45, "Exercices pratiques."), (8, 120, "Révision et mini-projet.")] {
            try m.enregistrer(Session(formationId: s.f, elementId: s.sc, debut: jour(d), duree: min * 60, note: n))
        }
        let x = m.biblio.synthese(s.sc)
        XCTAssertEqual(Duree.texte(x.temps), "4 h 15"); XCTAssertEqual(x.nbSessions, 3)
        XCTAssertEqual(x.premiere, jour(5)); XCTAssertEqual(x.derniere, jour(8))
        XCTAssertEqual(m.biblio.elements[s.sc]?.statut, .enCours); XCTAssertEqual(m.biblio.formation(s.f)?.statut, .enCours)
    }
    func testAucunDoubleComptage() throws {
        let s = try semer()
        for (e, min) in [(s.sc, 30.0), (s.ex, 20), (s.ch, 10), (nil as UUID?, 5)] { try m.enregistrer(Session(formationId: s.f, elementId: e, debut: jour(5), duree: min * 60)) }
        XCTAssertEqual(m.biblio.synthese(s.ch).temps, 60 * 60); XCTAssertEqual(m.biblio.synthese(s.ch).tempsDirect, 600)
        XCTAssertEqual(m.biblio.synthese(s.f).temps, 65 * 60); XCTAssertEqual(m.biblio.temps(), 65 * 60); XCTAssertEqual(m.biblio.synthese(s.f).nbSessions, 4)
        // Une session planifiée ne compte pas avant d'être réalisée.
        var p = Session(formationId: s.f, elementId: s.sc, debut: jour(9), duree: 3600, planifiee: true); try m.enregistrer(p)
        XCTAssertEqual(m.biblio.temps(), 65 * 60)
        p.planifiee = false; try m.enregistrer(p); XCTAssertEqual(m.biblio.temps(), 125 * 60)
        try m.supprimer(session: p.id); XCTAssertEqual(m.biblio.temps(), 65 * 60)
        // Tag posé à la fois sur le chapitre et le sous-chapitre : chaque session compte une fois.
        let t = m.biblio.tags[0].id
        try m.definirTags([t], sur: s.ch); try m.definirTags([t], sur: s.sc)
        XCTAssertEqual(m.biblio.temps(tag: t), 60 * 60)
    }
    func testValidationToujoursExplicite() throws {
        let s = try semer()
        // Ni une session, ni 100 %, ni la fin des sous-éléments ne terminent quoi que ce soit.
        try m.enregistrer(Session(formationId: s.f, elementId: s.ex, debut: jour(5), duree: 3600))
        XCTAssertEqual(m.biblio.elements[s.ex]?.statut, .enCours); XCTAssertEqual(m.biblio.synthese(s.ex).progression, 0)
        var x = m.biblio.elements[s.ex]!; x.progression = 1; try m.enregistrer(x)
        XCTAssertEqual(m.biblio.elements[s.ex]?.statut, .enCours); XCTAssertEqual(m.biblio.synthese(s.ch).progression, 0.5)
        x = m.biblio.elements[s.ex]!; x.statut = .terminee; try m.enregistrer(x)
        XCTAssertNotNil(m.biblio.elements[s.ex]?.finReelle)
        var e = m.biblio.elements[s.sc]!; e.statut = .terminee; try m.enregistrer(e)
        XCTAssertEqual(m.biblio.elements[s.sc]?.progression, 1); XCTAssertEqual(m.biblio.synthese(s.ch).progression, 1)
        XCTAssertEqual(m.biblio.elements[s.ch]?.statut, .enCours); XCTAssertEqual(m.biblio.formation(s.f)?.statut, .enCours)
        // Rouvrir un exercice rouvre le chapitre terminé.
        var c = m.biblio.elements[s.ch]!; c.statut = .terminee; try m.enregistrer(c)
        e = m.biblio.elements[s.sc]!; e.progression = 0.4; try m.enregistrer(e)
        XCTAssertEqual(m.biblio.elements[s.sc]?.statut, .enCours); XCTAssertNil(m.biblio.elements[s.sc]?.finReelle)
        XCTAssertEqual(m.biblio.elements[s.ch]?.statut, .enCours); XCTAssertEqual(m.biblio.synthese(s.ch).progression, 0.7, accuracy: 0.001)
        // Terminer un chapitre seul laisse sa progression réelle ; avec son contenu, tout est à 100 %.
        c = m.biblio.elements[s.ch]!; c.statut = .terminee; try m.enregistrer(c)
        XCTAssertEqual(m.biblio.elements[s.sc]?.statut, .enCours); XCTAssertEqual(m.biblio.synthese(s.ch).progression, 0.7, accuracy: 0.001)
        c = m.biblio.elements[s.ch]!; try m.enregistrer(c, terminerContenu: true)
        XCTAssertEqual(m.biblio.elements[s.sc]?.statut, .terminee); XCTAssertEqual(m.biblio.synthese(s.ch).progression, 1)
        // Un élément abandonné sort du calcul.
        x = m.biblio.elements[s.ex]!; x.statut = .abandonnee; try m.enregistrer(x); XCTAssertEqual(m.biblio.synthese(s.ch).progression, 1)
    }
    func testPonderation() throws {
        let s = try semer()
        var e = m.biblio.elements[s.sc]!; e.progression = 1; try m.enregistrer(e)
        XCTAssertEqual(m.biblio.synthese(s.ch).progression, 0.5)          // sans durée : parts égales
        e = m.biblio.elements[s.sc]!; e.dureeEstimee = 3 * 3600; try m.enregistrer(e)
        XCTAssertEqual(m.biblio.synthese(s.ch).progression, 0.5)          // une durée manque encore
        var x = m.biblio.elements[s.ex]!; x.dureeEstimee = 3600; try m.enregistrer(x)
        XCTAssertEqual(m.biblio.synthese(s.ch).progression, 0.75)
    }
    func testValidationDatesDureesDoublons() throws {
        let s = try semer()
        var e = m.biblio.elements[s.sc]!; e.debutPrevu = jour(9); e.finPrevue = jour(5)
        XCTAssertThrowsError(try m.enregistrer(e)); XCTAssertNil(m.biblio.elements[s.sc]?.finPrevue)
        let x = Session(formationId: s.f, elementId: s.sc, debut: jour(5), duree: 3600); try m.enregistrer(x)
        XCTAssertThrowsError(try m.enregistrer(Session(formationId: s.f, elementId: s.sc, debut: jour(5), duree: 3600)))
        XCTAssertThrowsError(try m.enregistrer(Session(formationId: s.f, elementId: s.sc, debut: jour(6), duree: 0)))
        try m.enregistrer(x)       // modifier la même session reste permis
        XCTAssertEqual(m.biblio.chevauchements(Session(formationId: s.f, elementId: s.ex, debut: jour(5) + 1800, duree: 60)).count, 1)
        XCTAssertEqual(m.biblio.chevauchements(Session(formationId: s.f, elementId: s.ex, debut: jour(5) + 3600, duree: 60)).count, 0)
    }
    func testFicheRechercheEtFiltres() throws {
        let s = try semer()
        var e = m.biblio.elements[s.sc]!; e.fiche.notes = "# Notes\nUne étiquette, pas une boîte"; e.fiche.aReviser = "Copie de liste"; e.fiche.taches = [.init(texte: "Relire")]; e.fiche.liens = [.init(titre: "Doc", adresse: "https://docs.python.org")]
        e.finPrevue = jour(4); try m.enregistrer(e)
        m = try Magasin(chemin: chemin); XCTAssertEqual(m.biblio.elements[s.sc], e)
        func cherche(_ f: (inout Criteres) -> Void) -> [String] { var c = Criteres(); f(&c); return m.biblio.rechercher(c, le: jour(9)).map(\.titre) }
        XCTAssertEqual(cherche { $0.texte = "ETIQUETTE" }, ["Les variables"]); XCTAssertEqual(cherche { $0.texte = "sous-chapitre" }, ["Les variables"])
        XCTAssertEqual(m.biblio.rechercher({ var c = Criteres(); c.texte = "boite"; return c }())[0].extrait, "Une étiquette, pas une boîte")
        XCTAssertEqual(cherche { $0.aReviser = true; $0.enRetard = true }, ["Les variables"]); XCTAssertEqual(cherche { $0.aReviser = true; $0.prioritaires = true }, [])
        let t = m.biblio.tags.first { $0.nom == "Prioritaire" }!; try m.definirTags([t.id], sur: s.ex)
        XCTAssertEqual(cherche { $0.prioritaires = true }, ["Exercice 1"]); XCTAssertEqual(cherche { $0.texte = "prioritaire" }, ["Exercice 1"])
        XCTAssertEqual(cherche { $0.statuts = [.nonCommencee]; $0.types = [.chapitre] }, ["Python fondamental"])
        try m.enregistrer(Session(formationId: s.f, elementId: s.ex, debut: jour(20), duree: 60)); XCTAssertEqual(cherche { $0.du = jour(20); $0.au = jour(20) }, ["Exercice 1"])
    }
    func testDoublonsFusionEtPropositions() throws {
        let s = try semer()
        let d = Element(formationId: s.f, parentId: s.ch, type: .sousChapitre, titre: "Les Variables "); try m.enregistrer(d)
        try m.enregistrer(Session(formationId: s.f, elementId: d.id, debut: jour(5), duree: 60)); try m.enregistrer(Session(formationId: s.f, elementId: s.sc, debut: jour(6), duree: 120))
        let p = m.biblio.propositions(s.f)
        XCTAssertEqual(p.map(\.action), [.fusionner(source: d.id, cible: s.sc), .tagger(s.ch, "Python")])
        for x in p { try m.appliquer(x) }
        XCTAssertNil(m.biblio.elements[d.id]); XCTAssertEqual(m.biblio.synthese(s.sc).temps, 180); XCTAssertEqual(m.biblio.synthese(s.f).temps, 180)
        XCTAssertEqual(m.biblio.tags(de: s.ch).map(\.nom), ["Python"]); XCTAssertEqual(m.biblio.propositions(s.f), [])
    }
    func testBilan() throws {
        let s = try semer()
        for d in [4, 5, 6, 9, 10] { try m.enregistrer(Session(formationId: s.f, elementId: s.sc, debut: jour(d), duree: 3600)) }
        let b = m.biblio.bilan(depuis: nil, le: jour(11))
        XCTAssertEqual(b.serie, 2); XCTAssertEqual(b.record, 3); XCTAssertEqual(b.joursActifs, 5); XCTAssertEqual(b.moyenneParSession, 3600); XCTAssertEqual(b.parJourSemaine, [3600, 3600, 3600, 0, 0, 3600, 3600])
        XCTAssertEqual(m.biblio.bilan(depuis: jour(9), le: jour(11)).temps, 7200)
    }
    func testClasseurExcel() throws {
        let s = try semer(); try m.enregistrer(Session(formationId: s.f, elementId: s.sc, debut: jour(5), duree: 5400, note: "a < b & \"c\""))
        let d = m.biblio.classeurExcel(); if let u = ProcessInfo.processInfo.environment["ESSAI_XLSX"] { try d.write(to: URL(fileURLWithPath: u)) }
        let l = try Lecteurs.xlsx(d).compactMap(\.cellules); XCTAssertTrue(l.contains { $0.contains("a < b & \"c\"") && $0.contains("1.5") })
    }
    func testSauvegardeEtRestauration() throws {
        let s = try semer(), fm = FileManager.default, dossier = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
        let pieces = dossier.appendingPathComponent("Pieces"); try fm.createDirectory(at: pieces.appendingPathComponent("a"), withIntermediateDirectories: true)
        try Data("plan".utf8).write(to: pieces.appendingPathComponent("a/plan.txt"))
        try m.enregistrer(Session(formationId: s.f, elementId: s.sc, debut: jour(5), duree: 60))
        let sv = dossier.appendingPathComponent("s.learningtrack")
        XCTAssertEqual(try Sauvegarde.creer(m, pieces: pieces, vers: sv).fichiers.count, 2); let avant = m.biblio
        try m.supprimer(formation: s.f); try fm.removeItem(at: pieces); m = nil
        try Sauvegarde.restaurer(sv, base: URL(fileURLWithPath: chemin), pieces: pieces); m = try Magasin(chemin: chemin)
        XCTAssertEqual(m.biblio.elements, avant.elements); XCTAssertEqual(m.biblio.sessions, avant.sessions); XCTAssertEqual(try String(contentsOf: pieces.appendingPathComponent("a/plan.txt"), encoding: .utf8), "plan")
        // Une sauvegarde altérée est refusée, et les données actuelles restent intactes.
        try Data("plaN".utf8).write(to: sv.appendingPathComponent("Pieces/a/plan.txt")); m = nil
        XCTAssertThrowsError(try Sauvegarde.restaurer(sv, base: URL(fileURLWithPath: chemin), pieces: pieces))
        m = try Magasin(chemin: chemin); XCTAssertEqual(m.biblio.elements.count, 3)
        XCTAssertThrowsError(try Sauvegarde.verifier(dossier))
    }
    func testMigrationDepuisLaVersion1() throws {
        let s = try semer(); m = nil
        let b = try BaseSQLite(chemin: chemin); try retirerVersion3(b); try b.executer("ALTER TABLE elements DROP COLUMN fiche"); try b.executer("PRAGMA user_version = 1")
        m = try Magasin(chemin: chemin); XCTAssertEqual(m.biblio.elements.count, 3); XCTAssertTrue(m.biblio.elements[s.sc]!.fiche.estVide)
    }
    func testGrosVolume() throws {
        var p = ProgrammeImporte(titre: "Gros")
        p.noeuds = (0..<100).map { c in NoeudImport(type: .chapitre, titre: "Chapitre \(c)", enfants: (0..<29).map { NoeudImport(type: .lecon, titre: "Leçon \(c).\($0)") }) }
        let f = try m.ajouter(p), e = m.biblio.descendants(f)
        try m.enregistrer(sessions: (0..<3000).map { Session(formationId: f, elementId: e[$0 % e.count].id, debut: jour(1) + Double($0) * 600, duree: 300) })
        let t = Date(); var x = e[50]; x.titre = "Renommé"; try m.enregistrer(x)
        print("Une modification avec 3000 éléments et 3000 sessions : \(Int(Date().timeIntervalSince(t) * 1000)) ms")
        XCTAssertEqual(m.biblio.synthese(f).temps, 900_000)
    }
    func testEstimationEtRetards() throws {
        let s = try semer()
        var e = m.biblio.elements[s.sc]!; e.dureeEstimee = 7200; e.finPrevue = jour(5); try m.enregistrer(e)
        var x = m.biblio.elements[s.ex]!; x.dureeEstimee = 3600; try m.enregistrer(x)
        try m.enregistrer(Session(formationId: s.f, elementId: s.sc, debut: jour(4), duree: 1800))
        XCTAssertEqual(m.biblio.synthese(s.f).estimee, 10800); XCTAssertEqual(m.biblio.synthese(s.f).restante, 9000)
        XCTAssertEqual(m.biblio.retards(le: jour(5, h: 23)).count, 0); XCTAssertEqual(m.biblio.retards(le: jour(6, h: 0)).map(\.id), [s.sc])
        XCTAssertEqual(m.biblio.echeances(apres: jour(5, h: 23)).map(\.id), [s.sc])
        try m.archiver(s.f, true); XCTAssertEqual(m.biblio.retards(le: jour(9)).count, 0)
    }
    func testPersistanceDuplicationSuppression() throws {
        let s = try semer(), t = m.biblio.tags[0].id
        try m.definirTags([t], sur: s.sc); try m.enregistrer(Session(formationId: s.f, elementId: s.sc, debut: jour(5), duree: 60))
        let avant = m.biblio
        m = try Magasin(chemin: chemin)
        XCTAssertEqual(m.biblio.formations, avant.formations); XCTAssertEqual(m.biblio.elements, avant.elements); XCTAssertEqual(m.biblio.sessions, avant.sessions); XCTAssertEqual(m.biblio.tags.count, 16)
        let c = try m.dupliquer(s.f)!
        XCTAssertEqual(m.biblio.descendants(c).map(\.titre), ["Python fondamental", "Les variables", "Exercice 1"]); XCTAssertEqual(m.biblio.synthese(c).temps, 0)
        XCTAssertEqual(m.biblio.cibles(tag: t).elements.count, 2)
        try m.supprimer(formation: s.f)
        XCTAssertEqual(m.biblio.formations.count, 1); XCTAssertEqual(m.biblio.sessions.count, 0); XCTAssertEqual(m.biblio.elements.count, 3); XCTAssertEqual(m.biblio.liens.count, 1)
    }
    func testExportReimport() throws {
        let s = try semer(); try m.definirTags([m.biblio.tags[1].id], sur: s.ch); try m.enregistrer(Session(formationId: s.f, elementId: s.sc, debut: jour(5), duree: 60, note: "=1+1"))
        guard case .export(let x) = try LecteurJSON.lire(m.exporter(s.f)) else { return XCTFail() }
        let n = try m.reimporter(x)
        XCTAssertEqual(m.biblio.synthese(n).temps, 60); XCTAssertEqual(m.biblio.tags(de: m.biblio.enfants(n)[0].id).count, 1); XCTAssertEqual(m.biblio.formations.count, 2)
        XCTAssertTrue(m.journalCSV().contains("05/01/2027;10:00;1;\"IA\";\"Python fondamental > Les variables\";\"'=1+1\""))
        let copie = chemin + ".copie"; try m.sauvegarder(vers: copie); XCTAssertEqual(try Magasin(chemin: copie).biblio.elements.count, 6)
    }
    func testDeplacement() throws {
        let s = try semer()
        try m.deplacer(s.ex, sous: s.ch, position: 0); XCTAssertEqual(m.biblio.enfants(s.ch).map(\.id), [s.ex, s.sc])
        try m.deplacer(s.ch, sous: s.sc, position: 0); XCTAssertNil(m.biblio.elements[s.ch]!.parentId)   // cycle refusé
        try m.deplacer(s.ex, sous: nil, position: 0); XCTAssertEqual(m.biblio.enfants(s.f).map(\.id), [s.ex, s.ch])
    }
    func testPlanification() throws {
        let s = try semer()
        var c = m.biblio.elements[s.ch]!; c.dureeEstimee = 7 * 3600; try m.enregistrer(c)
        let d = Element(formationId: s.f, type: .chapitre, titre: "Sans durée"); try m.enregistrer(d)
        XCTAssertEqual(try m.planifier(s.f, debut: jour(4), heuresParSemaine: 7).map(\.id), [d.id])
        let j = Calendar.francais.startOfDay(for: jour(4))
        XCTAssertEqual(m.biblio.elements[s.ch]?.debutPrevu, j); XCTAssertEqual(m.biblio.elements[s.ch]?.finPrevue, Calendar.francais.startOfDay(for: jour(10)))
        try m.decaler(s.f, jours: 3); XCTAssertEqual(m.biblio.elements[s.ch]?.debutPrevu, Calendar.francais.startOfDay(for: jour(7))); XCTAssertEqual(m.biblio.formation(s.f)?.debutPrevu, Calendar.francais.startOfDay(for: jour(7)))
        try m.enregistrer(Session(formationId: s.f, elementId: s.sc, debut: jour(12), duree: 60, planifiee: true))
        try m.decalerPlanifiees(formation: nil, aPartirDe: jour(1), jours: 2); XCTAssertEqual(m.biblio.sessions[0].debut, jour(14))
    }
    func testChrono() throws {
        let t0 = jour(5); var c = Chrono(formationId: UUID(), elementId: nil, maintenant: t0)
        c.pause(a: t0 + 60); XCTAssertEqual(c.duree(a: t0 + 600), 60)
        c.reprendre(a: t0 + 600); XCTAssertEqual(c.duree(a: t0 + 630), 90)
        c.vuA = t0 + 620; try m.enregistrer(chrono: c); XCTAssertEqual(try Magasin(chemin: chemin).chrono, c)
        c.recuperer(); XCTAssertEqual(c.duree(a: t0 + 9999), 80); XCTAssertFalse(c.enMarche)
        try m.enregistrer(chrono: nil); XCTAssertNil(m.chrono)
    }
    func testTagsEtSemaines() throws {
        XCTAssertThrowsError(try m.enregistrer(Tag(nom: "# python", couleur: "#000000"))); XCTAssertThrowsError(try m.enregistrer(Tag(nom: " # ", couleur: "#000000")))
        try m.enregistrer(Tag(nom: "mon tag", couleur: "#000000")); XCTAssertTrue(m.biblio.tags.contains { $0.nom == "monTag" })
        let s = try semer(); try m.enregistrer(Session(formationId: s.f, elementId: nil, debut: jour(3), duree: 60)); try m.enregistrer(Session(formationId: s.f, elementId: nil, debut: jour(4), duree: 120))
        XCTAssertEqual(m.biblio.tempsParSemaine(nombre: 3, jusque: jour(5)).map(\.temps), [0, 60, 120])   // dimanche 3, lundi 4
    }
}
