import AppKit
import PDFKit
import Coeur

/// Parcours complets sans interface : `--verifier dossier --donnees dossier-temporaire [--serveur http://127.0.0.1:port]`.
/// Le dossier contient les PDF d'essai créés par `Outils/essais.py`. Utilise le même code que les écrans.
@MainActor
enum Verifications {
    private static var echecs = 0
    private static func voir(_ nom: String, _ ok: Bool, _ detail: String = "") { if !ok { echecs += 1 }; print((ok ? "OK      " : "ÉCHEC   ") + nom + (detail.isEmpty ? "" : " : " + detail)); fflush(stdout) }

    static func lancer(_ dossier: URL) async {
        let app = AppModel.partage
        if let e = app.ouvertureImpossible { print("ÉCHEC   ouverture : \(e)"); exit(1) }
        func pdf(_ n: String) -> URL { dossier.appendingPathComponent(n) }
        func total(_ d: URL) -> String { (try? Data(contentsOf: d)).map { "\($0.count)-\(CRC32.calculer($0))" } ?? "absent" }
        let sources = ["python.pdf", "poo.pdf", "ml.pdf", "python-suite.pdf"], avant = sources.map { total(pdf($0)) }

        // 1, 4, 10, 11 : un seul PDF, sans IA.
        let a = AssistantModel(BrouillonImport(), app: app)
        a.ajouter([pdf("python.pdf")]); await a.attendre()
        voir("un PDF ajouté", a.documents.count == 1, "\(a.documents.first?.pages ?? 0) pages")
        a.analyser(); await a.attendre()
        voir("analyse sans IA", (a.resultat?.nombre ?? 0) > 0, a.erreur ?? "")
        print((a.resultat?.plat ?? []).map { "          " + String(repeating: "  ", count: $0.niveau) + "[\($0.noeud.type.libelle)] \($0.noeud.libelleComplet), p. \($0.noeud.origines.first?.page ?? 0)" }.joined(separator: "\n"))
        voir("chapitres et sous-chapitres", a.resultat?.plat.contains { $0.niveau > 0 } == true)
        voir("chaque élément a une page réelle", a.resultat?.plat.allSatisfy { x in !x.noeud.origines.isEmpty && x.noeud.origines.allSatisfy { o in PDFDocument(url: app.fichier(app.biblio.document(o.document)!))?.page(at: o.page - 1)?.string?.normalise.contains(x.noeud.titre.normalise.prefix(12)) == true } } == true)
        a.changer { $0.toutAccepter() }
        voir("validation du format interne", a.problemes().blocages.isEmpty, a.problemes().blocages.joined(separator: " "))
        guard let suivie = try? a.terminer(suivie: true) else { voir("création", false); exit(1) }
        voir("formation créée et suivie", app.biblio.formation(suivie)?.enSuivi == true && app.biblio.documents(de: suivie).count == 1)

        // 9 : fichiers abîmé, protégé, sans texte, doublon.
        let x = AssistantModel(BrouillonImport(), app: app)
        x.ajouter(["abime.pdf", "faux.pdf"].map(pdf)); await x.attendre()
        voir("PDF abîmés refusés", x.documents.isEmpty && x.avis.count == 2, x.avis.joined(separator: " | "))
        x.ajouter([pdf("protege.pdf")]); await x.attendre()
        voir("PDF protégé ouvert avec son mot de passe", x.documents.count == 1, x.avis.joined(separator: " | "))
        x.ajouter([pdf("poo.pdf"), pdf("poo.pdf")]); await x.attendre()
        voir("doublon signalé", x.documents.count == 2, x.avis.joined(separator: " | "))
        x.changer { $0.mode = .fusionner }; x.analyser(); await x.attendre()
        voir("fusion avec un PDF protégé", x.b.fusion != nil, x.erreur ?? "")
        app.abandonner(x.b); x.oublier()
        voir("abandon : documents inutilisés retirés", app.biblio.documents.count == 1)

        // 2, 3, 13, 14, 15, 17, 20 : plusieurs PDF, fusion, refus, interruption, bibliothèque sans suivi.
        let c = AssistantModel(BrouillonImport(), app: app)
        c.ajouter([pdf("ml.pdf"), pdf("poo.pdf")]); await c.attendre()
        c.deplacer(c.documents[1].id, -1)
        voir("ordre modifié", c.documents.map(\.nom) == ["poo.pdf", "ml.pdf"])
        c.changer { $0.mode = .fusionner }; c.analyser(); await c.attendre()
        if let f = c.b.fusion.flatMap(app.biblio.document), let d = PDFDocument(url: app.fichier(f)) {
            let origines = c.documents.flatMap { x in (1...x.pages).map { (x, $0) } }
            let memes = origines.enumerated().allSatisfy { i, o in PDFDocument(url: app.fichier(o.0))?.page(at: o.1 - 1)?.string == d.page(at: i)?.string && f.origine(pageFusionnee: i + 1) == Origine(document: o.0.id, page: o.1) }
            voir("fusion : toutes les pages, dans l'ordre, reliées aux originaux", d.pageCount == origines.count && memes, "\(d.pageCount) pages")
        } else { voir("fusion", false, c.erreur ?? "") }
        c.ecrire()
        guard let repris = app.lire({ try $0.brouillons() })?.first(where: { $0.id == c.b.id }) else { voir("reprise", false); exit(1) }
        let r = AssistantModel(repris, app: app)
        voir("reprise après interruption", r.resultat == c.resultat && r.b.etape == .apercu)
        if let m = r.enAttente.first { r.decision { $0.decider(m.id, .refusee) }; voir("modification refusée", !r.enAttente.contains { $0.id == m.id }, "\(m.nature.libelle) : \(m.original) → \(m.propose)") } else { print("          aucune modification à refuser") }
        r.annuler(); voir("retour en arrière", r.b.modifications == c.b.modifications)
        r.changer { $0.toutAccepter() }
        let rangee = try? r.terminer(suivie: false)
        voir("enregistrée sans suivi", app.biblio.formation(rangee ?? nil)?.suivie == false && !app.biblio.enSuivi.contains { $0.id == rangee })
        voir("originaux et fusion gardés", app.biblio.documents(de: (rangee ?? nil) ?? UUID()).count == 3)

        // 18, 19 : ajout de PDF à une formation suivie.
        let e = app.biblio.descendants(suivie)[1]
        app.faire { try $0.enregistrer(Session(formationId: suivie, elementId: e.id, debut: Date(timeIntervalSince1970: 1_780_000_000), duree: 2700, note: "essai")) }
        app.modifier(e.id) { $0.statut = .enCours; $0.progression = 0.4; $0.fiche.notes = "Ma note"; $0.finPrevue = Date(timeIntervalSince1970: 1_790_000_000) }
        let elements = app.biblio.descendants(suivie), sessions = app.biblio.sessions
        let u = AssistantModel(BrouillonImport(formationCible: suivie), app: app)
        u.ajouter([pdf("python-suite.pdf")]); await u.attendre(); u.analyser(); await u.attendre()
        print(u.b.modifications.map { "          \($0.nature.libelle) : \($0.original) → \($0.propose)" }.joined(separator: "\n"))
        u.changer { $0.toutAccepter() }
        do { _ = try u.terminer(suivie: true) } catch { voir("mise à jour", false, error.localizedDescription) }
        let apres = app.biblio.descendants(suivie)
        voir("mise à jour : nouveaux éléments", apres.count > elements.count, "\(elements.count) puis \(apres.count)")
        voir("sessions, dates, notes, statuts et identifiants intacts", app.biblio.sessions == sessions && elements.allSatisfy { x in app.biblio.elements[x.id].map { $0.statut == x.statut && $0.progression == x.progression && $0.fiche == x.fiche && $0.finPrevue == x.finPrevue && $0.titre == x.titre } == true })

        // 16 : préparation.
        let p = AssistantModel(BrouillonImport(), app: app)
        p.ajouter([pdf("ml.pdf")]); await p.attendre(); p.changer { $0.mode = .preparer }; p.analyser(); await p.attendre(); p.changer { $0.toutAccepter() }; p.ranger()
        voir("préparation rangée sans créer de formation", app.biblio.formations.count == 2 && app.lire({ try $0.brouillons() })?.first?.prepare == true)
        if let j = try? p.b.schema(app.biblio.documents).json(), case .programme(let q)? = try? LecteurJSON.lire(j) { voir("document préparé relu par l'import", q.nombre == p.resultat?.nombre, "\(q.nombre) éléments") } else { voir("document préparé relu par l'import", false) }

        if FileManager.default.fileExists(atPath: pdf("gros.pdf").path) {
            let g = AssistantModel(BrouillonImport(), app: app), t = Date()
            g.ajouter([pdf("gros.pdf")]); await g.attendre(); let l = Date(); g.analyser(); await g.attendre()
            voir("gros document", (g.resultat?.nombre ?? 0) > 100, "\(g.documents.first?.pages ?? 0) pages, \(g.resultat?.nombre ?? 0) éléments, lecture \(Int(l.timeIntervalSince(t))) s, analyse \(Int(Date().timeIntervalSince(l))) s")
            app.abandonner(g.b); g.oublier()
        }
        if let s = Lanceur.argument("--serveur") { await ia(s, app, pdf("python.pdf"), suivie) }
        if CommandLine.arguments.contains("--reels") { await reels() }
        if CommandLine.arguments.contains("--apple") { await apple(app, pdf("python.pdf"), suivie) }
        voir("fichiers d'origine inchangés", sources.map { total(pdf($0)) } == avant)
        voir("intégrité de la base", (try? app.lancer { try $0.controlerIntegrite() }) != nil)
        print("Apple : \(MoteurApple.empechement ?? "disponible")")
        langues()
        // Lecture : les pages de chaque partie, la reprise, et le lien corrigé à la main.
        let parties = app.biblio.passages(suivie), cours = app.biblio.documentsALire(suivie)
        voir("lecture : chaque partie a ses pages", !parties.isEmpty && parties.allSatisfy { x in x.debut >= 1 && x.debut <= x.fin && x.fin <= (cours.first { $0.id == x.document }?.pages ?? 0) }, "\(parties.count) parties")
        if let x = parties.last {
            app.faire { try $0.retenir(PositionLecture(formationId: suivie, elementId: x.elementId, document: x.document, page: x.fin)) }
            voir("lecture : reprise à la dernière page", app.lire { $0.lecture(suivie) }?.page == x.fin && app.lire { $0.derniereLecture() } == suivie)
            app.faire { try $0.relier(x.elementId, a: Origine(document: x.document, page: x.fin)) }
            voir("lecture : début corrigé à la main", app.biblio.passages(suivie).last?.debut == x.fin && app.erreur == nil, app.erreur ?? "")
        }
        // Marques : posées, configurées, gardées par la copie ; le suivi ne change pas.
        if let x = parties.first?.elementId {
            let avantMarques = app.biblio.elements, m = Marque(nom: "Essai", symbole: .idee, couleur: "#23864F")
            app.faire { try $0.enregistrer(m); try $0.basculer(marque: "important", sur: x); try $0.basculer(marque: m.id, sur: x) }
            voir("marques : posées sur une partie", app.biblio.marques(de: x).map(\.id) == ["important", m.id] && app.biblio.elements == avantMarques, app.erreur ?? "")
            app.faire { try $0.supprimer(marque: m.id) }
            voir("marques : la sienne supprimée, l'autre gardée", app.biblio.marques(de: x).map(\.id) == ["important"] && app.erreur == nil, app.erreur ?? "")
        }
        // Recommencer : le suivi repart de zéro, l'ancien reste relisible.
        let nb = app.biblio.descendants(suivie).count, temps = app.biblio.synthese(suivie).temps
        voir("recommencer : suivi à zéro, contenu intact", temps > 0 && app.recommencer(formation: suivie, .init()) && app.biblio.synthese(suivie).temps == 0 && app.biblio.descendants(suivie).count == nb && app.biblio.descendants(suivie).allSatisfy { $0.statut == .nonCommencee } && app.biblio.documents(de: suivie).count >= 1, app.erreur ?? Duree.texte(temps))
        let gardes = (try? FileManager.default.contentsOfDirectory(at: AppModel.avantRecommencement, includingPropertiesForKeys: nil)) ?? []
        if let g = gardes.first, let d = try? Data(contentsOf: g), case .export(let x)? = try? LecteurJSON.lire(d) { voir("recommencer : suivi précédent gardé dans un fichier", x.sessions.reduce(0) { $0 + $1.duree } == temps, g.lastPathComponent) } else { voir("recommencer : suivi précédent gardé dans un fichier", false) }
        print(echecs == 0 ? "TOUT EST CONFORME" : "\(echecs) ÉCHEC(S)")
        exit(echecs == 0 ? 0 : 1)
    }

