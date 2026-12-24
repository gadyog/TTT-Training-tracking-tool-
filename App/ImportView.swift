import SwiftUI
import UniformTypeIdentifiers
import Coeur

/// Modèle de vue de l'import : lire, analyser, corriger, valider.
@MainActor
final class ImportModel: ObservableObject {
    @Published var programme: ProgrammeImporte?
    @Published var colle = ""
    @Published var moteur: BrouillonImport.Moteur = .regles
    @Published var enCours = false
    @Published var erreur: String?
    @Published var choix: UUID?
    @Published private(set) var annulations: [ProgrammeImporte] = []

    /// Lecture et analyse se font hors de l'interface : un gros document ne la bloque pas.
    func lire(_ u: URL, _ app: AppModel, _ fini: @escaping () -> Void) {
        enCours = true; erreur = nil
        let nom = u.deletingPathExtension().lastPathComponent
        Task {
            do {
                switch try await Task.detached(operation: { try Extracteur.lire(u) }).value {
                case .lignes(let l): enCours = false; analyser(l, nom: nom, app); return
                case .programme(var p): if p.titre.isEmpty { p.titre = nom }; p.signalerDoublons(); p.proposerTags(); programme = p; annulations = []
                case .export(let x):
                    guard !app.biblio.formations.contains(where: { $0.titre.normalise == x.formation.titre.normalise }) || Self.accepterHomonyme(x.formation.titre) else { break }
                    if let id = app.faire({ try $0.reimporter(x) }) { app.lieu = .formation(id); fini() }
                }
            } catch { erreur = error.localizedDescription }
            enCours = false
        }
    }
    static func accepterHomonyme(_ titre: String) -> Bool {
        let a = NSAlert(); a.messageText = L("import.formation_0_existe_deja", "Une formation « {0} » existe déjà", titre); a.informativeText = L("import.importer_nouveau_cree_seconde_formation", "L'importer de nouveau crée une seconde formation séparée.")
        a.addButton(withTitle: L("commun.annuler", "Annuler")); a.addButton(withTitle: L("import.importer_quand_meme", "Importer quand même"))
        return a.runModal() == .alertSecondButtonReturn
    }
    func analyserCollage(_ app: AppModel) { analyser(Lecteurs.texte(colle, markdown: colle.contains("\n#") || colle.hasPrefix("#") || colle.contains("\n|")), nom: "", app) }
    private func analyser(_ l: [LigneSource], nom: String, _ app: AppModel) {
        let ia: (any MoteurIA)?
        do { ia = try app.ia.moteur(moteur) } catch { erreur = error.localizedDescription; return }
        if let ia {
            let t = AnalyseurIA.texte(l)
            guard app.ia.accord(moteur, contenu: L("import.texte_document", "le texte de ce document"), caracteres: t.count, demandes: t.count / max(1, ia.capacite) + 1, extrait: t, cle: nil) else { return }
        }
        let analyseur: any AnalyseurProgramme = ia.map { AnalyseurIA(moteur: $0) } ?? AnalyseurLocal()
        enCours = true; erreur = nil
        Task {
            defer { enCours = false }
            do {
                var p = try await Task.detached { try await analyseur.analyser(l) }.value
                if p.titre.isEmpty { p.titre = nom }
                if p.nombre == 0 { erreur = L("import.aucune_structure_reconnue_ajoutez_reperes", "Aucune structure reconnue. Ajoutez des repères comme « Chapitre 1 : … » ou « 1.1 … », ou créez la formation à la main.") } else { programme = p; annulations = [] }
            } catch { erreur = error.localizedDescription }
        }
    }
    func changer(_ f: (inout ProgrammeImporte) -> Void) {
        guard var p = programme else { return }
        let avant = p; f(&p)
        if p != avant { annulations.append(avant); programme = p }
    }
    func annuler() { if let p = annulations.popLast() { programme = p } }
}

struct ImportView: View {
    @EnvironmentObject private var modele: AppModel
    @Environment(\.dismiss) private var fermer
    @StateObject private var m = ImportModel()
    @State private var selecteur = false
    @State private var survol = false

    var body: some View {
        VStack(spacing: 0) { if m.programme == nil { source } else { apercu } }
            .frame(width: 900, height: 660)
            .fileImporter(isPresented: $selecteur, allowedContentTypes: Extracteur.types) { r in
                switch r { case .success(let u): m.lire(u, modele) { fermer() }; case .failure(let e): m.erreur = e.localizedDescription }
            }
            .alert(L("import.import_impossible", "Import impossible"), isPresented: Binding(get: { m.erreur != nil }, set: { if !$0 { m.erreur = nil } })) { Button(L("commun.ok", "OK")) {} } message: { Text(m.erreur ?? "") }
    }

