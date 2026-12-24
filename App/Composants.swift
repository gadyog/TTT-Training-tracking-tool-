import SwiftUI
import Coeur

extension Color {
    static let accent = Color(hex: "#0F8B8D")
    init(hex: String) {
        let n = UInt32(hex.replacingOccurrences(of: "#", with: ""), radix: 16) ?? 0x888888
        self.init(.sRGB, red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
    }
    var hex: String {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return "#888888" }
        return String(format: "#%02X%02X%02X", Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
    }
}
extension Statut {
    var couleur: Color { switch self { case .nonCommencee: return .secondary; case .enCours: return .accent; case .enPause: return .orange; case .terminee: return .green; case .abandonnee: return .gray } }
    var symbole: String { switch self { case .nonCommencee: return "circle"; case .enCours: return "circle.lefthalf.filled"; case .enPause: return "pause.circle"; case .terminee: return "checkmark.circle.fill"; case .abandonnee: return "xmark.circle" } }
}
extension TypeElement {
    var symbole: String {
        switch self {
        case .module: return "square.stack.3d.up"
        case .chapitre: return "book.closed"
        case .sousChapitre: return "text.alignleft"
        case .lecon: return "play.rectangle"
        case .exercice: return "pencil.and.list.clipboard"
        case .travauxPratiques: return "hammer"
        case .projet: return "shippingbox"
        case .evaluation: return "checkmark.seal"
        }
    }
}
extension View {
    /// Dates, calendrier et sens de lecture de la langue choisie, pour chaque fenêtre.
    func dansLaLangue() -> some View {
        environment(\.locale, Langue.courante.locale).environment(\.calendar, .francais)
            .environment(\.layoutDirection, Langue.courante.droiteAGauche ? .rightToLeft : .leftToRight)
    }
}

extension Date {
    var court: String { formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().locale(Langue.courante.locale)) }
    var jourMois: String { formatted(.dateTime.day().month(.abbreviated).locale(Langue.courante.locale)) }
    var quand: String { L("interface.0_a_1", "{0} à {1}", court, heure) }
    var heure: String { formatted(.dateTime.hour(.twoDigits(amPM: .abbreviated)).minute(.twoDigits).locale(Langue.courante.locale)) }
}
func periode(_ a: Date?, _ z: Date?) -> String {
    switch (a, z) {
    case let (a?, z?): return L("interface.0_1", "{0} au {1}", a.court, z.court)
    case let (a?, nil): return L("interface.depuis_0", "Depuis le {0}", a.court)
    case let (nil, z?): return L("interface.jusqu_0", "Jusqu'au {0}", z.court)
    default: return L("interface.aucune_date", "Aucune date")
    }
}
func pourcent(_ x: Double) -> String { "\(Int((x * 100).rounded())) %" }

extension Notification.Name { static let enregistrerTout = Notification.Name("enregistrerTout") }

/// Panneau arrondi commun à tous les écrans.
struct Panneau<C: View>: View {
    var titre: String?
    @ViewBuilder var contenu: () -> C
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let titre { Text(titre).font(.headline) }
            contenu()
        }
        .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.08)))
    }
}

struct Barre: View {
    var valeur: Double
    var couleur: Color = .accent
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1))
                Capsule().fill(couleur).frame(width: g.size.width * min(1, max(0, valeur)))
            }
        }
        .frame(height: 6).accessibilityLabel(L("commun.progression", "Progression")).accessibilityValue(pourcent(valeur))
    }
}

struct PastilleStatut: View {
    var statut: Statut
    var body: some View {
        Label(statut.libelle, systemImage: statut.symbole).font(.caption).foregroundStyle(statut.couleur).lineLimit(1).fixedSize()
    }
}

struct PastilleTag: View {
    var tag: Coeur.Tag
    var body: some View {
        HStack(spacing: 4) { Circle().fill(Color(hex: tag.couleur)).frame(width: 7, height: 7); Text("#" + tag.nom).lineLimit(1) }
            .font(.caption).padding(.horizontal, 7).padding(.vertical, 2)
            .background(Color(hex: tag.couleur).opacity(0.16), in: Capsule()).fixedSize()
    }
}

