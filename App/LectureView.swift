import SwiftUI
import PDFKit
import Coeur

/// Suivre une formation : le sommaire, les pages du cours, et ce qu'il faut pour noter son avancement.
struct LectureView: View {
    @EnvironmentObject private var modele: AppModel
    var body: some View {
        let suivies = modele.biblio.enSuivi
        if let f = modele.biblio.formation(modele.formationLue) ?? modele.biblio.formation(modele.lire { $0.derniereLecture() }) ?? suivies.first {
            CoursView(formation: f).id(f.id)
                .toolbar {
                    Picker(L("commun.formation", "Formation"), selection: Binding(get: { f.id }, set: { modele.formationLue = $0 })) {
                        // Ouverte depuis la bibliothèque ou les archives, elle n'est pas dans la liste.
                        if !suivies.contains(where: { $0.id == f.id }) { Text(f.titre).tag(f.id) }
                        ForEach(suivies) { Text($0.titre).tag($0.id) }
                    }.frame(maxWidth: 260)
                    Button { modele.lieu = .formation(f.id) } label: { Label(L("lecture.detail", "Détail de la formation"), systemImage: "list.bullet.rectangle") }.help(L("lecture.detail", "Détail de la formation"))
                }
        } else {
            ContentUnavailableView { Label(L("lecture.aucune", "Aucune formation à suivre"), systemImage: "book") } description: { Text(L("lecture.aucune_detail", "Importez les PDF d'une formation, ou activez le suivi d'une formation de la bibliothèque.")) } actions: {
                Button(L("commun.importer_formation_pdf", "Importer une formation (PDF)…")) { modele.importerPDF() }.buttonStyle(.borderedProminent)
            }.navigationTitle(L("commun.suivre_formation", "Suivre la formation"))
        }
    }
}

private struct CoursView: View {
    @EnvironmentObject private var modele: AppModel
    var formation: Formation
    @State private var choix: UUID?
    @State private var lieu: Origine?
    @State private var replies: Set<UUID> = []
    @State private var pret = false
    /// Marque cherchée dans le sommaire ; nil : toutes les parties.
    @State private var cherchee: String?
    @State private var attente: Task<Void, Never>?
    @AppStorage("lectureSommaire") private var sommaire = true
    @AppStorage("lectureNotes") private var notes = false

    private var b: Bibliotheque { modele.biblio }
    private var docs: [DocumentSource] { b.documentsALire(formation.id) }
    private func lignes(_ parent: UUID, _ k: Int = 0, gardes: Set<UUID>?) -> [(element: Element, niveau: Int)] {
        b.enfants(parent).filter { gardes?.contains($0.id) != false }.flatMap { e in [(e, k)] + (replies.contains(e.id) ? [] : lignes(e.id, k + 1, gardes: gardes)) }
    }

    var body: some View {
        let parties = b.passages(formation.id), e = choix.flatMap { b.elements[$0] }, partie = parties.first { $0.elementId == choix }
        // La largeur vient de la fenêtre, et non des boutons : sinon une fenêtre étroite couperait les bords.
        GeometryReader { g in
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Button { sommaire.toggle() } label: { Label(sommaire ? L("lecture.masquer_sommaire", "Masquer le sommaire") : L("lecture.afficher_sommaire", "Afficher le sommaire"), systemImage: "list.bullet.indent") }.labelStyle(.iconOnly).help(sommaire ? L("lecture.masquer_sommaire", "Masquer le sommaire") : L("lecture.afficher_sommaire", "Afficher le sommaire"))
                    Text(formation.titre).fontWeight(.medium).lineLimit(1)
                    Barre(valeur: b.synthese(formation.id).progression); Text(pourcent(b.synthese(formation.id).progression)).monospacedDigit()
                }.padding(.horizontal, 16).padding(.vertical, 10)
                Divider()
                HStack(spacing: 0) {
                    if sommaire { VStack(spacing: 0) { filtre; plan(parties) }.frame(width: 240); Divider() }
                    VStack(spacing: 0) {
                        entete(e, partie); Divider()
                        if let lieu, let d = b.document(lieu.document) { page(d, lieu, e, partie, parties) }
                        else if docs.isEmpty {
                            ContentUnavailableView { Label(L("lecture.sans_cours", "Cette formation n'a pas encore de document"), systemImage: "doc.badge.plus") } description: { Text(L("lecture.sans_cours_detail", "Ajoutez son PDF pour le lire ici.")) } actions: { Button(L("formations.ajouter_documents_pdf", "Ajouter des documents (PDF)…")) { modele.importerPDF(pour: formation.id) } }
                        } else { Spacer() }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }.frame(width: g.size.width, height: g.size.height)
        }
        .navigationTitle(L("commun.suivre_formation", "Suivre la formation"))
        .inspector(isPresented: $notes) {
            Group {
                if let e { NotesView(id: e.id).id(e.id) } else { ContentUnavailableView(L("formation.choisissez_element", "Choisissez un élément"), systemImage: "cursorarrow.click") }
            }.inspectorColumnWidth(min: 260, ideal: 320, max: 520)
        }
        .onAppear(perform: ouvrir)
        .onChange(of: modele.partieCible) { _, _ in viser() }
        .onChange(of: docs.map(\.id)) { _, d in if lieu == nil || !d.contains(lieu!.document) { lieu = nil; ouvrir() } }
        .onChange(of: lieu) { _, _ in retenirBientot() }.onChange(of: choix) { _, _ in retenirBientot() }
        .onDisappear(perform: retenir).onReceive(NotificationCenter.default.publisher(for: .enregistrerTout)) { _ in retenir() }
    }

