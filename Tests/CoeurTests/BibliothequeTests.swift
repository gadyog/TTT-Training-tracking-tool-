import XCTest
@testable import Coeur

/// Remet une base dans l'état de la 1.1.
func retirerVersion3(_ b: BaseSQLite) throws {
    for t in ["historique", "sources", "rattachements", "pages", "conversations", "documents", "brouillons", "usages_ia"] { try b.executer("DROP TABLE \(t)") }
    try b.executer("ALTER TABLE formations DROP COLUMN suivie"); try b.executer("ALTER TABLE elements DROP COLUMN numero")
}

final class BibliothequeTests: XCTestCase {
    var chemin = "", m: Magasin!
    override func setUpWithError() throws { chemin = NSTemporaryDirectory() + UUID().uuidString + ".sqlite"; m = try Magasin(chemin: chemin) }
    /// Range un document fictif : une chaîne par page.
    func document(_ nom: String, _ pages: [String]) throws -> DocumentSource {
        let d = DocumentSource(nom: nom + ".pdf", taille: pages.joined().utf8.count, controle: CRC32.calculer(Data(pages.joined().utf8)), pages: pages.count)
        try m.enregistrer(document: d, pages: pages.enumerated().map { i, t in
            let o = Origine(document: d.id, page: i + 1)
            return PageTexte(origine: o, lignes: Lecteurs.texte(t).map { var l = $0; l.origine = o; return l })
        })
        return d
    }
    func analyser(_ docs: [DocumentSource], cible: UUID? = nil) throws -> BrouillonImport {
        var b = BrouillonImport(formationCible: cible); b.definir(documents: docs.map(\.id))
        b.decouper(try docs.map { try m.pages($0.id) }, capacite: .max)
        for i in b.lots.indices { b.lots[i].programme = AnalyseurLocal.analyserDocument(try m.pages(b.lots[i].document).flatMap(\.lignes)) }
        b.conclure(noms: Dictionary(uniqueKeysWithValues: docs.map { ($0.id, String($0.nom.dropLast(4))) }), existant: cible.flatMap { m.biblio.programme($0) })
        return b
    }
    func arbre(_ p: ProgrammeImporte?) -> [String] { p?.plat.map { String(repeating: "  ", count: $0.niveau) + $0.noeud.libelleComplet } ?? [] }
    var troisPDF: [(String, [String])] { [
        ("python", ["CHAPITRE 1 - PYTHON\n1.1 Variables\nTexte courant qui explique longuement les variables et leur usage.", "1.2 Boucles\nExercice 1 : Compter"]),
        ("poo", ["Module II : Programmation orientée objet\n2.1 Classes", "2.2 Héritage\nTP 1 : Modéliser une banque"]),
        ("ml", ["Partie 3 - Machine Learning\n3.1 Régression\nProjet : Prédire un prix"]),
    ] }

