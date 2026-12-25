import SwiftUI
import Coeur

/// Une formation : ses chiffres, son arborescence et l'inspecteur de l'élément choisi.
struct FormationView: View {
    @EnvironmentObject private var modele: AppModel
    var id: UUID
    @State private var choix: UUID?
    @State private var replies: Set<UUID> = []
    @State private var recherche = ""
    @State private var tag: UUID?
    @State private var inspecteur = true
    @State private var aSupprimer: Element?
    /// Ligne à amener à l'écran.
    @State private var aMontrer: UUID?

    private var b: Bibliotheque { modele.biblio }
    private var filtre: Bool { !recherche.isEmpty || tag != nil }
    private func correspond(_ e: Element) -> Bool {
        (recherche.isEmpty || e.titre.normalise.contains(recherche.normalise) || e.commentaire.normalise.contains(recherche.normalise)) && (tag == nil || b.liens[e.id]?.contains(tag!) == true)
    }
    private func lignes(_ parent: UUID, _ k: Int = 0) -> [(element: Element, niveau: Int)] {
        b.enfants(parent).flatMap { e -> [(element: Element, niveau: Int)] in
            let dessous = (filtre || !replies.contains(e.id)) ? lignes(e.id, k + 1) : []
            return filtre && dessous.isEmpty && !correspond(e) ? [] : [(e, k)] + dessous
        }
    }