    private var source: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L("import.importer_autre_format", "Importer un autre format")).font(.title2.weight(.semibold))
            Button { selecteur = true } label: {
                VStack(spacing: 8) { Image(systemName: "doc.badge.arrow.up").font(.system(size: 34)).foregroundStyle(Color.accent); Text(L("import.choisir_fichier_deposer_ici", "Choisir un fichier ou le déposer ici")).font(.headline); Text(L("import.pdf_word_docx_markdown_texte", "PDF, Word (.docx), Markdown, texte, Excel (.xlsx), JSON")).foregroundStyle(.secondary) }
                    .frame(maxWidth: .infinity).frame(height: 150).contentShape(Rectangle())
                    .background(survol ? Color.accent.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(survol ? Color.accent : Color.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6])))
            }.buttonStyle(.plain)
                .dropDestination(for: URL.self) { u, _ in guard let f = u.first else { return false }; m.lire(f, modele) { fermer() }; return true } isTargeted: { survol = $0 }
            HStack { Text(L("import.plusieurs_pdf_apercu_rapport_modifications", "Pour un ou plusieurs PDF avec aperçu et rapport de modifications :")).foregroundStyle(.secondary); Button(L("import.ouvrir_assistant_pdf", "Ouvrir l'assistant PDF")) { fermer(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { modele.importerPDF() } } }.font(.callout)
            Text(L("import.coller_texte_programme", "Ou coller le texte du programme")).font(.headline)
            TextEditor(text: $m.colle).font(.body.monospaced()).padding(6).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.3)))
            HStack {
                ChoixMoteur(titre: L("import.analyse", "Analyse"), moteur: $m.moteur).frame(maxWidth: 360)
                if modele.ia.profil(m.moteur)?.envoieDehors == true { Text(L("import.votre_accord_sera_demande_avant", "Votre accord sera demandé avant tout envoi.")).font(.caption).foregroundStyle(.orange) }
                Spacer()
                if m.enCours { ProgressView().controlSize(.small) }
                Button(L("commun.annuler", "Annuler"), role: .cancel) { fermer() }.keyboardShortcut(.cancelAction)
                Button(L("import.analyser_texte", "Analyser le texte")) { m.analyserCollage(modele) }.keyboardShortcut(.defaultAction).disabled(m.colle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || m.enCours)
            }
        }.padding(22)
    }

    @ViewBuilder private var apercu: some View {
        if let p = m.programme {
            let doutes = p.doutes.count
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    TextField(L("import.titre_formation", "Titre de la formation"), text: Binding(get: { m.programme?.titre ?? "" }, set: { m.programme?.titre = $0 })).font(.title3).textFieldStyle(.roundedBorder)
                    if !p.objectif.isEmpty { Text(L("import.objectifs_reperes_0", "Objectifs repérés : {0}", p.objectif.replacingOccurrences(of: "\n", with: " ; "))).font(.callout).foregroundStyle(.secondary).lineLimit(2) }
                    let tags = p.plat.filter { !$0.noeud.tags.isEmpty }.count
                    if tags > 0 || !p.tags.isEmpty { HStack { Text(L("import.tags_proposes", "Tags proposés : ") + (p.tags.isEmpty ? "" : p.tags.map { "#" + $0 }.joined(separator: " ") + ", ") + L("commun.0_elements", "{0} éléments", tags)).font(.callout).foregroundStyle(.secondary); Button(L("import.mettre_tags", "Ne pas mettre de tags")) { m.changer { $0.retirerTags() } }.controlSize(.small) } }
                    HStack {
                        Text(L("import.0_elements_detectes", "{0} éléments détectés.", p.nombre)).foregroundStyle(.secondary)
                        if doutes > 0 { Label(L("import.0_confirmer_avant_import", "{0} à confirmer avant l'import", doutes), systemImage: "questionmark.circle.fill").foregroundStyle(.orange); Button(L("import.tout_confirmer", "Tout confirmer")) { m.changer { $0.toutValider() } }; Button(L("import.retirer_tous_doutes", "Retirer tous les doutes")) { m.changer { p in for d in p.doutes { p.supprimer(d.id, garderEnfants: true) } } } }
                        Spacer()
                        Button { m.annuler() } label: { Label(L("import.annuler_modification", "Annuler la modification"), systemImage: "arrow.uturn.backward") }.labelStyle(.iconOnly).disabled(m.annulations.isEmpty).help(L("import.annuler_derniere_correction", "Annuler la dernière correction")).keyboardShortcut("z")
                    }
                }.padding(16)
                Divider()
                List(selection: $m.choix) {
                    ForEach(p.plat, id: \.noeud.id) { x in ligne(x.noeud, x.niveau).tag(x.noeud.id) }
                    if !p.ignorees.isEmpty {
                        Section {
                            DisclosureGroup(L("import.0_lignes_laissees_cote_texte", "{0} lignes laissées de côté (texte courant)", p.ignorees.count)) {
                                ForEach(Array(p.ignorees.enumerated()).prefix(300), id: \.offset) { i, t in
                                    HStack { Text(t.texte).lineLimit(2).foregroundStyle(.secondary); Spacer(); Button(L("commun.reprendre", "Reprendre")) { m.changer { $0.reprendre(ligne: i, apres: m.choix) } }.buttonStyle(.borderless) }
                                }
                            }
                        }
                    }
                }
                Divider()
                HStack(spacing: 8) {
                    if let c = m.choix {
                        outil(L("import.monter", "Monter"), "arrow.up") { $0.monter(c) }; outil(L("import.descendre", "Descendre"), "arrow.down") { $0.descendre(c) }
                        outil(L("commun.sortir_niveau", "Sortir d'un niveau"), "decrease.indent") { $0.desimbriquer(c) }; outil(L("import.placer_precedent", "Placer dans le précédent"), "increase.indent") { $0.imbriquer(c) }
                        outil(L("import.fusionner_precedent", "Fusionner avec le précédent"), "arrow.triangle.merge") { $0.fusionnerAvecPrecedent(c) }; outil(L("commun.supprimer_2", "Supprimer"), "trash") { $0.supprimer(c) }
                    } else { Text(L("import.choisissez_ligne_deplacer_fusionner_supprimer", "Choisissez une ligne pour la déplacer, la fusionner ou la supprimer.")).font(.callout).foregroundStyle(.secondary) }
                    Spacer()
                    Button(L("import.retour", "Retour")) { m.programme = nil; m.choix = nil }
                    Button(L("commun.annuler", "Annuler"), role: .cancel) { fermer() }.keyboardShortcut(.cancelAction)
                    Button(L("commun.importer", "Importer")) { NSApp.keyWindow?.makeFirstResponder(nil); DispatchQueue.main.async(execute: importer) }.buttonStyle(.borderedProminent).disabled(doutes > 0 || p.nombre == 0)
                        .help(doutes > 0 ? L("import.confirmez_supprimez_abord_elements_orange", "Confirmez ou supprimez d'abord les éléments en orange") : L("import.creer_formation", "Créer la formation"))
                }.padding(14)
            }
        }
    }
    private func outil(_ t: String, _ i: String, _ f: @escaping (inout ProgrammeImporte) -> Void) -> some View { Button { m.changer(f) } label: { Label(t, systemImage: i) }.labelStyle(.iconOnly).help(t) }
    private func importer() {
        guard let p = m.programme, !modele.biblio.formations.contains(where: { $0.titre.normalise == p.titre.normalise }) || ImportModel.accepterHomonyme(p.titre) else { return }
        if let id = modele.faire({ try $0.ajouter(p) }) { modele.lieu = .formation(id); fermer() }
    }

    private func ligne(_ n: NoeudImport, _ k: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Menu { ForEach(TypeElement.allCases) { t in Button(t.libelle) { m.changer { $0.modifier(n.id) { $0.type = t } } } } } label: { Label(n.type.libelle, systemImage: n.type.symbole) }.frame(width: 160)
                ChampValide(titre: L("commun.titre", "Titre"), valeur: n.titre) { t in m.changer { $0.modifier(n.id) { $0.titre = t } } }.textFieldStyle(.plain).labelsHidden()
                ForEach(n.tags, id: \.self) { t in
                    Button { m.changer { $0.modifier(n.id) { $0.tags.removeAll { $0 == t } } } } label: { Text("#\(t) ×").font(.caption) }.buttonStyle(.borderless).foregroundStyle(.secondary).help(L("import.retirer_tag", "Retirer ce tag")).accessibilityLabel(L("import.retirer_tag_0", "Retirer le tag {0}", t))
                }
                Text(n.duree > 0 ? Duree.texte(n.duree) : "").foregroundStyle(.secondary).monospacedDigit()
            }
            if let d = n.doute {
                HStack { Image(systemName: "questionmark.circle.fill"); Text(d).lineLimit(1); Button(L("import.garder", "Garder")) { m.changer { $0.valider(n.id) } }; Button(L("commun.retirer", "Retirer")) { m.changer { $0.supprimer(n.id, garderEnfants: true) } } }
                    .font(.caption).foregroundStyle(.orange).controlSize(.small)
            }
        }
        .padding(.leading, CGFloat(k) * 22).padding(.vertical, 2)
        .draggable(n.id.uuidString)
        .dropDestination(for: String.self) { s, _ in guard let i = s.first.flatMap(UUID.init(uuidString:)) else { return false }; m.changer { $0.deplacer(i, dans: n.id) }; return true }
    }
}
