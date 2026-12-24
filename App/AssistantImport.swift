import SwiftUI
import UniformTypeIdentifiers
import Coeur

/// Exécute un travail long hors de l'interface, en transmettant l'annulation.
func horsInterface<T: Sendable>(_ f: @escaping @Sendable () async throws -> T) async throws -> T {
    let t = Task.detached(operation: f)
    return try await withTaskCancellationHandler { try await t.value } onCancel: { t.cancel() }
}

/// Coordonne l'import de PDF : chaque étape est enregistrée, l'import se reprend donc après une interruption.
@MainActor
final class AssistantModel: ObservableObject {
    @Published fileprivate(set) var b: BrouillonImport
    @Published private(set) var resultat: ProgrammeImporte?
    @Published private(set) var sansObjet: Set<UUID> = []
    @Published var erreur: String?
    @Published private(set) var etat = ""
    @Published private(set) var progres: Double?
    @Published private(set) var occupe = false
    @Published var avis: [String] = []
    /// Élément choisi et endroit montré dans le document.
    @Published var choix: UUID?
    @Published var montre: Origine?
    @Published var montreTexte: String?
    @Published private var annulations: [[Modification]] = []
    private var motsDePasse: [UUID: String] = [:]
    private var tache: Task<Void, Never>?
    fileprivate var sauvegarde: Task<Void, Never>?
    let app: AppModel

    init(_ b: BrouillonImport, app: AppModel) { self.b = b; self.app = app; recalculer(); montrerDebut() }
    /// Un import repris à l'aperçu montre aussitôt une page, comme après l'analyse.
    private func montrerDebut() { if b.base != nil { montre = resultat?.plat.first { !$0.noeud.origines.isEmpty }?.noeud.origines.first ?? b.documents.first.map { Origine(document: $0, page: 1) } } }

    fileprivate func recalculer() {
        guard let base = b.base else { resultat = nil; sansObjet = []; return }
        let r = base.rejouer(b.modifications); resultat = r.programme; sansObjet = r.sansObjet
    }
    /// Toute modification du brouillon passe ici : elle est enregistrée aussitôt.
    func changer(_ f: (inout BrouillonImport) throws -> Void) {
        var n = b
        do { try f(&n) } catch { erreur = error.localizedDescription; return }
        let structure = n.modifications != b.modifications || n.base != b.base
        b = n
        if structure { recalculer() }
        enregistrer()
    }
    func decision(_ f: (inout BrouillonImport) throws -> Void) {
        let avant = b.modifications
        changer(f)
        if b.modifications != avant { annulations.append(avant) }
    }
    var annulable: Bool { !annulations.isEmpty }
    func annuler() { if let a = annulations.popLast() { changer { $0.modifications = a } } }
    /// Rien n'est gardé tant qu'aucun document n'a été choisi. Les décisions rapprochées sont écrites ensemble.
    private func enregistrer() {
        guard !b.documents.isEmpty || b.base != nil else { return }
        sauvegarde?.cancel()
        sauvegarde = Task { try? await Task.sleep(for: .milliseconds(400)); if !Task.isCancelled { ecrire() } }
    }
    func ecrire() {
        sauvegarde?.cancel(); sauvegarde = nil
        guard !b.documents.isEmpty || b.base != nil else { return }
        do { try app.lancer { try $0.enregistrer(b) } } catch { erreur = error.localizedDescription }
    }
    var enAttente: [Modification] { b.modifications.filter { $0.etat == .enAttente && !sansObjet.contains($0.id) } }
    var documents: [DocumentSource] { b.documents.compactMap(app.biblio.document) }
    var nomPropose: String { documents.first.map { ($0.nom as NSString).deletingPathExtension } ?? L("commun.formation", "Formation") }