    var body: some View {
        if let f = b.formation(id) {
            VStack(spacing: 0) {
                if !f.suivie {
                    HStack { Label(L("formation.formation_bibliotheque_sans_suivi_sessions", "Cette formation est dans la bibliothèque, sans suivi : pas de sessions ni de chronomètre."), systemImage: "books.vertical"); Spacer(); Button(L("commun.activer_suivi", "Activer le suivi")) { modele.activer(id, true) }.buttonStyle(.borderedProminent) }.padding(.horizontal, 20).padding(.vertical, 8).background(Color.accent.opacity(0.1))
                }
                entete(f).padding(.horizontal, 20).padding(.vertical, 14)
                Divider()
                let l = lignes(id)
                if b.enfants(id).isEmpty {
                    ContentUnavailableView { Label(L("formation.aucun_chapitre", "Aucun chapitre"), systemImage: "list.bullet.indent") } description: { Text(L("formation.ajoutez_premier_chapitre_importez_programme", "Ajoutez un premier chapitre, ou importez un programme complet.")) } actions: { Button(L("formation.ajouter_chapitre", "Ajouter un chapitre")) { ajouter(.chapitre, sous: nil) } }
                } else {
                    ScrollViewReader { defilement in List(selection: $choix) {
                        ForEach(l, id: \.element.id) { x in
                            LigneElement(element: x.element, niveau: x.niveau, replie: replies.contains(x.element.id)) { if replies.remove(x.element.id) == nil { replies.insert(x.element.id) } }
                                .tag(x.element.id).contextMenu { menu(x.element) }
                        }
                        if l.isEmpty { Text(L("formation.aucun_element_correspond", "Aucun élément ne correspond.")).foregroundStyle(.secondary) }
                    }.listStyle(.inset(alternatesRowBackgrounds: true))
                        .task(id: aMontrer) {
                            guard let c = aMontrer else { return }
                            try? await Task.sleep(for: .seconds(0.2))     // la liste doit d'abord être en place
                            guard !Task.isCancelled else { return }
                            defilement.scrollTo(c, anchor: .center); aMontrer = nil
                        }
                    }
                }
            }
            .navigationTitle(f.titre)
            .searchable(text: $recherche, prompt: L("formation.chercher_formation", "Chercher dans la formation"))
            .toolbar {
                Menu {
                    ForEach(TypeElement.allCases) { t in Button(t.libelle) { ajouter(t, sous: parentPour(t)) } }
                } label: { Label(L("commun.ajouter", "Ajouter"), systemImage: "plus") }.help(L("formation.ajouter_element", "Ajouter un élément"))
                Button { modele.suivre(formation: id) } label: { Label(L("commun.suivre_cours", "Suivre le cours"), systemImage: "book") }.help(L("commun.suivre_cours", "Suivre le cours"))
                Button { modele.demarrer(formation: id, element: choix) } label: { Label(L("commun.demarrer_chronometre", "Démarrer le chronomètre"), systemImage: "play.fill") }.help(L("formation.demarrer_chronometre_selection", "Démarrer le chronomètre sur la sélection")).disabled(!f.suivie)
                Button { modele.nouvelleSession(formation: id, element: choix) } label: { Label(L("commun.ajouter_session", "Ajouter une session"), systemImage: "clock.badge.checkmark") }.help(L("commun.ajouter_session", "Ajouter une session")).disabled(!f.suivie)
                Picker(L("commun.tag", "Tag"), selection: $tag) { Text(L("formation.tous_tags", "Tous les tags")).tag(UUID?.none); ForEach(b.tags) { Text("#" + $0.nom).tag(UUID?.some($0.id)) } }
                Menu {
                    MenuFormation(formation: f)
                    Divider()
                    Button(L("formation.tout_deplier", "Tout déplier")) { replies = [] }
                    Button(L("formation.tout_replier", "Tout replier")) { replies = Set(b.descendants(id).filter { !b.enfants($0.id).isEmpty }.map(\.id)) }
                } label: { Label(L("formation.actions", "Actions"), systemImage: "ellipsis.circle") }
                Button { inspecteur.toggle() } label: { Label(L("formation.inspecteur", "Inspecteur"), systemImage: "sidebar.trailing") }
            }
            .inspector(isPresented: $inspecteur) {
                Group {
                    if let c = choix, b.elements[c] != nil { InspecteurElement(id: c).id(c) }
                    else { ContentUnavailableView(L("formation.choisissez_element", "Choisissez un élément"), systemImage: "cursorarrow.click", description: Text(L("formation.ses_dates_son_temps_ses", "Ses dates, son temps et ses sessions s'affichent ici."))) }
                }.inspectorColumnWidth(min: 320, ideal: 370, max: 560)
            }
            .onAppear(perform: viser).onChange(of: modele.elementCible) { _, _ in viser() }
            .confirmationDialog(L("commun.supprimer_0", "Supprimer « {0} » ?", aSupprimer?.titre ?? ""), isPresented: Binding(get: { aSupprimer != nil }, set: { if !$0 { aSupprimer = nil } }), presenting: aSupprimer) { e in
                Button(L("commun.supprimer_2", "Supprimer"), role: .destructive) { if choix == e.id { choix = nil }; modele.supprimer(element: e.id) }
            } message: { e in
                let s = b.synthese(e.id)
                Text(L("formation.0_sous_elements_1_sessions", "{0} sous-éléments et {1} sessions ({2}) seront supprimés avec lui.", b.descendants(e.id).count, s.nbSessions, Duree.texte(s.temps)))
            }
        }
    }

