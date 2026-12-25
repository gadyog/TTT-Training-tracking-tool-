import SwiftUI
import Coeur

struct FormationsView: View {
    @EnvironmentObject private var modele: AppModel
    @State private var recherche = ""
    @State private var statut: Statut?
    @State private var tags: Set<UUID> = []
    @State private var archives = false
    @AppStorage("formationsEnListe") private var enListe = false

    private var b: Bibliotheque { modele.biblio }
    /// Une formation correspond aux tags si elle, ou l'un de ses éléments, porte chacun d'eux.
    private var liste: [Formation] {
        let q = recherche.normalise
        return b.formations.filter { f in
            guard f.suivie, f.archivee == archives, statut == nil || f.statut == statut else { return false }
            let ids = [f.id] + b.descendants(f.id).map(\.id)
            guard tags.allSatisfy({ t in ids.contains { b.liens[$0]?.contains(t) == true } }) else { return false }
            return q.isEmpty || [f.titre, f.domaine, f.description].contains { $0.normalise.contains(q) } || b.descendants(f.id).contains { $0.titre.normalise.contains(q) }
        }
    }

    var body: some View {
        Group {
            if b.formations.isEmpty { Accueil() } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Picker(L("commun.statut", "Statut"), selection: $statut) { Text(L("formations.tous_statuts", "Tous les statuts")).tag(Statut?.none); ForEach(Statut.allCases) { Text($0.libelle).tag(Statut?.some($0)) } }.labelsHidden().frame(width: 180)
                            Toggle(L("formations.archivees", "Archivées"), isOn: $archives)
                            Spacer()
                            Picker(L("formations.affichage", "Affichage"), selection: $enListe) { Image(systemName: "square.grid.2x2").accessibilityLabel(L("formations.cartes", "Cartes")).tag(false); Image(systemName: "list.bullet").accessibilityLabel(L("commun.liste", "Liste")).tag(true) }.pickerStyle(.segmented).labelsHidden().frame(width: 90)
                            if !tags.isEmpty { Button(L("formations.effacer_tags", "Effacer les tags")) { tags = [] }.buttonStyle(.borderless) }
                        }
                        HStack(alignment: .top) { Text(L("formations.filtrer_par_tags", "Filtrer par tags")).foregroundStyle(.secondary); ChoixTags(choix: $tags) }
                        if liste.isEmpty { ContentUnavailableView(L("formations.aucune_formation_correspond", "Aucune formation ne correspond"), systemImage: "line.3.horizontal.decrease.circle", description: Text(L("formations.modifiez_recherche_filtres", "Modifiez la recherche ou les filtres."))) }
                        if enListe { LazyVStack(spacing: 6) { ForEach(liste) { LigneFormation(formation: $0) } } } else { LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 16)], spacing: 16) { ForEach(liste) { CarteFormation(formation: $0) } } }
                    }.padding(20)
                }.searchable(text: $recherche, prompt: L("formations.formation_chapitre_exercice", "Formation, chapitre, exercice"))
            }
        }
        .navigationTitle(L("commun.formations", "Formations"))
        .toolbar {
            Menu { Button(L("commun.importer_formation_pdf", "Importer une formation (PDF)…")) { modele.importerPDF() }; Button(L("commun.importer_autre_format", "Importer un autre format…")) { modele.feuille = .importer } } label: { Label(L("commun.importer", "Importer"), systemImage: "square.and.arrow.down") }.help(L("commun.importer_formation", "Importer une formation"))
            Button { modele.feuille = .formation(nil) } label: { Label(L("formations.nouvelle_formation", "Nouvelle formation"), systemImage: "plus") }.help(L("formations.nouvelle_formation", "Nouvelle formation"))
        }
    }
}

struct LigneFormation: View {
    @EnvironmentObject private var modele: AppModel
    var formation: Formation
    var body: some View {
        let s = modele.biblio.synthese(formation.id)
        Button { modele.lieu = .formation(formation.id) } label: {
            HStack(spacing: 14) {
                Image(systemName: formation.statut.symbole).foregroundStyle(formation.statut.couleur).help(formation.statut.libelle)
                Text(formation.titre).fontWeight(.medium).lineLimit(1); Spacer()
                Text(formation.finPrevue.map { L("formations.fin_prevue_0", "Fin prévue {0}", $0.court) } ?? "").foregroundStyle(modele.biblio.enRetard(formation) ? Color.red : .secondary)
                Text(Duree.texte(s.temps)).monospacedDigit().frame(width: 80, alignment: .trailing)
                Barre(valeur: s.progression).frame(width: 110); Text(pourcent(s.progression)).monospacedDigit().frame(width: 46, alignment: .trailing)
            }.padding(12).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8)).contentShape(Rectangle())
        }.buttonStyle(.plain).contextMenu { MenuFormation(formation: formation) }
    }
}