    // MARK: Travaux longs
    private func lancer(_ titre: String, _ f: @escaping () async throws -> Void) {
        guard tache == nil else { return }
        occupe = true; etat = titre; progres = nil; erreur = nil
        tache = Task {
            do { try await f() } catch is CancellationError { etat = L("import.arrete_deja_fait_garde", "Arrêté. Ce qui est déjà fait est gardé.") } catch { erreur = error.localizedDescription }
            occupe = false; progres = nil; tache = nil; ecrire()
        }
    }
    func arreter() { tache?.cancel() }
    /// Attend la fin du travail en cours (vérifications en ligne de commande).
    func attendre() async { await tache?.value }
    private func suivre(_ debut: Double = 0, _ part: Double = 1) -> @Sendable (Double) -> Void {
        { p in Task { @MainActor in if self.occupe { self.progres = debut + part * p } } }
    }

    // MARK: 1. Documents
    func ajouter(_ urls: [URL]) {
        lancer(L("import.lecture_documents", "Lecture des documents")) { [self] in
            var refus: [String] = []
            for (i, u) in urls.enumerated() {
                try Task.checkCancellation()
                etat = L("import.lecture_0", "Lecture de « {0} »", u.lastPathComponent)
                var mdp: String?
                essai: while true {
                    let m = mdp, dossier = AppModel.documents, p = suivre(Double(i) / Double(urls.count), 1 / Double(urls.count))
                    do {
                        let r = try await horsInterface { try ServicePDF.recevoir(u, motDePasse: m, dossier: dossier, progres: p) }
                        // Le même fichier, déjà dans la bibliothèque, n'est pas gardé deux fois.
                        if let d = app.biblio.documents.first(where: { !$0.estFusion && $0.identique(a: r.document) }) {
                            try? FileManager.default.removeItem(at: app.fichier(r.document).deletingLastPathComponent())
                            if let m { motsDePasse[d.id] = m }
                            if b.documents.contains(d.id) { refus.append(L("import.0_deja_liste", "« {0} » est déjà dans la liste.", u.lastPathComponent)) } else { changer { $0.definir(documents: $0.documents + [d.id]) } }
                        } else {
                            do { try app.lancer { try $0.enregistrer(document: r.document, pages: r.pages) } } catch { try? FileManager.default.removeItem(at: app.fichier(r.document).deletingLastPathComponent()); throw error }
                            if let m { motsDePasse[r.document.id] = m }
                            changer { $0.definir(documents: $0.documents + [r.document.id]) }
                            if r.sansTexte == r.document.pages { refus.append(L("import.0_contient_images_aucun_texte", "« {0} » ne contient que des images : aucun texte à analyser. Passez-le d'abord dans une reconnaissance de texte.", r.document.nom)) }
                            else if r.sansTexte > 0 { refus.append(L("import.0_1_page_sans_texte", "« {0} » : {1} page(s) sans texte ne pourront pas être analysées.", r.document.nom, r.sansTexte)) }
                        }
                        ecrire(); break essai
                    } catch ErreurPDF.motDePasse(let n) { guard let s = demanderMotDePasse(n) else { refus.append(L("import.0_ete_ajoute_protege", "« {0} » n'a pas été ajouté : il est protégé.", n)); break essai }; mdp = s }
                    catch ErreurPDF.mauvaisMotDePasse(let n) { guard let s = demanderMotDePasse(n, erreur: true) else { refus.append(L("import.0_ete_ajoute_mot_passe", "« {0} » n'a pas été ajouté : mot de passe incorrect.", n)); break essai }; mdp = s }
                    catch is CancellationError { throw CancellationError() }
                    catch { refus.append(error.localizedDescription); break essai }
                }
            }
            avis = refus; etat = ""
        }
    }
    func deplacer(_ id: UUID, _ d: Int) { changer { b in var l = b.documents; if let i = l.firstIndex(of: id), l.indices.contains(i + d) { l.swapAt(i, i + d); b.definir(documents: l) } } }
    func reordonner(_ de: IndexSet, _ a: Int) { changer { b in var l = b.documents; l.move(fromOffsets: de, toOffset: a); b.definir(documents: l) } }
    func retirer(_ id: UUID) {
        if b.documents.count == 1, b.base == nil || b.formationCible == nil { let i = b.id; sauvegarde?.cancel(); app.faire { try $0.supprimer(brouillon: i) }; b.definir(documents: []); recalculer() }
        else { changer { $0.definir(documents: $0.documents.filter { $0 != id }) }; ecrire() }
        app.rangerDocuments()
    }