    // MARK: Zones
    /// Une marque retirée de sa dernière partie ne laisse pas un sommaire vide.
    private var marqueFiltree: String? { b.marquesPosees(formation.id).first { $0.id == cherchee }?.id }
    @ViewBuilder private var filtre: some View {
        let presentes = b.marquesPosees(formation.id)
        if !presentes.isEmpty {
            Picker(L("marques.parties_affichees", "Parties affichées"), selection: Binding(get: { marqueFiltree }, set: { cherchee = $0 })) {
                Text(L("marques.toutes_parties", "Toutes les parties")).tag(String?.none)
                ForEach(presentes) { Label($0.nom, systemImage: $0.symbole.image).tag(Optional($0.id)) }
            }.labelsHidden().padding(.horizontal, 10).padding(.vertical, 8)
            Divider()
        }
    }
    private func plan(_ parties: [PagesElement]) -> some View {
        let l = lignes(formation.id, gardes: marqueFiltree.map { b.marques($0, dans: formation.id) }), avecPage = Set(parties.map(\.elementId))
        return ScrollViewReader { defilement in
            List(selection: Binding(get: { choix }, set: { if let x = $0 { lire(x, parties) } })) {
                ForEach(l, id: \.element.id) { x in
                    let e = x.element, dossier = !b.enfants(e.id).isEmpty, replie = replies.contains(e.id)
                    HStack(spacing: 6) {
                        Button { if replies.remove(e.id) == nil { replies.insert(e.id) } } label: { Image(systemName: replie ? "chevron.forward" : "chevron.down").font(.caption2.weight(.semibold)).frame(width: 12, height: 18).contentShape(Rectangle()) }
                            .buttonStyle(.plain).foregroundStyle(.secondary).opacity(dossier ? 1 : 0).disabled(!dossier).accessibilityLabel(replie ? L("formation.deplier", "Déplier") : L("formation.replier", "Replier"))
                        Image(systemName: e.statut.symbole).foregroundStyle(e.statut.couleur).help(e.statut.libelle).accessibilityLabel(e.statut.libelle)
                        ForEach(b.marques(de: e.id)) { ImageMarque(marque: $0).font(.caption) }
                        Text(e.libelleComplet).fontWeight(x.niveau == 0 ? .medium : .regular).lineLimit(2).foregroundStyle(avecPage.contains(e.id) ? .primary : .secondary).help(e.libelleComplet)
                    }.padding(.leading, CGFloat(x.niveau) * 14).tag(e.id)
                        .contextMenu {
                            let siennes = b.marques(de: e.id)
                            ForEach(b.marques) { m in Toggle(isOn: Binding(get: { siennes.contains(m) }, set: { _ in modele.faire { try $0.basculer(marque: m.id, sur: e.id) } })) { Label(m.nom, systemImage: m.symbole.image) } }
                        }
                }
                if l.isEmpty { Text(L("formation.aucun_chapitre", "Aucun chapitre")).foregroundStyle(.secondary) }
            }.listStyle(.inset)
                .task(id: pret) { if pret, let choix { try? await Task.sleep(for: .seconds(0.2)); defilement.scrollTo(choix, anchor: .center) } }
        }
    }

