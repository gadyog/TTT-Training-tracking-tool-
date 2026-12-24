import SwiftUI
import Coeur

@MainActor
final class ConversationModel: ObservableObject {
    @Published var fil: Conversation?
    @Published var question = ""
    @Published var erreur: String?
    @Published private(set) var occupe = false
    /// Documents pris en compte, pour l'annoncer avant l'envoi.
    @Published private(set) var portee: [UUID: ClosedRange<Int>] = [:]
    @Published private(set) var elargie = false
    private var tache: Task<Void, Never>?
    private var pages: [PageTexte] = []

    func ouvrir(_ f: UUID, _ e: UUID?, _ app: AppModel) {
        arreter()
        fil = app.lire { try $0.conversation(formation: f, element: e) } ?? Conversation(formationId: f, elementId: e)
        portee = AssistantFormation.portee(app.biblio, formation: f, element: e); elargie = false
        // Chapitre sans page connue : on cherche dans tous les documents de la formation, et on le dit.
        if portee.isEmpty, e != nil { portee = AssistantFormation.portee(app.biblio, formation: f, element: nil); elargie = !portee.isEmpty }
        pages = portee.keys.flatMap { d in app.lire { try $0.pages(d) } ?? [] }
        erreur = nil
    }
    func arreter() { tache?.cancel() }
    func attendre() async { await tache?.value }
    func envoyer(_ q: String, moteur m: BrouillonImport.Moteur, app: AppModel) {
        let q = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, tache == nil, var c = fil else { return }
        erreur = nil
        do {
            guard let moteur = try app.ia.moteur(m) else { throw ErreurImport(L("conversation.choisissez_ia_converser_vous_pouvez", "Choisissez une IA pour converser. Vous pouvez en ajouter une dans Paramètres > Intelligence artificielle.")) }
            let b = app.biblio, sujet = b.nom(formation: c.formationId, element: c.elementId)
            let petit = moteur.capacite < 10_000
            let budget = petit ? Int(Double(moteur.capacite) * 0.6) : min(40_000, moteur.capacite * 7 / 10)
            let noms = Dictionary(uniqueKeysWithValues: portee.keys.map { ($0, b.document($0)?.nom ?? L("commun.document", "Document")) })
            let ordre = b.documents(de: c.formationId).map(\.id)
            let tri = pages.sorted { (ordre.firstIndex(of: $0.origine.document) ?? 0, $0.origine.page) < (ordre.firstIndex(of: $1.origine.document) ?? 0, $1.origine.page) }
            let extraits = AssistantFormation.passages(q + " " + (c.elementId.flatMap { b.elements[$0]?.titre } ?? ""), pages: tri, noms: noms, budget: budget, portee: portee)
            let plan = b.descendants(c.elementId ?? c.formationId).prefix(petit ? 20 : 60).map(\.libelleComplet)
            let d = AssistantFormation.demande(q, sujet: sujet, plan: Array(plan), passages: extraits, historique: petit ? Array(c.messages.suffix(2)) : c.messages)
            let liste = noms.values.sorted().joined(separator: ", ")
            let cle = portee.sorted { $0.key.uuidString < $1.key.uuidString }.map { "\($0.key)\($0.value)" }.joined(separator: ",")
            guard app.ia.accord(m, contenu: extraits.isEmpty ? L("conversation.votre_question_plan_formation_sans", "votre question et le plan de la formation, sans document") : L("conversation.votre_question_plan_extraits_0", "votre question, le plan et des extraits de : {0}. Cet accord vaut pour les questions suivantes sur les mêmes pages, jusqu'à la fermeture de l'application.", liste), caracteres: d.caracteres, demandes: 1, extrait: extraits.first?.texte ?? q, cle: "conversation|\(c.formationId)|\(cle)") else { return }
            c.messages.append(.init(role: .utilisateur, texte: q)); fil = c; question = ""; occupe = true
            tache = Task {
                do {
                    let r = try await horsInterface { try await moteur.repondre(d) }
                    let x = AssistantFormation.controler(r.texte, passages: extraits)
                    c.messages.append(.init(role: .assistant, texte: x.texte, citations: x.citations, moteur: app.ia.nom(m), avertissement: [x.avertissement, r.coupee ? L("conversation.reponse_ete_coupee_avant_fin", "La réponse a été coupée avant la fin.") : nil].compactMap { $0 }.joined(separator: " ").vide))
                    // La conversation affichée a pu changer entre-temps : la réponse est rangée avec la sienne.
                    if fil?.id == c.id { fil = c }
                    app.faire { try $0.enregistrer(c) }
                } catch {
                    // La question revient dans le champ pour être renvoyée.
                    if fil?.id == c.id { fil?.messages.removeLast(); if question.isEmpty { question = q }; if !(error is CancellationError) { erreur = error.localizedDescription } }
                }
                occupe = false; tache = nil
            }
        } catch { erreur = error.localizedDescription }
    }
    func effacer(_ app: AppModel) { guard let c = fil else { return }; app.faire { try $0.supprimer(conversation: c.id) }; fil = Conversation(formationId: c.formationId, elementId: c.elementId) }
}
private extension String { var vide: String? { isEmpty ? nil : self } }

