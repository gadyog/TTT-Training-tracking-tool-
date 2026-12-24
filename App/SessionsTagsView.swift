import SwiftUI
import Coeur

struct EditeurSession: View {
    @EnvironmentObject private var modele: AppModel
    @Environment(\.dismiss) private var fermer
    @State private var s: Session
    @State private var duree: String
    @State private var suppression = false
    private let nouvelle: Bool
    init(session: Session, nouvelle: Bool) { _s = State(initialValue: session); _duree = State(initialValue: Duree.texte(session.duree)); self.nouvelle = nouvelle }
    /// Sans modification du texte, la durée mesurée garde ses secondes.
    private var secondes: TimeInterval? { duree == Duree.texte(s.duree) ? s.duree : Duree.lire(duree).flatMap { $0 > 0 && $0 <= 86400 ? $0 : nil } }
    private var essai: Session { var x = s; x.duree = secondes ?? 0; return x }
    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section(nouvelle ? L("sessions.nouvelle_session", "Nouvelle session") : L("commun.session", "Session")) {
                    Picker(L("commun.formation", "Formation"), selection: $s.formationId) { ForEach(modele.biblio.formations.filter { $0.enSuivi || $0.id == s.formationId }) { Text($0.titre).tag($0.id) } }
                        .onChange(of: s.formationId) { _, _ in s.elementId = nil }
                    ChoixElement(formation: s.formationId, element: $s.elementId)
                    DatePicker(L("sessions.date_heure_debut", "Date et heure de début"), selection: $s.debut)
                    TextField(L("commun.duree", "Durée"), text: $duree, prompt: Text(L("commun.ex_1_h_30", "ex. 1 h 30"))).foregroundStyle(secondes == nil ? Color.red : Color.primary)
                    if secondes == nil { Text(L("sessions.ecrivez_par_exemple_1_h", "Écrivez par exemple 1 h 30, 45 min ou 90. Maximum 24 h.")).font(.caption).foregroundStyle(.red) }
                    Toggle(L("sessions.session_planifiee_compte_encore", "Session planifiée (ne compte pas encore)"), isOn: $s.planifiee)
                    if !s.planifiee, s.debut > Date() { Text(L("sessions.date_futur_cochez_planifiee_si", "Cette date est dans le futur : cochez « planifiée » si la session n'a pas eu lieu.")).font(.caption).foregroundStyle(.orange) }
                    let croisees = modele.biblio.chevauchements(essai)
                    if let x = croisees.first { Label(L("sessions.meme_creneau_0_1_2", "Même créneau que « {0} » ({1}, {2}). Ce temps serait compté deux fois.", modele.biblio.nom(formation: x.formationId, element: x.elementId), x.debut.heure, Duree.texte(x.duree)), systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
                    TextField(L("commun.note", "Note"), text: $s.note, axis: .vertical).lineLimit(3...8)
                }
            }.formStyle(.grouped)
            HStack {
                if !nouvelle { Button(L("commun.supprimer", "Supprimer…"), role: .destructive) { suppression = true }.confirmationDialog(L("commun.supprimer_session_0", "Supprimer cette session de {0} ?", Duree.texte(s.duree)), isPresented: $suppression) { Button(L("commun.supprimer_2", "Supprimer"), role: .destructive) { modele.faire { try $0.supprimer(session: s.id) }; fermer() } } }
                Spacer()
                Button(nouvelle ? L("commun.annuler", "Annuler") : L("commun.fermer", "Fermer"), role: .cancel) { fermer() }.keyboardShortcut(.cancelAction)
                Button(L("commun.enregistrer", "Enregistrer")) {
                    guard let d = secondes else { return }
                    var x = s; x.duree = d
                    if modele.faire({ try $0.enregistrer(x) }) != nil { fermer() }
                }.keyboardShortcut(.defaultAction).disabled(secondes == nil)
            }.padding(16)
        }.frame(width: 520, height: 480)
    }
}