    // MARK: 4. Analyse
    func analyser(reglesPourLaSuite: Bool = false) {
        lancer(L("import.preparation", "Préparation")) { [self] in
            // Fusion demandée : elle est faite et contrôlée avant l'analyse.
            if b.veutFusion, b.fusion == nil, b.documents.count > 1 {
                etat = L("import.fusion_documents", "Fusion des documents")
                let docs = documents, nom = nomPropose + L("import.fusion", " (fusion)"), dossier = AppModel.documents, p = suivre()
                // Un document protégé redemande son mot de passe après une reprise.
                for d in docs where motsDePasse[d.id] == nil && ServicePDF.protege(app.fichier(d)) {
                    guard let m = demanderMotDePasse(d.nom) else { throw ErreurPDF.motDePasse(d.nom) }
                    motsDePasse[d.id] = m
                }
                let mdp = motsDePasse
                let f = try await horsInterface { try ServicePDF.fusionner(docs, nom: nom, motsDePasse: mdp, dossier: dossier, progres: p) }
                try app.lancer { try $0.enregistrer(document: f, pages: []) }
                changer { $0.fusion = f.id }; ecrire()
            } else if !b.veutFusion, b.fusion != nil { changer { $0.fusion = nil }; ecrire(); app.rangerDocuments() }

            let choisi: BrouillonImport.Moteur = reglesPourLaSuite ? .regles : b.moteur
            let moteur = try app.ia.moteur(choisi)
            let pages = b.documents.map { d in app.lire { try $0.pages(d) } ?? [] }
            guard pages.contains(where: { $0.contains { $0.texte.contains(where: \.isLetter) } }) else { throw ErreurImport(L("import.aucun_texte_documents_images_passez", "Aucun texte dans ces documents : ce sont des images. Passez-les d'abord dans une reconnaissance de texte.")) }
            if b.lots.isEmpty { changer { $0.decouper(pages, capacite: moteur?.capacite ?? .max) }; ecrire() }
            let par = Dictionary(uniqueKeysWithValues: pages.flatMap { $0 }.map { ($0.origine, $0.lignes) })
            func lignes(_ l: BrouillonImport.Lot) -> [LigneSource] { l.derniere < l.premiere ? [] : (l.premiere...l.derniere).flatMap { par[Origine(document: l.document, page: $0)] ?? [] } }
            let reste = b.lots.filter { $0.programme == nil }
            if moteur != nil, !reste.isEmpty {
                let t = reste.map { AnalyseurIA.texte(lignes($0)) }, noms = documents.map(\.nom).joined(separator: ", ")
                guard app.ia.accord(choisi, contenu: L("import.texte_0", "le texte de {0}", noms), caracteres: t.reduce(0) { $0 + $1.count }, demandes: reste.count, extrait: t.first ?? "", cle: nil) else { throw CancellationError() }
            }
            for i in b.lots.indices where b.lots[i].programme == nil {
                try Task.checkCancellation()
                let l = lignes(b.lots[i]), suite = b.contexte(avant: i), lot = b.lots[i]
                etat = L("import.analyse_0_pages_1_2", "Analyse de « {0} », pages {1} à {2}", app.biblio.document(lot.document)?.nom ?? "", lot.premiere, lot.derniere)
                progres = Double(i) / Double(b.lots.count)
                let r: ProgrammeImporte
                if let moteur { r = try await horsInterface { try await AnalyseurIA(moteur: moteur).lot(l, suite: suite) } } else { r = try await horsInterface { AnalyseurLocal.analyserDocument(l) } }
                changer { $0.lots[i].programme = r }; ecrire()
            }
            etat = L("import.mise_ordre_structure", "Mise en ordre de la structure")
            var c = b
            let noms = Dictionary(uniqueKeysWithValues: documents.map { ($0.id, ($0.nom as NSString).deletingPathExtension) }), existant = b.formationCible.flatMap(app.biblio.programme)
            if b.formationCible != nil, existant == nil { throw ErreurImport(L("import.formation_mettre_jour_existe_plus", "La formation à mettre à jour n'existe plus.")) }
            c = try await horsInterface { [c] in var x = c; x.conclure(noms: noms, existant: existant); return x }
            guard (c.resultat?.nombre ?? 0) > 0 else { throw ErreurImport(L("import.aucune_structure_reconnue_documents_essayez", "Aucune structure reconnue dans ces documents. Essayez avec une IA, ou créez la formation à la main.")) }
            c.etape = .apercu
            changer { $0 = c }
            annulations = []; montrerDebut()
            etat = L("import.analyse_terminee", "Analyse terminée")
        }
    }
    /// L'IA propose des tags sur la structure actuelle ; tout arrive dans le rapport.
    func proposer(tagsSeulement: Bool, moteur m: BrouillonImport.Moteur) {
        guard let p = resultat else { return }
        lancer(tagsSeulement ? L("import.recherche_tags", "Recherche de tags") : L("import.recherche_ameliorations", "Recherche d'améliorations")) { [self] in
            let n = try await Self.propositions(p, tagsSeulement: tagsSeulement, moteur: m, app: app)
            if n.isEmpty { avis = [L("commun.ia_rien_propose_plus", "L'IA n'a rien proposé de plus.")] } else { decision { $0.modifications += n }; avis = [L("import.0_proposition_ajoutee_rapport_modifications", "{0} proposition(s) ajoutée(s) au rapport des modifications.", n.count)] }
            etat = ""
        }
    }
    static func propositions(_ p: ProgrammeImporte, tagsSeulement: Bool, moteur m: BrouillonImport.Moteur, app: AppModel) async throws -> [Modification] {
        guard let moteur = try app.ia.moteur(m) else { throw ErreurImport(L("import.choisissez_ia_action", "Choisissez une IA pour cette action.")) }
        let d = OrganisateurIA.demande(p, tagsSeulement: tagsSeulement, tagsConnus: app.biblio.tags.map(\.nom))
        guard d.caracteres <= moteur.capacite + 4000 else { throw ErreurIA.tropLong(d.caracteres, moteur.capacite) }
        guard app.ia.accord(m, contenu: L("import.plan_0_titres_tags_seulement", "le plan de « {0} » (titres et tags seulement)", p.titre), caracteres: d.caracteres, demandes: 1, extrait: d.messages[0].texte, cle: nil) else { throw CancellationError() }
        return try OrganisateurIA.lire(try await horsInterface { try await moteur.repondre(d) }.texte, pour: p)
    }