/// Dispose les vues en lignes successives.
struct Flux: Layout {
    var espace: CGFloat = 6
    var interligne: CGFloat?
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { placer(proposal.width ?? .infinity, subviews).taille }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, placer(b.width, subviews).points) { v.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .unspecified) }
    }
    private func placer(_ largeur: CGFloat, _ s: Subviews) -> (taille: CGSize, points: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, h: CGFloat = 0, max: CGFloat = 0, p: [CGPoint] = []
        for v in s {
            let t = v.sizeThatFits(.unspecified)
            if x > 0, x + t.width > largeur { x = 0; y += h + (interligne ?? espace); h = 0 }
            p.append(CGPoint(x: x, y: y)); x += t.width + espace; h = Swift.max(h, t.height); max = Swift.max(max, x - espace)
        }
        return (CGSize(width: max, height: y + h), p)
    }
}

struct ChoixTags: View {
    @EnvironmentObject private var modele: AppModel
    @Binding var choix: Set<UUID>
    @State private var ouvert = false
    @State private var nouveau = ""
    var body: some View {
        Flux {
            ForEach(modele.biblio.tags.filter { choix.contains($0.id) }) { t in PastilleTag(tag: t) }
            Button { ouvert = true } label: { Label(L("commun.tags", "Tags"), systemImage: "plus").font(.caption) }.buttonStyle(.borderless)
                .popover(isPresented: $ouvert) {
                    VStack(alignment: .leading, spacing: 8) {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(modele.biblio.tags) { t in
                                    Toggle(isOn: Binding(get: { choix.contains(t.id) }, set: { if $0 { choix.insert(t.id) } else { choix.remove(t.id) } })) { PastilleTag(tag: t) }
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.frame(height: 260)
                        TextField(L("interface.nouveau_tag_puis_entree", "Nouveau tag, puis Entrée"), text: $nouveau).textFieldStyle(.roundedBorder).onSubmit {
                            let t = Coeur.Tag(nom: nouveau, couleur: "#0F8B8D")
                            if modele.faire({ try $0.enregistrer(t) }) != nil { choix.insert(t.id); nouveau = "" }
                        }
                    }.padding(12).frame(width: 240)
                }
        }
    }
}

/// Champ qui n'enregistre qu'à la validation ou quand on le quitte.
struct ChampValide: View {
    var titre: String
    var valeur: String
    var lignes = 1
    var compact = false     // une seule ligne tant que le texte est court
    var enregistrer: (String) -> Void
    @State private var texte = ""
    @FocusState private var actif: Bool
    var body: some View {
        TextField(titre, text: $texte, axis: lignes > 1 ? .vertical : .horizontal).lineLimit(lignes > 1 ? (compact ? 1 : lignes)...12 : 1...1)
            .focused($actif)
            .onAppear { texte = valeur }.onChange(of: valeur) { _, n in if !actif { texte = n } }
            .onSubmit(valider).onChange(of: actif) { _, a in if !a { valider() } }.onDisappear(perform: valider)
            .onReceive(NotificationCenter.default.publisher(for: .enregistrerTout)) { _ in valider() }
    }
    private func valider() { if texte != valeur { enregistrer(texte) } }
}

struct ChampDuree: View {
    var titre: String
    var secondes: TimeInterval
    var invite = L("commun.ex_1_h_30", "ex. 1 h 30")
    var enregistrer: (TimeInterval) -> Void
    @State private var texte = ""
    @State private var invalide = false
    @FocusState private var actif: Bool
    var body: some View {
        TextField(titre, text: $texte, prompt: Text(invite)).focused($actif).foregroundStyle(invalide ? Color.red : Color.primary)
            .help(L("interface.exemples_1_h_30_45", "Exemples : 1 h 30, 45 min, 90 (minutes)"))
            .onAppear(perform: relire).onChange(of: secondes) { _, _ in if !actif { relire() } }
            .onSubmit(valider).onChange(of: actif) { _, a in if !a { valider() } }.onDisappear(perform: valider)
            .onReceive(NotificationCenter.default.publisher(for: .enregistrerTout)) { _ in valider() }
    }
    private func relire() { texte = secondes > 0 ? Duree.texte(secondes) : ""; invalide = false }
    private func valider() {
        let t = texte.trimmingCharacters(in: .whitespaces)
        guard t != (secondes > 0 ? Duree.texte(secondes) : "") else { return }
        if t.isEmpty { invalide = false; enregistrer(0) } else if let d = Duree.lire(t) { invalide = false; enregistrer(d) } else { invalide = true }
    }
}

struct DateFacultative: View {
    var titre: String
    @Binding var date: Date?
    var body: some View {
        LabeledContent(titre) {
            HStack(spacing: 6) {
                if let d = date {
                    DatePicker("", selection: Binding(get: { d }, set: { date = $0 }), displayedComponents: .date).labelsHidden().datePickerStyle(.field)
                    Button { date = nil } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.borderless).foregroundStyle(.secondary).help(L("interface.effacer_date", "Effacer la date")).accessibilityLabel(L("interface.effacer_date", "Effacer la date"))
                } else { Button(L("interface.definir", "Définir")) { date = Calendar.francais.startOfDay(for: Date()) }.buttonStyle(.borderless) }
            }
        }
    }
}

