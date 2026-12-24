import SwiftUI
import Coeur

// MARK: Calendrier
struct CalendrierView: View {
    @EnvironmentObject private var modele: AppModel
    @State private var date = Date()
    @State private var semaine = false
    private let c = Calendar.francais
    private var jours: [Date] {
        let debut = c.semaine(semaine ? date : c.mois(date))
        let n: Int
        if semaine { n = 7 } else {
            let fin = c.dateInterval(of: .month, for: date)!.end.addingTimeInterval(-1)
            n = c.dateComponents([.day], from: debut, to: c.dateInterval(of: .weekOfYear, for: fin)!.end).day!
        }
        return (0..<n).map { c.date(byAdding: .day, value: $0, to: debut)! }
    }
    private var titre: String {
        let l = Langue.courante.locale
        return semaine ? L("planning.semaine", "Semaine du ") + c.semaine(date).formatted(.dateTime.day().month(.wide).year().locale(l)) : date.formatted(.dateTime.month(.wide).year().locale(l)).capitalized
    }
    var body: some View {
        let b = modele.biblio
        let sessions = Dictionary(grouping: b.sessions) { c.startOfDay(for: $0.debut) }
        let fins = Dictionary(grouping: b.elements.values.filter { e in e.finPrevue != nil && b.formation(e.formationId)?.enSuivi == true }) { c.startOfDay(for: $0.finPrevue!) }
        VStack(spacing: 10) {
            HStack {
                Text(titre).font(.title2.weight(.semibold)); Spacer()
                Label(L("planning.session_faite", "Session faite"), systemImage: "checkmark.circle").foregroundStyle(Color.accent); Label(L("planning.session_planifiee", "Session planifiée"), systemImage: "calendar.badge.clock").foregroundStyle(.orange); Label(L("commun.fin_prevue", "Fin prévue"), systemImage: "flag.fill").foregroundStyle(.secondary)
            }.font(.callout)
            HStack(spacing: 6) { ForEach([L("planning.lundi", "Lundi"), L("planning.mardi", "Mardi"), L("planning.mercredi", "Mercredi"), L("planning.jeudi", "Jeudi"), L("planning.vendredi", "Vendredi"), L("planning.samedi", "Samedi"), L("planning.dimanche", "Dimanche")], id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity) } }
            GeometryReader { g in
                let rangs = CGFloat(jours.count / 7), h = (g.size.height - 6 * (rangs - 1)) / rangs
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(jours, id: \.self) { j in
                        CaseJour(jour: j, attenue: !semaine && !c.isDate(j, equalTo: date, toGranularity: .month), sessions: sessions[j] ?? [], fins: (fins[j] ?? []).sorted { $0.titre < $1.titre }, maximum: max(1, Int((h - 30) / 21))).frame(height: max(60, h))
                    }
                }
            }
        }
        .padding(18).navigationTitle(L("commun.calendrier", "Calendrier"))
        .toolbar {
            Picker(L("planning.vue", "Vue"), selection: $semaine) { Text(L("planning.mois", "Mois")).tag(false); Text(L("commun.semaine", "Semaine")).tag(true) }.pickerStyle(.segmented)
            Button { avancer(-1) } label: { Label(L("planning.precedent", "Précédent"), systemImage: "chevron.backward") }
            Button(L("commun.aujourd_hui", "Aujourd'hui")) { date = Date() }
            Button { avancer(1) } label: { Label(L("planning.suivant", "Suivant"), systemImage: "chevron.forward") }
        }
    }
    private func avancer(_ n: Int) { date = c.date(byAdding: semaine ? .weekOfYear : .month, value: n, to: date)! }
}

