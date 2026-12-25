import SwiftUI
import UniformTypeIdentifiers
import Coeur

/// Fiche détaillée d'un élément : suivi, notes et ressources.
struct InspecteurElement: View {
    enum Onglet: String, CaseIterable { 
        case suivi = "Suivi", notes = "Notes", ressources = "Ressources"      // valeurs enregistrées : ne pas traduire
        var nom: String { switch self { case .suivi: return L("fiche.suivi", "Suivi"); case .notes: return L("fiche.notes", "Notes"); case .ressources: return L("fiche.ressources", "Ressources") } }
    }
    @EnvironmentObject private var modele: AppModel
    var id: UUID
    @AppStorage("ongletFiche") private var onglet = Onglet.suivi.rawValue
    @State private var glisse: Double?
    @FocusState private var titreActif: Bool

    private func lien<T: Equatable>(_ k: WritableKeyPath<Element, T>, defaut: T) -> Binding<T> {
        Binding(get: { modele.biblio.elements[id]?[keyPath: k] ?? defaut }, set: { v in modele.modifier(id) { $0[keyPath: k] = v } })
    }
    var body: some View {
        if let e = modele.biblio.elements[id] {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    ChampValide(titre: L("commun.titre", "Titre"), valeur: e.titre, lignes: 3, compact: true) { t in if !t.trimmingCharacters(in: .whitespaces).isEmpty { modele.modifier(id) { $0.titre = t } } }
                        .textFieldStyle(.plain).labelsHidden().font(.title3.weight(.semibold)).focused($titreActif)
                    Flux {
                        Button { modele.suivre(formation: e.formationId, element: id) } label: { Label(L("fiche.lire", "Lire"), systemImage: "book") }.help(L("commun.lire_partie", "Lire cette partie"))
                        Button { modele.demarrer(formation: e.formationId, element: id) } label: { Label(L("fiche.demarrer", "Démarrer"), systemImage: "play.fill") }.disabled(modele.chrono?.elementId == id).help(L("commun.demarrer_chronometre", "Démarrer le chronomètre"))
                        Button { modele.nouvelleSession(formation: e.formationId, element: id) } label: { Label(L("commun.session", "Session"), systemImage: "plus") }.help(L("commun.ajouter_session", "Ajouter une session"))
                        Button { modele.changerStatut(id, e.statut == .terminee ? .enCours : .terminee) } label: { Label(e.statut == .terminee ? L("commun.rouvrir", "Rouvrir") : L("fiche.terminer", "Terminer"), systemImage: e.statut == .terminee ? "arrow.uturn.backward" : "checkmark") }
                        Button { titreActif = true } label: { Label(L("fiche.modifier", "Modifier"), systemImage: "pencil") }.help(L("fiche.modifier_titre", "Modifier le titre"))
                        Button { onglet = Onglet.notes.rawValue } label: { Label(L("commun.note", "Note"), systemImage: "square.and.pencil") }.help(L("fiche.ajouter_note", "Ajouter une note"))
                    }.controlSize(.small)
                    ChoixTags(choix: Binding(get: { modele.biblio.liens[id] ?? [] }, set: { t in modele.faire { try $0.definirTags(t, sur: id) } }))
                    Picker(L("commun.rubrique", "Rubrique"), selection: $onglet) { ForEach(Onglet.allCases, id: \.rawValue) { Text($0.nom).tag($0.rawValue) } }.pickerStyle(.segmented).labelsHidden()
                }.padding(14)
                Divider()
                switch Onglet(rawValue: onglet) ?? .suivi {
                case .suivi: suivi(e)
                case .notes: NotesView(id: id)
                case .ressources: RessourcesView(id: id)
                }
            }
        }
    }

    private func suivi(_ e: Element) -> some View {
        let b = modele.biblio, s = b.synthese(id), feuille = b.enfants(id).isEmpty
        return Form {
            Section(L("commun.progression", "Progression")) {
                LabeledContent(L("fiche.numero", "Numéro")) { ChampValide(titre: L("fiche.numero", "Numéro"), valeur: e.numero ?? "") { t in modele.modifier(id) { $0.numero = t.trimmingCharacters(in: .whitespaces).isEmpty ? nil : t.trimmingCharacters(in: .whitespaces) } }.labelsHidden().frame(width: 90) }
                ForEach(b.sources(de: id).prefix(5), id: \.self) { x in LabeledContent(L("fiche.source", "Source"), value: L("commun.0_page_1", "{0}, page {1}", b.document(x.origine.document)?.nom ?? L("commun.document", "Document"), x.origine.page)) }
                Picker(L("commun.type", "Type"), selection: lien(\.type, defaut: .lecon)) { ForEach(TypeElement.allCases) { Text($0.libelle).tag($0) } }
                Picker(L("commun.statut", "Statut"), selection: Binding(get: { e.statut }, set: { modele.changerStatut(id, $0) })) { ForEach(Statut.allCases) { Text($0.libelle).tag($0) } }
                if feuille {
                    LabeledContent(L("fiche.progression_0", "Progression : {0}", pourcent(glisse ?? e.progression))) {
                        Slider(value: Binding(get: { glisse ?? e.progression }, set: { glisse = $0 }), in: 0...1, step: 0.05) { actif in
                            if !actif, let g = glisse { modele.modifier(id) { $0.progression = g }; glisse = nil }
                        }.accessibilityLabel(L("commun.progression", "Progression"))
                    }
                } else { LabeledContent(L("commun.progression", "Progression"), value: L("fiche.0_apres_contenu", "{0}, d'après le contenu", pourcent(s.progression))) }
                if s.progression >= 1, e.statut != .terminee { HStack { Text(L("fiche.tout_100", "Tout est à 100 %.")).foregroundStyle(.secondary); Spacer(); Button(L("fiche.valider_comme_termine", "Valider comme terminé")) { modele.terminer(id) } } }
                LabeledContent(L("commun.derniere_activite", "Dernière activité"), value: s.derniere?.court ?? L("commun.aucune", "Aucune"))
            }
            Section(L("fiche.temps", "Temps")) {
                LabeledContent(L("fiche.temps_total_passe", "Temps total passé"), value: Duree.texte(s.temps))
                if !feuille { LabeledContent(L("fiche.dont_directement_ici", "dont directement ici"), value: Duree.texte(s.tempsDirect)) }
                LabeledContent(L("commun.sessions", "Sessions"), value: "\(s.nbSessions)")
                if let p = s.premiere { LabeledContent(L("fiche.premiere_date", "Première date"), value: p.court) }
                ChampDuree(titre: L("commun.duree_estimee", "Durée estimée"), secondes: e.dureeEstimee, invite: feuille || s.estimee == 0 ? L("commun.ex_1_h_30", "ex. 1 h 30") : L("fiche.somme_0", "Somme : {0}", Duree.texte(s.estimee))) { d in modele.modifier(id) { $0.dureeEstimee = d } }
                LabeledContent(L("fiche.duree_estimee_restante", "Durée estimée restante"), value: s.estimee > 0 ? Duree.texte(s.restante) : L("commun.non_definie", "Non définie"))
            }
            Section(L("fiche.dates_prevues", "Dates prévues")) {
                DateFacultative(titre: L("commun.debut", "Début"), date: lien(\.debutPrevu, defaut: nil)); DateFacultative(titre: L("fiche.fin", "Fin"), date: lien(\.finPrevue, defaut: nil))
                if b.enRetard(e) { Label(L("commun.retard", "En retard"), systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            }
            Section(L("fiche.dates_reelles", "Dates réelles")) {
                DateFacultative(titre: L("commun.debut", "Début"), date: Binding(get: { e.debutReel ?? s.premiere }, set: { d in modele.modifier(id) { $0.debutReel = d } }))
                DateFacultative(titre: L("fiche.fin", "Fin"), date: lien(\.finReelle, defaut: nil))
            }
            Section(L("fiche.commentaire_progression", "Commentaire sur la progression")) { ChampValide(titre: L("commun.commentaire", "Commentaire"), valeur: e.commentaire, lignes: 2) { t in modele.modifier(id) { $0.commentaire = t } }.labelsHidden() }
            Section(feuille ? L("fiche.historique_sessions", "Historique des sessions") : L("fiche.historique_sessions_contenu_compris", "Historique des sessions, contenu compris")) {
                let l = b.sessionsTotales(id)
                if l.isEmpty { Text(L("fiche.aucune_session", "Aucune session.")).foregroundStyle(.secondary) }
                ForEach(l.prefix(50)) { LigneSession(session: $0, avecNom: !feuille) }
                if l.count > 50 { Text(L("fiche.0_plus_anciennes_visibles_sessions", "Et {0} plus anciennes, visibles dans « Sessions de travail ».", l.count - 50)).font(.caption).foregroundStyle(.secondary) }
            }
        }.formStyle(.grouped)
    }
}

// MARK: Notes
struct NotesView: View {
    @EnvironmentObject private var modele: AppModel
    var id: UUID
    @State private var rubrique = 0
    private static var rubriques: [(String, WritableKeyPath<Fiche, String>)] { [(L("fiche.notes", "Notes"), \.notes), (L("fiche.resume", "Résumé"), \.resume), (L("fiche.difficultes", "Difficultés"), \.difficultes), (L("commun.reviser", "À réviser"), \.aReviser)] }
    var body: some View {
        let (nom, champ) = Self.rubriques[rubrique]
        VStack(spacing: 10) {
            Picker(L("commun.rubrique", "Rubrique"), selection: $rubrique) {
                ForEach(Self.rubriques.indices, id: \.self) { i in Text(Self.rubriques[i].0 + (modele.biblio.elements[id]?.fiche[keyPath: Self.rubriques[i].1].isEmpty == false ? " •" : "")).tag(i) }
            }.pickerStyle(.segmented).labelsHidden()
            EditeurMarkdown(nom: nom, valeur: modele.biblio.elements[id]?.fiche[keyPath: champ] ?? "") { t in modele.modifier(id) { $0.fiche[keyPath: champ] = t } }.id(rubrique)
        }.padding(14)
    }
}

/// Éditeur Markdown simple : texte, boutons de mise en forme et aperçu.
struct EditeurMarkdown: View {
    var nom: String, valeur: String
    var enregistrer: (String) -> Void
    @State private var texte = ""
    @State private var pret = false
    @State private var apercu = false
    @State private var attente: Task<Void, Never>?
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                outil(L("commun.titre", "Titre"), "textformat.size") { "## " + $0 }; outil(L("fiche.gras", "Gras"), "bold") { "**\($0)**" }; outil(L("fiche.italique", "Italique"), "italic") { "*\($0)*" }
                outil(L("commun.liste", "Liste"), "list.bullet") { "- " + $0 }; outil(L("fiche.case_cocher", "Case à cocher"), "checklist") { "- [ ] " + $0 }; outil(L("fiche.code", "Code"), "chevron.left.forwardslash.chevron.right") { "`\($0)`" }; outil(L("fiche.lien", "Lien"), "link") { "[\($0)](https://)" }
                Spacer()
                Toggle(L("commun.apercu", "Aperçu"), isOn: $apercu).toggleStyle(.button).controlSize(.small)
            }
            if apercu { ScrollView { TexteMarkdown(texte: texte).frame(maxWidth: .infinity, alignment: .leading).padding(8) } }
            else {
                TextEditor(text: $texte).font(.body.monospaced()).scrollContentBackground(.hidden).padding(4)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.12))).accessibilityLabel(nom)
            }
            Text(L("fiche.enregistre_automatiquement_markdown_titre_gras", "Enregistré automatiquement. Markdown : # titre, **gras**, - liste, - [ ] case.")).font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { texte = valeur; pret = true }
        .onChange(of: texte) { _, _ in
            guard pret else { return }
            attente?.cancel(); attente = Task { try? await Task.sleep(for: .seconds(0.8)); if !Task.isCancelled { valider() } }
        }
        .onDisappear(perform: valider).onReceive(NotificationCenter.default.publisher(for: .enregistrerTout)) { _ in valider() }
    }
    private func valider() { attente?.cancel(); if pret, texte != valeur { enregistrer(texte) } }
    /// Agit sur la sélection de l'éditeur actif ; à défaut, ajoute à la fin.
    private func outil(_ t: String, _ i: String, _ f: @escaping (String) -> String) -> some View {
        Button {
            if let v = NSApp.keyWindow?.firstResponder as? NSTextView, v.isEditable, !v.isFieldEditor {
                let r = v.selectedRange(), choisi = (v.string as NSString).substring(with: r)
                v.insertText(f(choisi.isEmpty ? t.lowercased() : choisi), replacementRange: r)
            } else { texte += (texte.isEmpty || texte.hasSuffix("\n") ? "" : "\n") + f(t.lowercased()) }
        } label: { Image(systemName: i).frame(width: 22, height: 18) }.buttonStyle(.borderless).help(t).accessibilityLabel(t).disabled(apercu)
    }
}