    private func entete(_ f: Formation) -> some View {
        let s = b.synthese(id)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) { PastilleStatut(statut: f.statut); if !f.domaine.isEmpty { Text(f.domaine).foregroundStyle(.secondary) }; if !f.niveau.isEmpty { Text(f.niveau).foregroundStyle(.secondary) }; Flux { ForEach(b.tags(de: id)) { PastilleTag(tag: $0) } }; Spacer() }
            HStack(spacing: 12) { Barre(valeur: s.progression, couleur: f.statut == .terminee ? .green : .accent); Text(pourcent(s.progression)).font(.title3.weight(.semibold)).monospacedDigit() }
            Flux(espace: 22, interligne: 8) {
                chiffre(L("formation.temps_passe", "Temps passé"), Duree.texte(s.temps)); chiffre(L("commun.duree_estimee", "Durée estimée"), s.estimee > 0 ? Duree.texte(s.estimee) : L("commun.non_definie", "Non définie")); chiffre(L("formation.reste", "Reste"), Duree.texte(s.restante)); chiffre(L("commun.sessions", "Sessions"), "\(s.nbSessions)"); chiffre(L("commun.derniere_activite", "Dernière activité"), s.derniere?.court ?? L("commun.aucune", "Aucune"))
                chiffre(L("formation.prevu", "Prévu"), periode(f.debutPrevu, f.finPrevue)); chiffre(L("commun.reel", "Réel"), periode(f.debutReel ?? s.premiere, f.finReelle))
            }
        }
    }
    private func chiffre(_ t: String, _ v: String) -> some View { VStack(alignment: .leading, spacing: 1) { Text(t).font(.caption).foregroundStyle(.secondary); Text(v).monospacedDigit() }.fixedSize() }

    /// Déplie et sélectionne l'élément demandé par un autre écran.
    private func viser() {
        guard let c = modele.elementCible, b.elements[c]?.formationId == id else { return }
        recherche = ""; tag = nil; replies.subtract(b.chemin(c).map(\.id)); choix = c; aMontrer = c; inspecteur = true; modele.elementCible = nil
    }

    // MARK: Structure
    /// Le nouvel élément se place sous l'ancêtre le plus proche qui peut le contenir.
    private func parentPour(_ t: TypeElement) -> UUID? {
        guard let c = choix else { return nil }
        return b.chemin(c).last { $0.type.rang < t.rang }?.id
    }
    private func ajouter(_ t: TypeElement, sous parent: UUID?) {
        let e = Element(formationId: id, parentId: parent, type: t, titre: L("commun.nouveau_0", "Nouveau : {0}", t.libelle.lowercased()))
        if modele.faire({ try $0.enregistrer(e) }) != nil { if let parent { replies.remove(parent) }; choix = e.id; inspecteur = true }
    }
    private func deplacer(_ e: Element, _ d: Int) {
        guard let i = b.enfants(e.parentId ?? id).firstIndex(where: { $0.id == e.id }) else { return }
        modele.faire { try $0.deplacer(e.id, sous: e.parentId, position: i + d) }
    }
    @ViewBuilder private func menu(_ e: Element) -> some View {
        let freres = b.enfants(e.parentId ?? id), i = freres.firstIndex { $0.id == e.id } ?? 0
        Button(L("commun.lire_partie", "Lire cette partie")) { modele.suivre(formation: id, element: e.id) }
        Button(L("commun.demarrer_chronometre", "Démarrer le chronomètre")) { modele.demarrer(formation: id, element: e.id) }
        Button(L("commun.ajouter_session_2", "Ajouter une session…")) { modele.nouvelleSession(formation: id, element: e.id) }
        Button(L("formation.planifier_session", "Planifier une session…")) { modele.nouvelleSession(formation: id, element: e.id, le: Date(), planifiee: true) }
        Divider()
        Button(L("commun.converser_ia", "Converser avec l'IA")) { modele.converser(formation: id, element: e.id) }
        Menu(L("commun.statut", "Statut")) { ForEach(Statut.allCases) { s in Button(s.libelle) { modele.changerStatut(e.id, s) } } }
        Menu(L("formation.ajouter_dedans", "Ajouter dedans")) { ForEach(TypeElement.allCases.filter { $0.rang > e.type.rang }) { t in Button(t.libelle) { ajouter(t, sous: e.id) } } }.disabled(e.type.estActivite)
        Menu(L("formation.deplacer", "Déplacer")) {
            Button(L("formation.vers_haut", "Vers le haut")) { deplacer(e, -1) }.disabled(i == 0)
            Button(L("formation.vers_bas", "Vers le bas")) { deplacer(e, 1) }.disabled(i + 1 >= freres.count)
            Button(L("formation.element_precedent", "Dans l'élément précédent")) { modele.faire { try $0.deplacer(e.id, sous: freres[i - 1].id, position: .max) } }.disabled(i == 0)
            Button(L("commun.sortir_niveau", "Sortir d'un niveau")) {
                guard let p = e.parentId.flatMap({ b.elements[$0] }), let j = b.enfants(p.parentId ?? id).firstIndex(where: { $0.id == p.id }) else { return }
                modele.faire { try $0.deplacer(e.id, sous: p.parentId, position: j + 1) }
            }.disabled(e.parentId == nil)
        }
        Divider()
        Button(L("commun.supprimer", "Supprimer…"), role: .destructive) { aSupprimer = e }
    }
}