    private func entete(_ e: Element?, _ partie: PagesElement?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(e?.libelleComplet ?? formation.titre).font(.headline).lineLimit(1).help(e?.libelleComplet ?? formation.titre)
                Spacer(minLength: 8)
                if let e {
                    HStack(spacing: 10) {
                        Text(e.statut.libelle).foregroundStyle(e.statut.couleur)
                        if let partie { Text(partie.debut == partie.fin ? L("lecture.page_0", "page {0}", partie.debut) : L("lecture.pages_0_1", "pages {0} à {1}", partie.debut, partie.fin)) }
                        if b.synthese(e.id).temps > 0 { Text(Duree.texte(b.synthese(e.id).temps)) }
                    }.font(.caption).foregroundStyle(.secondary).fixedSize()
                }
            }
            // Dans une fenêtre étroite, le chronomètre et la note se réduisent à leur icône.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { chronoEtNote(e).labelStyle(.titleAndIcon); terminer(e) }
                HStack(spacing: 8) { chronoEtNote(e).labelStyle(.iconOnly); terminer(e) }
            }
            if let e { BarreMarques(element: e.id) }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 8)
    }
    @ViewBuilder private func chronoEtNote(_ e: Element?) -> some View {
        Group {
            if let e, modele.chrono?.elementId == e.id { Label(L("lecture.chrono_lance", "Chronomètre lancé"), systemImage: "timer").foregroundStyle(Color.accent).help(L("lecture.chrono_lance", "Chronomètre lancé")) }
            else if formation.suivie { Button { modele.demarrer(formation: formation.id, element: choix) } label: { Label(L("commun.demarrer_chronometre", "Démarrer le chronomètre"), systemImage: "play.fill") }.help(L("commun.demarrer_chronometre", "Démarrer le chronomètre")) }
            else { Button(L("commun.activer_suivi", "Activer le suivi")) { modele.activer(formation.id, true) } }
            Button { notes.toggle() } label: { Label(L("lecture.prendre_note", "Prendre une note"), systemImage: "square.and.pencil") }.help(L("lecture.prendre_note", "Prendre une note")).disabled(e == nil && !notes)
        }.lineLimit(1).fixedSize()
    }
    @ViewBuilder private func terminer(_ e: Element?) -> some View {
        if let e {
            Group {
                if e.statut == .terminee { Button(L("commun.rouvrir", "Rouvrir")) { modele.changerStatut(e.id, .enCours) } }
                else { Button { modele.terminer(e.id) } label: { Label(L("formation.marquer_comme_termine", "Marquer comme terminé"), systemImage: "checkmark") }.buttonStyle(.borderedProminent) }
            }.lineLimit(1).fixedSize()
        }
    }

    @ViewBuilder private func page(_ d: DocumentSource, _ l: Origine, _ e: Element?, _ partie: PagesElement?, _ parties: [PagesElement]) -> some View {
        let ici = partie?.document == l.document, suite = suivante(parties)
        if e != nil, partie == nil { avis(L("lecture.sans_page", "Cette partie n'est reliée à aucune page. Allez à sa première page, puis choisissez « Commence à cette page ».")) }
        let u = modele.fichier(d)
        if FileManager.default.fileExists(atPath: u.path) {
            PagePDF(url: u, page: l.page) { n in if lieu?.document == d.id, lieu?.page != n { lieu?.page = n } }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else { ContentUnavailableView(L("pdf.fichier_absent", "Fichier absent"), systemImage: "doc.questionmark", description: Text(d.nom)).frame(maxHeight: .infinity) }
        if ici, let partie, l.page >= partie.fin {
            HStack {
                Text(e?.statut == .terminee ? L("lecture.partie_terminee", "Partie terminée.") : L("lecture.fin_partie", "Vous êtes à la fin de cette partie."))
                Spacer()
                if let suite, let s = b.elements[suite.elementId] { Button(L("lecture.continuer_0", "Continuer : {0}", s.libelleComplet)) { lire(suite.elementId, parties) }.lineLimit(1) }
            }.padding(.horizontal, 14).padding(.vertical, 8).background(Color.accent.opacity(0.12))
        }
        Divider()
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { feuilleter(d, l); Spacer(minLength: 8); changerDePartie(l, e, partie, parties) }
            VStack(spacing: 8) { HStack(spacing: 8) { feuilleter(d, l); Spacer(minLength: 0) }; HStack(spacing: 8) { Spacer(minLength: 0); changerDePartie(l, e, partie, parties) } }
        }.padding(.horizontal, 14).padding(.vertical, 8)
    }
    @ViewBuilder private func feuilleter(_ d: DocumentSource, _ l: Origine) -> some View {
        Button { aller(l.page - 1, d) } label: { Image(systemName: "chevron.backward") }.disabled(l.page <= 1).help(L("lecture.page_precedente", "Page précédente")).accessibilityLabel(L("lecture.page_precedente", "Page précédente"))
        ChampPage(page: l.page, pages: d.pages) { aller($0, d) }
        Button { aller(l.page + 1, d) } label: { Image(systemName: "chevron.forward") }.disabled(l.page >= d.pages).help(L("lecture.page_suivante", "Page suivante")).accessibilityLabel(L("lecture.page_suivante", "Page suivante"))
        if docs.count > 1 {
            Picker(L("commun.document", "Document"), selection: Binding(get: { d.id }, set: { lieu = Origine(document: $0, page: 1) })) { ForEach(docs) { Text($0.nom).tag($0.id) } }.labelsHidden().frame(width: 180)
        } else { Text(d.nom).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).frame(maxWidth: 180, alignment: .leading) }
    }
    @ViewBuilder private func changerDePartie(_ l: Origine, _ e: Element?, _ partie: PagesElement?, _ parties: [PagesElement]) -> some View {
        Group {
            if let e, !(partie?.document == l.document && partie?.debut == l.page) {
                Button(L("lecture.commence_ici", "Commence à cette page")) { modele.faire { try $0.relier(e.id, a: l) } }.help(L("lecture.commence_ici_aide", "La page affichée devient la première page de cette partie."))
            }
            Button(L("lecture.partie_precedente", "Partie précédente")) { if let x = precedente(parties) { lire(x.elementId, parties) } }.disabled(precedente(parties) == nil)
            Button(L("lecture.partie_suivante", "Partie suivante")) { if let x = suivante(parties) { lire(x.elementId, parties) } }.disabled(suivante(parties) == nil)
        }.lineLimit(1).fixedSize()
    }
    private func avis(_ t: String) -> some View { Label(t, systemImage: "info.circle").font(.callout).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 8).background(Color.accent.opacity(0.12)) }

    // MARK: Déplacements
    /// Le contenu d'un élément est lu avec lui : la suite est le premier qui n'en fait pas partie.
    private func suivante(_ parties: [PagesElement]) -> PagesElement? {
        let ordre = b.descendants(formation.id).map(\.id), debut = choix.flatMap { c in ordre.firstIndex(of: c).map { $0 + 1 + b.descendants(c).count } } ?? 0
        let apres = Set(ordre[debut...])
        return parties.first { apres.contains($0.elementId) }
    }
    private func precedente(_ parties: [PagesElement]) -> PagesElement? {
        let ordre = b.descendants(formation.id).map(\.id), avant = Set(ordre[..<(choix.flatMap(ordre.firstIndex) ?? 0)])
        return parties.last { avant.contains($0.elementId) }
    }
    private func lire(_ id: UUID, _ parties: [PagesElement]) {
        choix = id; replies.subtract(b.chemin(id).dropLast().map(\.id))
        if let p = parties.first(where: { $0.elementId == id }) { lieu = Origine(document: p.document, page: p.debut) }
    }
    private func aller(_ n: Int, _ d: DocumentSource) { lieu = Origine(document: d.id, page: min(max(1, n), d.pages)) }

    /// Reprend à la dernière page. La première fois : ce qui reste à faire, sans s'arrêter sur ce qui n'a pas de page.
    private func ouvrir() {
        guard lieu == nil else { return viser() }
        if let p = modele.lire({ $0.lecture(formation.id) }) { choix = p.elementId; lieu = Origine(document: p.document, page: p.page) }
        else {
            let parties = b.passages(formation.id)
            if let p = parties.first(where: { p in b.elements[p.elementId].map { $0.statut != .terminee && $0.statut != .abandonnee } == true }) { lire(p.elementId, parties) }
            else if let d = docs.first { lieu = Origine(document: d.id, page: 1) }
        }
        viser(); pret = true
    }
    private func viser() {
        guard let c = modele.partieCible, b.elements[c]?.formationId == formation.id else { return }
        modele.partieCible = nil
        if c != choix { lire(c, b.passages(formation.id)) }     // déjà en cours de lecture : on garde la page
    }
    /// La page est retenue une fois qu'on s'y arrête, et aussi quand l'écran se ferme juste après.
    private func retenirBientot() {
        attente?.cancel(); attente = Task { try? await Task.sleep(for: .seconds(0.6)); if !Task.isCancelled { retenir() } }
    }
    private func retenir() {
        attente?.cancel(); attente = nil
        guard let lieu else { return }
        _ = modele.lire { try $0.retenir(PositionLecture(formationId: formation.id, elementId: choix, document: lieu.document, page: lieu.page)) }
    }
}