struct TexteMarkdown: View {
    var texte: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(lignes.enumerated()), id: \.offset) { _, l in
                switch l {
                case .titre(let n, let t): Text(riche(t)).font(n == 1 ? .title2.weight(.bold) : n == 2 ? .title3.weight(.semibold) : .headline).padding(.top, 4)
                case .puce(let k, let t): HStack(alignment: .firstTextBaseline, spacing: 6) { Text("•"); Text(riche(t)) }.padding(.leading, CGFloat(k) * 8)
                case .cas(let ok, let t): HStack(alignment: .firstTextBaseline, spacing: 6) { Image(systemName: ok ? "checkmark.square" : "square"); Text(riche(t)) }
                case .code(let t): Text(t).font(.callout.monospaced()).padding(8).frame(maxWidth: .infinity, alignment: .leading).background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                case .texte(let t): Text(riche(t))
                }
            }
        }.textSelection(.enabled)
    }
    private enum Bloc { case titre(Int, String), puce(Int, String), cas(Bool, String), code(String), texte(String) }
    private var lignes: [Bloc] {
        var r: [Bloc] = [], code: [String]?
        for l in texte.components(separatedBy: "\n") {
            let t = l.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") { if let c = code { r.append(.code(c.joined(separator: "\n"))); code = nil } else { code = [] }; continue }
            if code != nil { code!.append(l); continue }
            if t.isEmpty { continue }
            let n = t.prefix { $0 == "#" }.count
            if n > 0, n < 7, t.dropFirst(n).hasPrefix(" ") { r.append(.titre(n, String(t.dropFirst(n + 1)))); continue }
            let u = t.hasPrefix("- ") || t.hasPrefix("* ") ? String(t.dropFirst(2)) : nil
            let c = (u ?? t).lowercased()
            if c.hasPrefix("[ ] ") || c.hasPrefix("[x] ") { r.append(.cas(c.hasPrefix("[x]"), String((u ?? t).dropFirst(4)))) }
            else if let u { r.append(.puce(l.prefix { $0 == " " }.count, u)) } else { r.append(.texte(t)) }
        }
        if let c = code { r.append(.code(c.joined(separator: "\n"))) }
        return r
    }
    private func riche(_ s: String) -> AttributedString { (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s) }
}

