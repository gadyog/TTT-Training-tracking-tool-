import SwiftUI
import Charts
import Coeur

struct RechercheView: View {
    @EnvironmentObject private var modele: AppModel
    @State private var c = Criteres()
    @FocusState private var actif: Bool
    var body: some View {
        let b = modele.biblio, r = c.estVide ? [] : b.rechercher(c)
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(L("statistiques.titre_tag_statut_note_mot", "Titre, tag, statut, note, mot-clé…"), text: $c.texte).textFieldStyle(.plain).font(.title3).focused($actif)
                    if !c.estVide { Button(L("statistiques.tout_effacer", "Tout effacer")) { c = Criteres() }.buttonStyle(.borderless) }
                }.padding(10).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.12)))
                Flux(espace: 8) {
                    statut(L("commun.cours", "En cours"), .enCours); statut(L("statistiques.termines", "Terminés"), .terminee); statut(L("statistiques.non_commences", "Non commencés"), .nonCommencee)
                    Toggle(L("commun.retard", "En retard"), isOn: $c.enRetard); Toggle(L("commun.reviser", "À réviser"), isOn: $c.aReviser); Toggle(L("statistiques.prioritaires", "Prioritaires"), isOn: $c.prioritaires)
                }.toggleStyle(.button)
                HStack(spacing: 14) {
                    Picker(L("commun.formation", "Formation"), selection: $c.formation) { Text(L("commun.toutes", "Toutes")).tag(UUID?.none); ForEach(b.formations) { Text($0.titre).tag(UUID?.some($0.id)) } }.frame(maxWidth: 260)
                    Picker(L("commun.type", "Type"), selection: Binding(get: { c.types.first }, set: { c.types = $0.map { [$0] } ?? [] })) { Text(L("statistiques.tous", "Tous")).tag(TypeElement?.none); ForEach(TypeElement.allCases) { Text($0.libelle).tag(TypeElement?.some($0)) } }.frame(maxWidth: 200)
                    DateFacultative(titre: L("statistiques.du", "Du"), date: $c.du); DateFacultative(titre: L("statistiques.au", "Au"), date: $c.au)
                }
                HStack(alignment: .top) { Text(L("commun.tags", "Tags")).foregroundStyle(.secondary); ChoixTags(choix: $c.tags) }
            }.padding(18)
            Divider()
            if c.estVide { ContentUnavailableView(L("statistiques.cherchez_vous", "Que cherchez-vous ?"), systemImage: "magnifyingglass", description: Text(L("statistiques.ecrivez_mot_choisissez_filtre_filtres", "Écrivez un mot ou choisissez un filtre. Les filtres se combinent."))).frame(maxWidth: .infinity, maxHeight: .infinity) }
            else if r.isEmpty { ContentUnavailableView(L("statistiques.aucun_resultat", "Aucun résultat"), systemImage: "magnifyingglass", description: Text(L("statistiques.retirez_filtre_changez_mot", "Retirez un filtre ou changez de mot."))).frame(maxWidth: .infinity, maxHeight: .infinity) }
            else {
                List {
                    Section(L("statistiques.0_resultat", "{0} résultat(s)", r.count)) {
                        ForEach(r.prefix(500)) { x in
                            Button { if let e = x.element { modele.ouvrir(e) } else { modele.lieu = .formation(x.formationId) } } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Image(systemName: x.element?.type.symbole ?? "books.vertical").frame(width: 18).foregroundStyle(.secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(x.titre)
                                        if let e = x.element { Text(([b.formation(x.formationId)?.titre ?? ""] + b.chemin(e.id).dropLast().map(\.titre)).joined(separator: " › ")).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                                        if let t = x.extrait { Text("« \(t) »").font(.caption).italic().foregroundStyle(.secondary).lineLimit(2) }
                                    }
                                    Spacer()
                                    ForEach(b.tags(de: x.id).prefix(3)) { PastilleTag(tag: $0) }
                                    PastilleStatut(statut: x.statut); Text(pourcent(b.synthese(x.id).progression)).monospacedDigit().frame(width: 46, alignment: .trailing)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                        if r.count > 500 { Text(L("statistiques.500_premiers_affiches", "Les 500 premiers sont affichés.")).foregroundStyle(.secondary) }
                    }
                }
            }
        }.navigationTitle(L("commun.recherche", "Recherche")).onAppear { actif = true }
    }
    private func statut(_ t: String, _ s: Statut) -> some View { Toggle(t, isOn: Binding(get: { c.statuts.contains(s) }, set: { if $0 { c.statuts.insert(s) } else { c.statuts.remove(s) } })) }
}