struct CarteFormation: View {
    @EnvironmentObject private var modele: AppModel
    var formation: Formation
    var body: some View {
        let b = modele.biblio, s = b.synthese(formation.id), retards = b.retards().filter { $0.formationId == formation.id }.count
        Button { modele.lieu = .formation(formation.id) } label: {
            Panneau {
                HStack { PastilleStatut(statut: formation.statut); Spacer(); if retards > 0 { Label(L("formations.0_retard", "{0} en retard", retards), systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.red) } }
                Text(formation.titre).font(.title3.weight(.semibold)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                HStack { Barre(valeur: s.progression, couleur: formation.statut == .terminee ? .green : .accent); Text(pourcent(s.progression)).monospacedDigit() }
                HStack { Label(Duree.texte(s.temps), systemImage: "clock"); if s.estimee > 0 { Text(L("formations.0", "sur {0}", Duree.texte(s.estimee))).foregroundStyle(.secondary) }; Spacer(); if let f = formation.finPrevue { Label(f.jourMois, systemImage: "flag").foregroundStyle(b.enRetard(formation) ? Color.red : .secondary) } }.font(.callout)
                Flux { ForEach(b.tags(de: formation.id)) { PastilleTag(tag: $0) } }
            }
        }.buttonStyle(.plain).contextMenu { MenuFormation(formation: formation) }
    }
}

struct MenuFormation: View {
    @EnvironmentObject private var modele: AppModel
    @Environment(\.openWindow) private var ouvrir
    var formation: Formation
    var body: some View {
        Button(L("formations.ouvrir_nouvelle_fenetre", "Ouvrir dans une nouvelle fenêtre")) { ouvrir(id: "formation", value: formation.id) }
        Button(L("commun.suivre_cours", "Suivre le cours")) { modele.suivre(formation: formation.id) }
        Button(L("commun.modifier", "Modifier…")) { modele.feuille = .formation(formation) }
        Button(L("formations.planifier", "Planifier…")) { modele.feuille = .planifier(formation.id) }
        Button(L("formations.recommencer", "Recommencer depuis le début…")) { modele.feuille = .recommencer(formation.id) }.disabled(!modele.aRecommencer(formation.id))
        Button(L("formations.dupliquer", "Dupliquer")) { if let id = modele.faire({ try $0.dupliquer(formation.id) }) ?? nil { modele.lieu = .formation(id) } }
        Button(L("formations.ajouter_documents_pdf", "Ajouter des documents (PDF)…")) { modele.importerPDF(pour: formation.id) }
        Button(L("commun.converser_ia", "Converser avec l'IA")) { modele.converser(formation: formation.id) }
        Button(L("formations.voir_bibliotheque", "Voir dans la bibliothèque")) { modele.ficheCible = formation.id; modele.lieu = .bibliotheque }
        Button(formation.suivie ? L("formations.retirer_suivi", "Retirer du suivi") : L("commun.activer_suivi", "Activer le suivi")) { modele.activer(formation.id, !formation.suivie) }
        Button(L("formations.proposer_ameliorations", "Proposer des améliorations…")) { modele.feuille = .propositions(formation.id) }
        Menu(L("commun.exporter", "Exporter")) { Button(L("commun.excel_xlsx", "Excel (.xlsx)…")) { modele.exporterExcel(formation.id) }; Button(L("commun.pdf", "PDF…")) { modele.exporterPDF(formation.id) }; Button(L("formations.json_reimportable", "JSON (réimportable)…")) { modele.exporter(formation.id) } }
        Button(formation.archivee ? L("formations.desarchiver", "Désarchiver") : L("formations.archiver", "Archiver")) { modele.faire { try $0.archiver(formation.id, !formation.archivee) } }
        Divider()
        Button(L("commun.supprimer", "Supprimer…"), role: .destructive) { confirmer() }
    }
    /// Fenêtre système : une confirmation SwiftUI disparaîtrait avec le menu.
    private func confirmer() {
        let s = modele.biblio.synthese(formation.id), a = NSAlert()
        a.alertStyle = .critical; a.messageText = L("commun.supprimer_0", "Supprimer « {0} » ?", formation.titre)
        a.informativeText = L("formations.0_elements_1_sessions_2", "{0} éléments et {1} sessions ({2}) seront supprimés. Une sauvegarde est créée juste avant.", modele.biblio.descendants(formation.id).count, s.nbSessions, Duree.texte(s.temps))
        a.addButton(withTitle: L("commun.annuler", "Annuler")); a.addButton(withTitle: L("commun.supprimer_2", "Supprimer")).hasDestructiveAction = true
        if a.runModal() == .alertSecondButtonReturn { modele.supprimer(formation: formation.id) }
    }
}

struct EditeurFormation: View {
    @EnvironmentObject private var modele: AppModel
    @Environment(\.dismiss) private var fermer
    @State private var f: Formation
    @State private var tags: Set<UUID> = []
    private let nouvelle: Bool
    init(formation: Formation?) { _f = State(initialValue: formation ?? Formation(titre: "")); nouvelle = formation == nil }