// MARK: Ressources
struct RessourcesView: View {
    @EnvironmentObject private var modele: AppModel
    var id: UUID
    @State private var titre = ""
    @State private var adresse = ""
    @State private var tache = ""
    @State private var selecteur = false
    /// Seuls les liens web s'ouvrent.
    private func web(_ s: String) -> URL? { let t = s.contains("://") ? s : "https://" + s; return URL(string: t).flatMap { ["http", "https"].contains($0.scheme?.lowercased() ?? "") && $0.host?.contains(".") == true ? $0 : nil } }
    var body: some View {
        let f = modele.biblio.elements[id]?.fiche ?? Fiche()
        Form {
            Section(L("fiche.taches", "Tâches")) {
                ForEach(f.taches) { t in
                    HStack {
                        Toggle(isOn: Binding(get: { t.faite }, set: { v in modele.modifier(id) { e in if let i = e.fiche.taches.firstIndex(where: { $0.id == t.id }) { e.fiche.taches[i].faite = v } } })) { Text(t.texte).strikethrough(t.faite).foregroundStyle(t.faite ? .secondary : .primary) }.toggleStyle(.checkbox)
                        Spacer(); oter(L("fiche.tache_0", "la tâche {0}", t.texte)) { modele.modifier(id) { $0.fiche.taches.removeAll { $0.id == t.id } } }
                    }
                }
                TextField(L("fiche.nouvelle_tache", "Nouvelle tâche"), text: $tache, prompt: Text(L("fiche.nouvelle_tache_puis_entree", "Nouvelle tâche, puis Entrée"))).labelsHidden().onSubmit { let t = tache.trimmingCharacters(in: .whitespaces); if !t.isEmpty { modele.modifier(id) { $0.fiche.taches.append(.init(texte: t)) }; tache = "" } }
            }
            Section(L("fiche.liens", "Liens")) {
                ForEach(f.liens) { l in HStack { if let u = web(l.adresse) { Link(destination: u) { Label(l.titre, systemImage: "link") } } else { Text(l.titre) }; Spacer(); oter(L("fiche.lien_0", "le lien {0}", l.titre)) { modele.modifier(id) { $0.fiche.liens.removeAll { $0.id == l.id } } } } }
                TextField(L("fiche.adresse", "Adresse"), text: $adresse, prompt: Text("https://…")); TextField(L("fiche.nom_lien", "Nom du lien"), text: $titre, prompt: Text(L("fiche.facultatif", "Facultatif")))
                Button(L("fiche.ajouter_lien", "Ajouter le lien")) { if let u = web(adresse) { modele.modifier(id) { $0.fiche.liens.append(.init(titre: titre.isEmpty ? (u.host ?? adresse) : titre, adresse: u.absoluteString)) }; adresse = ""; titre = "" } }.disabled(web(adresse) == nil)
            }
            Section(L("fiche.pieces_jointes", "Pièces jointes")) {
                ForEach(f.pieces) { p in
                    HStack { Button { let u = modele.fichier(p); if !NSWorkspace.shared.open(u) { modele.erreur = L("fiche.0_introuvable_peut_etre_ouvert", "« {0} » est introuvable ou ne peut pas être ouvert.", p.nom) } } label: { Label(p.nom, systemImage: "paperclip") }.buttonStyle(.link); Spacer(); Text(Int64(p.taille).formatted(.byteCount(style: .file))).font(.caption).foregroundStyle(.secondary); oter(L("fiche.piece_0", "la pièce {0}", p.nom)) { modele.retirer(p, de: id) } }
                }
                Button(L("fiche.joindre_fichier", "Joindre un fichier…")) { selecteur = true }
                Text(L("fiche.deposez_fichiers_ici_ils_copies", "Ou déposez des fichiers ici. Ils sont copiés dans l'application.")).font(.caption).foregroundStyle(.secondary)
            }
            Section(L("fiche.references_documentaires", "Références documentaires")) { ChampValide(titre: L("fiche.references", "Références"), valeur: f.references, lignes: 4) { t in modele.modifier(id) { $0.fiche.references = t } }.labelsHidden() }
        }
        .formStyle(.grouped)
        .dropDestination(for: URL.self) { l, _ in let x = l.filter(\.isFileURL); x.forEach { modele.joindre($0, a: id) }; return !x.isEmpty }
        .fileImporter(isPresented: $selecteur, allowedContentTypes: [.item], allowsMultipleSelection: true) { r in if case .success(let l) = r { l.forEach { modele.joindre($0, a: id) } } }
    }
    private func oter(_ quoi: String, _ f: @escaping () -> Void) -> some View { Button(action: f) { Image(systemName: "xmark.circle.fill") }.buttonStyle(.borderless).foregroundStyle(.secondary).help(L("commun.retirer", "Retirer")).accessibilityLabel(L("commun.retirer_0", "Retirer {0}", quoi)) }
}