struct StatistiquesView: View {
    @EnvironmentObject private var modele: AppModel
    @State private var jours = 30
    @State private var formation: UUID?
    private let nomsJours = [L("statistiques.lun", "Lun"), L("statistiques.mar", "Mar"), L("statistiques.mer", "Mer"), L("statistiques.jeu", "Jeu"), L("statistiques.ven", "Ven"), L("statistiques.sam", "Sam"), L("statistiques.dim", "Dim")]
    var body: some View {
        let b = modele.biblio, c = Calendar.francais, ajd = Date()
        let depuis = jours == 0 ? nil : c.date(byAdding: .day, value: 1 - jours, to: c.startOfDay(for: ajd))
        let x = b.bilan(depuis: depuis, formation: formation), tout = b.bilan(depuis: nil, formation: formation)
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Picker(L("statistiques.periode", "Période"), selection: $jours) { Text(L("statistiques.7_jours", "7 jours")).tag(7); Text(L("statistiques.30_jours", "30 jours")).tag(30); Text(L("statistiques.90_jours", "90 jours")).tag(90); Text(L("statistiques.1_an", "1 an")).tag(365); Text(L("statistiques.tout", "Tout")).tag(0) }.pickerStyle(.segmented).frame(width: 380)
                    Spacer()
                    Picker(L("commun.formation", "Formation"), selection: $formation) { Text(L("commun.toutes_formations", "Toutes les formations")).tag(UUID?.none); ForEach(b.formations) { Text($0.titre).tag(UUID?.some($0.id)) } }.labelsHidden().frame(width: 260)
                }
                Panneau {
                    HStack(alignment: .top) {
                        chiffre(Duree.texte(x.temps), L("statistiques.travail", "de travail")); chiffre("\(x.sessions)", L("statistiques.sessions", "sessions")); chiffre(Duree.texte(x.moyenneParSession), L("statistiques.par_session", "par session"))
                        chiffre("\(x.joursActifs)", L("statistiques.jours_actifs", "jours actifs")); chiffre(Duree.texte(x.moyenneParJourActif), L("statistiques.par_jour_actif", "par jour actif")); chiffre(L("statistiques.0_j", "{0} j", tout.serie), L("statistiques.serie_cours", "série en cours")); chiffre(L("statistiques.0_j", "{0} j", tout.record), L("statistiques.meilleure_serie", "meilleure série"))
                    }
                }.fixedSize(horizontal: false, vertical: true)
                if x.sessions == 0 { ContentUnavailableView(L("statistiques.aucune_session_periode", "Aucune session sur cette période"), systemImage: "chart.bar") } else {
                    HStack(alignment: .top, spacing: 16) {
                        Panneau(titre: L("statistiques.par_jour_semaine_heures", "Par jour de la semaine (heures)")) {
                            Chart(Array(zip(nomsJours, x.parJourSemaine)), id: \.0) { n, t in BarMark(x: .value(L("commun.jour", "Jour"), n), y: .value(L("commun.heures", "Heures"), t / 3600)).foregroundStyle(Color.accent).cornerRadius(3) }.frame(height: 200)
                        }
                        barres(L("statistiques.par_formation", "Par formation"), x.parFormation.compactMap { k, t in b.formation(k).map { ($0.titre, t, Color.accent) } })
                    }.fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .top, spacing: 16) {
                        barres(L("statistiques.par_tag", "Par tag"), x.parTag.compactMap { k, t in b.tags.first { $0.id == k }.map { ("#" + $0.nom, t, Color(hex: $0.couleur)) } }, note: L("statistiques.session_peut_porter_plusieurs_tags", "Une session peut porter plusieurs tags : ces temps ne s'additionnent pas."))
                        barres(L("statistiques.par_type_element", "Par type d'élément"), x.parType.map { ($0.key.libelle, $0.value, Color.accent) })
                    }.fixedSize(horizontal: false, vertical: true)
                }
            }.padding(20)
        }
        .navigationTitle(L("commun.statistiques", "Statistiques"))
        .toolbar { Menu { Button(L("commun.excel_xlsx", "Excel (.xlsx)…")) { modele.exporterExcel(formation) }; Button(L("commun.pdf", "PDF…")) { modele.exporterPDF(formation) }; Button(L("commun.historique_sessions_csv", "Historique des sessions (CSV)…")) { modele.exporterJournal() } } label: { Label(L("commun.exporter", "Exporter"), systemImage: "square.and.arrow.up") } }
    }
    private func chiffre(_ v: String, _ t: String) -> some View { VStack(alignment: .leading, spacing: 3) { Text(v).font(.title2.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6); Text(t).font(.callout).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8) }.frame(maxWidth: .infinity, alignment: .leading) }
    private func barres(_ titre: String, _ l: [(String, TimeInterval, Color)], note: String? = nil) -> some View {
        let t = l.sorted { $0.1 > $1.1 }.prefix(8), m = t.first?.1 ?? 1
        return Panneau(titre: titre) {
            if t.isEmpty { Text(L("statistiques.rien_periode", "Rien sur cette période.")).foregroundStyle(.secondary) }
            ForEach(Array(t.enumerated()), id: \.offset) { _, x in VStack(spacing: 4) { HStack { Text(x.0).lineLimit(1); Spacer(); Text(Duree.texte(x.1)).monospacedDigit() }; Barre(valeur: x.1 / m, couleur: x.2) } }
            if let note, !t.isEmpty { Text(note).font(.caption).foregroundStyle(.secondary) }
        }
    }
}

