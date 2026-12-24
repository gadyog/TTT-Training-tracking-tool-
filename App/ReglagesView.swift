import SwiftUI
import Coeur

struct ReglagesView: View {
    @EnvironmentObject private var modele: AppModel
    @AppStorage("apparence") private var apparence = "systeme"
    @AppStorage("barreMenus") private var barreMenus = true
    @AppStorage("notifs") private var notifs = false
    @AppStorage("notifEcheances") private var echeances = true
    @AppStorage("notifSessions") private var sessions = true
    @AppStorage("notifQuotidien") private var quotidien = false
    @AppStorage("notifHeure") private var heure = 9
    @AppStorage("notifJours") private var jours = 1
    @AppStorage("notifMinutes") private var minutes = 15
    @AppStorage("notifQuotidienHeure") private var heureQuotidien = 19
    @State private var refus = false
    @State private var onglet = "general"

    /// Sélecteur simple : la barre d'onglets de macOS s'affichait en noir à l'intérieur de la fenêtre principale.
    private var onglets: [(String, String)] {
        [("general", L("parametres.general", "Général")), ("notifications", L("parametres.notifications", "Notifications")),
         ("ia", L("parametres.intelligence_artificielle", "Intelligence artificielle")), ("donnees", L("parametres.donnees", "Données"))]
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $onglet) { ForEach(onglets, id: \.0) { Text($0.1).tag($0.0) } }
                .pickerStyle(.segmented).labelsHidden().fixedSize().padding(.top, 14)
            switch onglet {
            case "notifications":
                Form {
                    Toggle(L("parametres.activer_notifications", "Activer les notifications"), isOn: $notifs).onChange(of: notifs) { _, oui in
                        guard oui else { modele.programmerNotifications(); return }
                        Task { refus = !(await Notifications.demander()); if refus { notifs = false } else { modele.programmerNotifications() } }
                    }
                    if refus { Text(L("parametres.macos_refusees_autorisez_learningtrack_ai", "macOS les a refusées. Autorisez LearningTrack AI dans Réglages Système > Notifications.")).foregroundStyle(.orange) }
                    Section(L("parametres.echeances", "Échéances")) {
                        Toggle(L("parametres.rappeler_fins_prevues", "Rappeler les fins prévues"), isOn: $echeances)
                        Stepper(jours == 0 ? L("parametres.jour_meme", "Le jour même") : L("parametres.0_jour_avant", "{0} jour(s) avant", jours), value: $jours, in: 0...14); Stepper(L("parametres.a_0_h", "À {0} h", heure), value: $heure, in: 6...22)
                    }.disabled(!notifs)
                    Section(L("parametres.sessions_planifiees", "Sessions planifiées")) { Toggle(L("parametres.rappeler_sessions", "Rappeler les sessions"), isOn: $sessions); Stepper(L("parametres.0_minutes_avant", "{0} minutes avant", minutes), value: $minutes, in: 0...120, step: 5) }.disabled(!notifs)
                    Section(L("parametres.habitude", "Habitude")) { Toggle(L("parametres.rappel_quotidien", "Rappel quotidien"), isOn: $quotidien); Stepper(L("parametres.a_0_h", "À {0} h", heureQuotidien), value: $heureQuotidien, in: 6...23) }.disabled(!notifs)
                }.formStyle(.grouped)
                    .onChange(of: [echeances, sessions, quotidien].description + "\(heure)-\(jours)-\(minutes)-\(heureQuotidien)") { _, _ in modele.programmerNotifications() }
            case "ia": ReglagesIA()
            case "donnees":
                Form {
                    Section(L("parametres.sauvegardes", "Sauvegardes")) {
                        Text(L("parametres.sauvegarde_complete_pieces_jointes_pdf", "Une sauvegarde complète, pièces jointes et PDF compris, est créée et contrôlée chaque jour d'utilisation. Les 20 dernières sont gardées sur ce Mac.")).foregroundStyle(.secondary)
                        Button(L("commun.sauvegarder_maintenant", "Sauvegarder maintenant")) { modele.sauvegarderMaintenant() }; Button(L("parametres.sauvegarder_ailleurs_disque_externe", "Sauvegarder ailleurs (disque externe…)")) { modele.sauvegarderSous() }; Button(L("commun.restaurer_sauvegarde", "Restaurer une sauvegarde…")) { modele.restaurer() }; Button(L("parametres.ouvrir_dossier_donnees", "Ouvrir le dossier des données")) { NSWorkspace.shared.open(AppModel.dossier) }
                    }
                    Section(L("parametres.export_toutes_formations", "Export de toutes les formations")) { Button(L("commun.excel_xlsx", "Excel (.xlsx)…")) { modele.exporterExcel() }; Button(L("commun.pdf", "PDF…")) { modele.exporterPDF() }; Button(L("parametres.exporter_journal_sessions_csv", "Exporter le journal des sessions (CSV)…")) { modele.exporterJournal() } }
                }.formStyle(.grouped)
            default:
                Form {
                    ReglagesLangue()
                    Picker(L("parametres.apparence", "Apparence"), selection: $apparence) { Text(L("parametres.comme_mac", "Comme le Mac")).tag("systeme"); Text(L("parametres.clair", "Clair")).tag("clair"); Text(L("parametres.sombre", "Sombre")).tag("sombre") }
                    Toggle(L("parametres.afficher_chronometre_barre_menus", "Afficher le chronomètre dans la barre des menus"), isOn: $barreMenus)
                }.formStyle(.grouped)
            }
        }.frame(minWidth: 600, maxWidth: 760, minHeight: 480)
    }
}