    // MARK: 5. Aperçu
    func montrer(_ n: NoeudImport) { if let o = n.origines.first { montre = o; montreTexte = n.original ?? n.titre } }
    func montrer(_ m: Modification) { choix = m.action.cible; if let o = m.origine { montre = o; montreTexte = m.action.cible.flatMap { b.base?.noeud($0)?.original } ?? m.original } }
    enum Geste { case monter, descendre, sortir, entrer, reunir }
    func geste(_ g: Geste, _ id: UUID) {
        guard let p = resultat, let k = p.position(id) else { return }
        let parent = p.parent(id), freres = parent.flatMap { p.noeud($0)?.enfants } ?? p.noeuds
        let a: ActionStructure
        switch g {
        case .monter: guard k > 0 else { return }; a = .deplacer(id, sous: parent, position: k - 1)
        case .descendre: guard k + 1 < freres.count else { return }; a = .deplacer(id, sous: parent, position: k + 1)
        case .sortir: guard let parent, let j = p.position(parent) else { return }; a = .deplacer(id, sous: p.parent(parent), position: j + 1)
        case .entrer: guard k > 0 else { return }; a = .deplacer(id, sous: freres[k - 1].id, position: .max)
        case .reunir: guard k > 0 else { return }; a = .fusionner(id, dans: freres[k - 1].id)
        }
        decision { try $0.corriger(a) }
    }
    func deposer(_ id: UUID, dans cible: UUID) {
        guard let p = resultat, id != cible, p.noeud(id) != nil, !p.contient(cible, sous: id), p.parent(id) != cible else { return }
        decision { try $0.corriger(.deplacer(id, sous: cible, position: .max)) }
    }
    func ajouter(_ t: TypeElement, titre: String = "", ligne: LigneIgnoree? = nil) {
        guard let p = resultat else { return }
        var n = NoeudImport(type: t, titre: titre.isEmpty ? L("commun.nouveau_0", "Nouveau : {0}", t.libelle.lowercased()) : titre)
        n.original = ligne?.texte; n.origines = [ligne?.origine].compactMap { $0 }
        // Sous le plus proche parent qui peut le contenir, sinon juste après la sélection.
        var parent = choix
        while let i = parent, let x = p.noeud(i), x.type.rang >= t.rang { parent = p.parent(i) }
        var place = Int.max
        if let c = choix, c != parent, p.parent(c) == parent { place = (p.position(c) ?? 0) + 1 }
        decision { try $0.corriger(.ajouter(n, sous: parent, position: place)) }
        choix = n.id
    }