    /// L'exemple du cahier des charges : trois conventions de titres, une hiérarchie cohérente.
    func testTroisStructuresDifferentes() throws {
        let docs = try troisPDF.map { try document($0.0, $0.1) }
        let b = try analyser(docs)
        XCTAssertEqual(arbre(b.resultat), ["Module 1 : Python", "  1.1 Variables", "  1.2 Boucles", "  Exercice 1 : Compter", "Module 2 : Programmation orientée objet", "  2.1 Classes", "  2.2 Héritage", "  Travaux pratiques 1 : Modéliser une banque", "Module 3 : Machine Learning", "  3.1 Régression", "  Projet Prédire un prix"].map { $0.replacingOccurrences(of: "Projet Prédire", with: "Prédire") })
        // Chaque changement est décrit, sourcé, justifié ; l'original reste lisible.
        let t = b.modifications.first { $0.nature == .titre && $0.propose == "Python" }!
        XCTAssertEqual(t.original, "CHAPITRE 1 - PYTHON"); XCTAssertEqual(t.origine, Origine(document: docs[0].id, page: 1)); XCTAssertNotNil(t.confiance)
        XCTAssertTrue(b.modifications.allSatisfy { !$0.justification.isEmpty && $0.etat == .enAttente })
        XCTAssertEqual(b.resultat!.plat.first { $0.noeud.titre == "Héritage" }!.noeud.origines, [Origine(document: docs[1].id, page: 2)])
        XCTAssertTrue(b.base!.ignorees.contains { $0.texte.contains("longuement") && $0.origine?.page == 1 })
    }
    func testRienSansValidation() throws {
        var b = try analyser(try troisPDF.map { try document($0.0, $0.1) })
        XCTAssertFalse(b.blocages(m.biblio.documents).isEmpty); XCTAssertThrowsError(try m.terminer(b, suivie: true)); XCTAssertEqual(m.biblio.formations.count, 0)
        // Refuser, modifier à la main, revenir en arrière.
        let t = b.modifications.first { $0.propose == "Python" }!, avant = b.resultat
        b.decider(t.id, .refusee); XCTAssertEqual(b.resultat!.noeuds[0].titre, "PYTHON"); b.decider(t.id, .enAttente); XCTAssertEqual(b.resultat, avant)
        b.remplacer(t.id, par: "Python pour débuter"); XCTAssertEqual(b.resultat!.noeuds[0].titre, "Python pour débuter"); XCTAssertEqual(b.modifications.first { $0.id == t.id }!.original, "CHAPITRE 1 - PYTHON")
        b.toutAccepter(); XCTAssertEqual(b.blocages(m.biblio.documents), [])
        let id = try XCTUnwrap(try m.terminer(b, suivie: true))
        XCTAssertEqual(m.biblio.descendants(id).count, 11); XCTAssertEqual(m.biblio.documents(de: id).count, 3)
        let e = m.biblio.descendants(id).first { $0.titre == "Classes" }!
        XCTAssertEqual(e.libelleComplet, "2.1 Classes"); XCTAssertEqual(m.biblio.sources(de: e.id).first?.origine.page, 1)
        let h = try m.historique(id); XCTAssertEqual(h.count, 1); XCTAssertEqual(h[0].modifications.count, b.modifications.count); XCTAssertEqual(h[0].avant?.noeuds[0].titre, "PYTHON")
        try m.controlerIntegrite()
    }
    func testRefuserToutRendLaDetectionBrute() throws {
        var b = try analyser([try document("a", ["CHAPITRE 1 - PYTHON\nCHAPITRE 2 - PYTHON"])])
        XCTAssertEqual(b.resultat!.nombre, 1)         // doublon proposé à la fusion
        for x in b.modifications { b.decider(x.id, .refusee) }
        XCTAssertEqual(arbre(b.resultat), ["Chapitre 1 : PYTHON", "Chapitre 2 : PYTHON"])
        b.modifications = []; XCTAssertEqual(b.resultat, b.base)
    }
    func testElementIncertainRefuse() throws {
        var b = try analyser([try document("a", ["1. Préparer\n2. Construire"])])
        let d = b.modifications.filter { $0.nature == .incertain }; XCTAssertEqual(d.count, 2)
        b.decider(d[0].id, .refusee)
        XCTAssertEqual(b.resultat!.noeuds.map(\.titre), ["Construire"]); XCTAssertTrue(b.resultat!.ignorees.contains { $0.texte.contains("Préparer") })
        XCTAssertFalse(b.enAttente.contains { $0.action.cible == d[0].action.cible })
    }
    func testChapitresRenumerotesParDocument() throws {
        let b = try analyser([try document("Socle", ["Chapitre 1 : Git\nChapitre 2 : Python"]), try document("Suite", ["Chapitre 1 : API\nChapitre 2 : Tests"])])
        XCTAssertEqual(arbre(b.resultat), ["Module 1 : Socle", "  Chapitre 1 : Git", "  Chapitre 2 : Python", "Module 2 : Suite", "  Chapitre 1 : API", "  Chapitre 2 : Tests"])
        var c = b; for x in b.modifications where x.nature == .rattachement { c.decider(x.id, .refusee) }
        XCTAssertEqual(c.resultat!.noeuds.count, 4)
        let s = try analyser([try document("p1", ["Chapitre 2 : Objets\n2.1 Classes"]), try document("p2", ["2.2 Héritage"])])
        XCTAssertEqual(arbre(s.resultat), ["Chapitre 2 : Objets", "  2.1 Classes", "  2.2 Héritage"])
    }
    func testSommaireEtTailles() throws {
        let d = try document("a", ["Sommaire\nChapitre 1 : Bases 3\nChapitre 2 : Objets 9", "Introduction", "Chapitre 1 : Bases", "Chapitre 2 : Objets"])
        let b = try analyser([d]); XCTAssertEqual(arbre(b.resultat), ["Chapitre 1 : Bases", "Chapitre 2 : Objets"])
        XCTAssertEqual(b.resultat!.noeuds.map { $0.origines[0].page }, [3, 4])      // la page du chapitre, pas celle du sommaire
        let l = [("Python", 24.0), ("Un texte courant assez long pour dominer le document.", 11), ("Variables", 16), ("Encore du texte courant dans ce document de cours.", 11)].map { t, c in var l = LigneSource(t); l.corps = c; return l }
        let p = AnalyseurLocal.analyserDocument(l); XCTAssertEqual(p.titre, "Python"); XCTAssertEqual(p.plat.map(\.noeud.titre), ["Variables"]); XCTAssertEqual(p.doutes.count, 1)
    }
    func testCorrectionsManuelles() throws {
        var b = try analyser([try document("a", ["Chapitre 1 : A\n1.1 Un\nChapitre 2 : B"])])
        let a = b.resultat!.noeuds[0], un = a.enfants[0], z = b.resultat!.noeuds[1]
        try b.corriger(.deplacer(un.id, sous: z.id, position: 0)); try b.corriger(.typer(un.id, .lecon)); try b.corriger(.retirer(a.id, garderContenu: false))
        XCTAssertEqual(arbre(b.resultat), ["Chapitre 2 : B", "  1.1 Un"]); XCTAssertEqual(b.modifications.filter { $0.auteur == .utilisateur }.count, 3)
        XCTAssertTrue(b.resultat!.ignorees.contains { $0.texte == "Chapitre 1 : A" })
        try b.corriger(.deplacer(z.id, sous: un.id, position: 0)); XCTAssertEqual(b.resultat!.nombre, 2)     // boucle impossible
    }
    func testFusionEtCorrespondance() throws {
        let a = try document("a", ["x", "y"]), b = try document("b", ["z", "t", "u"])
        let f = DocumentSource(nom: "f.pdf", taille: 1, controle: 1, pages: 5, composition: [.init(document: a.id, nom: a.nom, pages: 2), .init(document: b.id, nom: b.nom, pages: 3)])
        XCTAssertEqual(f.pageFusionnee(Origine(document: b.id, page: 2)), 4); XCTAssertEqual(f.origine(pageFusionnee: 4), Origine(document: b.id, page: 2))
        XCTAssertEqual((1...5).compactMap { f.origine(pageFusionnee: $0) }.map { f.pageFusionnee($0)! }, [1, 2, 3, 4, 5]); XCTAssertNil(f.origine(pageFusionnee: 6)); XCTAssertNil(f.pageFusionnee(Origine(document: a.id, page: 3)))
    }
    func testSchema() throws {
        var b = try analyser(try troisPDF.map { try document($0.0, $0.1) }); b.toutAccepter()
        let s = b.schema(m.biblio.documents), d = try s.json(), r = try SchemaFormation.lire(d)
        XCTAssertEqual(r.programme, b.resultat); XCTAssertEqual(ValidateurSchema.controler(s).filter { $0.gravite == .erreur }, [])
        let o = try JSONSerialization.jsonObject(with: d) as! [String: Any]
        XCTAssertEqual(o["schemaVersion"] as? String, "1.0"); XCTAssertEqual(((o["formation"] as! [String: Any])["modules"] as! [Any]).count, 3)
        // L'ancien chemin d'import lit aussi ce format.
        guard case .programme(let p) = try LecteurJSON.lire(d) else { return XCTFail() }; XCTAssertEqual(p.nombre, 11)
        for (de, vers) in [("\"1.0\"", "\"2.0\""), ("\"page\" : 1", "\"page\" : 99"), ("\"title\" : \"Classes\"", "\"title\" : \"\""), ("\"title\" : \"Classes\"", "\"titre\" : \"Classes\"")] {
            let faux = String(decoding: d, as: UTF8.self).replacingOccurrences(of: de, with: vers); XCTAssertNotEqual(faux, String(decoding: d, as: UTF8.self)); XCTAssertThrowsError(try SchemaFormation.lire(Data(faux.utf8)), vers)
        }
        XCTAssertEqual(try SchemaFormation.lire(Data(#"{"titre":"Vieux","chapitres":["A","B"]}"#.utf8)).programme.nombre, 2)
    }
    func testBibliothequeSansSuivi() throws {
        var b = try analyser(try troisPDF.map { try document($0.0, $0.1) }); b.toutAccepter()
        let id = try XCTUnwrap(try m.terminer(b, suivie: false))
        XCTAssertFalse(m.biblio.formation(id)!.suivie); XCTAssertTrue(m.biblio.enSuivi.isEmpty); XCTAssertEqual(m.biblio.progressionGlobale, 0)
        XCTAssertThrowsError(try m.enregistrer(Session(formationId: id, elementId: nil, debut: Date(), duree: 60)))
        try m.activer(id, true); try m.enregistrer(Session(formationId: id, elementId: nil, debut: Date(), duree: 60)); XCTAssertEqual(m.biblio.enSuivi.count, 1)
        try m.activer(id, false); XCTAssertEqual(m.biblio.sessions.count, 1)        // retirer du suivi ne supprime rien
        let copie = try XCTUnwrap(try m.dupliquer(id)); XCTAssertEqual(m.biblio.documents(de: copie).count, 3)
        XCTAssertEqual(m.biblio.sources(de: m.biblio.descendants(copie)[0].id).count, 1)
        try m.supprimer(formation: id); XCTAssertTrue(try m.documentsOrphelins().isEmpty); try m.supprimer(formation: copie); XCTAssertEqual(try m.documentsOrphelins().count, 3)
    }

    /// Le cœur de la demande : ajouter des PDF sans rien perdre du suivi.
    func testMiseAJourSansPerte() throws {
        var b = try analyser(try troisPDF.prefix(1).map { try document($0.0, $0.1) }); b.toutAccepter()
        let id = try XCTUnwrap(try m.terminer(b, suivie: true))
        var v = m.biblio.descendants(id).first { $0.titre == "Variables" }!
        v.commentaire = "acquis"; v.fiche.notes = "mes notes"; v.finPrevue = Date(timeIntervalSince1970: 2_000_000_000); v.statut = .terminee; try m.enregistrer(v)
        try m.enregistrer(Session(formationId: id, elementId: v.id, debut: Date(timeIntervalSince1970: 1_900_000_000), duree: 5400, note: "lecture"))
        let avant = m.biblio.descendants(id), sessions = m.biblio.sessions, stat = m.biblio.synthese(v.id)

        let nouveau = try document("python v2", ["CHAPITRE 1 - PYTHON\n1.1 Variables (2 h)\n1.2 Boucles\n1.3 FONCTIONS\n1.4 Les boucles Python", "Chapitre 2 : Objets\n2.1 Classes"])
        var u = try analyser([nouveau], cible: id)
        XCTAssertEqual(u.modifications.filter { $0.nature == .ajout }.map(\.propose), ["Sous-chapitre : FONCTIONS", "Chapitre : Objets et son contenu (1)"].map { $0 })
        XCTAssertEqual(u.modifications.filter { $0.nature == .doublon }.count, 1); XCTAssertEqual(u.modifications.filter { $0.nature == .duree }.count, 1)
        let double = u.modifications.first { $0.nature == .doublon }!; u.decider(double.id, .refusee)
        XCTAssertThrowsError(try u.corriger(.retirer(v.id, garderContenu: true)))
        u.toutAccepter(); try m.terminer(u, suivie: true)

        let apres = m.biblio.descendants(id)
        XCTAssertEqual(apres.count, avant.count + 3); XCTAssertEqual(m.biblio.sessions, sessions); XCTAssertEqual(m.biblio.synthese(v.id).temps, stat.temps)
        for a in avant { XCTAssertEqual(m.biblio.elements[a.id]?.suivi, a.suivi, a.titre) }
        let w = m.biblio.elements[v.id]!; XCTAssertEqual(w.statut, .terminee); XCTAssertEqual(w.fiche.notes, "mes notes"); XCTAssertEqual(w.dureeEstimee, 7200)
        XCTAssertEqual(m.biblio.sources(de: v.id).count, 2); XCTAssertTrue(apres.contains { $0.titre == "Fonctions" })
        XCTAssertEqual(try m.historique(id).count, 2)
        // Le même document une seconde fois n'apporte rien.
        let encore = try analyser([nouveau], cible: id); XCTAssertTrue(encore.modifications.allSatisfy { $0.nature == .doublon }, "\(encore.modifications.map(\.propose))")
        // Une structure où un élément a disparu est refusée en bloc.
        var p = m.biblio.programme(id)!; p.supprimer(v.id); XCTAssertThrowsError(try m.mettreAJour(id, avec: p)); XCTAssertEqual(m.biblio.descendants(id).count, apres.count)
    }
    func testRepriseApresInterruption() throws {
        let docs = try troisPDF.map { try document($0.0, $0.1) }
        var b = BrouillonImport(); b.definir(documents: docs.map(\.id)); b.decouper(try docs.map { try m.pages($0.id) }, capacite: 60)
        XCTAssertGreaterThan(b.lots.count, 3)
        b.lots[0].programme = AnalyseurLocal.analyserDocument(try m.pages(docs[0].id).filter { $0.origine.page <= b.lots[0].derniere }.flatMap(\.lignes)); b.etape = .analyse
        try m.enregistrer(b); m = nil; m = try Magasin(chemin: chemin)
        var r = try XCTUnwrap(try m.brouillons().first); XCTAssertEqual(r.id, b.id); XCTAssertEqual(r.etape, .analyse); XCTAssertNotNil(r.lots[0].programme); XCTAssertFalse(r.analyseComplete)
        for i in r.lots.indices where r.lots[i].programme == nil { let l = r.lots[i]; r.lots[i].programme = AnalyseurLocal.analyserDocument(try m.pages(l.document).filter { (l.premiere...l.derniere).contains($0.origine.page) }.flatMap(\.lignes)) }
        r.conclure(noms: [:]); XCTAssertEqual(r.resultat!.nombre, 11); XCTAssertTrue(try m.documentsOrphelins().isEmpty)
        r.definir(documents: Array(r.documents.reversed())); XCTAssertNil(r.base)
        try m.supprimer(brouillon: r.id); XCTAssertEqual(try m.documentsOrphelins().count, 3)
    }
    func testPreparationGardee() throws {
        var b = try analyser([try document("a", ["Chapitre 1 : A"])]); b.mode = .preparer; b.toutAccepter(); b.prepare = true; try m.enregistrer(b)
        XCTAssertEqual(m.biblio.formations.count, 0); let p = try XCTUnwrap(try m.brouillons().first); XCTAssertTrue(p.prepare)
        try m.terminer(p, suivie: false); XCTAssertEqual(m.biblio.formations.count, 1); XCTAssertTrue(try m.brouillons().isEmpty)
    }
    func testMigrationDepuisLaVersion2() throws {
        // Base de la 1.1 reconstituée : on retire tout ce que la version 3 ajoute.
        let f = Formation(titre: "Ancienne"); try m.enregistrer(f); let e = Element(formationId: f.id, type: .chapitre, titre: "C"); try m.enregistrer(e)
        try m.enregistrer(Session(formationId: f.id, elementId: e.id, debut: Date(timeIntervalSince1970: 1_900_000_000), duree: 60)); m = nil
        do {
            let b = try BaseSQLite(chemin: chemin)
            try retirerVersion3(b); try b.executer("PRAGMA user_version = 2")
        }
        m = try Magasin(chemin: chemin)
        XCTAssertEqual(m.biblio.formations.first?.suivie, true); XCTAssertEqual(m.biblio.elements.count, 1); XCTAssertEqual(m.biblio.sessions.count, 1); try m.controlerIntegrite()
        // Un export de la 1.1 se relit.
        var o = try JSONSerialization.jsonObject(with: try m.exporter(f.id)) as! [String: Any]; var x = o["formation"] as! [String: Any]; x["suivie"] = nil; o["formation"] = x
        guard case .export(let y) = try LecteurJSON.lire(try JSONSerialization.data(withJSONObject: o)) else { return XCTFail() }; XCTAssertTrue(y.formation.suivie)
    }
    func testSauvegardeAvecDocuments() throws {
        let d = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString), docs = d.appendingPathComponent("Documents"), pieces = d.appendingPathComponent("Pieces")
        try FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true); try Data("pdf".utf8).write(to: docs.appendingPathComponent("a.pdf"))
        let s = d.appendingPathComponent("s.learningtrack"); try Sauvegarde.creer(m, pieces: pieces, documents: docs, vers: s)
        try FileManager.default.removeItem(at: docs); m = nil
        try Sauvegarde.restaurer(s, base: URL(fileURLWithPath: chemin), pieces: pieces, documents: docs)
        XCTAssertEqual(try String(contentsOf: docs.appendingPathComponent("a.pdf"), encoding: .utf8), "pdf"); m = try Magasin(chemin: chemin)
    }
    func testGrosDocument() throws {
        // 1 200 pages, 400 chapitres : analyse, rapport et enregistrement restent rapides.
        let d = try document("gros", (1...1200).map { $0 % 3 == 1 ? "Chapitre \($0 / 3 + 1) : Sujet \($0)\nTexte courant de la page \($0)." : "\($0 / 3 + 1).\($0 % 3 + 1) Notion \($0)\nUne phrase de cours assez longue pour ressembler à du vrai texte." })
        let t = Date(); var b = try analyser([d]); b.toutAccepter(); let id = try XCTUnwrap(try m.terminer(b, suivie: true))
        XCTAssertGreaterThan(m.biblio.descendants(id).count, 1100); let s = Date().timeIntervalSince(t); print("GROS", b.modifications.count, s); XCTAssertLessThan(s, 60)
    }

    func testTitreEnTeteDuDocument() {
        func l(_ t: String, _ c: Double) -> LigneSource { var x = LigneSource(t); x.corps = c; x.origine = Origine(document: UUID(), page: 1); return x }
        let texte = (0..<5).map { _ in l("Du texte courant explique la notion.", 11) }
        let p = AnalyseurLocal.analyserDocument([l("Formation Python", 18), l("CHAPITRE 1 - PYTHON", 18)] + texte)
        XCTAssertEqual(p.titre, "Formation Python"); XCTAssertEqual(p.nombre, 1); XCTAssertFalse(p.ignorees.contains { $0.texte == "Formation Python" })
        XCTAssertEqual(AnalyseurLocal.analyserDocument([l("Un texte ordinaire", 11), l("CHAPITRE 1 - PYTHON", 18)] + texte).titre, "")
    }
}