    private var datesIncoherentes: Bool { if let a = f.debutPrevu, let b = f.finPrevue { return b < a }; return false }
    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section(nouvelle ? L("formations.nouvelle_formation", "Nouvelle formation") : L("formations.modifier_formation", "Modifier la formation")) {
                    TextField(L("commun.titre", "Titre"), text: $f.titre); TextField(L("commun.domaine", "Domaine"), text: $f.domaine)
                    TextField(L("commun.niveau", "Niveau"), text: $f.niveau, prompt: Text(L("formations.debutant_intermediaire_avance", "Débutant, intermédiaire, avancé…")))
                    TextField(L("formations.objectif_pedagogique", "Objectif pédagogique"), text: $f.objectif, axis: .vertical).lineLimit(1...4)
                    TextField(L("formations.description", "Description"), text: $f.description, axis: .vertical).lineLimit(2...6)
                    Picker(L("commun.statut", "Statut"), selection: $f.statut) { ForEach(Statut.allCases) { Text($0.libelle).tag($0) } }
                    LabeledContent(L("commun.tags", "Tags")) { ChoixTags(choix: $tags) }
                }
                Section(L("formations.dates_duree", "Dates et durée")) {
                    DateFacultative(titre: L("commun.debut_prevu", "Début prévu"), date: $f.debutPrevu); DateFacultative(titre: L("commun.fin_prevue", "Fin prévue"), date: $f.finPrevue)
                    if datesIncoherentes { Text(L("formations.fin_prevue_precede_debut_prevu", "La fin prévue précède le début prévu.")).foregroundStyle(.red) }
                    DateFacultative(titre: L("commun.debut_reel", "Début réel"), date: $f.debutReel); DateFacultative(titre: L("commun.fin_reelle", "Fin réelle"), date: $f.finReelle)
                    ChampDuree(titre: L("commun.duree_estimee", "Durée estimée"), secondes: f.dureeEstimee, invite: L("formations.vide_somme_chapitres", "Vide : somme des chapitres")) { f.dureeEstimee = $0 }
                }
            }.formStyle(.grouped)
            HStack {
                Spacer()
                Button(L("commun.annuler", "Annuler"), role: .cancel) { fermer() }.keyboardShortcut(.cancelAction)
                Button(nouvelle ? L("commun.creer", "Créer") : L("commun.enregistrer", "Enregistrer")) {
                    // La validation du champ de durée passe avant l'enregistrement.
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    DispatchQueue.main.async { if modele.faire({ try $0.enregistrer(f, tags: tags) }) != nil { if nouvelle { modele.lieu = .formation(f.id) }; fermer() } }
                }.keyboardShortcut(.defaultAction).disabled(f.titre.trimmingCharacters(in: .whitespaces).isEmpty || datesIncoherentes)
            }.padding(16)
        }
        .frame(width: 560, height: 640).onAppear { tags = modele.biblio.liens[f.id] ?? [] }
    }
}

struct PlanifierView: View {
    @EnvironmentObject private var modele: AppModel
    @Environment(\.dismiss) private var fermer
    var id: UUID
    @State private var debut = Date()
    @State private var heures = 5.0
    @State private var sans: [Element]?
    var body: some View {
        let reste = modele.biblio.synthese(id).restante
        VStack(alignment: .leading, spacing: 16) {
            Text(L("formations.planifier_formation", "Planifier la formation")).font(.title2.weight(.semibold))
            if let sans {
                Text(L("formations.dates_prevues_posees", "Les dates prévues sont posées."))
                if !sans.isEmpty { Text(L("formations.sans_duree_estimee_donc_sans", "Sans durée estimée, donc sans date : ") + sans.prefix(8).map(\.titre).joined(separator: ", ") + (sans.count > 8 ? "…" : "")).foregroundStyle(.secondary) }
                HStack { Spacer(); Button(L("formations.voir_gantt", "Voir le Gantt")) { modele.lieu = .gantt; fermer() }; Button(L("commun.fermer", "Fermer")) { fermer() }.keyboardShortcut(.defaultAction) }
            } else {
                Text(L("formations.chapitres_non_termines_places_uns", "Les chapitres non terminés sont placés les uns après les autres, selon leur durée restante. Leurs dates prévues actuelles sont remplacées.")).foregroundStyle(.secondary)
                DatePicker(L("commun.debut", "Début"), selection: $debut, displayedComponents: .date)
                Stepper(L("formations.rythme_0_h_par_semaine", "Rythme : {0} h par semaine", heures.formatted()), value: $heures, in: 1...40, step: 1)
                if reste > 0 { Text(L("formations.reste_0_soit_environ_1", "Reste {0}, soit environ {1} semaines.", Duree.texte(reste), max(1, Int((reste / 3600 / heures).rounded(.up))))) } else { Text(L("formations.aucune_duree_estimee_restante_renseignez", "Aucune durée estimée restante : renseignez celle des chapitres d'abord.")).foregroundStyle(.orange) }
                HStack { Spacer(); Button(L("commun.annuler", "Annuler"), role: .cancel) { fermer() }.keyboardShortcut(.cancelAction); Button(L("formations.planifier_2", "Planifier")) { sans = modele.faire { try $0.planifier(id, debut: debut, heuresParSemaine: heures) } }.keyboardShortcut(.defaultAction).disabled(reste <= 0) }
            }
        }.padding(22).frame(width: 460)
    }
}