    // MARK: 7 et 8. Validation et rangement
    func problemes() -> (blocages: [String], avertissements: [String]) {
        (b.blocages(app.biblio.documents), ValidateurSchema.controler(b.schema(app.biblio.documents)).filter { $0.gravite == .avertissement }.map(\.description))
    }
    /// Renvoie la formation créée ou mise à jour.
    func terminer(suivie: Bool) throws -> UUID? {
        sauvegarde?.cancel(); sauvegarde = nil
        let id = try app.lancer { try $0.terminer(b, suivie: suivie) }
        app.rangerDocuments(); app.programmerNotifications()
        return id
    }
    func ranger() { changer { $0.prepare = true; $0.nom = $0.titre }; ecrire(); app.rangerDocuments() }
}

// MARK: Vue
struct AssistantView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var ia: ServiceIA
    @Environment(\.dismiss) private var fermer
    @StateObject private var m: AssistantModel
    @State private var selecteur = false
    @State private var survol = false
    init(_ b: BrouillonImport, app: AppModel) { _m = StateObject(wrappedValue: AssistantModel(b, app: app)) }

    var body: some View {
        VStack(spacing: 0) {
            BarreEtapes(etape: m.b.etape)
            Divider()
            Group {
                switch m.b.etape {
                case .documents: documents
                case .mode: mode
                case .ia: moteur
                case .analyse: analyse
                case .apercu: ApercuImport(m: m)
                case .rapport: RapportImport(m: m)
                case .validation: ValidationImport(m: m)
                case .fin: FinImport(m: m, fermer: { fermer() })
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            if !m.avis.isEmpty {
                HStack(alignment: .top) { Image(systemName: "info.circle").foregroundStyle(.orange); VStack(alignment: .leading) { ForEach(m.avis, id: \.self) { Text($0) } }.font(.callout).textSelection(.enabled); Spacer(); Button(L("import.masquer", "Masquer")) { m.avis = [] }.controlSize(.small) }
                    .padding(10).background(Color.orange.opacity(0.1))
            }
            Divider()
            pied
        }
        .frame(minWidth: 960, idealWidth: 1140, minHeight: 620, idealHeight: 740)
        .fileImporter(isPresented: $selecteur, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { r in
            switch r { case .success(let u): m.ajouter(u); case .failure(let e): m.erreur = e.localizedDescription }
        }
        .alert(L("import.etape_non_terminee", "Étape non terminée"), isPresented: Binding(get: { m.erreur != nil && m.b.etape != .analyse }, set: { if !$0 { m.erreur = nil } })) { Button(L("commun.ok", "OK")) {} } message: { Text(m.erreur ?? "") }
        .interactiveDismissDisabled()
        .onDisappear { m.arreter(); m.ecrire() }
    }

    // MARK: Étapes 1 à 4
    private var documents: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(m.b.formationCible.flatMap { app.biblio.formation($0)?.titre }.map { L("import.ajouter_documents_0", "Ajouter des documents à « {0} »", $0) } ?? L("import.quels_pdf_composent_formation", "Quels PDF composent cette formation ?")).font(.title2.weight(.semibold))
            Button { selecteur = true } label: {
                VStack(spacing: 6) { Image(systemName: "doc.badge.plus").font(.system(size: 30)).foregroundStyle(Color.accent); Text(L("import.choisir_plusieurs_pdf_deposer_ici", "Choisir un ou plusieurs PDF, ou les déposer ici")).font(.headline) }
                    .frame(maxWidth: .infinity).frame(height: m.b.documents.isEmpty ? 220 : 90).contentShape(Rectangle())
                    .background(survol ? Color.accent.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(survol ? Color.accent : Color.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6])))
            }.buttonStyle(.plain).disabled(m.occupe).dropDestination(for: URL.self) { u, _ in guard !u.isEmpty, !m.occupe else { return false }; m.ajouter(u); return true } isTargeted: { survol = $0 }
            if !m.b.documents.isEmpty {
                Text(L("import.ordre_lecture_glissez_lignes_utilisez", "Ordre de lecture : glissez les lignes ou utilisez les flèches.")).font(.callout).foregroundStyle(.secondary)
                List {
                    ForEach(Array(m.documents.enumerated()), id: \.element.id) { i, d in
                        HStack(spacing: 10) {
                            Text("\(i + 1)").monospacedDigit().foregroundStyle(.secondary).frame(width: 24)
                            Image(systemName: "doc.richtext").foregroundStyle(Color.accent)
                            Text(d.nom).lineLimit(1); Spacer()
                            Text(L("import.0_page_1", "{0} page(s), {1}", d.pages, Int64(d.taille).formatted(.byteCount(style: .file).locale(Langue.courante.locale)))).foregroundStyle(.secondary).monospacedDigit()
                            Button { m.deplacer(d.id, -1) } label: { Image(systemName: "arrow.up") }.disabled(i == 0).help(L("import.monter", "Monter")).accessibilityLabel(L("import.monter_0", "Monter {0}", d.nom))
                            Button { m.deplacer(d.id, 1) } label: { Image(systemName: "arrow.down") }.disabled(i + 1 == m.documents.count).help(L("import.descendre", "Descendre")).accessibilityLabel(L("import.descendre_0", "Descendre {0}", d.nom))
                            Button { m.retirer(d.id) } label: { Image(systemName: "xmark") }.help(L("import.retirer_import", "Retirer de l'import")).accessibilityLabel(L("commun.retirer_0", "Retirer {0}", d.nom))
                        }.buttonStyle(.borderless).padding(.vertical, 3)
                    }.onMove { m.reordonner($0, $1) }
                }.disabled(m.occupe)
            } else { Spacer() }
        }.padding(22)
    }
    private var mode: some View {
        let l = m.b.formationCible == nil ? BrouillonImport.Mode.allCases : [.creer, .fusionner]
        return VStack(alignment: .leading, spacing: 12) {
            Text(L("import.faire_0", "Que faire de {0} ?", m.b.documents.count > 1 ? L("import.0_documents", "ces {0} documents", m.b.documents.count) : L("import.document", "ce document"))).font(.title2.weight(.semibold))
            ForEach(l, id: \.self) { x in
                let bloque = x == .fusionner && m.b.documents.count < 2
                Button { m.changer { $0.mode = x } } label: {
                    HStack(spacing: 14) {
                        Image(systemName: m.b.mode == x ? "largecircle.fill.circle" : "circle").foregroundStyle(Color.accent).font(.title3)
                        Image(systemName: x == .creer ? "books.vertical" : x == .fusionner ? "doc.on.doc" : "archivebox").font(.title2).frame(width: 34)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(m.b.formationCible == nil ? x.libelle : x == .creer ? L("import.ajouter_formation", "Ajouter à la formation") : L("import.fusionner_ajouter_formation", "Fusionner et ajouter à la formation")).font(.headline)
                            Text(bloque ? L("import.faut_moins_deux_documents", "Il faut au moins deux documents.") : x.explication).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }.padding(14).contentShape(Rectangle()).background(m.b.mode == x ? Color.accent.opacity(0.1) : Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(.plain).disabled(bloque)
            }
            if m.b.mode == .preparer, m.b.documents.count > 1 { Toggle(L("import.fusionner_aussi_pdf_seul_document", "Fusionner aussi les PDF en un seul document"), isOn: Binding(get: { m.b.fusionnerAussi }, set: { v in m.changer { $0.fusionnerAussi = v } })).padding(.leading, 14) }
            Label(L("import.tous_cas_vos_pdf_origine", "Dans tous les cas, vos PDF d'origine sont copiés dans la bibliothèque et restent intacts."), systemImage: "lock.doc").font(.callout).foregroundStyle(.secondary).padding(.top, 6)
            Spacer()
        }.padding(22)
    }
    private var moteur: some View {
        let p = ia.profil(m.b.moteur)
        return VStack(alignment: .leading, spacing: 16) {
            Text(L("import.comment_analyser_documents", "Comment analyser les documents ?")).font(.title2.weight(.semibold))
            ChoixMoteur(titre: L("import.analyse_par", "Analyse par"), moteur: Binding(get: { m.b.moteur }, set: { v in guard v != m.b.moteur else { return }; m.changer { $0.moteur = v; $0.oublierAnalyse() } })).frame(maxWidth: 560)
            if m.b.moteur == .regles { Label(L("import.rien_quitte_mac_convient_programmes", "Rien ne quitte ce Mac. Convient aux programmes bien structurés : « Chapitre 1 », « Module II », « 1.2 »…"), systemImage: "lock.shield").foregroundStyle(.secondary) }
            else if let p, p.envoieDehors { Label(L("import.texte_documents_sera_envoye_0", "Le texte des documents sera envoyé à {0}. Votre accord sera demandé juste avant, avec le volume et le coût estimé.", p.modeleDistant ? L("import.ollama_ligne", "Ollama en ligne") : p.hote), systemImage: "cloud").foregroundStyle(.orange) }
            else { Label(L("import.ia_tourne_mac_aucun_envoi", "L'IA tourne sur ce Mac : aucun envoi. Une IA locale est plus lente, surtout sur un gros document."), systemImage: "desktopcomputer").foregroundStyle(.secondary) }
            if let p, p.verifieLe == nil { Label(L("import.connexion_jamais_ete_testee_succes", "Cette connexion n'a jamais été testée avec succès."), systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            Text(L("import.chaque_titre_propose_par_ia", "Chaque titre proposé par une IA est recherché dans le document. S'il n'y figure pas, il est signalé comme incertain.")).font(.callout).foregroundStyle(.secondary)
            if ia.choix.count == 1 { Text(L("import.utiliser_ia_ajoutez_connexion_parametres", "Pour utiliser une IA, ajoutez une connexion dans Paramètres > Intelligence artificielle. Cet import sera gardé.")).font(.callout).foregroundStyle(.secondary) }
            Spacer()
        }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
    }
    private var analyse: some View {
        VStack(spacing: 18) {
            Spacer()
            if let e = m.erreur {
                Image(systemName: "exclamationmark.triangle").font(.system(size: 38)).foregroundStyle(.orange)
                Text(e).multilineTextAlignment(.center).textSelection(.enabled).frame(maxWidth: 620)
                let faits = m.b.lots.filter { $0.programme != nil }.count
                if faits > 0 { Text(L("import.0_partie_1_deja_analysee", "{0} partie(s) sur {1} déjà analysée(s) : elles ne seront pas refaites.", faits, m.b.lots.count)).foregroundStyle(.secondary) }
                HStack { Button(L("import.reessayer", "Réessayer")) { m.analyser() }.buttonStyle(.borderedProminent); if m.b.moteur != .regles { Button(L("import.continuer_regles_locales", "Continuer avec les règles locales")) { m.analyser(reglesPourLaSuite: true) } } }
            } else if m.occupe {
                ProgressView(value: m.progres).frame(width: 420)
                Text(m.etat).foregroundStyle(.secondary).lineLimit(1)
                Button(L("commun.arreter", "Arrêter")) { m.arreter() }
            } else {
                Text(m.etat.isEmpty ? L("import.pret_analyser", "Prêt à analyser") : m.etat).font(.headline)
                Button(m.b.lots.contains { $0.programme != nil } ? L("import.reprendre_analyse", "Reprendre l'analyse") : L("import.lancer_analyse", "Lancer l'analyse")) { m.analyser() }.buttonStyle(.borderedProminent)
            }
            Spacer()
        }.padding(22)
    }

    // MARK: Pied
    private var suivantPossible: Bool {
        guard !m.occupe else { return false }
        switch m.b.etape {
        case .documents: return !m.b.documents.isEmpty
        case .mode: return m.b.mode != .fusionner || m.b.documents.count > 1
        case .analyse: return m.b.base != nil
        case .rapport: return m.enAttente.isEmpty
        case .validation: return m.problemes().blocages.isEmpty
        case .fin: return false
        default: return true
        }
    }
    private var pied: some View {
        HStack {
            Button(L("import.fermer_reprendre_plus_tard", "Fermer et reprendre plus tard")) { fermer() }.disabled(m.b.documents.isEmpty && m.b.base == nil)
            Button(L("import.annuler_import", "Annuler l'import…"), role: .destructive) { abandonner() }
            Spacer()
            if m.occupe, m.b.etape != .analyse { ProgressView(value: m.progres).frame(width: 140); Text(m.etat).font(.caption).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: 260); Button(L("commun.arreter", "Arrêter")) { m.arreter() } }
            Button(L("import.retour", "Retour")) { reculer() }.disabled(m.b.etape == .documents || m.occupe || (m.b.documents.isEmpty && m.b.etape == .rapport))
            if m.b.etape != .fin {
                Button(L("import.continuer", "Continuer")) { avancer() }.keyboardShortcut(.defaultAction).disabled(!suivantPossible)
                    .help(m.b.etape == .rapport && !m.enAttente.isEmpty ? L("import.acceptez_refusez_abord_chaque_modification", "Acceptez ou refusez d'abord chaque modification") : L("import.etape_suivante", "Étape suivante"))
            }
        }.padding(14)
    }
    private func avancer() {
        guard let n = BrouillonImport.Etape(rawValue: m.b.etape.rawValue + 1) else { return }
        // Un champ en cours de saisie est validé avant de changer d'étape.
        NSApp.keyWindow?.makeFirstResponder(nil)
        DispatchQueue.main.async {
            if n == .analyse, m.b.base != nil, m.b.analyseComplete { m.changer { $0.etape = .apercu }; return }
            m.changer { $0.etape = n }
            if n == .analyse { m.analyser() }
        }
    }
    private func reculer() {
        let r = m.b.etape == .apercu ? BrouillonImport.Etape.ia : BrouillonImport.Etape(rawValue: m.b.etape.rawValue - 1) ?? .documents
        m.erreur = nil; m.changer { $0.etape = r }
    }
    private func abandonner() {
        if !m.b.documents.isEmpty || m.b.base != nil {
            let a = NSAlert(); a.messageText = L("import.annuler_cet_import", "Annuler cet import ?")
            a.informativeText = L("import.analyse_vos_corrections_effacees_vos", "L'analyse et vos corrections sont effacées. Vos fichiers d'origine ne changent pas, et aucune formation existante n'est touchée.")
            a.addButton(withTitle: L("import.continuer_import", "Continuer l'import")); a.addButton(withTitle: L("import.annuler_import_2", "Annuler l'import")).hasDestructiveAction = true
            guard a.runModal() == .alertSecondButtonReturn else { return }
        }
        m.arreter(); let b = m.b
        m.oublier(); app.abandonner(b); fermer()
    }
}
extension AssistantModel {
    /// Après un abandon, rien ne doit être réécrit à la fermeture de la fenêtre.
    func oublier() { sauvegarde?.cancel(); sauvegarde = nil; b = BrouillonImport(); recalculer() }
}

struct BarreEtapes: View {
    var etape: BrouillonImport.Etape
    var body: some View {
        HStack(spacing: 6) {
            ForEach(BrouillonImport.Etape.allCases, id: \.self) { e in
                VStack(spacing: 5) {
                    Capsule().fill(e <= etape ? Color.accent : Color.primary.opacity(0.12)).frame(height: 5)
                    Text("\(e.rawValue). \(e.libelle)").font(.caption).fontWeight(e == etape ? .semibold : .regular).foregroundStyle(e == etape ? .primary : .secondary).lineLimit(1)
                }
            }
        }.padding(.horizontal, 18).padding(.vertical, 12).accessibilityElement(children: .ignore).accessibilityLabel(L("import.etape_0_8_1", "Étape {0} sur 8 : {1}", etape.rawValue, etape.libelle))
    }
}
