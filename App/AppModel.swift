import SwiftUI
import Coeur

enum Lieu: Hashable { case tableau, recherche, statistiques, parametres, formations, lecture, bibliotheque, conversation, calendrier, gantt, sessions, tags, formation(UUID) }

enum Feuille: Identifiable {
    case formation(Formation?), importer, session(Session, nouvelle: Bool), planifier(UUID), recommencer(UUID), propositions(UUID), assistant(BrouillonImport)
    var id: String {
        switch self {
        case .formation(let f): return "f\(f?.id.uuidString ?? "")"
        case .importer: return "i"
        case .session(let s, _): return "s\(s.id)"
        case .planifier(let i): return "p\(i)"
        case .recommencer(let i): return "r\(i)"
        case .propositions(let i): return "o\(i)"
        case .assistant(let b): return "a\(b.id)"
        }
    }
}

/// Modèle de vue principal : relie le magasin de données à l'interface.
@MainActor
final class AppModel: ObservableObject {
    static let partage = AppModel()

    @Published private(set) var biblio = Bibliotheque()
    @Published private(set) var chrono: Chrono?
    @Published var lieu: Lieu? = .tableau
    @Published var feuille: Feuille?
    /// Élément à montrer à l'ouverture d'une formation (résultat de recherche, échéance).
    @Published var elementCible: UUID?
    @Published var erreur: String?
    @Published var info: String?
    @Published private(set) var ouvertureImpossible: String?
    let ia = ServiceIA()
    /// Formation et élément ouverts dans la conversation.
    @Published var sujet: (formation: UUID, element: UUID?)?
    /// Formation à montrer en ouvrant la bibliothèque.
    @Published var ficheCible: UUID?
    /// Formation ouverte dans « Suivre la formation » ; à défaut, la dernière lue.
    @Published var formationLue: UUID?
    /// Partie à montrer en ouvrant cet écran.
    @Published var partieCible: UUID?
    private var magasin: Magasin?
    private var battement: Timer?
    private var notifications: Task<Void, Never>?

    nonisolated static let dossier: URL = {
        if let b = Lanceur.argument("--donnees") { return URL(fileURLWithPath: b, isDirectory: true) }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("LearningTrack AI", isDirectory: true)
    }()
    static var fichier: URL { dossier.appendingPathComponent("donnees.sqlite") }
    static var pieces: URL { dossier.appendingPathComponent("Pieces", isDirectory: true) }
    static var documents: URL { dossier.appendingPathComponent("Documents", isDirectory: true) }
    static var sauvegardes: URL { dossier.appendingPathComponent("Sauvegardes", isDirectory: true) }

    private init() { ia.app = self; ouvrir() }

    private func ouvrir() {
        do {
            try FileManager.default.createDirectory(at: Self.sauvegardes, withIntermediateDirectories: true)
            try copierAvantMigration()
            let m = try Magasin(chemin: Self.fichier.path)
            magasin = m; biblio = m.biblio; ouvertureImpossible = nil
            if var c = m.chrono { c.recuperer(); try m.enregistrer(chrono: c); chrono = c }
            ia.charger()
            sauvegardeDuJour()
            programmerNotifications()
        } catch { ouvertureImpossible = error.localizedDescription }
    }