struct CaseJour: View {
    @EnvironmentObject private var modele: AppModel
    var jour: Date, attenue: Bool, sessions: [Session], fins: [Element], maximum: Int
    @State private var survol = false
    @State private var tout = false
    var body: some View {
        let ajd = Calendar.francais.isDateInToday(jour), total = sessions.count + fins.count, visibles = total > maximum ? max(0, maximum - 1) : total
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("\(Calendar.francais.component(.day, from: jour))").font(.callout.weight(ajd ? .bold : .regular)).foregroundStyle(ajd ? Color.white : attenue ? .secondary : .primary).padding(.horizontal, 6).background(ajd ? Color.accent : .clear, in: Capsule())
                Spacer()
                Button { modele.nouvelleSession(le: jour, planifiee: jour >= Calendar.francais.startOfDay(for: Date())) } label: { Image(systemName: "plus") }.buttonStyle(.borderless).opacity(survol ? 1 : 0).accessibilityLabel(L("planning.ajouter_session_0", "Ajouter une session le {0}", jour.court))
            }
            entrees(limite: visibles)
            if total > visibles { Button(L("planning.0_autres", "+ {0} autres", total - visibles)) { tout = true }.buttonStyle(.borderless).font(.caption).popover(isPresented: $tout) { VStack(alignment: .leading, spacing: 4) { Text(jour.court).font(.headline); entrees(limite: total) }.padding(14).frame(width: 300) } }
            Spacer(minLength: 0)
        }
        .padding(6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor).opacity(attenue ? 0.4 : 1), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.08)))
        .onHover { survol = $0 }
        .dropDestination(for: String.self) { l, _ in l.first.map(deposer) ?? false }
    }
    @ViewBuilder private func entrees(limite: Int) -> some View {
        ForEach(fins.prefix(limite)) { e in
            let retard = modele.biblio.enRetard(e)
            puce(e.titre, "flag.fill", e.statut == .terminee ? .green : retard ? .red : .secondary).draggable("e:" + e.id.uuidString).onTapGesture(count: 2) { modele.ouvrir(e) }.help(L("planning.fin_prevue_0", "Fin prévue : {0}", e.titre) + (retard ? L("planning.retard", " (en retard)") : ""))
        }
        ForEach(sessions.prefix(max(0, limite - fins.count))) { s in
            let nom = modele.biblio.nom(formation: s.formationId, element: s.elementId)
            if s.planifiee { puce("\(s.debut.heure) \(nom)", "calendar.badge.clock", .orange).draggable("s:" + s.id.uuidString).onTapGesture(count: 2) { modele.feuille = .session(s, nouvelle: false) }.help(L("planning.0_1_planifiee_glissez_changer", "{0}, {1}, planifiée. Glissez pour changer de jour.", nom, Duree.texte(s.duree))) }
            else { puce("\(Duree.texte(s.duree)) \(nom)", "checkmark.circle", .accent).onTapGesture(count: 2) { modele.feuille = .session(s, nouvelle: false) }.help("\(nom), \(Duree.texte(s.duree))") }
        }
    }
    private func puce(_ t: String, _ i: String, _ k: Color) -> some View {
        HStack(spacing: 4) { Image(systemName: i).foregroundStyle(k); Text(t).lineLimit(1) }.font(.caption).padding(.horizontal, 5).padding(.vertical, 2).frame(maxWidth: .infinity, alignment: .leading).background(k.opacity(0.13), in: RoundedRectangle(cornerRadius: 4)).contentShape(Rectangle())
    }
    /// Une session planifiée change de jour et garde son heure ; une échéance déplace la fin prévue.
    private func deposer(_ s: String) -> Bool {
        let c = Calendar.francais
        guard let id = UUID(uuidString: String(s.dropFirst(2))) else { return false }
        if s.hasPrefix("s:"), var x = modele.biblio.sessions.first(where: { $0.id == id }) {
            let h = c.dateComponents([.hour, .minute], from: x.debut)
            x.debut = c.date(bySettingHour: h.hour!, minute: h.minute!, second: 0, of: jour) ?? jour
            modele.faire { try $0.enregistrer(x) }; return true
        }
        guard s.hasPrefix("e:") else { return false }
        modele.modifier(id) { e in e.finPrevue = jour; if let d = e.debutPrevu, d > jour { e.debutPrevu = jour } }
        return true
    }
}

// MARK: Gantt
struct GanttView: View {
    @EnvironmentObject private var modele: AppModel
    @State private var largeur = 10.0          // points par jour
    @State private var formation: UUID?
    @State private var detail = false
    private let c = Calendar.francais, hauteur: CGFloat = 40, colonne: CGFloat = 270, miroir = Langue.courante.droiteAGauche