    /// Fichiers de langue livrés avec l'application, et sens de lecture de ce lancement.
    private static func langues() {
        let d = Langues.dossier, l = d.disponibles(), c = Langue.courante
        voir("langues : fichiers placés dans le dossier des données", d.fournies.count == 4 && d.fournies.allSatisfy { FileManager.default.isReadableFile(atPath: d.fichier($0).path) }, l.map { "\($0.nom) \($0.textes.count)" }.joined(separator: ", "))
        voir("langues : aucune ligne ignorée", l.allSatisfy { $0.problemes.isEmpty && $0.textes.count == l[0].textes.count })
        voir("langue \(c.code) : sens des fenêtres", (NSApplication.shared.userInterfaceLayoutDirection == .rightToLeft) == c.droiteAGauche, "\(c.nom), \(L("commun.annuler", "Annuler")), \(Date().court)")
    }

    /// Faux serveurs locaux, un par protocole. La clé d'essai est rangée dans un service séparé du trousseau, puis effacée.
    private static func ia(_ serveur: String, _ app: AppModel, _ doc: URL, _ formation: UUID) async {
        for (f, chemin) in [("openai", "/v1"), ("anthropic", "/v1"), ("gemini", "/v1beta"), ("ollama", "")] {
            var p = ProfilIA(fournisseur: .trouver(f)); p.adresse = serveur + "/" + f + chemin; p.nom = "Essai " + f; p.delai = 10
            let cle: String? = p.description.cleRequise ? "cle-essai-0001" : nil
            do {
                let l = try await app.ia.client(p, cle: cle ?? "").modeles()
                p.modele = l.first { $0.compatible != false }?.id ?? ""
                _ = try await app.ia.client(p, cle: cle ?? "").tester()
                try app.ia.enregistrer(p, cle: cle)
                voir("\(f) : modèles et test", !p.modele.isEmpty, "\(l.count) modèles")
            } catch { voir("\(f) : modèles et test", false, error.localizedDescription); continue }
            if cle != nil {
                voir("\(f) : clé dans le trousseau, absente des fichiers", Trousseau.lire(Trousseau.compte(p.id)) == cle && !contient("cle-essai-0001"))
                do { _ = try await app.ia.client(p, cle: "mauvaise-cle").tester(); voir("\(f) : clé refusée", false) } catch { voir("\(f) : clé refusée", (error as? ErreurIA).map { if case .cleRefusee = $0 { return true }; return false } == true, error.localizedDescription) }
            }
            // 5, 6, 7 : même document, autre fournisseur.
            let a = AssistantModel(BrouillonImport(), app: app)
            a.ajouter([doc]); await a.attendre(); a.changer { $0.moteur = .profil(p.id) }; a.analyser(); await a.attendre()
            voir("\(f) : analyse", (a.resultat?.nombre ?? 0) > 0, a.erreur ?? "\(a.resultat?.nombre ?? 0) éléments")
            voir("\(f) : titre inventé signalé", a.resultat?.plat.contains { $0.noeud.titre == "Chapitre fantôme" && $0.noeud.doute != nil } == true || a.b.modifications.contains { $0.nature == .incertain })
            app.abandonner(a.b); a.oublier()
            let c = ConversationModel(); c.ouvrir(formation, nil, app)
            c.envoyer("Que dit le cours sur les variables ?", moteur: .profil(p.id), app: app); await c.attendre()
            let m = c.fil?.messages.last
            voir("\(f) : réponse avec source réelle", m?.citations.count == 1 && m?.avertissement?.contains("inexistante") == true, (m?.citations.first?.libelle ?? c.erreur ?? "") + " | " + (m?.avertissement ?? ""))
            c.effacer(app)
        }
        // Délai, annulation, serveur absent.
        if var p = app.ia.profils.first(where: { $0.fournisseur == "openai" }) {
            p.adresse = serveur + "/lent/v1"; p.delai = 1
            do { _ = try await app.ia.client(p).tester(); voir("délai dépassé", false) } catch { voir("délai dépassé", error as? ErreurIA == .delai, error.localizedDescription) }
            p.delai = 30; let c = app.ia.client(p), t = Date()
            let tache = Task { try await c.tester() }; try? await Task.sleep(for: .milliseconds(300)); tache.cancel()
            do { _ = try await tache.value; voir("annulation", false) } catch { voir("annulation", error is CancellationError && Date().timeIntervalSince(t) < 2) }
            p.adresse = serveur + "/redirige/v1"
            do { _ = try await app.ia.client(p).tester(); voir("redirection refusée", false) } catch { voir("redirection refusée", true, error.localizedDescription) }
            p.adresse = "http://127.0.0.1:9"
            do { _ = try await app.ia.client(p).tester(); voir("serveur absent", false) } catch { voir("serveur absent", true, error.localizedDescription) }
        }
        for p in app.ia.profils { app.ia.supprimer(p.id); voir("\(p.nom) : clé effacée", Trousseau.lire(Trousseau.compte(p.id)) == nil) }
    }
    /// Vrais fournisseurs, avec une clé volontairement fausse : l'adresse répond et l'erreur est comprise. Aucun document n'est envoyé.
    private static func reels() async {
        for f in FournisseurIA.tous where !f.local && f.id != "personnalise" {
            var p = ProfilIA(fournisseur: f); p.delai = 20
            do { let l = try await ClientIA(profil: p, cle: "cle-invalide-essai", transport: Reseau.partage).modeles(); voir("\(f.nom) réel : liste publique", !l.isEmpty, "\(l.count) modèles") }
            catch { voir("\(f.nom) réel : fausse clé refusée", (error as? ErreurIA).map { if case .cleRefusee = $0 { return true }; return false } == true, error.localizedDescription) }
        }
    }
    /// Vraies demandes à l'IA d'Apple, sur ce Mac.
    private static func apple(_ app: AppModel, _ doc: URL, _ formation: UUID) async {
        let a = AssistantModel(BrouillonImport(), app: app)
        a.ajouter([doc]); await a.attendre(); a.changer { $0.moteur = .apple }; a.analyser(); await a.attendre()
        voir("IA d'Apple : analyse", (a.resultat?.nombre ?? 0) > 0, a.erreur ?? "\(a.b.lots.count) partie(s)")
        print((a.resultat?.plat ?? []).map { "          " + String(repeating: "  ", count: $0.niveau) + "[\($0.noeud.type.libelle)] \($0.noeud.libelleComplet)" + ($0.noeud.doute == nil ? "" : " (incertain)") }.joined(separator: "\n"))
        app.abandonner(a.b); a.oublier()
        let c = ConversationModel(); c.ouvrir(formation, nil, app)
        c.envoyer("Qu'est-ce qu'une variable d'après le cours ?", moteur: .apple, app: app); await c.attendre()
        let m = c.fil?.messages.last
        voir("IA d'Apple : conversation", m?.role == .assistant, c.erreur ?? "\(m?.texte ?? "") | \(m?.citations.map(\.libelle).joined(separator: ", ") ?? "") | \(m?.avertissement ?? "")")
        c.effacer(app)
    }
    private static func contient(_ s: String) -> Bool {
        let e = FileManager.default.enumerator(at: AppModel.dossier, includingPropertiesForKeys: nil)
        while let u = e?.nextObject() as? URL { if let d = try? Data(contentsOf: u), d.range(of: Data(s.utf8)) != nil { return true } }
        return false
    }
}