/// Remise à zéro du suivi d'une formation : tout ce qui sera effacé ou gardé est écrit avant le bouton.
struct RecommencerView: View {
    @EnvironmentObject private var modele: AppModel
    @Environment(\.dismiss) private var fermer
    var id: UUID
    @State private var o = Magasin.Recommencement()
    @State private var fait = false
    var body: some View {
        let b = modele.biblio, s = b.synthese(id), planifiees = b.sessionsTotales(id).filter(\.planifiee).count
        let dates = planifiees > 0 || b.formation(id)?.debutPrevu != nil || b.formation(id)?.finPrevue != nil || b.descendants(id).contains { $0.debutPrevu != nil || $0.finPrevue != nil }
        VStack(alignment: .leading, spacing: 16) {
            Text(L("recommencer.titre", "Recommencer « {0} »", b.formation(id)?.titre ?? "")).font(.title2.weight(.semibold)).lineLimit(3)
            if fait {
                Text(L("recommencer.fait", "La formation repart de zéro. Votre suivi précédent est gardé dans un fichier que vous pouvez importer comme une formation séparée."))
                HStack { Button(L("recommencer.voir_fichier", "Voir le fichier")) { NSWorkspace.shared.open(AppModel.avantRecommencement) }; Spacer(); Button(L("commun.fermer", "Fermer")) { fermer() }.keyboardShortcut(.defaultAction) }
            } else {
                bloc(L("recommencer.efface", "Remis à zéro"), "arrow.counterclockwise", .orange, L("recommencer.efface_detail", "{0} sessions ({1}), les statuts, les progressions, leurs commentaires et les dates réelles.", s.nbSessions, Duree.texte(s.temps)))
                bloc(L("recommencer.garde", "Gardé"), "checkmark.shield", .green, L("recommencer.garde_detail", "La structure, les documents, les tags, les liens, les pièces jointes, les durées estimées et les conversations."))
                if dates {
                    Picker(L("fiche.dates_prevues", "Dates prévues"), selection: $o.dates) {
                        Text(L("recommencer.decaler", "Reporter le plan pour qu'il commence aujourd'hui")).tag(Magasin.Recommencement.Dates.decaler)
                        Text(L("recommencer.garder_dates", "Garder les dates actuelles")).tag(Magasin.Recommencement.Dates.garder)
                        Text(L("recommencer.effacer_dates", "Effacer les dates et les sessions planifiées")).tag(Magasin.Recommencement.Dates.effacer)
                    }.pickerStyle(.radioGroup)
                    if planifiees > 0, o.dates != .effacer { Text(L("recommencer.planifiees", "Sessions planifiées concernées : {0}. Elles suivent le même choix.", planifiees)).font(.callout).foregroundStyle(.secondary) }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(L("recommencer.decocher", "Décocher les tâches"), isOn: $o.decocherTaches)
                    Toggle(L("recommencer.effacer_notes", "Effacer aussi mes notes, résumés, difficultés et points à réviser"), isOn: $o.effacerNotes)
                }
                Text(L("recommencer.sauvegarde", "Une sauvegarde est créée et contrôlée juste avant. Si elle échoue, rien ne change.")).font(.callout).foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    Button(L("commun.annuler", "Annuler"), role: .cancel) { fermer() }.keyboardShortcut(.cancelAction)
                    Button(L("recommencer.bouton", "Recommencer depuis le début"), role: .destructive) { if modele.recommencer(formation: id, o) { fait = true } else { fermer() } }
                }
            }
        }.padding(22).frame(width: 520)
    }
    private func bloc(_ t: String, _ i: String, _ k: Color, _ d: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: i).foregroundStyle(k).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline); Text(d).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }
}