/// Propositions pour une formation existante : rien ne change sans un clic.
struct PropositionsView: View {
    @EnvironmentObject private var modele: AppModel
    @Environment(\.dismiss) private var fermer
    var id: UUID
    @State private var ignorees: Set<Proposition.Action> = []
    var body: some View {
        let l = modele.biblio.propositions(id).filter { !ignorees.contains($0.id) }
        VStack(alignment: .leading, spacing: 12) {
            Text(L("statistiques.ameliorations_proposees", "Améliorations proposées")).font(.title2.weight(.semibold))
            Text(L("statistiques.analyse_faite_mac_chaque_changement", "Analyse faite sur ce Mac. Chaque changement attend votre accord.")).foregroundStyle(.secondary)
            if l.isEmpty { ContentUnavailableView(L("statistiques.rien_proposer", "Rien à proposer"), systemImage: "checkmark.seal", description: Text(L("statistiques.aucun_doublon_aucun_rangement_incoherent", "Aucun doublon, aucun rangement incohérent, aucun tag évident."))) } else {
                List(l.prefix(200)) { p in
                    HStack { VStack(alignment: .leading, spacing: 2) { Text(p.titre); Text(p.raison).font(.caption).foregroundStyle(.secondary) }; Spacer(); Button(L("statistiques.ignorer", "Ignorer")) { ignorees.insert(p.id) }; Button(L("commun.appliquer", "Appliquer")) { modele.faire { try $0.appliquer(p) } }.buttonStyle(.borderedProminent) }.padding(.vertical, 3)
                }
            }
            HStack { Spacer(); Button(L("commun.fermer", "Fermer")) { fermer() }.keyboardShortcut(.defaultAction) }
        }.padding(22).frame(width: 660, height: 520)
    }
}
