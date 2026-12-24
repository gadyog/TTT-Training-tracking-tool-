import Foundation
import PDFKit
import UserNotifications
import UniformTypeIdentifiers
import Coeur

/// Transforme un fichier en lignes à analyser.
enum Extracteur {
    enum Contenu { case lignes([LigneSource]), programme(ProgrammeImporte), export(FormationExportee) }
    static let types: [UTType] = [.pdf, .json, .plainText, .text] + ["docx", "xlsx", "md", "markdown", "txt"].compactMap { UTType(filenameExtension: $0) }

    static func lire(_ u: URL) throws -> Contenu {
        let acces = u.startAccessingSecurityScopedResource(); defer { if acces { u.stopAccessingSecurityScopedResource() } }
        let d = try Data(contentsOf: u)
        switch u.pathExtension.lowercased() {
        case "pdf": return .lignes(try pdf(d))
        case "docx": return .lignes(try Lecteurs.docx(d))
        case "xlsx": return .lignes(try Lecteurs.xlsx(d))
        case "json":
            switch try LecteurJSON.lire(d) { case .export(let x): return .export(x); case .programme(let p): return .programme(p) }
        case "doc", "xls": throw ErreurImport(L("notifications.ancien_format_office_enregistrez_fichier", "Ancien format Office : enregistrez le fichier en .docx ou .xlsx, puis réessayez."))
        case let e:
            guard let s = String(data: d, encoding: .utf8) ?? String(data: d, encoding: .utf16) ?? String(data: d, encoding: .windowsCP1252) else { throw ErreurImport(L("notifications.encodage_texte_non_reconnu", "Encodage du texte non reconnu.")) }
            return .lignes(Lecteurs.texte(s, markdown: e == "md" || e == "markdown"))
        }
    }

    static func pdf(_ d: Data) throws -> [LigneSource] {
        let doc: PDFDocument
        do { doc = try ServicePDF.ouvrir(d, nom: L("notifications.document", "Ce document"), motDePasse: nil) } catch ErreurPDF.motDePasse { throw ErreurImport(L("notifications.pdf_protege_par_mot_passe", "Ce PDF est protégé par un mot de passe. L'import de formation PDF permet de le saisir.")) }
        let l = try ServicePDF.lignes(doc, document: UUID()).flatMap(\.lignes)
        guard l.contains(where: { $0.texte.contains(where: \.isLetter) }) else { throw ErreurImport(L("notifications.pdf_contient_images_aucun_texte", "Ce PDF ne contient que des images : aucun texte à analyser. Convertissez-le d'abord avec une reconnaissance de texte.")) }
        return l
    }
}

// MARK: Notifications locales
enum Notifications {
    /// Un essai avec `--donnees` ne doit ni effacer ni remplacer les rappels des vraies données.
    static var possible: Bool { Bundle.main.bundleIdentifier != nil && Lanceur.argument("--donnees") == nil && Lanceur.argument("--captures") == nil }
    static func demander() async -> Bool {
        guard possible else { return false }
        return (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Reprogramme tout à partir des données : échéances, sessions planifiées, rappel quotidien.
    static func programmer(_ b: Bibliotheque) async {
        guard possible else { return }
        let u = UserDefaults.standard, centre = UNUserNotificationCenter.current(), c = Calendar.francais, maintenant = Date()
        centre.removeAllPendingNotificationRequests()
        guard u.bool(forKey: "notifs") else { return }
        func reglage(_ k: String, _ d: Int) -> Int { u.object(forKey: k) as? Int ?? d }
        var l: [(Date, String, String)] = []
        let heure = reglage("notifHeure", 9)
        if u.object(forKey: "notifEcheances") as? Bool ?? true {
            let avance = reglage("notifJours", 1)
            for e in b.echeances(apres: maintenant) {
                guard let f = e.finPrevue, let j = c.date(byAdding: .day, value: -avance, to: f), let d = c.date(bySettingHour: heure, minute: 0, second: 0, of: j) else { continue }
                l.append((d, L("notifications.echeance_0", "Échéance : {0}", e.titre), avance == 0 ? L("notifications.terminer_aujourd_hui", "À terminer aujourd'hui.") : L("notifications.terminer_0", "À terminer le {0}.", f.formatted(.dateTime.day().month(.wide).locale(Langue.courante.locale)))))
            }
        }
        if u.object(forKey: "notifSessions") as? Bool ?? true {
            let avance = reglage("notifMinutes", 15)
            for s in b.sessions where s.planifiee { l.append((s.debut.addingTimeInterval(TimeInterval(-avance * 60)), L("notifications.session_prevue", "Session prévue"), "\(b.nom(formation: s.formationId, element: s.elementId)), \(Duree.texte(s.duree))")) }
        }
        // macOS limite le nombre de rappels en attente : les plus proches d'abord.
        for (d, t, m) in l.filter({ $0.0 > maintenant }).sorted(by: { $0.0 < $1.0 }).prefix(60) {
            let k = UNMutableNotificationContent(); k.title = t; k.body = m; k.sound = .default
            try? await centre.add(UNNotificationRequest(identifier: UUID().uuidString, content: k, trigger: UNCalendarNotificationTrigger(dateMatching: c.dateComponents([.year, .month, .day, .hour, .minute], from: d), repeats: false)))
        }
        if u.bool(forKey: "notifQuotidien") {
            let k = UNMutableNotificationContent(); k.title = L("notifications.heure_apprendre", "C'est l'heure d'apprendre"); k.body = L("notifications.quelques_minutes_suffisent_garder_rythme", "Quelques minutes suffisent pour garder le rythme."); k.sound = .default
            try? await centre.add(UNNotificationRequest(identifier: "quotidien", content: k, trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: reglage("notifQuotidienHeure", 19), minute: 0), repeats: true)))
        }
    }
}