struct SessionsView: View {
    @EnvironmentObject private var modele: AppModel
    @State private var recherche = ""
    @State private var formation: UUID?
    @State private var decalage = 1
    @State private var decaler = false
    private func garde(_ s: Session) -> Bool {
        (formation == nil || s.formationId == formation) && (recherche.isEmpty || (s.note + " " + modele.biblio.nom(formation: s.formationId, element: s.elementId)).normalise.contains(recherche.normalise))
    }
    var body: some View {
        let l = modele.biblio.sessions.filter(garde), futures = l.filter(\.planifiee), jours = Dictionary(grouping: l.filter { !$0.planifiee }) { Calendar.francais.startOfDay(for: $0.debut) }.sorted { $0.key > $1.key }
        List {
            if !futures.isEmpty { Section(L("sessions.planifiees", "Planifiées")) { ForEach(futures) { LigneSession(session: $0) } } }
            ForEach(jours, id: \.key) { j, s in
                Section { ForEach(s.sorted { $0.debut > $1.debut }) { LigneSession(session: $0) } } header: {
                    HStack { Text(j.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(Langue.courante.locale))); Spacer(); Text(Duree.texte(s.reduce(0) { $0 + $1.duree })).monospacedDigit() }
                }
            }
        }
        .overlay { if l.isEmpty { ContentUnavailableView(L("sessions.aucune_session", "Aucune session"), systemImage: "clock", description: Text(L("sessions.lancez_chronometre_ajoutez_session_passee", "Lancez le chronomètre ou ajoutez une session passée."))) } }
        .searchable(text: $recherche, prompt: L("sessions.note_chapitre", "Note ou chapitre")).navigationTitle(L("commun.sessions", "Sessions"))
        .toolbar {
            Picker(L("commun.formation", "Formation"), selection: $formation) { Text(L("commun.toutes_formations", "Toutes les formations")).tag(UUID?.none); ForEach(modele.biblio.formations.filter { $0.suivie }) { Text($0.titre).tag(UUID?.some($0.id)) } }
            Button { decaler = true } label: { Label(L("sessions.decaler_sessions_futures", "Décaler les sessions futures"), systemImage: "calendar.badge.plus") }.help(L("sessions.decaler_sessions_futures", "Décaler les sessions futures")).disabled(futures.isEmpty)
                .popover(isPresented: $decaler) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(L("sessions.decaler_sessions_planifiees", "Décaler les sessions planifiées")).font(.headline)
                        Stepper(decalage >= 0 ? L("sessions.repousser_0_jour", "Repousser de {0} jour(s)", decalage) : L("sessions.avancer_0_jour", "Avancer de {0} jour(s)", -decalage), value: $decalage, in: -60...60)
                        Button(L("commun.appliquer", "Appliquer")) { modele.faire { try $0.decalerPlanifiees(formation: formation, aPartirDe: Calendar.francais.startOfDay(for: Date()), jours: decalage) }; decaler = false }.disabled(decalage == 0)
                    }.padding(16)
                }
            Button { modele.exporterJournal() } label: { Label(L("sessions.exporter_excel", "Exporter pour Excel"), systemImage: "square.and.arrow.up") }.help(L("sessions.exporter_excel_csv", "Exporter pour Excel (CSV)")).disabled(modele.biblio.realisees.isEmpty)
            Button { modele.nouvelleSession(formation: formation) } label: { Label(L("commun.ajouter", "Ajouter"), systemImage: "plus") }.disabled(modele.biblio.formations.isEmpty)
        }
    }
}