struct LigneElement: View {
    @EnvironmentObject private var modele: AppModel
    var element: Element, niveau: Int, replie: Bool
    var basculer: () -> Void
    var body: some View {
        let b = modele.biblio, s = b.synthese(element.id), dossier = !b.enfants(element.id).isEmpty, retard = b.enRetard(element)
        HStack(spacing: 8) {
            Button(action: basculer) { Image(systemName: replie ? "chevron.forward" : "chevron.down").font(.caption.weight(.semibold)).frame(width: 14, height: 20).contentShape(Rectangle()) }
                .buttonStyle(.plain).foregroundStyle(.secondary).opacity(dossier ? 1 : 0).disabled(!dossier).accessibilityLabel(replie ? L("formation.deplier", "Déplier") : L("formation.replier", "Replier"))
            Button { modele.changerStatut(element.id, element.statut == .terminee ? .enCours : .terminee) } label: { Image(systemName: element.statut.symbole).foregroundStyle(element.statut.couleur).font(.title3) }
                .buttonStyle(.plain).help(element.statut == .terminee ? L("commun.rouvrir", "Rouvrir") : L("formation.marquer_comme_termine", "Marquer comme terminé"))
            Image(systemName: element.type.symbole).foregroundStyle(.secondary).frame(width: 18).help(element.type.libelle)
            // Titre sur sa propre ligne, détails dessous : il reste lisible même avec l'inspecteur ouvert.
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(element.libelleComplet).fontWeight(element.type.rang <= 2 ? .semibold : .regular).lineLimit(1).strikethrough(element.statut == .abandonnee).help(element.libelleComplet)
                    ForEach(b.tags(de: element.id).prefix(2)) { PastilleTag(tag: $0) }
                }
                HStack(spacing: 12) {
                    Text(element.statut.libelle).foregroundStyle(element.statut.couleur)
                    if let d = s.derniere { Label(d.jourMois, systemImage: "clock.arrow.circlepath").help(L("commun.derniere_activite", "Dernière activité")) }
                    if s.temps > 0 || s.estimee > 0 { Text(Duree.texte(s.temps) + (s.estimee > 0 ? " / " + Duree.texte(s.estimee) : "")).monospacedDigit().help(L("formation.temps_passe_duree_estimee", "Temps passé / durée estimée")) }
                    if let f = element.finPrevue { Label(f.jourMois, systemImage: "flag").foregroundStyle(retard ? Color.red : .secondary).help(retard ? L("commun.retard", "En retard") : L("commun.fin_prevue", "Fin prévue")) }
                }.labelStyle(.titleAndIcon).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if modele.chrono?.elementId == element.id { Image(systemName: "timer").foregroundStyle(Color.accent) }
            if !element.fiche.estVide { Image(systemName: "note.text").font(.caption).foregroundStyle(.secondary).help(L("formation.contient_notes_ressources", "Contient des notes ou des ressources")) }
            Barre(valeur: s.progression, couleur: element.statut == .terminee ? .green : .accent).frame(width: 44)
            Text(pourcent(s.progression)).font(.caption).monospacedDigit().frame(width: 44, alignment: .trailing)
        }.padding(.leading, CGFloat(niveau) * 20).padding(.vertical, 3)
    }
}

