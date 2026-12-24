import SwiftUI
import UniformTypeIdentifiers
import Coeur

/// Choix de la langue. Elle est fixée au lancement : les menus, les dialogues du système
/// et le sens des fenêtres (droite à gauche en arabe) ne changent pas dans une application ouverte.
enum Langues {
    static let livrees = Lanceur.argument("--langues").map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? (Bundle.main.resourceURL ?? URL(fileURLWithPath: ".")).appendingPathComponent("Langues", isDirectory: true)
    static let dossier = DossierLangues(livrees: livrees, dossier: AppModel.dossier.appendingPathComponent("Langues", isDirectory: true))
    static private(set) var erreur: String?

    static func demarrer() {
        do { try dossier.preparer() } catch { erreur = error.localizedDescription }
        let code = Lanceur.argument("--langue") ?? dossier.choix ?? dossier.parDefaut(Locale.preferredLanguages)
        Langue.courante = dossier.charger(code) ?? dossier.charger("fr") ?? .francais
        // Réglages de ce lancement seulement : rien n'est écrit dans les préférences du Mac.
        let l = Langue.courante, d = UserDefaults.standard
        var a = d.volatileDomain(forName: UserDefaults.argumentDomain)
        a["AppleLanguages"] = [l.code, "fr"]; a["AppleTextDirection"] = l.droiteAGauche; a["NSForceRightToLeftWritingDirection"] = l.droiteAGauche
        d.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        d.setVolatileDomain(a, forName: UserDefaults.argumentDomain)
    }

    /// Rouvre l'application quand celle-ci est bien fermée : deux copies n'ouvrent jamais les données ensemble.
    @MainActor static func relancer() {
        var arguments = Array(CommandLine.arguments.dropFirst())
        for x in ["--langue", "--relancer"] { if let i = arguments.firstIndex(of: x) { arguments.removeSubrange(i..<min(i + 2, arguments.count)) } }
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.2; done; p=\"$2\"; shift 2; exec /usr/bin/open -n \"$p\" --args \"$@\"", "sh", String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath] + arguments
        do { try p.run(); NSApp.terminate(nil) } catch { AppModel.partage.erreur = error.localizedDescription }
    }
}

struct ReglagesLangue: View {
    @EnvironmentObject private var modele: AppModel
    @State private var langues = Langues.dossier.disponibles()
    @State private var choix = Langue.courante.code

    var body: some View {
        Section(L("langues.titre", "Langue")) {
            Picker(L("langues.titre", "Langue"), selection: $choix) { ForEach(langues, id: \.code) { Text($0.nom).tag($0.code) } }
                .onChange(of: choix) { _, n in if n != Langue.courante.code { proposer(n) } }
            HStack {
                Button(L("langues.ouvrir_dossier", "Ouvrir le dossier des langues")) { NSWorkspace.shared.open(Langues.dossier.dossier) }
                Button(L("langues.appliquer", "Appliquer mes modifications")) { proposer(Langue.courante.code) }
            }
            Text(L("langues.aide", "Un fichier texte par langue, une ligne par texte : la variable, puis sa traduction. Vos modifications sont gardées lors des mises à jour.")).font(.callout).foregroundStyle(.secondary)
            HStack {
                Button(L("langues.exporter_modele", "Exporter un modèle…")) { exporter() }
                Button(L("langues.ajouter", "Ajouter une langue…")) { ajouter() }
                Button(L("langues.retablir", "Rétablir les textes d'origine…")) { retablir() }
            }
            if let e = Langues.erreur { Text(e).foregroundStyle(.orange) }
            let p = Langue.courante.problemes
            if !p.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Label(L("langues.lignes_ignorees", "Lignes ignorées dans {0} : {1}. Le texte d'origine est affiché à leur place.", Langue.courante.code + ".txt", p.count), systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    ForEach(p.prefix(8), id: \.ligne) { Text(L("langues.ligne_0", "Ligne {0} : {1}", $0.ligne, $0.message)).font(.callout).foregroundStyle(.secondary) }
                }
            }
        }
    }
    private func demander(_ titre: String, _ detail: String, _ oui: String) -> Bool {
        let a = NSAlert(); a.messageText = titre; a.informativeText = detail
        a.addButton(withTitle: oui); a.addButton(withTitle: L("commun.annuler", "Annuler"))
        return a.runModal() == .alertFirstButtonReturn
    }
    private func proposer(_ code: String) {
        let nom = langues.first { $0.code == code }?.nom ?? code
        let detail = L("langues.relance_detail", "L'application se ferme puis se rouvre. Vos données sont enregistrées ; un chronomètre en marche est mis en pause.")
        guard demander(L("langues.relance_titre", "Relancer LearningTrack AI en {0} ?", nom), detail, L("langues.relancer", "Relancer")) else { choix = Langue.courante.code; return }
        do { try Langues.dossier.choisir(code); Langues.relancer() } catch { choix = Langue.courante.code; modele.erreur = error.localizedDescription }
    }
    private func exporter() {
        let p = NSSavePanel(); p.allowedContentTypes = [.plainText]; p.nameFieldStringValue = L("langues.nom_modele", "modele-langue.txt")
        guard p.runModal() == .OK, let u = p.url else { return }
        do { try Data(Langues.dossier.modele(depuis: Langue.courante.code).utf8).write(to: u, options: .atomic); NSWorkspace.shared.activateFileViewerSelecting([u]) } catch { modele.erreur = error.localizedDescription }
    }
    private func ajouter() {
        let p = NSOpenPanel(); p.allowedContentTypes = [.plainText]; p.message = L("langues.choisir_fichier", "Choisissez un fichier de langue traduit, par exemple de.txt")
        guard p.runModal() == .OK, let u = p.url else { return }
        do {
            let a = try Langues.dossier.examiner(u)
            var detail = L("langues.bilan", "Textes traduits : {0} sur {1}. Les autres s'afficheront en français.", a.traduits, a.total)
            if !a.langue.problemes.isEmpty { detail += "\n" + a.langue.problemes.prefix(5).map { L("langues.ligne_0", "Ligne {0} : {1}", $0.ligne, $0.message) }.joined(separator: "\n") }
            if a.existe { detail += "\n" + L("langues.remplacement", "Le fichier {0} existe déjà. Il sera remplacé et rangé dans « Anciennes ».", a.langue.code + ".txt") }
            guard demander(L("langues.ajouter_0", "Ajouter « {0} » ?", a.langue.nom), detail, L("commun.ajouter", "Ajouter")) else { return }
            try Langues.dossier.ajouter(a); langues = Langues.dossier.disponibles(); proposer(a.langue.code)
        } catch { modele.erreur = error.localizedDescription }
    }
    private func retablir() {
        guard demander(L("langues.retablir_titre", "Rétablir les textes d'origine ?"), L("langues.retablir_detail", "Les fichiers fournis retrouvent leurs textes d'origine. Vos versions sont rangées dans « Anciennes ». Les langues que vous avez ajoutées ne changent pas."), L("langues.retablir_bouton", "Rétablir")) else { return }
        do { try Langues.dossier.retablir(); langues = Langues.dossier.disponibles(); proposer(Langue.courante.code) } catch { modele.erreur = error.localizedDescription }
    }
}