    struct Ligne: Identifiable { var id: UUID, formation: UUID, titre: String, niveau: Int, statut: Statut, prevu: (Date?, Date?), reel: (Date?, Date?), progression: Double, retard: Bool }
    private var lignes: [Ligne] {
        let b = modele.biblio
        func reel(_ debut: Date?, _ fin: Date?, _ id: UUID) -> (Date?, Date?) { let s = b.synthese(id); return (debut ?? s.premiere, fin ?? s.derniere) }
        func voir(_ p: UUID, _ k: Int) -> [Ligne] {
            b.enfants(p).filter { detail || $0.type.rang <= 2 || k == 1 }.flatMap { e in
                [Ligne(id: e.id, formation: e.formationId, titre: e.titre, niveau: k, statut: e.statut, prevu: (e.debutPrevu, e.finPrevue), reel: reel(e.debutReel, e.finReelle, e.id), progression: b.synthese(e.id).progression, retard: b.enRetard(e))] + voir(e.id, k + 1)
            }
        }
        return b.formations.filter { $0.enSuivi && (formation == nil || $0.id == formation) }.flatMap { f in
            [Ligne(id: f.id, formation: f.id, titre: f.titre, niveau: 0, statut: f.statut, prevu: (f.debutPrevu, f.finPrevue), reel: reel(f.debutReel, f.finReelle, f.id), progression: b.synthese(f.id).progression, retard: b.enRetard(f))] + voir(f.id, 1)
        }
    }