struct TagsView: View {
    @EnvironmentObject private var modele: AppModel
    @State private var choix: UUID?
    @State private var nouveau = ""
    @State private var couleur = Color.accent
    @State private var aSupprimer: Coeur.Tag?
    var body: some View {
        let b = modele.biblio, temps = Dictionary(uniqueKeysWithValues: b.tags.map { ($0.id, b.temps(tag: $0.id)) }), max = Swift.max(1, temps.values.max() ?? 1)
        HSplitView {
            VStack(spacing: 0) {
                HStack { ColorPicker(L("sessions.couleur", "Couleur"), selection: $couleur, supportsOpacity: false).labelsHidden(); TextField(L("sessions.nouveau_tag", "Nouveau tag"), text: $nouveau).textFieldStyle(.roundedBorder).onSubmit(creer); Button(L("commun.creer", "Créer"), action: creer).disabled(Coeur.Tag.nettoyer(nouveau).isEmpty) }.padding(14)
                List(selection: $choix) {
                    ForEach(b.tags) { t in
                        HStack(spacing: 10) {
                            ColorPicker(L("sessions.couleur_0", "Couleur de {0}", t.nom), selection: Binding(get: { Color(hex: t.couleur) }, set: { var n = t; n.couleur = $0.hex; if n != t { modele.faire { try $0.enregistrer(n) } } }), supportsOpacity: false).labelsHidden()
                            ChampValide(titre: L("sessions.nom", "Nom"), valeur: t.nom) { n in var x = t; x.nom = n; modele.faire { try $0.enregistrer(x) } }.textFieldStyle(.plain).frame(minWidth: 120)
                            Barre(valeur: (temps[t.id] ?? 0) / max, couleur: Color(hex: t.couleur)).frame(width: 90)
                            Text(Duree.texte(temps[t.id] ?? 0)).monospacedDigit().foregroundStyle(.secondary).frame(width: 74, alignment: .trailing)
                            Button { aSupprimer = t } label: { Image(systemName: "trash") }.buttonStyle(.borderless).accessibilityLabel(L("sessions.supprimer_0", "Supprimer {0}", t.nom))
                        }.tag(t.id)
                    }
                }
            }.frame(minWidth: 420)
            detail.frame(minWidth: 280, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(L("commun.tags", "Tags"))
        .confirmationDialog(L("sessions.supprimer_0_2", "Supprimer #{0} ?", aSupprimer?.nom ?? ""), isPresented: Binding(get: { aSupprimer != nil }, set: { if !$0 { aSupprimer = nil } }), presenting: aSupprimer) { t in
            Button(L("commun.supprimer_2", "Supprimer"), role: .destructive) { modele.faire { try $0.supprimer(tag: t.id) } }
        } message: { _ in Text(L("sessions.sera_retire_tous_elements_elements", "Il sera retiré de tous les éléments. Les éléments et leurs sessions sont conservés.")) }
    }
    @ViewBuilder private var detail: some View {
        if let t = modele.biblio.tags.first(where: { $0.id == choix }) {
            let c = modele.biblio.cibles(tag: t.id)
            List {
                Section(L("sessions.0_formations_1_elements", "{0} formations, {1} éléments", c.formations.count, c.elements.count)) {
                    if c.formations.isEmpty && c.elements.isEmpty { Text(L("sessions.tag_encore_utilise", "Ce tag n'est pas encore utilisé.")).foregroundStyle(.secondary) }
                    ForEach(c.formations) { f in Button { modele.lieu = .formation(f.id) } label: { Label(f.titre, systemImage: "books.vertical") }.buttonStyle(.plain) }
                    ForEach(c.elements) { e in
                        Button { modele.ouvrir(e) } label: { HStack { Label(e.titre, systemImage: e.type.symbole); Spacer(); Text(pourcent(modele.biblio.synthese(e.id).progression)).foregroundStyle(.secondary) } }.buttonStyle(.plain).help(modele.biblio.formation(e.formationId)?.titre ?? "")
                    }
                }
            }
        } else { ContentUnavailableView(L("sessions.choisissez_tag", "Choisissez un tag"), systemImage: "tag", description: Text(L("sessions.elements_portent_affichent_ici", "Les éléments qui le portent s'affichent ici."))) }
    }
    private func creer() { if modele.faire({ try $0.enregistrer(Coeur.Tag(nom: nouveau, couleur: couleur.hex)) }) != nil { nouveau = "" } }
}
