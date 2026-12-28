import SwiftUI
import Coeur

/// Point d'entrée. Trois modes de vérification sans interface sont prévus :
/// `--analyser fichier` affiche la structure détectée, `--captures dossier` photographie chaque écran,
/// `--langue code` impose une langue pour ce lancement ; `--exports dossier` (avec `--donnees`) écrit les exports Excel, PDF, CSV et JSON sans dialogue.
@main
enum Lanceur {
    static func argument(_ nom: String) -> String? {
        let a = CommandLine.arguments
        return a.firstIndex(of: nom).flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil }
    }
    /// Faux pendant les vérifications en ligne de commande : aucune fenêtre ne doit attendre une réponse.
    static var interactif: Bool { argument("--verifier") == nil }
    static func main() {
        Langues.demarrer()
        if let f = argument("--analyser") {
            do {
                switch try Extracteur.lire(URL(fileURLWithPath: f)) {
                case .export(let x): print("Export de l'application : \(x.formation.titre), \(x.elements.count) éléments")
                case .lignes(let l): afficher(AnalyseurLocal.analyser(l))
                case .programme(let p): afficher(p)
                }
                exit(0)
            } catch { print("Erreur : \(error.localizedDescription)"); exit(1) }
        }
        if let d = argument("--exports") { MainActor.assumeIsolated { Exports.ecrire(dans: URL(fileURLWithPath: d, isDirectory: true)) } }
        if let d = argument("--verifier") {
            guard argument("--donnees") != nil else { print("Erreur : --verifier s'utilise avec --donnees dossier"); exit(1) }
            Task { @MainActor in await Verifications.lancer(URL(fileURLWithPath: d, isDirectory: true)) }
            NSApplication.shared.setActivationPolicy(.prohibited); NSApplication.shared.run()
        }
        LearningTrackApp.main()
    }
    private static func afficher(_ p: ProgrammeImporte) {
        print("FORMATION : \(p.titre)")
        for (n, k) in p.plat { print(String(repeating: "   ", count: k) + "[\(n.type.libelle)] \(n.titre)" + (n.duree > 0 ? " (\(Duree.texte(n.duree)))" : "") + (n.doute.map { "  ⚠︎ \($0)" } ?? "")) }
        print("\(p.nombre) éléments, \(p.doutes.count) à valider, \(p.ignorees.count) lignes laissées de côté")
    }
}

struct LearningTrackApp: App {
    @NSApplicationDelegateAdaptor(Delegue.self) private var delegue
    @StateObject private var modele = AppModel.partage
    @AppStorage("apparence") private var apparence = "systeme"
    @AppStorage("barreMenus") private var barreMenus = true