    var body: some View {
        let l = lignes, dates = l.flatMap { [$0.prevu.0, $0.prevu.1, $0.reel.0, $0.reel.1].compactMap { $0 } } + [Date()]
        let debut = c.semaine(c.date(byAdding: .day, value: -7, to: dates.min()!)!), fin = c.date(byAdding: .day, value: 45, to: dates.max()!)!
        let n = max(60, c.dateComponents([.day], from: debut, to: fin).day!)
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                HStack(spacing: 6) { RoundedRectangle(cornerRadius: 3).fill(Color.secondary.opacity(0.25)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.secondary)).frame(width: 26, height: 12); Text(L("planning.prevu_glisser", "Prévu (à glisser)")) }
                HStack(spacing: 6) { RoundedRectangle(cornerRadius: 3).fill(Color.accent).frame(width: 26, height: 7); Text(L("commun.reel", "Réel")) }
                HStack(spacing: 6) { RoundedRectangle(cornerRadius: 3).strokeBorder(Color.red).frame(width: 26, height: 12); Text(L("commun.retard", "En retard")) }
                Spacer(); Image(systemName: "minus.magnifyingglass"); Slider(value: $largeur, in: 2...40).frame(width: 150).accessibilityLabel(L("planning.echelle", "Échelle")); Image(systemName: "plus.magnifyingglass")
            }.font(.callout).foregroundStyle(.secondary).padding(.horizontal, 18).padding(.vertical, 10)
            Divider()
            if modele.biblio.formations.isEmpty { Accueil().frame(maxHeight: .infinity) } else {
                ScrollView(.vertical) {
                    HStack(alignment: .top, spacing: 0) {
                        VStack(spacing: 0) { Color.clear.frame(height: 34); ForEach(l) { nom($0) } }.frame(width: colonne)
                        Divider()
                        ScrollViewReader { defil in
                            ScrollView(.horizontal) {
                                ZStack(alignment: .topLeading) {
                                    Fond(debut: debut, jours: n, largeur: largeur, lignes: l.count, hauteur: hauteur)
                                    // Repère placé par un vrai espace : le défilement ne suit pas un décalage visuel.
                                    HStack(spacing: 0) { Color.clear.frame(width: max(0, miroir ? CGFloat(Double(n) * largeur) - x(Date(), debut) + 80 : x(Date(), debut) - 80), height: 1); Color.clear.frame(width: 1, height: 1).id("ajd") }
                                    VStack(spacing: 0) { Color.clear.frame(height: 34); ForEach(l) { BarreGantt(ligne: $0, debut: debut, largeur: largeur, hauteur: hauteur, total: CGFloat(Double(n) * largeur)) } }
                                }.frame(width: CGFloat(Double(n) * largeur), alignment: .topLeading)
                            }
                            .toolbar { Button(L("commun.aujourd_hui", "Aujourd'hui")) { withAnimation { defil.scrollTo("ajd", anchor: miroir ? .trailing : .leading) } } }
                            // Le temps est dessiné de droite à gauche en arabe : les positions sont calculées ici, pas retournées par le système.
                            .environment(\.layoutDirection, .leftToRight)
                            .defaultScrollAnchor(miroir ? .trailing : .leading)
                        }
                    }
                }
                if l.allSatisfy({ $0.prevu.0 == nil && $0.prevu.1 == nil }) { Text(L("planning.aucune_date_prevue_clic_droit", "Aucune date prévue. Clic droit sur une formation, puis « Planifier ».")).foregroundStyle(.secondary).padding(10) }
            }
        }
        .navigationTitle(L("commun.gantt", "Gantt"))
        .toolbar {
            Picker(L("commun.formation", "Formation"), selection: $formation) { Text(L("commun.toutes_formations", "Toutes les formations")).tag(UUID?.none); ForEach(modele.biblio.enSuivi) { Text($0.titre).tag(UUID?.some($0.id)) } }
            Toggle(L("planning.sous_chapitres", "Sous-chapitres"), isOn: $detail)
        }
    }
    private func x(_ d: Date, _ debut: Date) -> CGFloat { CGFloat(d.timeIntervalSince(debut) / 86400 * largeur) }
    private func nom(_ l: Ligne) -> some View {
        Button { if let e = modele.biblio.elements[l.id] { modele.ouvrir(e) } else { modele.lieu = .formation(l.formation) } } label: {
            HStack(spacing: 6) { Image(systemName: l.statut.symbole).foregroundStyle(l.statut.couleur); Text(l.titre).fontWeight(l.niveau == 0 ? .semibold : .regular).lineLimit(1); Spacer(minLength: 4); Text(pourcent(l.progression)).font(.caption).foregroundStyle(.secondary) }
                .padding(.leading, 12 + CGFloat(l.niveau) * 14).padding(.trailing, 8).frame(height: hauteur).contentShape(Rectangle())
        }.buttonStyle(.plain).help(l.titre).contextMenu { if l.niveau == 0, let f = modele.biblio.formation(l.id) { MenuFormation(formation: f) } }
    }

    struct Fond: View {
        var debut: Date, jours: Int, largeur: Double, lignes: Int, hauteur: CGFloat
        var body: some View {
            Canvas { g, t in
                let c = Calendar.francais, l = Langue.courante.locale, miroir = Langue.courante.droiteAGauche
                func place(_ x: CGFloat, _ l: CGFloat) -> CGFloat { miroir ? t.width - x - l : x }
                for i in 0..<lignes { g.fill(Path(CGRect(x: 0, y: 34 + CGFloat(i) * hauteur, width: t.width, height: hauteur)), with: .color(.primary.opacity(i % 2 == 0 ? 0.03 : 0))) }
                for i in 0..<jours {
                    let d = c.date(byAdding: .day, value: i, to: debut)!, x = CGFloat(Double(i) * largeur), premier = c.component(.day, from: d) == 1, lundi = c.component(.weekday, from: d) == 2
                    if premier || (lundi && largeur >= 5) { g.fill(Path(CGRect(x: place(x, 1), y: premier ? 0 : 18, width: 1, height: t.height)), with: .color(.primary.opacity(premier ? 0.22 : 0.08))) }
                    if premier || i == 0 {
                        // Le nom du mois se raccourcit, puis disparaît, s'il déborde sur le mois suivant.
                        let suivant = c.dateInterval(of: .month, for: d)?.end ?? d
                        let libre = CGFloat(Double(c.dateComponents([.day], from: d, to: suivant).day ?? 31) * largeur) - 8
                        let noms: [String] = [d.formatted(.dateTime.month(.wide).year().locale(l)), d.formatted(.dateTime.month(.abbreviated).year().locale(l)), d.formatted(.dateTime.month(.abbreviated).locale(l))]
                        for nom in noms {
                            let r = g.resolve(Text(nom).font(.caption.weight(.semibold)))
                            if r.measure(in: t).width <= libre { g.draw(r, at: CGPoint(x: place(x + 5, 0), y: 9), anchor: miroir ? .trailing : .leading); break }
                        }
                    }
                    if lundi, largeur >= 5 { g.draw(Text("\(c.component(.day, from: d))").font(.caption2).foregroundStyle(.secondary), at: CGPoint(x: place(x + 4, 0), y: 26), anchor: miroir ? .trailing : .leading) }
                }
                g.fill(Path(CGRect(x: place(CGFloat(Date().timeIntervalSince(debut) / 86400 * largeur), 2), y: 18, width: 2, height: t.height)), with: .color(.red.opacity(0.7)))
            }.frame(width: CGFloat(Double(jours) * largeur), height: 34 + CGFloat(lignes) * hauteur)
        }
    }
}

