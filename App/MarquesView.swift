import SwiftUI
import Coeur

extension SymboleMarque {
    var image: String {
        switch self {
        case .drapeau: return "flag.fill"
        case .sensInterdit: return "minus.circle.fill"
        case .etoile: return "star.fill"
        case .question: return "questionmark.circle.fill"
        case .alerte: return "exclamationmark.triangle.fill"
        case .signet: return "bookmark.fill"
        case .idee: return "lightbulb.fill"
        case .revoir: return "arrow.clockwise"
        }
    }
    var libelle: String {
        switch self {
        case .drapeau: return L("marques.drapeau", "Drapeau")
        case .sensInterdit: return L("marques.sens_interdit", "Sens interdit")
        case .etoile: return L("marques.etoile", "Étoile")
        case .question: return L("marques.question", "Question")
        case .alerte: return L("marques.alerte", "Attention")
        case .signet: return L("marques.signet", "Marque-page")
        case .idee: return L("marques.idee", "Idée")
        case .revoir: return L("marques.revoir", "À revoir")
        }
    }
}

/// Le dessin d'une marque. Son nom est lu et s'affiche au survol : la couleur n'est jamais seule à la distinguer.
struct ImageMarque: View {
    var marque: Marque
    var body: some View { Image(systemName: marque.symbole.image).foregroundStyle(Color(hex: marque.couleur)).help(marque.nom).accessibilityLabel(marque.nom) }
}

/// Un clic pose la marque sur la partie, un autre la retire.
struct BarreMarques: View {
    @EnvironmentObject private var modele: AppModel
    var element: UUID
    @State private var configurer = false
    var body: some View {
        let b = modele.biblio, posees = Set(b.marques(de: element).map(\.id))
        // Dans une fenêtre étroite, ou avec beaucoup de marques, il ne reste que les dessins.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { boutons(b.marques, posees, noms: true); reglage }
            HStack(spacing: 6) { boutons(b.marques, posees, noms: false); reglage }
            HStack(spacing: 6) { ScrollView(.horizontal) { HStack(spacing: 6) { boutons(b.marques, posees, noms: false) } }.scrollIndicators(.hidden); reglage }
        }
        .sheet(isPresented: $configurer) { ConfigurerMarques().environmentObject(modele).dansLaLangue().tint(.accent) }
    }
    private func boutons(_ marques: [Marque], _ posees: Set<String>, noms: Bool) -> some View {
        ForEach(marques) { m in
            let oui = posees.contains(m.id)
            Button { modele.faire { try $0.basculer(marque: m.id, sur: element) } } label: {
                HStack(spacing: 5) { ImageMarque(marque: m); if noms { Text(m.nom).fontWeight(oui ? .semibold : .regular).lineLimit(1) } }
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(oui ? Color.accent.opacity(0.16) : .clear, in: Capsule())
                    .overlay(Capsule().strokeBorder(oui ? Color.accent : Color.secondary.opacity(0.35)))
                    .contentShape(Capsule())
            }.buttonStyle(.plain).fixedSize().help(m.nom).accessibilityLabel(m.nom).accessibilityAddTraits(oui ? .isSelected : [])
        }
    }
    private var reglage: some View {
        Button { configurer = true } label: { Image(systemName: "slider.horizontal.3") }.buttonStyle(.borderless).help(L("marques.configurer", "Configurer les marques…")).accessibilityLabel(L("marques.configurer", "Configurer les marques…"))
    }
}

/// Ajouter, modifier et supprimer ses marques. Les deux de base restent.
struct ConfigurerMarques: View {
    @EnvironmentObject private var modele: AppModel
    @Environment(\.dismiss) private var fermer
    @State private var nouvelle = Marque(nom: "", symbole: .etoile, couleur: "#2468C2")
    @State private var aSupprimer: Marque?
    @State private var erreur: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("marques.titre", "Vos marques")).font(.title2.weight(.semibold))
            Text(L("marques.aide", "Une marque se voit dans le sommaire. Elle ne change ni le statut ni l'avancement.")).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            List {
                ForEach(Marque.deBase) { m in
                    HStack { ImageMarque(marque: m).frame(width: 22); Text(m.nom); Spacer(); Text(L("marques.de_base", "Toujours disponible")).font(.caption).foregroundStyle(.secondary) }
                }
                ForEach(modele.biblio.marquesPersonnelles) { m in
                    HStack(spacing: 8) {
                        choix(Binding(get: { m }, set: { x in if x != m { faire { try $0.enregistrer(x) } } }))
                        ChampValide(titre: L("marques.nom", "Nom de la marque"), valeur: m.nom) { n in var x = m; x.nom = n; faire { try $0.enregistrer(x) } }.textFieldStyle(.plain)
                        Button { aSupprimer = m } label: { Image(systemName: "trash") }.buttonStyle(.borderless).help(L("commun.supprimer_2", "Supprimer")).accessibilityLabel(L("sessions.supprimer_0", "Supprimer {0}", m.nom))
                    }
                }
            }.frame(minHeight: 180)
            HStack(spacing: 8) {
                choix($nouvelle)
                TextField(L("marques.nouvelle", "Nouvelle marque"), text: $nouvelle.nom).textFieldStyle(.roundedBorder).onSubmit(creer)
                Button(L("commun.creer", "Créer"), action: creer).disabled(nouvelle.nom.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let erreur { Label(erreur, systemImage: "exclamationmark.triangle").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack { Spacer(); Button(L("commun.fermer", "Fermer")) { fermer() }.keyboardShortcut(.cancelAction) }
        }
        .padding(20).frame(width: 520, height: 460)
        .confirmationDialog(L("commun.supprimer_0", "Supprimer « {0} » ?", aSupprimer?.nom ?? ""), isPresented: Binding(get: { aSupprimer != nil }, set: { if !$0 { aSupprimer = nil } }), presenting: aSupprimer) { m in
            Button(L("commun.supprimer_2", "Supprimer"), role: .destructive) { faire { try $0.supprimer(marque: m.id) } }
        } message: { _ in Text(L("marques.supprimer_detail", "Elle sera retirée des parties qui la portent.")) }
    }
    @ViewBuilder private func choix(_ m: Binding<Marque>) -> some View {
        // Le dessin est à côté du menu : macOS ne garde pas la couleur dans un menu.
        ImageMarque(marque: m.wrappedValue).frame(width: 22)
        Picker(L("marques.symbole", "Symbole"), selection: m.symbole) { ForEach(SymboleMarque.allCases) { s in Label(s.libelle, systemImage: s.image).tag(s) } }.labelsHidden().frame(width: 140)
        ColorPicker(L("sessions.couleur", "Couleur"), selection: Binding(get: { Color(hex: m.wrappedValue.couleur) }, set: { m.wrappedValue.couleur = $0.hex }), supportsOpacity: false).labelsHidden()
    }
    private func creer() {
        if faire({ try $0.enregistrer(nouvelle) }) { nouvelle = Marque(nom: "", symbole: nouvelle.symbole, couleur: nouvelle.couleur) }
    }
    /// L'erreur s'écrit dans cette fenêtre : une alerte de la fenêtre principale passerait dessous.
    @discardableResult private func faire(_ action: (Magasin) throws -> Void) -> Bool {
        do { try modele.lancer(action); erreur = nil; return true } catch { erreur = error.localizedDescription; return false }
    }
}