/// Numéro de page modifiable : validé par Entrée ou en quittant le champ.
private struct ChampPage: View {
    var page: Int, pages: Int
    var aller: (Int) -> Void
    @State private var texte = ""
    @FocusState private var actif: Bool
    var body: some View {
        HStack(spacing: 4) {
            TextField(L("lecture.page", "Page"), text: $texte).labelsHidden().frame(width: 52).multilineTextAlignment(.center).monospacedDigit().focused($actif).onSubmit(valider)
            Text("/ \(pages)").foregroundStyle(.secondary).monospacedDigit()
        }
        .onAppear { texte = "\(page)" }.onChange(of: page) { _, p in texte = "\(p)" }.onChange(of: actif) { _, a in if !a { valider() } }
    }
    private func valider() { if let n = Int(texte.trimmingCharacters(in: .whitespaces)), n != page { aller(n) }; if Int(texte) == nil { texte = "\(page)" } }
}

/// Une page à la fois, à la taille de la fenêtre. Les flèches du clavier et le défilement changent de page.
private struct PagePDF: NSViewRepresentable {
    var url: URL, page: Int
    var changer: (Int) -> Void

    final class Vue: PDFView {
        var avancer: ((Int) -> Void)?
        override func keyDown(with e: NSEvent) {
            // En arabe, la suite est à gauche, comme les boutons.
            let sens = Langue.courante.droiteAGauche ? -1 : 1
            switch e.specialKey {
            case .rightArrow?: avancer?(sens)
            case .leftArrow?: avancer?(-sens)
            default: super.keyDown(with: e)
            }
        }
        /// Les flèches doivent marcher dès l'ouverture, sans cliquer sur la page.
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); DispatchQueue.main.async { [weak self] in guard let self else { return }; self.window?.makeFirstResponder(self) } }
    }
    @MainActor final class Coordinateur {
        var url: URL?, changer: (Int) -> Void = { _ in }, suivi: NSObjectProtocol?
        /// Vrai pendant un déplacement demandé par l'application : il ne doit pas revenir comme un geste de l'utilisateur.
        var enDeplacement = false
    }
    func makeCoordinator() -> Coordinateur { Coordinateur() }
    func makeNSView(context: Context) -> Vue {
        let v = Vue(), c = context.coordinator
        v.displayMode = .singlePage; v.autoScales = true; v.backgroundColor = .windowBackgroundColor
        v.avancer = { [weak v, weak c] pas in
            guard let v, let d = v.document, let p = v.currentPage else { return }
            let n = d.index(for: p) + 1 + pas
            if (1...max(1, d.pageCount)).contains(n) { c?.changer(n) }
        }
        c.suivi = NotificationCenter.default.addObserver(forName: .PDFViewPageChanged, object: v, queue: .main) { [weak v, weak c] _ in
            MainActor.assumeIsolated {
                guard let v, let c, !c.enDeplacement, let d = v.document, let p = v.currentPage else { return }
                c.changer(d.index(for: p) + 1)
            }
        }
        return v
    }
    func updateNSView(_ v: Vue, context: Context) {
        let c = context.coordinator
        c.changer = changer; c.enDeplacement = true; defer { c.enDeplacement = false }
        if c.url != url { v.document = PDFDocument(url: url); c.url = url; v.autoScales = true }
        guard let d = v.document, !d.isLocked, d.pageCount > 0, let p = d.page(at: min(max(1, page), d.pageCount) - 1), v.currentPage != p else { return }
        v.go(to: p)
    }
    static func dismantleNSView(_ v: Vue, coordinator c: Coordinateur) { if let s = c.suivi { NotificationCenter.default.removeObserver(s) } }
}