    var body: some Scene {
        Window("LearningTrack AI", id: "principale") {
            RacineView().environmentObject(modele).environmentObject(modele.ia).dansLaLangue()
                .tint(.accent).frame(minWidth: 980, minHeight: 640)
                .onAppear { appliquer(apparence) }.onChange(of: apparence) { _, n in appliquer(n) }
        }
        .defaultSize(width: 1280, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(L("commun.nouvelle_formation", "Nouvelle formation…")) { modele.feuille = .formation(nil) }.keyboardShortcut("n")
                Button(L("commun.importer_formation_pdf", "Importer une formation (PDF)…")) { modele.importerPDF() }.keyboardShortcut("i")
                Button(L("commun.importer_autre_format", "Importer un autre format…")) { modele.feuille = .importer }.keyboardShortcut("i", modifiers: [.command, .shift])
                Button(L("commun.ajouter_session_2", "Ajouter une session…")) { modele.nouvelleSession() }.keyboardShortcut("t").disabled(modele.biblio.formations.isEmpty)
            }
            CommandGroup(after: .importExport) {
                Menu(L("menus.exporter_tout", "Exporter tout")) {
                    Button(L("commun.excel_xlsx", "Excel (.xlsx)…")) { modele.exporterExcel() }; Button(L("commun.pdf", "PDF…")) { modele.exporterPDF() }; Button(L("commun.historique_sessions_csv", "Historique des sessions (CSV)…")) { modele.exporterJournal() }
                }.disabled(modele.biblio.formations.isEmpty)
                Button(L("commun.sauvegarder_maintenant", "Sauvegarder maintenant")) { modele.sauvegarderMaintenant() }
                Button(L("commun.restaurer_sauvegarde", "Restaurer une sauvegarde…")) { modele.restaurer() }
            }
            CommandGroup(after: .textEditing) { Button(L("menus.recherche_globale", "Recherche globale")) { modele.lieu = .recherche }.keyboardShortcut("f", modifiers: [.command, .shift]) }
            CommandGroup(replacing: .help) {
                Button(L("menus.guide_utilisateur", "Guide utilisateur")) { if let u = Bundle.main.url(forResource: "Guide utilisateur", withExtension: "pdf") { NSWorkspace.shared.open(u) } else { modele.erreur = L("menus.guide_absent_application", "Le guide est absent de l'application.") } }
            }
            CommandMenu(L("menus.chronometre", "Chronomètre")) {
                Button(modele.chrono?.enMarche == true ? L("menus.mettre_pause", "Mettre en pause") : L("commun.reprendre", "Reprendre")) { modele.basculerPause() }.keyboardShortcut("p", modifiers: [.command, .shift]).disabled(modele.chrono == nil)
                Button(L("commun.arreter_enregistrer", "Arrêter et enregistrer")) { modele.arreterChrono() }.keyboardShortcut(".", modifiers: [.command, .shift]).disabled(modele.chrono == nil)
            }
        }
        // Une fenêtre par formation : plusieurs formations restent visibles côte à côte.
        WindowGroup(L("commun.formation", "Formation"), id: "formation", for: UUID.self) { $id in
            Group {
                if let id, modele.biblio.formation(id) != nil { NavigationStack { FormationView(id: id) } }
                else { ContentUnavailableView(L("menus.formation_introuvable", "Formation introuvable"), systemImage: "questionmark.folder") }
            }
            .environmentObject(modele).environmentObject(modele.ia).dansLaLangue().tint(.accent).frame(minWidth: 760, minHeight: 520)
        }
        Settings { ReglagesView().environmentObject(modele).environmentObject(modele.ia).dansLaLangue().tint(.accent) }
        MenuBarExtra(isInserted: $barreMenus) {
            if let c = modele.chrono {
                Text(modele.biblio.nom(formation: c.formationId, element: c.elementId))
                Button(c.enMarche ? L("menus.mettre_pause", "Mettre en pause") : L("commun.reprendre", "Reprendre")) { modele.basculerPause() }
                Button(L("commun.arreter_enregistrer", "Arrêter et enregistrer")) { modele.arreterChrono() }
            } else { Text(L("menus.aucun_chronometre_cours", "Aucun chronomètre en cours")) }
            Divider()
            Text(L("menus.aujourd_hui_0", "Aujourd'hui : {0}", Duree.texte(modele.biblio.temps(depuis: Calendar.francais.startOfDay(for: Date())))))
            Button(L("menus.quitter_learningtrack_ai", "Quitter LearningTrack AI")) { NSApp.terminate(nil) }
        } label: { Image(systemName: modele.chrono?.enMarche == true ? "timer" : "graduationcap") }
    }
    private func appliquer(_ a: String) {
        NSApp.appearance = a == "clair" ? NSAppearance(named: .aqua) : a == "sombre" ? NSAppearance(named: .darkAqua) : nil
    }
}

final class Delegue: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        // La mise en veille ne compte pas comme du temps de travail.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { AppModel.partage.pause() }
        }
        // Essai du changement de langue : choisit, ferme, rouvre avec les autres options.
        if let l = Lanceur.argument("--relancer"), Lanceur.argument("--donnees") != nil { try? Langues.dossier.choisir(l); DispatchQueue.main.async { MainActor.assumeIsolated { Langues.relancer() } }; return }
        if let d = Lanceur.argument("--captures") { Task { @MainActor in await Captures.prendre(dans: URL(fileURLWithPath: d)) } }
    }
    /// Les champs en cours de saisie sont enregistrés avant de quitter.
    func applicationShouldTerminate(_ s: NSApplication) -> NSApplication.TerminateReply {
        NotificationCenter.default.post(name: .enregistrerTout, object: nil)
        for f in s.windows { f.makeFirstResponder(nil) }
        return .terminateNow
    }
    func applicationWillTerminate(_ n: Notification) { MainActor.assumeIsolated { AppModel.partage.pause() } }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { false }
}