    /// Les données d'une version antérieure sont copiées telles quelles avant d'être mises au nouveau format.
    private func copierAvantMigration() throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: Self.fichier.path), let v = Magasin.version(chemin: Self.fichier.path), v > 0, v < Magasin.versionActuelle else { return }
        let d = Self.sauvegardes.appendingPathComponent("Avant mise à jour (format \(v))", isDirectory: true)
        guard !fm.fileExists(atPath: d.path) else { return }
        try fm.createDirectory(at: d, withIntermediateDirectories: true)
        for x in ["", "-wal", "-shm"] where fm.fileExists(atPath: Self.fichier.path + x) { try fm.copyItem(atPath: Self.fichier.path + x, toPath: d.appendingPathComponent("donnees.sqlite" + x).path) }
    }

    /// Accès sans message d'erreur automatique, pour les écrans qui montrent eux-mêmes l'erreur.
    func lancer<T>(_ action: (Magasin) throws -> T) throws -> T {
        guard let magasin else { throw ErreurImport(L("application.vos_donnees_ouvertes", "Vos données ne sont pas ouvertes.")) }
        defer { biblio = magasin.biblio }
        return try action(magasin)
    }
    /// Lecture seule, sans rafraîchir l'interface.
    func lire<T>(_ action: (Magasin) throws -> T?) -> T? { magasin.flatMap { try? action($0) } }

    /// Exécute une modification et met à jour toute l'interface ; affiche l'erreur s'il y en a une.
    @discardableResult
    func faire<T>(_ action: (Magasin) throws -> T) -> T? {
        guard let magasin else { return nil }
        do { let r = try action(magasin); biblio = magasin.biblio; programmerNotifications(); return r }
        catch { erreur = error.localizedDescription; return nil }
    }

    func modifier(_ id: UUID, _ f: (inout Element) -> Void) {
        guard var e = biblio.elements[id] else { return }
        let avant = e; f(&e)
        if e != avant { faire { try $0.enregistrer(e) } }
    }

    func ouvrir(_ e: Element) { elementCible = e.id; lieu = .formation(e.formationId) }

    /// Terminer est toujours un geste explicite ; s'il reste du contenu ouvert, on demande quoi en faire.
    func terminer(_ id: UUID) {
        guard var e = biblio.elements[id] else { return }
        let restants = biblio.descendants(id).filter { $0.statut != .terminee && $0.statut != .abandonnee }.count
        var tout = false
        if restants > 0 {
            let a = NSAlert(); a.messageText = L("application.terminer_0", "Terminer « {0} » ?", e.titre)
            a.informativeText = L("application.0_sous_element_termines", "{0} sous-élément(s) ne sont pas terminés.", restants)
            a.addButton(withTitle: L("application.terminer_aussi_contenu", "Terminer aussi le contenu")); a.addButton(withTitle: L("application.seulement_cet_element", "Seulement cet élément")); a.addButton(withTitle: L("commun.annuler", "Annuler"))
            switch a.runModal() { case .alertFirstButtonReturn: tout = true; case .alertSecondButtonReturn: break; default: return }
        }
        e.statut = .terminee
        faire { try $0.enregistrer(e, terminerContenu: tout) }
    }
    func changerStatut(_ id: UUID, _ s: Statut) { if s == .terminee { terminer(id) } else { modifier(id) { $0.statut = s } } }

    // MARK: Pièces jointes
    func fichier(_ p: Fiche.Piece) -> URL { Self.pieces.appendingPathComponent(p.id.uuidString, isDirectory: true).appendingPathComponent(p.nom) }
    /// Le fichier est copié : l'original peut ensuite bouger sans rien casser.
    func joindre(_ u: URL, a id: UUID) {
        let acces = u.startAccessingSecurityScopedResource(); defer { if acces { u.stopAccessingSecurityScopedResource() } }
        do {
            let v = try u.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
            guard v.isDirectory != true else { throw ErreurImport(L("application.dossier_peut_etre_joint_compressez", "Un dossier ne peut pas être joint. Compressez-le d'abord.")) }
            let p = Fiche.Piece(nom: u.lastPathComponent, taille: v.fileSize ?? 0), cible = fichier(p)
            try FileManager.default.createDirectory(at: cible.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: u, to: cible)
            modifier(id) { $0.fiche.pieces.append(p) }
        } catch { erreur = L("application.piece_ete_jointe_0", "La pièce n'a pas été jointe : {0}", error.localizedDescription) }
    }
    func retirer(_ p: Fiche.Piece, de id: UUID) {
        modifier(id) { $0.fiche.pieces.removeAll { $0.id == p.id } }
        guard biblio.elements[id]?.fiche.pieces.contains(where: { $0.id == p.id }) == false else { return }
        try? FileManager.default.trashItem(at: fichier(p).deletingLastPathComponent(), resultingItemURL: nil)
    }

    // MARK: Documents
    func fichier(_ d: DocumentSource) -> URL { ServicePDF.fichier(d, dans: Self.documents) }
    /// Met à la corbeille les PDF que plus rien n'utilise.
    func rangerDocuments() {
        for d in lire({ try $0.documentsOrphelins() }) ?? [] {
            guard (try? lancer { try $0.oublier(document: d.id) }) != nil else { continue }
            try? FileManager.default.trashItem(at: fichier(d).deletingLastPathComponent(), resultingItemURL: nil)
        }
    }
    func abandonner(_ b: BrouillonImport) { faire { try $0.supprimer(brouillon: b.id) }; rangerDocuments() }
    /// Ouvre l'assistant en 8 étapes, avec le moteur choisi par défaut.
    func importerPDF(pour formation: UUID? = nil) { var b = BrouillonImport(formationCible: formation); b.moteur = ia.defaut; feuille = .assistant(b) }
    func converser(formation: UUID, element: UUID? = nil) { sujet = (formation, element); lieu = .conversation }
    func suivre(formation: UUID, element: UUID? = nil) { formationLue = formation; partieCible = element; lieu = .lecture }
    func activer(_ id: UUID, _ oui: Bool) {
        if !oui, chrono?.formationId == id { arreterChrono(ouvrir: false) }
        faire { try $0.activer(id, oui) }
    }

    // MARK: Chronomètre
    func demarrer(formation: UUID, element: UUID?) {
        guard biblio.formation(formation)?.suivie != false else { erreur = L("application.formation_seulement_bibliotheque_activez_son", "Cette formation est seulement dans la bibliothèque. Activez son suivi pour mesurer votre temps."); return }
        if chrono != nil { arreterChrono(ouvrir: false) }
        definir(Chrono(formationId: formation, elementId: element))
    }
    func pause() { if var c = chrono, c.enMarche { c.pause(); definir(c) } }
    func basculerPause() {
        guard var c = chrono else { return }
        if c.enMarche { c.pause() } else { c.reprendre() }
        definir(c)
    }
    /// Enregistre la durée mesurée, puis ouvre la session pour y ajouter une note.
    func arreterChrono(ouvrir: Bool = true) {
        guard let c = chrono else { return }
        let s = Session(formationId: c.formationId, elementId: c.elementId, debut: c.debut, duree: c.duree().rounded())
        guard s.duree >= 1, biblio.formation(s.formationId) != nil, s.elementId == nil || biblio.elements[s.elementId!] != nil else { definir(nil); return }
        guard faire({ try $0.enregistrer(s) }) != nil else { return }     // en cas d'erreur, la mesure n'est pas perdue
        definir(nil)
        if ouvrir { feuille = .session(s, nouvelle: false) }
    }
    func annulerChrono() { definir(nil) }
    private func definir(_ c: Chrono?) {
        chrono = c
        do { try magasin?.enregistrer(chrono: c) } catch { erreur = error.localizedDescription }
        battement?.invalidate(); battement = nil
        guard c?.enMarche == true else { return }
        battement = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, var c = self.chrono, c.enMarche else { return }
                c.vuA = Date(); try? self.magasin?.enregistrer(chrono: c)
            }
        }
    }

    // MARK: Raccourcis
    func nouvelleSession(formation: UUID? = nil, element: UUID? = nil, le jour: Date? = nil, planifiee: Bool = false) {
        let courante: UUID? = { if case .formation(let i) = lieu { return i }; return nil }()
        guard let f = formation ?? courante ?? biblio.sessions.last?.formationId ?? biblio.enSuivi.first?.id else { return }
        guard biblio.formation(f)?.suivie != false else { erreur = L("application.formation_seulement_bibliotheque_activez_son_2", "Cette formation est seulement dans la bibliothèque. Activez son suivi pour y ajouter des sessions."); return }
        let c = Calendar.francais
        let debut = jour.flatMap { c.date(bySettingHour: planifiee ? 18 : c.component(.hour, from: Date()), minute: 0, second: 0, of: $0) } ?? Date().addingTimeInterval(-3600)
        feuille = .session(Session(formationId: f, elementId: element, debut: debut, duree: 3600, planifiee: planifiee), nouvelle: true)
    }
    func supprimer(formation id: UUID) {
        do { try sauvegarder() } catch { erreur = L("application.rien_ete_supprime_sauvegarde_prealable", "Rien n'a été supprimé : la sauvegarde préalable a échoué. {0}", error.localizedDescription); return }
        if chrono?.formationId == id { annulerChrono() }
        if lieu == .formation(id) { lieu = .formations }
        faire { try $0.supprimer(formation: id) }
        rangerDocuments()
    }
    func aRecommencer(_ id: UUID) -> Bool { magasin?.aRecommencer(id) ?? false }
    static var avantRecommencement: URL { sauvegardes.appendingPathComponent("Avant de recommencer", isDirectory: true) }
    /// Le suivi actuel est d'abord gardé deux fois : sauvegarde complète, et fichier de la formation que rien n'efface ensuite.
    func recommencer(formation id: UUID, _ o: Magasin.Recommencement) -> Bool {
        do {
            guard let magasin else { throw ErreurImport(L("application.vos_donnees_ouvertes", "Vos données ne sont pas ouvertes.")) }
            NotificationCenter.default.post(name: .enregistrerTout, object: nil)
            try sauvegarder()
            try FileManager.default.createDirectory(at: Self.avantRecommencement, withIntermediateDirectories: true)
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH-mm-ss"
            let u = Self.avantRecommencement.appendingPathComponent(nomFichier(id).prefix(80) + " " + f.string(from: Date()) + ".json")
            try magasin.exporter(id).write(to: u, options: .atomic)
        } catch { erreur = L("application.rien_ete_modifie_sauvegarde_prealable", "Rien n'a été modifié : la sauvegarde préalable a échoué. {0}", error.localizedDescription); return false }
        if chrono?.formationId == id { annulerChrono() }
        return faire { try $0.recommencer(id, o) } != nil
    }
    func supprimer(element id: UUID) {
        if let c = chrono?.elementId, c == id || biblio.descendants(id).contains(where: { $0.id == c }) { annulerChrono() }
        faire { try $0.supprimer(element: id) }
    }
    func chargerFormationFournie() {
        guard let u = Bundle.main.url(forResource: "formation-ai-delivery-lead", withExtension: "json"), let d = try? Data(contentsOf: u),
              case .programme(let p)? = try? LecteurJSON.lire(d) else { erreur = L("application.programme_fourni_introuvable_application", "Le programme fourni est introuvable dans l'application."); return }
        if let id = faire({ try $0.ajouter(p) }) { lieu = .formation(id) }
    }

    // MARK: Fichiers
    func exporter(_ id: UUID) {
        guard let f = biblio.formation(id), let d = faire({ try $0.exporter(id) }) else { return }
        ecrire(d, nom: f.titre.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-") + ".json")
    }
    /// Format interne versionné, relisible par l'import.
    func exporterStructure(_ id: UUID) {
        guard let p = biblio.programme(id), let d = try? SchemaFormation(p, documents: biblio.documents(de: id)).json() else { return }
        ecrire(d, nom: nomFichier(id) + L("application.structure_json", " (structure).json"))
    }
    func exporterStructure(_ b: BrouillonImport) {
        guard let d = try? b.schema(biblio.documents).json() else { return }
        ecrire(d, nom: b.titre.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-") + L("application.structure_json", " (structure).json"))
    }
    func exporterExcel(_ id: UUID? = nil) { ecrire(biblio.classeurExcel(formation: id), nom: nomFichier(id) + ".xlsx") }
    func exporterPDF(_ id: UUID? = nil) { ecrire(RapportPDF.creer(biblio, formation: id), nom: nomFichier(id) + ".pdf") }
    private func nomFichier(_ id: UUID?) -> String { (biblio.formation(id)?.titre ?? L("commun.mes_formations", "Mes formations")).replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-") }
    func exporterJournal() { if let s = faire({ $0.journalCSV() }) { ecrire(Data(s.utf8), nom: L("application.journal_sessions_csv", "Journal des sessions.csv")) } }
    private func ecrire(_ d: Data, nom: String) {
        let p = NSSavePanel(); p.nameFieldStringValue = nom; p.canCreateDirectories = true
        guard p.runModal() == .OK, let u = p.url else { return }
        do { try d.write(to: u, options: .atomic); info = L("application.fichier_enregistre_0", "Fichier enregistré : {0}", u.lastPathComponent) } catch { erreur = error.localizedDescription }
    }
    private func sauvegarder(_ nom: String? = nil) throws {
        guard let magasin else { return }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH-mm-ss"
        let u = Self.sauvegardes.appendingPathComponent((nom ?? f.string(from: Date())) + "." + Sauvegarde.suffixe, isDirectory: true)
        if FileManager.default.fileExists(atPath: u.path) { return }
        try Sauvegarde.creer(magasin, pieces: Self.pieces, documents: Self.documents, vers: u)
        // On garde les 20 plus récentes ; ce dossier ne contient que les sauvegardes de l'application.
        let tous = try FileManager.default.contentsOfDirectory(at: Self.sauvegardes, includingPropertiesForKeys: nil).filter { $0.pathExtension == Sauvegarde.suffixe }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        for v in tous.dropFirst(20) { try FileManager.default.removeItem(at: v) }
    }
    func sauvegarderAvantMiseAJour() -> Bool {
        do { try sauvegarder(); return true } catch { self.erreur = L("application.rien_ete_modifie_sauvegarde_prealable", "Rien n'a été modifié : la sauvegarde préalable a échoué. {0}", error.localizedDescription); return false }
    }
    private func sauvegardeDuJour() {
        guard !biblio.formations.isEmpty else { return }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        do { try sauvegarder(f.string(from: Date())) } catch { self.erreur = L("application.sauvegarde_automatique_echoue_0", "La sauvegarde automatique a échoué : {0}", error.localizedDescription) }
    }
    func sauvegarderMaintenant() { do { try sauvegarder(); info = L("application.sauvegarde_creee_controlee", "Sauvegarde créée et contrôlée.") } catch { self.erreur = error.localizedDescription } }
    /// Copie une sauvegarde ailleurs : disque externe, autre dossier.
    func sauvegarderSous() {
        guard let magasin else { return }
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true; p.prompt = L("application.sauvegarder_ici", "Sauvegarder ici")
        guard p.runModal() == .OK, let d = p.url else { return }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH-mm-ss"
        do { try Sauvegarde.creer(magasin, pieces: Self.pieces, documents: Self.documents, vers: d.appendingPathComponent("LearningTrack " + f.string(from: Date()) + "." + Sauvegarde.suffixe, isDirectory: true)); info = L("application.sauvegarde_creee_controlee_0", "Sauvegarde créée et contrôlée dans {0}.", d.lastPathComponent) } catch { self.erreur = error.localizedDescription }
    }
    func restaurer() {
        let p = NSOpenPanel(); p.directoryURL = Self.sauvegardes; p.canChooseDirectories = true; p.canChooseFiles = true; p.prompt = L("application.choisir", "Choisir"); p.message = L("application.choisissez_sauvegarde_0", "Choisissez une sauvegarde (.{0})", Sauvegarde.suffixe)
        guard p.runModal() == .OK, let u = p.url else { return }
        do {
            let m = try Sauvegarde.verifier(u)
            let a = NSAlert(); a.messageText = L("application.restaurer_sauvegarde", "Restaurer cette sauvegarde ?")
            a.informativeText = L("application.creee_0_1_formations_2", "Créée le {0} : {1} formations, {2} éléments, {3} sessions. Contrôle réussi.\nElle remplacera vos données actuelles, qui seront d'abord sauvegardées.", m.creeLe.court, m.formations, m.elements, m.sessions)
            a.addButton(withTitle: L("application.restaurer", "Restaurer")); a.addButton(withTitle: L("commun.annuler", "Annuler"))
            guard a.runModal() == .alertFirstButtonReturn else { return }
            if magasin != nil { try sauvegarder() }
            pause(); battement?.invalidate(); battement = nil; feuille = nil; lieu = .tableau
            chrono = nil; magasin = nil
            defer { ouvrir() }
            try Sauvegarde.restaurer(u, base: Self.fichier, pieces: Self.pieces, documents: Self.documents)
            info = L("application.sauvegarde_restauree", "Sauvegarde restaurée.")
        } catch { self.erreur = L("application.restauration_impossible_vos_donnees_ont", "Restauration impossible, vos données n'ont pas changé. {0}", error.localizedDescription) }
    }

    // MARK: Notifications
    func programmerNotifications() {
        notifications?.cancel()
        let b = biblio
        notifications = Task { try? await Task.sleep(for: .seconds(1)); if !Task.isCancelled { await Notifications.programmer(b) } }
    }
}