struct BarreGantt: View {
    @EnvironmentObject private var modele: AppModel
    var ligne: GanttView.Ligne, debut: Date, largeur: Double, hauteur: CGFloat, total: CGFloat
    @GestureState private var glisse: CGFloat = 0
    @GestureState private var etire: CGFloat = 0
    private let c = Calendar.francais
    /// -1 quand le temps va de droite à gauche.
    private let sens: CGFloat = Langue.courante.droiteAGauche ? -1 : 1
    private func gauche(_ x: CGFloat, _ l: CGFloat) -> CGFloat { sens < 0 ? total - x - l : x }
    private func rang(_ d: Date) -> Int { c.dateComponents([.day], from: debut, to: c.startOfDay(for: d)).day! }
    /// La barre couvre les journées entières, fin comprise.
    private func place(_ p: (Date?, Date?)) -> (x: CGFloat, l: CGFloat)? {
        guard let a = p.0 ?? p.1, let z = p.1 ?? p.0 else { return nil }
        return (CGFloat(Double(rang(a)) * largeur), CGFloat(Double(max(1, rang(z) - rang(a) + 1)) * largeur))
    }
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(maxWidth: .infinity)
            if let p = place(ligne.prevu) {
                let l = max(CGFloat(largeur), p.l + etire * sens)
                RoundedRectangle(cornerRadius: 5).fill(Color.secondary.opacity(0.22)).overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(ligne.retard ? Color.red : Color.secondary, lineWidth: ligne.retard ? 1.5 : 1))
                    .frame(width: l, height: 18).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 3).updating($glisse) { v, s, _ in s = v.translation.width }.onEnded { v in
                        let j = Int((Double(v.translation.width * sens) / largeur).rounded()); if j != 0 { modele.faire { try $0.decaler(ligne.id, jours: j) } }
                    })
                    .overlay(alignment: sens < 0 ? .leading : .trailing) {
                        Rectangle().fill(Color.primary.opacity(0.001)).frame(width: min(10, l / 2)).onHover { $0 ? NSCursor.resizeLeftRight.push() : NSCursor.pop() }
                            .highPriorityGesture(DragGesture(minimumDistance: 2, coordinateSpace: .global).updating($etire) { v, s, _ in s = v.translation.width }.onEnded { v in etirer(Int((Double(v.translation.width * sens) / largeur).rounded())) })
                    }
                    .offset(x: gauche(p.x, l) + glisse, y: 5).help(L("planning.prevu_0_1_glissez_deplacer", "Prévu : {0} au {1}. Glissez pour déplacer, tirez le bord droit pour changer la fin.", ligne.prevu.0?.court ?? "…", ligne.prevu.1?.court ?? "…"))
            }
            if let r = place(ligne.reel) {
                RoundedRectangle(cornerRadius: 3).fill(ligne.statut == .terminee ? Color.green : Color.accent).frame(width: r.l, height: 7).offset(x: gauche(r.x, r.l), y: 27).help(L("planning.reel_0_1", "Réel : {0} au {1}", ligne.reel.0?.court ?? "…", ligne.reel.1?.court ?? "…"))
            }
        }.frame(height: hauteur, alignment: .topLeading)
    }
    private func etirer(_ j: Int) {
        guard j != 0, let z = ligne.prevu.1 ?? ligne.prevu.0, let fin = c.date(byAdding: .day, value: j, to: z) else { return }
        let f = max(fin, ligne.prevu.0 ?? fin)
        if var x = modele.biblio.formation(ligne.id) { x.finPrevue = f; modele.faire { try $0.enregistrer(x) } } else { modele.modifier(ligne.id) { $0.finPrevue = f } }
    }
}