/// Liste indentée des éléments d'une formation, pour les menus.
struct ChoixElement: View {
    @EnvironmentObject private var modele: AppModel
    var formation: UUID
    @Binding var element: UUID?
    var body: some View {
        Picker(L("commun.element", "Élément"), selection: $element) {
            Text(L("interface.formation_entiere", "Formation entière")).tag(UUID?.none)
            ForEach(modele.biblio.descendants(formation)) { e in
                Text(String(repeating: "    ", count: modele.biblio.chemin(e.id).count - 1) + e.libelleComplet).tag(UUID?.some(e.id))
            }
        }
    }
}

struct LigneSession: View {
    @EnvironmentObject private var modele: AppModel
    var session: Session
    var avecNom = true
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: session.planifiee ? "calendar.badge.clock" : "checkmark.circle").foregroundStyle(session.planifiee ? Color.orange : Color.accent)
            VStack(alignment: .leading, spacing: 1) {
                if avecNom { Text(modele.biblio.nom(formation: session.formationId, element: session.elementId)).lineLimit(1) }
                Text(session.debut.quand + (session.planifiee ? L("interface.planifiee", ", planifiée") : "")).font(avecNom ? .caption : .body).foregroundStyle(avecNom ? .secondary : .primary)
                if !session.note.isEmpty { Text(session.note).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
            }
            Spacer(minLength: 8)
            Text(Duree.texte(session.duree)).monospacedDigit().fontWeight(.medium)
        }
        .contentShape(Rectangle())
        .contextMenu {
            Button(L("commun.modifier", "Modifier…")) { modele.feuille = .session(session, nouvelle: false) }
            if session.planifiee { Button(L("interface.marquer_comme_realisee", "Marquer comme réalisée")) { var s = session; s.planifiee = false; modele.faire { try $0.enregistrer(s) } } }
            Button(L("commun.supprimer", "Supprimer…"), role: .destructive) {
                let a = NSAlert(); a.messageText = L("commun.supprimer_session_0", "Supprimer cette session de {0} ?", Duree.texte(session.duree)); a.informativeText = L("interface.son_temps_sera_plus_compte", "Son temps ne sera plus compté.")
                a.addButton(withTitle: L("commun.annuler", "Annuler")); a.addButton(withTitle: L("commun.supprimer_2", "Supprimer")).hasDestructiveAction = true
                if a.runModal() == .alertSecondButtonReturn { modele.faire { try $0.supprimer(session: session.id) } }
            }
        }
        .onTapGesture(count: 2) { modele.feuille = .session(session, nouvelle: false) }
    }
}
