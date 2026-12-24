import SwiftUI
import Charts
import Coeur

struct TableauView: View {
    @EnvironmentObject private var modele: AppModel
    @State private var formationRepartition: UUID?
    private var b: Bibliotheque { modele.biblio }
    private var actives: [Formation] { b.enSuivi }

    var body: some View {
        Group {
            if b.formations.isEmpty { Accueil() } else {
                // Recalculé chaque minute : « aujourd'hui » reste juste après minuit.
                TimelineView(.everyMinute) { t in ScrollView { corps(t.date).padding(20) } }
            }
        }
        .navigationTitle(L("commun.tableau_bord", "Tableau de bord"))
        .toolbar { Button { modele.nouvelleSession() } label: { Label(L("commun.ajouter_session", "Ajouter une session"), systemImage: "plus") }.disabled(b.formations.isEmpty) }
    }

    @ViewBuilder private func corps(_ maintenant: Date) -> some View {
        let c = Calendar.francais, jour = c.startOfDay(for: maintenant)
        let restant = actives.reduce(0) { $0 + b.synthese($1.id).restante }
        VStack(spacing: 16) {
            HStack(spacing: 16) {
                Panneau(titre: L("tableau.progression_globale", "Progression globale")) {
                    HStack(spacing: 18) {
                        ZStack {
                            Circle().stroke(Color.primary.opacity(0.1), lineWidth: 12)
                            Circle().trim(from: 0, to: b.progressionGlobale).stroke(Color.accent, style: StrokeStyle(lineWidth: 12, lineCap: .round)).rotationEffect(.degrees(-90))
                                // Départ en haut ; en arabe, l'anneau se remplit dans l'autre sens.
                                .environment(\.layoutDirection, .leftToRight).scaleEffect(x: Langue.courante.droiteAGauche ? -1 : 1)
                            Text(pourcent(b.progressionGlobale)).font(.title2.weight(.semibold))
                        }.frame(width: 104, height: 104)
                        VStack(alignment: .leading, spacing: 6) {
                            compte(b.formations.count, L("tableau.total", "au total")); compte(b.formations.filter { $0.statut == .enCours }.count, L("tableau.cours", "en cours")); compte(b.formations.filter { $0.statut == .terminee }.count, L("tableau.terminees", "terminées"))
                        }
                    }
                }.frame(maxWidth: 330)
                Panneau(titre: L("tableau.temps_apprentissage", "Temps d'apprentissage")) {
                    HStack(alignment: .top, spacing: 12) {
                        temps(L("commun.aujourd_hui", "Aujourd'hui"), b.temps(depuis: jour, avant: c.date(byAdding: .day, value: 1, to: jour)))
                        temps(L("tableau.semaine", "Cette semaine"), b.temps(depuis: c.semaine(maintenant), avant: c.dateInterval(of: .weekOfYear, for: maintenant)?.end))
                        temps(L("tableau.mois", "Ce mois"), b.temps(depuis: c.mois(maintenant), avant: c.dateInterval(of: .month, for: maintenant)?.end))
                        temps(L("tableau.total_2", "Au total"), b.temps()); temps(L("tableau.restant_estime", "Restant estimé"), restant)
                    }
                }
            }.fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 16) {
                Panneau(titre: L("tableau.chapitres_retard", "Chapitres en retard")) {
                    let r = b.retards(le: maintenant)
                    if r.isEmpty { vide(L("tableau.aucun_retard", "Aucun retard.")) }
                    ForEach(r.prefix(6)) { e in echeance(e, retard: true) }
                    if r.count > 6 { Text(L("tableau.0_autres", "Et {0} autres", r.count - 6)).font(.caption).foregroundStyle(.secondary) }
                }
                Panneau(titre: L("tableau.prochaines_echeances", "Prochaines échéances")) {
                    let r = b.echeances(apres: maintenant)
                    if r.isEmpty { vide(L("tableau.aucune_date_prevue_ouvrez_formation", "Aucune date prévue. Ouvrez une formation, puis « Planifier ».")) }
                    ForEach(r.prefix(6)) { e in echeance(e, retard: false) }
                }
                Panneau(titre: L("tableau.dernieres_sessions", "Dernières sessions")) {
                    let r = Array(b.realisees.reversed().prefix(5))
                    if r.isEmpty { vide(L("tableau.demarrez_chronometre_depuis_chapitre", "Démarrez le chronomètre depuis un chapitre.")) }
                    ForEach(r) { LigneSession(session: $0) }
                }
            }.fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 16) {
                Panneau(titre: L("tableau.progression_par_formation", "Progression par formation")) {
                    ForEach(actives) { f in
                        Button { modele.lieu = .formation(f.id) } label: {
                            VStack(spacing: 4) { HStack { Text(f.titre).lineLimit(1); Spacer(); Text(pourcent(b.synthese(f.id).progression)).monospacedDigit() }; Barre(valeur: b.synthese(f.id).progression, couleur: f.statut == .terminee ? .green : .accent) }
                        }.buttonStyle(.plain)
                    }
                }
                Panneau(titre: L("tableau.temps_passe_par_semaine_heures", "Temps passé par semaine (heures)")) {
                    let semaines = b.tempsParSemaine(nombre: 12, jusque: maintenant)
                    // Une date sur deux : les douze ne tiennent pas en largeur.
                    let reperes: [String] = semaines.indices.filter { $0 % 2 == 1 }.map { semaines[$0].semaine.jourMois }
                    Chart(semaines, id: \.semaine) { s in
                        BarMark(x: .value(L("commun.semaine", "Semaine"), s.semaine.jourMois), y: .value(L("commun.heures", "Heures"), s.temps / 3600)).foregroundStyle(Color.accent).cornerRadius(3)
                    }
                    .chartXAxis { AxisMarks(values: reperes) { _ in AxisValueLabel(collisionResolution: .disabled).font(.caption) } }
                    .frame(height: 200)
                }
            }.fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 16) { repartition; comparaison }.fixedSize(horizontal: false, vertical: true)
            Panneau(titre: L("tableau.historique_sessions_60_derniers_jours", "Historique des sessions, 60 derniers jours (heures)")) { historique(maintenant) }
            Panneau(titre: L("tableau.calendrier_activite", "Calendrier d'activité")) { Activite(jours: b.tempsParJour(), fin: maintenant) }
        }
    }

    private func compte(_ n: Int, _ t: String) -> some View { HStack(spacing: 6) { Text("\(n)").font(.title3.weight(.semibold)).monospacedDigit(); Text(t).foregroundStyle(.secondary) } }
    private func temps(_ t: String, _ s: TimeInterval) -> some View {
        VStack(alignment: .leading, spacing: 4) { Text(Duree.texte(s)).font(.title2.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6); Text(t).font(.callout).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8) }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func vide(_ t: String) -> some View { Text(t).foregroundStyle(.secondary).font(.callout) }
    private func echeance(_ e: Element, retard: Bool) -> some View {
        Button { modele.ouvrir(e) } label: {
            HStack { Image(systemName: e.type.symbole).frame(width: 18).foregroundStyle(.secondary); Text(e.libelleComplet).lineLimit(1); Spacer(); Text(e.finPrevue?.jourMois ?? "").foregroundStyle(retard ? Color.red : .secondary) }
        }.buttonStyle(.plain).help(b.formation(e.formationId)?.titre ?? "")
    }

    /// Chapitres ayant reçu du temps ; à défaut de chapitre, l'élément racine.
    private func chapitres(_ f: UUID?) -> [Element] {
        actives.filter { f == nil || $0.id == f }.flatMap { b.descendants($0.id).filter { $0.type == .chapitre || ($0.parentId == nil && $0.type != .module) } }
    }
    private var choixFormation: some View {
        Picker(L("commun.formation", "Formation"), selection: $formationRepartition) { Text(L("commun.toutes", "Toutes")).tag(UUID?.none); ForEach(actives) { Text($0.titre).tag(UUID?.some($0.id)) } }.labelsHidden().frame(maxWidth: 260)
    }
    private var repartition: some View {
        Panneau(titre: L("tableau.repartition_temps_par_chapitre", "Répartition du temps par chapitre")) {
            choixFormation
            let l = chapitres(formationRepartition).map { ($0, b.synthese($0.id).temps) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }
            if l.isEmpty { vide(L("tableau.aucun_temps_enregistre_chapitre", "Aucun temps enregistré sur un chapitre.")) } else {
                let max = l[0].1
                ForEach(l.prefix(8), id: \.0.id) { e, t in
                    VStack(spacing: 4) { HStack { Text(e.libelleComplet).lineLimit(1); Spacer(); Text(Duree.texte(t)).monospacedDigit() }; Barre(valeur: t / max) }
                }
            }
        }
    }
    private var comparaison: some View {
        Panneau(titre: L("tableau.duree_estimee_duree_reelle_heures", "Durée estimée et durée réelle (heures)")) {
            let l = chapitres(formationRepartition).filter { b.synthese($0.id).estimee > 0 }.sorted { (b.synthese($0.id).temps, $1.titre) > (b.synthese($1.id).temps, $0.titre) }.prefix(6)
            if l.isEmpty { vide(L("tableau.renseignez_durees_estimees_comparer", "Renseignez des durées estimées pour comparer.")) } else {
                Chart(Array(l)) { e in
                    let s = b.synthese(e.id), cle = e.id.uuidString
                    BarMark(x: .value(L("commun.heures", "Heures"), s.estimee / 3600), y: .value(L("commun.chapitre", "Chapitre"), cle)).foregroundStyle(by: .value(L("commun.duree", "Durée"), L("tableau.estimee", "Estimée"))).position(by: .value(L("commun.duree", "Durée"), L("tableau.estimee", "Estimée")))
                    BarMark(x: .value(L("commun.heures", "Heures"), s.temps / 3600), y: .value(L("commun.chapitre", "Chapitre"), cle)).foregroundStyle(by: .value(L("commun.duree", "Durée"), L("tableau.reelle", "Réelle"))).position(by: .value(L("commun.duree", "Durée"), L("tableau.reelle", "Réelle")))
                }
                .chartForegroundStyleScale([L("tableau.estimee", "Estimée"): Color.secondary.opacity(0.5), L("tableau.reelle", "Réelle"): Color.accent])
                .chartYAxis {
                    AxisMarks(position: .leading) { v in
                        AxisGridLine()
                        AxisValueLabel { if let cle = v.as(String.self), let e = l.first(where: { $0.id.uuidString == cle }) { Text(e.titre).font(.caption).lineLimit(1).frame(width: 170, alignment: .leading) } }
                    }
                }
                .frame(height: 260)
            }
        }
    }
    private func historique(_ maintenant: Date) -> some View {
        let c = Calendar.francais, fin = c.date(byAdding: .day, value: 1, to: c.startOfDay(for: maintenant))!, debut = c.date(byAdding: .day, value: -60, to: fin)!
        return Chart(b.realisees.filter { $0.debut >= debut && $0.debut < fin }) { s in
            BarMark(x: .value(L("commun.jour", "Jour"), s.debut, unit: .day), y: .value(L("commun.heures", "Heures"), s.duree / 3600)).foregroundStyle(Color.accent.opacity(0.8))
        }
        .chartXScale(domain: debut...fin).frame(height: 170)
    }
}

