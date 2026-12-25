import SwiftUI
import Coeur

struct RacineView: View {
    @EnvironmentObject private var modele: AppModel
    var body: some View {
        if let m = modele.ouvertureImpossible {
            ContentUnavailableView { Label(L("navigation.vos_donnees_ont_pu_etre", "Vos données n'ont pas pu être ouvertes"), systemImage: "externaldrive.badge.exclamationmark") } description: { Text(L("navigation.0_rien_ete_efface_dossier", "{0}\nRien n'a été effacé. Dossier : {1}", m, AppModel.dossier.path)) } actions: {
                Button(L("commun.restaurer_sauvegarde", "Restaurer une sauvegarde…")) { modele.restaurer() }
                Button(L("navigation.ouvrir_dossier", "Ouvrir le dossier")) { NSWorkspace.shared.open(AppModel.dossier) }
            }
        } else { contenu }
    }

    private var contenu: some View {
        NavigationSplitView {
            List(selection: $modele.lieu) {
                Section {
                    Label(L("commun.tableau_bord", "Tableau de bord"), systemImage: "chart.bar.xaxis").tag(Lieu.tableau)
                    Label(L("commun.recherche", "Recherche"), systemImage: "magnifyingglass").tag(Lieu.recherche)
                    Label(L("commun.mes_formations", "Mes formations"), systemImage: "books.vertical").badge(modele.biblio.enSuivi.count).tag(Lieu.formations)
                    Label(L("commun.suivre_formation", "Suivre la formation"), systemImage: "book").tag(Lieu.lecture)
                    Label(L("commun.bibliotheque", "Bibliothèque"), systemImage: "archivebox").tag(Lieu.bibliotheque)
                    Label(L("commun.conversation", "Conversation"), systemImage: "bubble.left.and.text.bubble.right").tag(Lieu.conversation)
                    Label(L("commun.calendrier", "Calendrier"), systemImage: "calendar").tag(Lieu.calendrier)
                    Label(L("commun.gantt", "Gantt"), systemImage: "chart.bar.doc.horizontal").tag(Lieu.gantt)
                    Label(L("navigation.sessions_travail", "Sessions de travail"), systemImage: "clock").tag(Lieu.sessions)
                    Label(L("commun.statistiques", "Statistiques"), systemImage: "chart.xyaxis.line").tag(Lieu.statistiques)
                    Label(L("commun.tags", "Tags"), systemImage: "tag").tag(Lieu.tags)
                    Label(L("navigation.parametres", "Paramètres"), systemImage: "gearshape").tag(Lieu.parametres)
                }
                Section(L("navigation.acces_direct", "Accès direct")) {
                    ForEach(modele.biblio.enSuivi) { f in
                        HStack { Image(systemName: f.statut.symbole).foregroundStyle(f.statut.couleur); Text(f.titre).lineLimit(1); Spacer(); Text(pourcent(modele.biblio.synthese(f.id).progression)).font(.caption).foregroundStyle(.secondary) }
                            .tag(Lieu.formation(f.id)).contextMenu { MenuFormation(formation: f) }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 210, ideal: 250)
        } detail: {
            // La barre est sous le contenu, et non en marge : les vues partagées (HSplitView) ignorent la marge et passeraient dessous.
            VStack(spacing: 0) {
                Group {
                    switch modele.lieu ?? .tableau {
                    case .tableau: TableauView()
                    case .recherche: RechercheView()
                    case .statistiques: StatistiquesView()
                    case .parametres: ReglagesView().padding(.top, 16).frame(maxWidth: .infinity, maxHeight: .infinity).navigationTitle(L("navigation.parametres", "Paramètres"))
                    case .formations: FormationsView()
                    case .lecture: LectureView()
                    case .bibliotheque: BibliothequeView()
                    case .conversation: ConversationView()
                    case .calendrier: CalendrierView()
                    case .gantt: GanttView()
                    case .sessions: SessionsView()
                    case .tags: TagsView()
                    case .formation(let id):
                        if modele.biblio.formation(id) != nil { FormationView(id: id).id(id) } else { FormationsView() }
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                BarreChrono()
            }
        }
        .sheet(item: $modele.feuille) { f in
            Group {
                switch f {
                case .formation(let x): EditeurFormation(formation: x)
                case .importer: ImportView()
                case .assistant(let b): AssistantView(b, app: modele)
                case .session(let s, let n): EditeurSession(session: s, nouvelle: n)
                case .planifier(let id): PlanifierView(id: id)
                case .recommencer(let id): RecommencerView(id: id)
                case .propositions(let id): PropositionsView(id: id)
                }
            }.environmentObject(modele).environmentObject(modele.ia).dansLaLangue().tint(.accent)
        }
        .alert(L("navigation.action_impossible", "Action impossible"), isPresented: Binding(get: { modele.erreur != nil }, set: { if !$0 { modele.erreur = nil } })) { Button(L("commun.ok", "OK")) {} } message: { Text(modele.erreur ?? "") }
        .alert(L("navigation.fait", "C'est fait"), isPresented: Binding(get: { modele.info != nil }, set: { if !$0 { modele.info = nil } })) { Button(L("commun.ok", "OK")) {} } message: { Text(modele.info ?? "") }
    }
}

struct Accueil: View {
    @EnvironmentObject private var modele: AppModel
    var body: some View {
        ContentUnavailableView { Label(L("navigation.aucune_formation_instant", "Aucune formation pour l'instant"), systemImage: "graduationcap") } description: { Text(L("navigation.importez_programme_creez_formation_commencez", "Importez un programme, créez une formation, ou commencez avec votre parcours AI Delivery Lead déjà découpé en chapitres.")) } actions: {
            Button(L("navigation.charger_mon_parcours_ai_delivery", "Charger mon parcours AI Delivery Lead")) { modele.chargerFormationFournie() }.buttonStyle(.borderedProminent)
            Button(L("commun.importer_formation_pdf", "Importer une formation (PDF)…")) { modele.importerPDF() }
            Button(L("commun.importer_autre_format", "Importer un autre format…")) { modele.feuille = .importer }
            Button(L("commun.nouvelle_formation", "Nouvelle formation…")) { modele.feuille = .formation(nil) }
        }
    }
}

struct BarreChrono: View {
    @EnvironmentObject private var modele: AppModel
    @State private var abandon = false
    var body: some View {
        if let c = modele.chrono {
            HStack(spacing: 14) {
                Image(systemName: c.enMarche ? "timer" : "pause.fill").foregroundStyle(c.enMarche ? Color.accent : .orange)
                VStack(alignment: .leading, spacing: 1) {
                    Text(modele.biblio.nom(formation: c.formationId, element: c.elementId)).fontWeight(.medium).lineLimit(1)
                    Text(c.enMarche ? L("navigation.session_cours_depuis_0", "Session en cours depuis {0}", c.debut.heure) : L("commun.pause", "En pause")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { t in Text(Duree.horloge(c.duree(a: t.date))).font(.title2.monospacedDigit().weight(.semibold)) }
                Button { modele.basculerPause() } label: { Label(c.enMarche ? L("navigation.pause", "Pause") : L("commun.reprendre", "Reprendre"), systemImage: c.enMarche ? "pause.fill" : "play.fill") }
                Button { modele.arreterChrono() } label: { Label(L("commun.arreter_enregistrer", "Arrêter et enregistrer"), systemImage: "stop.fill") }.buttonStyle(.borderedProminent)
                Button { abandon = true } label: { Image(systemName: "trash") }.buttonStyle(.borderless).help(L("navigation.abandonner_mesure", "Abandonner la mesure")).accessibilityLabel(L("navigation.abandonner_mesure", "Abandonner la mesure"))
            }
            .padding(.horizontal, 18).padding(.vertical, 10).background(.bar).overlay(alignment: .top) { Divider() }
            .confirmationDialog(L("navigation.abandonner_mesure_2", "Abandonner cette mesure ?"), isPresented: $abandon) { Button(L("navigation.abandonner_sans_enregistrer", "Abandonner sans enregistrer"), role: .destructive) { modele.annulerChrono() } } message: { Text(L("navigation.temps_mesure_sera_compte", "Le temps mesuré ne sera pas compté.")) }
        }
    }
}