/// Photographie les écrans de l'application, sans autorisation système (contrôle visuel).
@MainActor
enum Captures {
    static func prendre(dans dossier: URL) async {
        let m = AppModel.partage
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        if m.biblio.formations.isEmpty, Lanceur.argument("--donnees") != nil { exemple(m) }     // jamais dans les vraies données
        try? await Task.sleep(for: .seconds(2))
        var ecrans: [(String, Lieu)] = [("tableau", .tableau), ("recherche", .recherche), ("statistiques", .statistiques), ("parametres", .parametres), ("formations", .formations), ("bibliotheque", .bibliotheque), ("conversation", .conversation), ("calendrier", .calendrier), ("gantt", .gantt), ("sessions", .sessions), ("tags", .tags)]
        if let f = m.biblio.formations.first { ecrans.append(("formation", .formation(f.id))) }
        for sombre in Lanceur.argument("--apparence") == "clair" ? [false] : [false, true] {
            NSApp.appearance = NSAppearance(named: sombre ? .darkAqua : .aqua)
            for (nom, lieu) in ecrans {
                if case .formation(let f) = lieu { m.elementCible = m.biblio.descendants(f).first { !$0.fiche.estVide }?.id }
                m.lieu = lieu
                try? await Task.sleep(for: .seconds(1.2))
                guard let f = NSApp.windows.first(where: { $0.isVisible && $0.frame.width > 700 }), let v = f.contentView?.superview ?? f.contentView, let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { continue }
                v.cacheDisplay(in: v.bounds, to: r)
                try? r.representation(using: .png, properties: [:])?.write(to: dossier.appendingPathComponent("\(nom)-\(sombre ? "sombre" : "clair").png"))
            }
        }
        NSApp.appearance = NSAppearance(named: .aqua)
        if let f = m.biblio.formations.first {
            m.lieu = .formations; m.feuille = .recommencer(f.id); try? await Task.sleep(for: .seconds(2))
            photographier(NSApp.windows.compactMap(\.attachedSheet).first, dossier.appendingPathComponent("recommencer.png")); m.feuille = nil; try? await Task.sleep(for: .seconds(1))
        }
        if let e = Lanceur.argument("--essais") { await assistant(m, URL(fileURLWithPath: e), dossier) }
        NSApp.terminate(nil)
    }
    private static func photographier(_ f: NSWindow?, _ u: URL) {
        guard let v = f?.contentView?.superview ?? f?.contentView, let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: r); try? r.representation(using: .png, properties: [:])?.write(to: u)
    }
    /// Étapes de l'import, bibliothèque et réglages d'IA, avec les PDF d'essai.
    private static func assistant(_ m: AppModel, _ essais: URL, _ dossier: URL) async {
        NSApp.appearance = NSAppearance(named: .aqua)
        let a = AssistantModel(BrouillonImport(), app: m)
        a.ajouter(["python.pdf", "poo.pdf", "ml.pdf"].map { essais.appendingPathComponent($0) }); await a.attendre()
        a.changer { $0.mode = .fusionner }; a.analyser(); await a.attendre()
        guard a.b.base != nil else { return }
        for e in BrouillonImport.Etape.allCases {
            var b = a.b; b.etape = e; if e > .rapport { b.toutAccepter() }
            m.feuille = .assistant(b)
            try? await Task.sleep(for: .seconds(2))
            photographier(NSApp.windows.compactMap(\.attachedSheet).first, dossier.appendingPathComponent("import-\(e.rawValue).png"))
            m.feuille = nil
            try? await Task.sleep(for: .seconds(1))
        }
        a.changer { $0.toutAccepter() }
        if let id = try? a.terminer(suivie: false) { m.lieu = .tableau; m.ficheCible = id; try? await Task.sleep(for: .seconds(0.5)); m.lieu = .bibliotheque; try? await Task.sleep(for: .seconds(2)); photographier(NSApp.windows.first { $0.isVisible && $0.frame.width > 700 }, dossier.appendingPathComponent("bibliotheque-documents.png"))
            var p = ProfilIA(fournisseur: .trouver("ollama")); p.modele = "modele-local"; try? m.ia.enregistrer(p, cle: nil)
            var c = Conversation(formationId: id, elementId: nil); let d = m.biblio.documents(de: id)[0]
            c.messages = [.init(role: .utilisateur, texte: "Qu'est-ce qu'une variable ?"), .init(role: .assistant, texte: "Une variable est une **étiquette** posée sur une valeur [S1].", citations: [Citation(repere: "S1", origine: Origine(document: d.id, page: 1), document: d.nom)], moteur: "Exemple")]
            m.faire { try $0.enregistrer(c) }; m.converser(formation: id); try? await Task.sleep(for: .seconds(1.5))
            photographier(NSApp.windows.first { $0.isVisible && $0.frame.width > 700 }, dossier.appendingPathComponent("conversation-exemple.png"))
            let parties = m.biblio.passages(id).map(\.elementId), revoir = Marque(nom: L("marques.revoir", "À revoir"), symbole: .revoir, couleur: "#2468C2")
            m.faire { x in try x.enregistrer(revoir); for (i, q) in ["important", "nonApplicable", revoir.id].enumerated() where i < parties.count { try x.basculer(marque: q, sur: parties[i]) } }
            m.activer(id, true); m.suivre(formation: id, element: m.biblio.passages(id).first { $0.debut > 1 }?.elementId); try? await Task.sleep(for: .seconds(2))
            photographier(NSApp.windows.first { $0.isVisible && $0.frame.width > 700 }, dossier.appendingPathComponent("lecture.png"))
        }
        for (nom, v) in [("marques", AnyView(ConfigurerMarques())), ("ia-reglages", AnyView(ReglagesIA().frame(width: 720, height: 720))), ("ia-profil", AnyView(EditeurProfil(profil: ProfilIA(fournisseur: .trouver("anthropic")), connu: false)))] {
            let f = NSWindow(contentViewController: NSHostingController(rootView: v.environmentObject(m).environmentObject(m.ia).dansLaLangue().tint(.accent)))
            f.isReleasedWhenClosed = false; f.makeKeyAndOrderFront(nil); try? await Task.sleep(for: .seconds(3)); photographier(f, dossier.appendingPathComponent(nom + ".png")); f.close()
        }
    }

    /// Données fictives, pour remplir les écrans photographiés.
    fileprivate static func exemple(_ m: AppModel) {
        m.chargerFormationFournie()
        guard let f = m.biblio.formations.first else { return }
        let c = Calendar.francais, ajd = Date()
        func jour(_ n: Int, _ h: Int = 18) -> Date { c.date(bySettingHour: h, minute: 0, second: 0, of: c.date(byAdding: .day, value: n, to: ajd)!)! }
        m.faire { try $0.planifier(f.id, debut: jour(-20), heuresParSemaine: 7) }
        let feuilles = m.biblio.descendants(f.id).filter { m.biblio.enfants($0.id).isEmpty }
        for (i, e) in feuilles.prefix(30).enumerated() {
            m.faire { try $0.enregistrer(Session(formationId: f.id, elementId: e.id, debut: jour(-20 + i * 2 / 3), duree: Double(20 + i * 7 % 50) * 60, note: i % 4 == 0 ? "Relire le schéma" : "")) }
            if i < 22 { m.modifier(e.id) { $0.statut = .terminee } }
        }
        for i in 1...4 { m.faire { try $0.enregistrer(Session(formationId: f.id, elementId: feuilles[30 + i].id, debut: jour(i * 2), duree: 3600, planifiee: true)) } }
        if let t = m.biblio.tags.first(where: { $0.nom == "Python" }), let ch = m.biblio.descendants(f.id).first(where: { $0.titre.contains("Python") }) { m.faire { try $0.definirTags([t.id], sur: ch.id) } }
        m.modifier(feuilles[24].id) {
            $0.fiche.notes = "## À retenir\n- Une variable est une **étiquette**\n- Une liste se partage\n\n[ ] Refaire le schéma"; $0.fiche.resume = "Un objet range ensemble données et actions."; $0.fiche.aReviser = "Copie de liste"
            $0.fiche.liens = [.init(titre: "Tutoriel officiel", adresse: "https://docs.python.org/fr/3/tutorial/")]; $0.fiche.taches = [.init(texte: "Refaire l'exercice sans regarder")]
        }
        m.demarrer(formation: f.id, element: feuilles[30].id)
    }
}

/// Écrit tous les exports sans dialogue, pour les contrôler en ligne de commande.
@MainActor
enum Exports {
    static func ecrire(dans dossier: URL) -> Never {
        guard Lanceur.argument("--donnees") != nil else { print("Erreur : --exports s'utilise avec --donnees dossier"); exit(1) }
        let m = AppModel.partage
        if m.biblio.formations.isEmpty { Captures.exemple(m) }
        let b = m.biblio
        guard let f = b.formations.first, let json = m.faire({ try $0.exporter(f.id) }), let csv = m.faire({ $0.journalCSV() }) else { print("Erreur : \(m.erreur ?? m.ouvertureImpossible ?? "aucune formation")"); exit(1) }
        do {
            try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
            for (nom, d) in [("formations.xlsx", b.classeurExcel()), ("formations.pdf", RapportPDF.creer(b, formation: nil)), ("sessions.csv", Data(csv.utf8)), ("formation.json", json)] {
                try d.write(to: dossier.appendingPathComponent(nom), options: .atomic); print("\(nom) : \(d.count) octets")
            }
        } catch { print("Erreur : \(error.localizedDescription)"); exit(1) }
        exit(0)
    }
}
