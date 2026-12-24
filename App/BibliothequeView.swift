import SwiftUI
import Coeur

/// Toutes les formations importées ou créées, les préparations et les imports interrompus.
struct BibliothequeView: View {
    enum Choix: Hashable { case formation(UUID), brouillon(UUID) }
    @EnvironmentObject private var app: AppModel
    @State private var recherche = ""
    @State private var archives = false
    @State private var choix: Choix?
    @State private var brouillons: [BrouillonImport] = []

    private func garder(_ t: [String]) -> Bool { recherche.isEmpty || t.contains { $0.normalise.contains(recherche.normalise) } }
    var body: some View {
        let b = app.biblio
        let l = b.formations.filter { f in f.archivee == archives && garder([f.titre, f.domaine, f.description] + b.tags(de: f.id).map(\.nom) + b.documents(de: f.id).map(\.nom)) }
        let br = archives ? [] : brouillons.filter { x in garder([x.titre] + x.documents.compactMap { b.document($0)?.nom }) }
        HSplitView {
            VStack(spacing: 0) {
                HStack { TextField(L("bibliotheque.titre_tag_document", "Titre, tag, document"), text: $recherche).textFieldStyle(.roundedBorder); Toggle(L("bibliotheque.archives", "Archives"), isOn: $archives) }.padding(10)
                Divider()
                List(selection: $choix) {
                    if !br.isEmpty { Section(L("bibliotheque.preparations_imports_cours", "Préparations et imports en cours")) { ForEach(br) { x in
                        Rangee(titre: x.titre, detail: x.prepare ? L("bibliotheque.pret_formation_non_creee", "Prêt, formation non créée") : L("bibliotheque.interrompu_etape_0_1", "Interrompu à l'étape {0} : {1}", x.etape.rawValue, x.etape.libelle), symbole: x.prepare ? "archivebox" : "clock.arrow.circlepath", couleur: .orange).tag(Choix.brouillon(x.id))
                    } } }
                    Section(L("commun.formations", "Formations")) {
                        ForEach(l) { f in
                            Rangee(titre: f.titre, detail: f.suivie ? L("bibliotheque.activee_suivi", "Activée pour le suivi") : L("bibliotheque.bibliotheque_seulement", "Dans la bibliothèque seulement"), symbole: f.suivie ? "play.circle.fill" : "books.vertical", couleur: f.suivie ? .accent : .secondary).tag(Choix.formation(f.id)).contextMenu { MenuFormation(formation: f) }
                        }
                        if l.isEmpty { Text(recherche.isEmpty ? L("bibliotheque.aucune_formation", "Aucune formation.") : L("bibliotheque.aucun_resultat", "Aucun résultat.")).foregroundStyle(.secondary) }
                    }
                }
            }.frame(minWidth: 260, idealWidth: 320, maxWidth: 420)
            Group {
                switch choix {
                case .formation(let id): if b.formation(id) != nil { FicheFormation(id: id).id(id) } else { vide }
                case .brouillon(let id): if let x = brouillons.first(where: { $0.id == id }) { fiche(x) } else { vide }
                case nil: vide
                }
            }.frame(minWidth: 480, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(L("commun.bibliotheque", "Bibliothèque"))
        .toolbar { Button { app.importerPDF() } label: { Label(L("commun.importer_formation", "Importer une formation"), systemImage: "doc.badge.plus") }.help(L("bibliotheque.importer_formation_partir_pdf", "Importer une formation à partir de PDF")) }
        .onAppear { recharger(); if let c = app.ficheCible { choix = .formation(c); app.ficheCible = nil } else if choix == nil, let f = l.first { choix = .formation(f.id) } }
        .onChange(of: app.feuille == nil) { _, ferme in if ferme { recharger(); if let c = app.ficheCible { choix = .formation(c); app.ficheCible = nil } } }
    }
    private var vide: some View { ContentUnavailableView { Label(L("bibliotheque.choisissez_formation", "Choisissez une formation"), systemImage: "books.vertical") } description: { Text(L("bibliotheque.importez_plusieurs_pdf_creer", "Ou importez un ou plusieurs PDF pour en créer une.")) } actions: { Button(L("bibliotheque.importer_formation", "Importer une formation…")) { app.importerPDF() } } }
    private func recharger() { brouillons = app.lire { try $0.brouillons() } ?? [] }

    private struct Rangee: View {
        var titre: String, detail: String, symbole: String, couleur: Color
        var body: some View { HStack(spacing: 10) { Image(systemName: symbole).foregroundStyle(couleur).frame(width: 20); VStack(alignment: .leading, spacing: 2) { Text(titre).lineLimit(1); Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1) } }.padding(.vertical, 2) }
    }

    private func fiche(_ x: BrouillonImport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(x.titre).font(.title2.weight(.semibold))
                Text(x.prepare ? L("bibliotheque.structure_validee_prete_devenir_formation", "Structure validée, prête à devenir une formation.") : L("bibliotheque.cet_import_ete_interrompu_etape", "Cet import a été interrompu à l'étape « {0} ». Vos choix sont gardés.", x.etape.libelle)).foregroundStyle(.secondary)
                HStack {
                    if x.prepare { Button(L("bibliotheque.creer_formation", "Créer la formation…")) { var y = x; y.mode = .creer; y.etape = .fin; app.feuille = .assistant(y) }.buttonStyle(.borderedProminent); Button(L("bibliotheque.revoir_structure", "Revoir la structure")) { var y = x; y.etape = .apercu; app.feuille = .assistant(y) }; Button(L("bibliotheque.exporter_json", "Exporter (JSON)…")) { app.exporterStructure(x) } }
                    else { Button(L("bibliotheque.reprendre_import", "Reprendre l'import")) { app.feuille = .assistant(x) }.buttonStyle(.borderedProminent) }
                    Button(L("commun.supprimer", "Supprimer…"), role: .destructive) {
                        let a = NSAlert(); a.messageText = L("commun.supprimer_0", "Supprimer « {0} » ?", x.titre); a.informativeText = L("bibliotheque.structure_analysee_effacee_copies_documents", "La structure analysée est effacée. Les copies de documents qui ne servent plus vont dans la corbeille ; vos fichiers d'origine ne bougent pas.")
                        a.addButton(withTitle: L("commun.annuler", "Annuler")); a.addButton(withTitle: L("commun.supprimer_2", "Supprimer")).hasDestructiveAction = true
                        if a.runModal() == .alertSecondButtonReturn { app.abandonner(x); choix = nil; recharger() }
                    }
                }
                Panneau(titre: L("commun.documents", "Documents")) { ForEach(x.documents.compactMap(app.biblio.document)) { Label(L("commun.0_1_pages", "{0}, {1} pages", $0.nom, $0.pages), systemImage: "doc.richtext") }; if let f = x.fusion.flatMap(app.biblio.document) { Label(L("commun.0_1_pages", "{0}, {1} pages", f.nom, f.pages), systemImage: "doc.on.doc") } }
                if let p = x.resultat { Panneau(titre: L("commun.0_elements", "{0} éléments", p.nombre)) { ForEach(p.plat.prefix(200), id: \.noeud.id) { n in Label(n.noeud.libelleComplet, systemImage: n.noeud.type.symbole).padding(.leading, CGFloat(n.niveau) * 18) }; if p.nombre > 200 { Text(L("bibliotheque.0_autres", "Et {0} autres.", p.nombre - 200)).foregroundStyle(.secondary) } } }
            }.padding(20)
        }
    }
}