struct ConversationView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var ia: ServiceIA
    @StateObject private var m = ConversationModel()
    @State private var formation: UUID?
    @State private var element: UUID?
    @State private var moteur: BrouillonImport.Moteur = .regles
    @State private var page: Origine?
    @State private var effacement = false

    var body: some View {
        Group {
            if app.biblio.formations.isEmpty { Accueil() }
            else if ia.choix.count < 2 {
                ContentUnavailableView { Label(L("conversation.aucune_ia_disponible", "Aucune IA disponible"), systemImage: "sparkles") } description: { Text(L("conversation.ajoutez_connexion_ligne_ia_locale", "Ajoutez une connexion en ligne ou une IA locale. Le reste de l'application fonctionne sans IA.")) } actions: { Button(L("conversation.ouvrir_parametres", "Ouvrir les paramètres")) { app.lieu = .parametres }.buttonStyle(.borderedProminent) }
            } else {
                HSplitView {
                    VStack(spacing: 0) { entete; Divider(); fil; Divider(); saisie }.frame(minWidth: 460, maxWidth: .infinity)
                    if let page {
                        VStack(spacing: 0) { HStack { Text(L("conversation.source_citee", "Source citée")).font(.headline); Spacer(); Button { self.page = nil } label: { Image(systemName: "xmark") }.buttonStyle(.borderless).help(L("commun.fermer", "Fermer")).accessibilityLabel(L("conversation.fermer_source", "Fermer la source")) }.padding(8); Divider(); Visionneuse(origine: page) }.frame(minWidth: 320, idealWidth: 420)
                    }
                }
            }
        }
        .navigationTitle(L("commun.conversation", "Conversation"))
        .onAppear {
            if let s = app.sujet { formation = s.formation; element = s.element; app.sujet = nil }
            if app.biblio.formation(formation) == nil { formation = (app.biblio.enSuivi.first ?? app.biblio.formations.first)?.id; element = nil }
            moteur = ia.defaut != .regles ? ia.defaut : ia.choix.first { $0 != .regles } ?? .regles
            rouvrir()
        }
        .onDisappear { m.arreter() }
    }
    private func rouvrir() { page = nil; if let formation { m.ouvrir(formation, element, app) } }

    private var entete: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker(L("commun.formation", "Formation"), selection: Binding(get: { formation }, set: { formation = $0; element = nil; rouvrir() })) { ForEach(app.biblio.formations) { Text($0.titre).tag(UUID?.some($0.id)) } }
                if let formation { ChoixElement(formation: formation, element: Binding(get: { element }, set: { element = $0; rouvrir() })) }
            }
            HStack {
                ChoixMoteur(titre: "IA", sansRegles: true, moteur: $moteur).frame(maxWidth: 380)
                Spacer()
                Button(L("conversation.effacer_conversation", "Effacer la conversation…")) { effacement = true }.disabled(m.fil?.messages.isEmpty != false || m.occupe)
                    .confirmationDialog(L("conversation.effacer_conversation_2", "Effacer cette conversation ?"), isPresented: $effacement) { Button(L("conversation.effacer", "Effacer"), role: .destructive) { m.effacer(app) } }
            }
            let n = m.portee.values.reduce(0) { $0 + $1.count }
            Text(m.portee.isEmpty ? L("conversation.aucun_document_rattache_ia_repondra", "Aucun document rattaché : l'IA répondra avec ses connaissances générales, sans source.") : L("conversation.sources_0_document_1_page", "Sources : {0} document(s), {1} page(s)", m.portee.count, n) + (m.elargie ? L("conversation.chapitre_relie_aucune_page_recherche", ". Ce chapitre n'est relié à aucune page : la recherche couvre toute la formation.") : ".")).font(.caption).foregroundStyle(m.portee.isEmpty ? Color.orange : .secondary)
        }.padding(12)
    }
    private var fil: some View {
        ScrollViewReader { d in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(m.fil?.messages ?? []) { x in bulle(x).id(x.id) }
                    if m.occupe { HStack { ProgressView().controlSize(.small); Text(L("conversation.reponse_cours", "Réponse en cours…")).foregroundStyle(.secondary); Button(L("commun.arreter", "Arrêter")) { m.arreter() } }.id("attente") }
                    if let e = m.erreur { Label(e, systemImage: "exclamationmark.triangle").foregroundStyle(.red).textSelection(.enabled) }
                    if m.fil?.messages.isEmpty != false, !m.occupe { ContentUnavailableView(L("conversation.posez_question", "Posez une question"), systemImage: "bubble.left.and.text.bubble.right", description: Text(L("conversation.reponses_citent_pages_vos_documents", "Les réponses citent les pages de vos documents quand elles s'y appuient."))).frame(maxWidth: .infinity) }
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            }.onChange(of: m.fil?.messages.count) { _, _ in if let i = m.fil?.messages.last?.id { d.scrollTo(i, anchor: .top) } }
        }
    }
    private func bulle(_ x: Conversation.Message) -> some View {
        let moi = x.role == .utilisateur
        return VStack(alignment: .leading, spacing: 8) {
            if !moi { Text(x.moteur).font(.caption).foregroundStyle(.secondary) }
            if moi { Text(x.texte).textSelection(.enabled) } else { TexteMarkdown(texte: x.texte) }
            if !x.citations.isEmpty { Flux { ForEach(x.citations) { c in Button { page = c.origine } label: { Label("[\(c.repere)] \(c.libelle)", systemImage: "doc.text.magnifyingglass") }.controlSize(.small) } } }
            if let a = x.avertissement { Label(a, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
            if !moi {
                HStack {
                    Button(L("conversation.copier", "Copier")) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(x.texte + (x.citations.isEmpty ? "" : L("conversation.sources", "\n\nSources\n") + x.citations.map { "[\($0.repere)] \($0.libelle)" }.joined(separator: "\n")), forType: .string) }
                    if let e = element { Button(L("conversation.ajouter_notes_element", "Ajouter aux notes de l'élément")) { app.modifier(e) { $0.fiche.notes += ($0.fiche.notes.isEmpty ? "" : "\n\n") + L("conversation.reponse_ia_0", "## Réponse de l'IA, {0}\n", x.date.court) + x.texte + (x.citations.isEmpty ? "" : "\n\n" + x.citations.map { "- [\($0.repere)] \($0.libelle)" }.joined(separator: "\n")) }; app.info = L("conversation.reponse_ajoutee_notes", "Réponse ajoutée aux notes.") } }
                }.buttonStyle(.borderless).font(.caption)
            }
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(moi ? Color.accent.opacity(0.12) : Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
    }
    private var saisie: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { ForEach(AssistantFormation.Tache.allCases) { t in Button(t.libelle) { if let formation { m.envoyer(t.question(element.flatMap { app.biblio.elements[$0]?.titre } ?? app.biblio.formation(formation)?.titre ?? ""), moteur: moteur, app: app) } } } }.controlSize(.small)
            HStack(alignment: .bottom) {
                TextField(L("conversation.votre_question", "Votre question"), text: $m.question, axis: .vertical).lineLimit(1...6).textFieldStyle(.roundedBorder).onSubmit { m.envoyer(m.question, moteur: moteur, app: app) }
                Button(L("commun.envoyer", "Envoyer")) { m.envoyer(m.question, moteur: moteur, app: app) }.buttonStyle(.borderedProminent).disabled(m.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if ia.profil(moteur)?.envoieDehors == true { Text(L("conversation.ligne_votre_accord_demande_avant", "En ligne : votre accord est demandé avant le premier envoi. Vos notes, dates et sessions ne partent jamais.")).font(.caption).foregroundStyle(.secondary) }
        }.disabled(m.occupe).padding(12)
    }
}