/// Une case par jour sur 26 semaines, du lundi au dimanche.
struct Activite: View {
    var jours: [Date: TimeInterval]
    var fin: Date
    var body: some View {
        let c = Calendar.francais, lundi = c.semaine(fin), initiales = L("tableau.initiales_jours", "L M M J V S D").split(separator: " ").map(String.init)
        HStack(alignment: .top, spacing: 4) {
            VStack(alignment: .trailing, spacing: 3) { Text("").font(.caption2).frame(height: 14); ForEach(0..<7, id: \.self) { i in Text(initiales.indices.contains(i) ? initiales[i] : "").font(.caption2).foregroundStyle(.secondary).frame(height: 16) } }
            ForEach(0..<26, id: \.self) { i in
                let s = c.date(byAdding: .weekOfYear, value: i - 25, to: lundi)!
                VStack(spacing: 3) {
                    Text(c.component(.day, from: s) <= 7 ? s.formatted(.dateTime.month(.abbreviated).locale(Langue.courante.locale)) : "").font(.caption2).foregroundStyle(.secondary).fixedSize().frame(width: 16, height: 14, alignment: .leading)
                    ForEach(0..<7, id: \.self) { j in
                        let d = c.startOfDay(for: c.date(byAdding: .day, value: j, to: s)!), t = jours[d] ?? 0
                        RoundedRectangle(cornerRadius: 3).fill(d > fin ? Color.clear : t == 0 ? Color.primary.opacity(0.08) : Color.accent.opacity(min(1, 0.3 + t / 3600 / 4)))
                            .frame(height: 16).help("\(d.court) : \(Duree.texte(t))")
                    }
                }.frame(maxWidth: .infinity)
            }
        }
    }
}