/// Fiche d'une formation : identité, documents, structure reliée aux pages, historique.
struct FicheFormation: View {
    enum Onglet: String, CaseIterable { 
        case structure, documents, historique
        var nom: String { switch self { case .structure: return L("bibliotheque.structure", "Structure"); case .documents: return L("commun.documents", "Documents"); case .historique: return L("bibliotheque.historique", "Historique") } }
    }
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var ia: ServiceIA
    var id: UUID
    @State private var onglet = Onglet.structure
    @State private var choix: UUID?
    @State private var montre: Origine?
    @State private var texte: String?
    @State private var historique: [EntreeHistorique] = []
    @State private var detail: UUID?
    @State private var travail: Task<Void, Never>?

    var body: some View {
        if let f = app.biblio.formation(id) {
            let b = app.biblio, docs = b.documents(de: id), s = b.synthese(id)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(f.titre).font(.title2.weight(.semibold)).textSelection(.enabled); Spacer()
                        Label(f.archivee ? L("bibliotheque.archivee", "Archivée") : f.suivie ? L("bibliotheque.activee_suivi", "Activée pour le suivi") : L("bibliotheque.bibliotheque", "Dans la bibliothèque"), systemImage: f.archivee ? "archivebox" : f.suivie ? "play.circle.fill" : "books.vertical").font(.callout).foregroundStyle(f.suivie && !f.archivee ? Color.accent : .secondary)
                    }
                    if !f.description.isEmpty { Text(f.description).foregroundStyle(.secondary).lineLimit(3) }
                    Flux(espace: 14) {
                        if !f.domaine.isEmpty { Label(f.domaine, systemImage: "folder") }
                        Label(L("bibliotheque.ajoutee_0", "Ajoutée le {0}", f.creeLe.court), systemImage: "calendar")
                        Label(L("commun.0_elements", "{0} éléments", b.descendants(id).count), systemImage: "list.bullet.indent")
                        Label(historique.isEmpty ? L("bibliotheque.creee_application", "Créée dans l'application") : L("bibliotheque.structure_validee_par_vous", "Structure validée par vous"), systemImage: "checkmark.seal")
                        if s.nbSessions > 0 { Label(L("bibliotheque.0_sessions_1", "{0} sessions, {1}", s.nbSessions, Duree.texte(s.temps)), systemImage: "clock") }
                        ForEach(b.tags(de: id)) { PastilleTag(tag: $0) }
                    }.font(.callout).foregroundStyle(.secondary)
                    HStack {
                        if f.suivie { Button(L("bibliotheque.ouvrir_suivi", "Ouvrir le suivi")) { app.lieu = .formation(id) }.buttonStyle(.borderedProminent) } else { Button(L("commun.activer_suivi", "Activer le suivi")) { app.activer(id, true) }.buttonStyle(.borderedProminent); Button(L("bibliotheque.modifier_structure", "Modifier la structure")) { app.lieu = .formation(id) } }
                        Button(L("bibliotheque.ajouter_documents", "Ajouter des documents…")) { app.importerPDF(pour: id) }
                        Button(L("bibliotheque.converser", "Converser")) { app.converser(formation: id) }
                        Menu(L("bibliotheque.plus", "Plus")) {
                            if !docs.filter({ !$0.estFusion }).isEmpty { Menu(L("bibliotheque.reimporter_document", "Réimporter un document")) { ForEach(docs.filter { !$0.estFusion }) { d in Button(d.nom) { var x = BrouillonImport(formationCible: id); x.documents = [d.id]; x.moteur = ia.defaut; x.etape = .ia; app.feuille = .assistant(x) } } } }
                            Menu(L("bibliotheque.ameliorer_ia", "Améliorer avec l'IA")) { ForEach(ia.choix.filter { $0 != .regles }, id: \.self) { m in Menu(ia.nom(m)) { Button(L("bibliotheque.proposer_tags", "Proposer des tags")) { organiser(true, m) }; Button(L("bibliotheque.proposer_meilleure_organisation", "Proposer une meilleure organisation")) { organiser(false, m) } } } }.disabled(ia.choix.count < 2)
                            Button(L("commun.exporter_structure_json", "Exporter la structure (JSON)…")) { app.exporterStructure(id) }
                            if f.suivie { Button(L("bibliotheque.retirer_suivi_rien_efface", "Retirer du suivi (rien n'est effacé)")) { app.activer(id, false) } }
                            Divider()
                            MenuFormation(formation: f)
                        }.fixedSize()
                        if travail != nil { ProgressView().controlSize(.small); Button(L("commun.arreter", "Arrêter")) { travail?.cancel() } }
                    }
                    Picker(L("commun.rubrique", "Rubrique"), selection: $onglet) { ForEach(Onglet.allCases, id: \.self) { Text($0.nom).tag($0) } }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 380)
                }.padding(16)
                Divider()
                switch onglet {
                case .structure: structure(docs)
                case .documents: documents(docs)
                case .historique: journal
                }
            }
            .task(id: b.descendants(id).count) { historique = app.lire { try $0.historique(id) } ?? []; if montre == nil { montre = docs.first.map { Origine(document: $0.id, page: 1) } } }
        }
    }
    private func organiser(_ tags: Bool, _ m: BrouillonImport.Moteur) {
        guard let p = app.biblio.programme(id) else { return }
        travail = Task {
            do {
                let l = try await AssistantModel.propositions(p, tagsSeulement: tags, moteur: m, app: app)
                if l.isEmpty { app.info = L("commun.ia_rien_propose_plus", "L'IA n'a rien proposé de plus.") } else {
                    var x = BrouillonImport(formationCible: id); x.moteur = m; x.base = p; x.modifications = l; x.existants = Set(p.plat.map(\.noeud.id)); x.etape = .rapport
                    app.feuille = .assistant(x)
                }
            } catch is CancellationError {} catch { app.erreur = error.localizedDescription }
            travail = nil
        }
    }
    @ViewBuilder private func structure(_ docs: [DocumentSource]) -> some View {
        let b = app.biblio
        let arbre = List(selection: $choix) {
            ForEach(b.descendants(id)) { e in
                let src = b.sources(de: e.id)
                HStack(spacing: 8) { Image(systemName: e.type.symbole).foregroundStyle(.secondary).frame(width: 18); Text(e.libelleComplet).lineLimit(1); Spacer(); if let o = src.first?.origine { Text(L("commun.p_0", "p. {0}", o.page)).font(.caption).foregroundStyle(.secondary) } }
                    .padding(.leading, CGFloat(b.chemin(e.id).count - 1) * 18).tag(e.id)
                    .contextMenu { Button(L("bibliotheque.converser_cet_element", "Converser sur cet élément")) { app.converser(formation: id, element: e.id) }; Button(L("bibliotheque.ouvrir_formation", "Ouvrir dans la formation")) { app.ouvrir(e) }; ForEach(src, id: \.self) { s in Button(L("bibliotheque.voir_0_page_1", "Voir {0}, page {1}", b.document(s.origine.document)?.nom ?? L("bibliotheque.document", "le document"), s.origine.page)) { montre = s.origine; texte = s.texte } } }
            }
        }.onChange(of: choix) { _, c in if let s = c.flatMap({ b.sources(de: $0).first }) { montre = s.origine; texte = s.texte } }
        if docs.isEmpty { arbre } else { HSplitView { arbre.frame(minWidth: 260); if let montre { Visionneuse(origine: montre, texte: texte).frame(minWidth: 260) } } }
    }
    @ViewBuilder private func documents(_ docs: [DocumentSource]) -> some View {
        if docs.isEmpty { ContentUnavailableView(L("bibliotheque.aucun_document_rattache", "Aucun document rattaché"), systemImage: "doc", description: Text(L("bibliotheque.ajoutez_pdf_relier_chapitres_leurs", "Ajoutez des PDF pour relier les chapitres à leurs pages."))) }
        else {
            HSplitView {
                List(docs) { d in
                    Button { montre = Origine(document: d.id, page: 1); texte = nil } label: {
                        Label { VStack(alignment: .leading, spacing: 2) { Text(d.nom); Text((d.estFusion ? L("bibliotheque.fusion_0_documents", "Fusion de {0} documents, ", d.composition?.count ?? 0) : L("bibliotheque.original", "Original, ")) + L("bibliotheque.0_pages_ajoute_1", "{0} pages, ajouté le {1}", d.pages, d.ajouteLe.court)).font(.caption).foregroundStyle(.secondary) } } icon: { Image(systemName: d.estFusion ? "doc.on.doc" : "doc.richtext") }
                    }.buttonStyle(.plain).contextMenu { Button(L("bibliotheque.ouvrir_apercu", "Ouvrir dans Aperçu")) { NSWorkspace.shared.open(app.fichier(d)) }; Button(L("bibliotheque.montrer_finder", "Montrer dans le Finder")) { NSWorkspace.shared.activateFileViewerSelecting([app.fichier(d)]) } }
                }.frame(minWidth: 240)
                if let montre { Visionneuse(origine: montre, texte: texte).frame(minWidth: 280) }
            }
        }
    }
    @ViewBuilder private var journal: some View {
        if historique.isEmpty { ContentUnavailableView(L("bibliotheque.aucun_import_pdf", "Aucun import de PDF"), systemImage: "clock", description: Text(L("bibliotheque.chaque_import_chaque_mise_jour", "Chaque import et chaque mise à jour apparaîtront ici, avec leurs modifications."))) }
        else {
            List(historique) { h in
                DisclosureGroup(isExpanded: Binding(get: { detail == h.id }, set: { detail = $0 ? h.id : nil })) {
                    ForEach(h.modifications) { x in VStack(alignment: .leading, spacing: 2) { Text("\(x.nature.libelle), \(x.etat == .refusee ? L("bibliotheque.refusee", "refusée") : L("bibliotheque.acceptee", "acceptée"))").font(.caption).foregroundStyle(.secondary); Text("\(x.original)  →  \(x.propose)").font(.callout).textSelection(.enabled) } }
                    if h.modifications.isEmpty { Text(L("bibliotheque.aucune_modification_texte_origine", "Aucune modification du texte d'origine.")).foregroundStyle(.secondary) }
                } label: { VStack(alignment: .leading) { Text(L("bibliotheque.0_1_2", "{0}, le {1} à {2}", h.action, h.date.court, h.date.heure)); Text(h.resume).font(.caption).foregroundStyle(.secondary) } }
            }
        }
    }
}
