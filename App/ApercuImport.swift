import SwiftUI
import Coeur

@MainActor
func demanderTexte(_ titre: String, _ valeur: String, aide: String = "") -> String? {
    let a = NSAlert(); a.messageText = titre; a.informativeText = aide
    let c = NSTextField(frame: NSRect(x: 0, y: 0, width: 340, height: 24)); c.stringValue = valeur; a.accessoryView = c
    a.addButton(withTitle: L("import.valider", "Valider")); a.addButton(withTitle: L("commun.annuler", "Annuler")); a.window.initialFirstResponder = c
    return a.runModal() == .alertFirstButtonReturn ? c.stringValue : nil
}

/// Document à gauche, avec le choix entre les originaux et le document fusionné.
struct PanneauDocument: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject var m: AssistantModel
    @State private var fusion = false
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Menu(m.montre.flatMap { app.biblio.document($0.document)?.nom } ?? L("commun.document", "Document")) { ForEach(m.documents) { d in Button(d.nom) { m.montre = Origine(document: d.id, page: 1); m.montreTexte = nil } } }.fixedSize(horizontal: false, vertical: true)
                if m.b.fusion != nil { Toggle(L("import.document_fusionne", "Document fusionné"), isOn: $fusion).controlSize(.small) }
            }.padding(8)
            Divider()
            if let o = m.montre {
                if fusion, let f = m.b.fusion.flatMap(app.biblio.document), let p = f.pageFusionnee(o) { Visionneuse(origine: Origine(document: f.id, page: p), texte: m.montreTexte) } else { Visionneuse(origine: o, texte: m.montreTexte) }
            } else { ContentUnavailableView(L("import.aucune_page_montrer", "Aucune page à montrer"), systemImage: "doc", description: Text(L("import.choisissez_element_voir_vient", "Choisissez un élément pour voir d'où il vient."))).frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
    }
}

/// Étape 5 : documents d'origine à gauche, structure proposée à droite.
struct ApercuImport: View {
    @EnvironmentObject private var ia: ServiceIA
    @ObservedObject var m: AssistantModel
    var body: some View {
        HSplitView {
            PanneauDocument(m: m).frame(minWidth: 340, idealWidth: 480, maxHeight: .infinity)
            structure.frame(minWidth: 520, idealWidth: 660, maxHeight: .infinity)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    @ViewBuilder private var structure: some View {
        if let p = m.resultat {
            let changes = Set(m.b.modifications.filter { $0.etat != .refusee && !m.sansObjet.contains($0.id) }.compactMap(\.action.cible))
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    ChampValide(titre: L("import.titre_formation", "Titre de la formation"), valeur: p.titre) { t in if !t.trimmingCharacters(in: .whitespaces).isEmpty { m.decision { try $0.corriger(.titreFormation(t)) } } }.font(.title3.weight(.semibold)).textFieldStyle(.roundedBorder)
                    HStack {
                        Text(L("import.0_elements_1_activites_pratiques", "{0} éléments, {1} activités pratiques", p.nombre, p.plat.filter { [.exercice, .travauxPratiques, .projet, .evaluation].contains($0.noeud.type) }.count)).foregroundStyle(.secondary)
                        if !m.enAttente.isEmpty { Label(L("import.0_modifications_valider_ensuite", "{0} modifications à valider ensuite", m.enAttente.count), systemImage: "pencil.line").foregroundStyle(.orange) }
                        Spacer()
                        if ia.choix.count > 1 { Menu(L("import.proposer_ia", "Proposer avec l'IA")) { ForEach(ia.choix.filter { $0 != .regles }, id: \.self) { x in Menu(ia.nom(x)) { Button(L("import.tags", "Des tags")) { m.proposer(tagsSeulement: true, moteur: x) }; Button(L("import.meilleure_organisation", "Une meilleure organisation")) { m.proposer(tagsSeulement: false, moteur: x) } } } }.fixedSize().disabled(m.occupe) }
                        Button { m.annuler() } label: { Label(L("commun.annuler", "Annuler"), systemImage: "arrow.uturn.backward") }.labelStyle(.iconOnly).disabled(!m.annulable).help(L("import.annuler_derniere_correction", "Annuler la dernière correction")).keyboardShortcut("z")
                    }.font(.callout)
                }.padding(12)
                Divider()
                List(selection: $m.choix) {
                    ForEach(p.plat, id: \.noeud.id) { x in ligne(x.noeud, x.niveau, change: changes.contains(x.noeud.id)).tag(x.noeud.id) }
                    if !p.ignorees.isEmpty {
                        DisclosureGroup(L("import.0_lignes_laissees_cote_texte", "{0} lignes laissées de côté (texte courant)", p.ignorees.count)) {
                            ForEach(Array(p.ignorees.enumerated()).prefix(500), id: \.offset) { _, l in
                                HStack { Text(l.texte).lineLimit(2).foregroundStyle(.secondary); Spacer(); if let o = l.origine { Button(L("commun.p_0", "p. {0}", o.page)) { m.montre = o; m.montreTexte = l.texte } }; Menu(L("commun.reprendre", "Reprendre")) { ForEach(TypeElement.allCases) { t in Button(t.libelle) { m.ajouter(t, titre: l.texte, ligne: l) } } }.fixedSize() }.buttonStyle(.borderless)
                            }
                            if p.ignorees.count > 500 { Text(L("import.500_premieres_affichees", "Les 500 premières sont affichées.")).foregroundStyle(.secondary) }
                        }
                    }
                }.onChange(of: m.choix) { _, c in if let n = c.flatMap(p.noeud) { m.montrer(n) } }
                Divider()
                HStack(spacing: 6) {
                    Menu { ForEach(TypeElement.allCases) { t in Button(t.libelle) { m.ajouter(t) } } } label: { Label(L("commun.ajouter", "Ajouter"), systemImage: "plus") }.fixedSize()
                    if let c = m.choix, p.noeud(c) != nil {
                        outil(L("import.monter", "Monter"), "arrow.up") { m.geste(.monter, c) }; outil(L("import.descendre", "Descendre"), "arrow.down") { m.geste(.descendre, c) }
                        outil(L("commun.sortir_niveau", "Sortir d'un niveau"), "decrease.indent") { m.geste(.sortir, c) }; outil(L("import.placer_precedent", "Placer dans le précédent"), "increase.indent") { m.geste(.entrer, c) }
                        outil(L("import.reunir_precedent", "Réunir avec le précédent"), "arrow.triangle.merge") { m.geste(.reunir, c) }
                        outil(L("import.retirer_gardant_son_contenu", "Retirer, en gardant son contenu"), "trash") { m.decision { try $0.corriger(.retirer(c, garderContenu: true)) } }
                    } else { Text(L("import.choisissez_ligne_voir_sa_page", "Choisissez une ligne pour voir sa page et la modifier.")).font(.callout).foregroundStyle(.secondary) }
                    Spacer()
                }.padding(10)
            }
        }
    }
    private func outil(_ t: String, _ i: String, _ f: @escaping () -> Void) -> some View { Button(action: f) { Label(t, systemImage: i) }.labelStyle(.iconOnly).help(t) }

    private func ligne(_ n: NoeudImport, _ k: Int, change: Bool) -> some View {
        HStack(spacing: 8) {
            Menu { ForEach(TypeElement.allCases) { t in Button(t.libelle) { if t != n.type { m.decision { try $0.corriger(.typer(n.id, t)) } } } } } label: { Image(systemName: n.type.symbole) }.menuStyle(.borderlessButton).frame(width: 40).help(n.type.libelle).accessibilityLabel(L("import.type_0", "Type : {0}", n.type.libelle))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if let x = n.numero, !x.isEmpty { Text(x).foregroundStyle(.secondary).monospacedDigit() }
                    ChampValide(titre: L("commun.titre", "Titre"), valeur: n.titre) { t in if !t.trimmingCharacters(in: .whitespaces).isEmpty { m.decision { try $0.corriger(.renommer(n.id, t)) } } }.textFieldStyle(.plain).labelsHidden().fontWeight(n.type.rang <= 2 ? .semibold : .regular)
                }
                HStack(spacing: 8) {
                    Text(n.type.libelle)
                    if let o = n.origines.first { Text(L("commun.p_0", "p. {0}", o.page) + (n.origines.count > 1 ? L("import.0_autre", " et {0} autre(s)", n.origines.count - 1) : "")) }
                    if n.duree > 0 { Text(Duree.texte(n.duree)) }
                    if !n.tags.isEmpty { Text(n.tags.map { "#" + $0 }.joined(separator: " ")).lineLimit(1) }
                    if m.b.existants.contains(n.id) { Text(L("import.deja_suivi", "déjà suivi")) }
                    if n.doute != nil { Label(L("import.incertain", "incertain"), systemImage: "questionmark.circle.fill").foregroundStyle(.orange).help(n.doute ?? "") }
                }.font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if change { Circle().fill(Color.orange).frame(width: 7, height: 7).help(L("import.modifie_par_rapport_document_detail", "Modifié par rapport au document. Détail à l'étape suivante.")).accessibilityLabel(L("import.modifie", "Modifié")) }
        }
        .padding(.leading, CGFloat(k) * 20).padding(.vertical, 1)
        .draggable(n.id.uuidString)
        .dropDestination(for: String.self) { s, _ in guard let i = s.first.flatMap(UUID.init(uuidString:)) else { return false }; m.deposer(i, dans: n.id); return true }
        .contextMenu {
            Button(L("import.modifier_numero", "Modifier le numéro…")) { if let t = demanderTexte(L("import.numero_0", "Numéro de « {0} »", n.titre), n.numero ?? "", aide: L("import.laissez_vide_afficher_numero", "Laissez vide pour ne pas afficher de numéro.")) { m.decision { try $0.corriger(.numeroter(n.id, t.isEmpty ? nil : t)) } } }
            Button(L("import.modifier_tags", "Modifier les tags…")) { if let t = demanderTexte(L("import.tags_0", "Tags de « {0} »", n.titre), n.tags.joined(separator: ", "), aide: L("import.separez_par_virgules", "Séparez-les par des virgules.")) { m.decision { try $0.corriger(.tags(n.id, t.components(separatedBy: ",").map(Tag.nettoyer).filter { !$0.isEmpty })) } } }
            Button(L("import.modifier_duree", "Modifier la durée…")) { if let t = demanderTexte(L("import.duree_0", "Durée de « {0} »", n.titre), n.duree > 0 ? Duree.texte(n.duree) : "", aide: L("import.exemples_1_h_30_45", "Exemples : 1 h 30, 45 min.")), let d = Duree.lire(t) { m.decision { try $0.corriger(.duree(n.id, d)) } } }
            Divider()
            Button(L("import.retirer_tout_son_contenu", "Retirer avec tout son contenu"), role: .destructive) { m.decision { try $0.corriger(.retirer(n.id, garderContenu: false)) } }
        }
    }
}

/// Étape 6 : chaque modification se valide, se refuse ou se corrige.
struct RapportImport: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject var m: AssistantModel
    @State private var nature: Modification.Nature?
    @State private var aDecider = false
    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("import.rapport_modifications", "Rapport des modifications")).font(.title3.weight(.semibold))
                    HStack {
                        let r = m.b.modifications.filter { $0.etat == .refusee }.count, a = m.b.modifications.filter { $0.etat == .acceptee }.count
                        Text(L("import.0_decider_1_acceptees_2", "{0} à décider, {1} acceptées, {2} refusées", m.enAttente.count, a, r)).foregroundStyle(.secondary)
                        Spacer()
                        Button { m.annuler() } label: { Label(L("import.revenir_arriere", "Revenir en arrière"), systemImage: "arrow.uturn.backward") }.disabled(!m.annulable).keyboardShortcut("z")
                        Button(L("import.tout_accepter", "Tout accepter")) { m.decision { $0.toutAccepter() } }.disabled(m.enAttente.isEmpty)
                    }
                    HStack {
                        Picker(L("commun.type", "Type"), selection: $nature) { Text(L("import.tous_types", "Tous les types")).tag(Modification.Nature?.none); ForEach(Modification.Nature.allCases.filter { x in m.b.modifications.contains { $0.nature == x } }, id: \.self) { Text($0.libelle).tag(Modification.Nature?.some($0)) } }.frame(maxWidth: 260)
                        Toggle(L("import.seulement_decider", "Seulement à décider"), isOn: $aDecider)
                    }
                }.padding(12)
                Divider()
                let l = m.b.modifications.filter { (nature == nil || $0.nature == nature) && (!aDecider || ($0.etat == .enAttente && !m.sansObjet.contains($0.id))) }
                if l.isEmpty { ContentUnavailableView(m.b.modifications.isEmpty ? L("import.aucune_modification_proposee", "Aucune modification proposée") : L("import.rien_decider_ici", "Rien à décider ici"), systemImage: "checkmark.circle", description: Text(m.b.modifications.isEmpty ? L("import.structure_reprend_document_tel_quel", "La structure reprend le document tel quel.") : L("import.changez_filtre_continuez", "Changez de filtre ou continuez."))) }
                else { List(l) { x in ligne(x).listRowSeparator(.visible) } }
            }.frame(minWidth: 560, idealWidth: 720, maxHeight: .infinity)
            PanneauDocument(m: m).frame(minWidth: 320, idealWidth: 420, maxHeight: .infinity)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func ligne(_ x: Modification) -> some View {
        let vide = m.sansObjet.contains(x.id)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(x.nature.libelle).font(.caption.weight(.semibold)).padding(.horizontal, 7).padding(.vertical, 2).background(Color.accent.opacity(0.15), in: Capsule())
                Text(x.auteur.libelle).font(.caption).foregroundStyle(.secondary)
                if let o = x.origine { Button(L("commun.0_page_1", "{0}, page {1}", app.biblio.document(o.document)?.nom ?? L("commun.document", "Document"), o.page)) { m.montrer(x) }.buttonStyle(.link).font(.caption).lineLimit(1) } else { Text(L("import.sans_page_origine", "Sans page d'origine")).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Text(x.confiance.map { L("import.confiance_0", "Confiance {0}", pourcent($0)) } ?? L("import.confiance_non_estimee", "Confiance non estimée")).font(.caption).foregroundStyle((x.confiance ?? 0.5) < 0.6 ? Color.orange : .secondary)
            }
            Grid(alignment: .topLeading, horizontalSpacing: 10, verticalSpacing: 3) {
                GridRow { Text(L("import.original", "Original")).foregroundStyle(.secondary); Text(x.original).textSelection(.enabled) }
                GridRow { Text(L("import.propose", "Proposé")).foregroundStyle(.secondary); Text(x.propose).fontWeight(.medium).textSelection(.enabled).strikethrough(x.etat == .refusee) }
            }.font(.callout)
            Text(x.justification).font(.caption).foregroundStyle(.secondary)
            HStack {
                if vide { Text(L("import.sans_objet_depend_modification_refusee", "Sans objet : dépend d'une modification refusée.")).font(.caption).foregroundStyle(.secondary) } else {
                    Button { m.decision { $0.decider(x.id, .acceptee) } } label: { Label(x.etat == .acceptee ? L("import.acceptee", "Acceptée") : L("import.accepter", "Accepter"), systemImage: x.etat == .acceptee ? "checkmark.circle.fill" : "checkmark") }.tint(x.etat == .acceptee ? .green : nil)
                    Button { m.decision { $0.decider(x.id, .refusee) } } label: { Label(x.etat == .refusee ? L("import.refusee", "Refusée") : L("import.refuser", "Refuser"), systemImage: x.etat == .refusee ? "xmark.circle.fill" : "xmark") }.tint(x.etat == .refusee ? .red : nil)
                    if let t = x.texteModifiable { Button(L("commun.modifier", "Modifier…")) { if let n = demanderTexte(L("import.votre_version", "Votre version"), t, aide: L("import.original_0", "Original : {0}", x.original)) { m.decision { $0.remplacer(x.id, par: n) } } } }
                    if x.etat != .enAttente { Button(L("import.remettre_attente", "Remettre en attente")) { m.decision { $0.decider(x.id, .enAttente) } }.buttonStyle(.borderless) }
                }
            }.controlSize(.small)
        }.padding(.vertical, 6).opacity(vide ? 0.5 : 1)
    }
}

/// Étape 7 : contrôles avant enregistrement.
struct ValidationImport: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject var m: AssistantModel
    var body: some View {
        let x = m.problemes(), p = m.resultat ?? ProgrammeImporte()
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Label(x.blocages.isEmpty ? L("import.tout_pret", "Tout est prêt") : L("import.regler_avant_continuer", "À régler avant de continuer"), systemImage: x.blocages.isEmpty ? "checkmark.seal.fill" : "exclamationmark.octagon.fill").font(.title2.weight(.semibold)).foregroundStyle(x.blocages.isEmpty ? Color.green : .red)
                ForEach(x.blocages, id: \.self) { Label($0, systemImage: "xmark.circle").foregroundStyle(.red) }
                ForEach(x.avertissements.prefix(20), id: \.self) { Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                Panneau(titre: "« \(p.titre) »") {
                    ForEach(TypeElement.allCases) { t in let n = p.plat.filter { $0.noeud.type == t }.count; if n > 0 { LabeledContent(t.libelle, value: "\(n)") } }
                    LabeledContent(L("import.lignes_laissees_cote_conservees", "Lignes laissées de côté, conservées"), value: "\(p.ignorees.count)")
                    LabeledContent(L("import.modifications_acceptees_refusees", "Modifications acceptées et refusées"), value: L("import.0_1", "{0} et {1}", m.b.modifications.filter { $0.etat == .acceptee }.count, m.b.modifications.filter { $0.etat == .refusee }.count))
                }
                Panneau(titre: L("import.documents_gardes", "Documents gardés")) {
                    ForEach(m.documents) { Label(L("commun.0_1_pages", "{0}, {1} pages", $0.nom, $0.pages), systemImage: "doc.richtext") }
                    if let f = m.b.fusion.flatMap(app.biblio.document) { Label(L("commun.0_1_pages", "{0}, {1} pages", f.nom, f.pages), systemImage: "doc.on.doc") }
                    if m.b.documents.isEmpty { Text(L("import.aucun_nouveau_document", "Aucun nouveau document.")).foregroundStyle(.secondary) }
                }
                if let f = m.b.formationCible {
                    let s = app.biblio.synthese(f), n = p.plat.filter { !m.b.existants.contains($0.noeud.id) }.count
                    Panneau(titre: L("import.votre_suivi_change", "Votre suivi ne change pas")) {
                        Label(L("import.0_sessions_1_conserves_dates", "{0} sessions et {1} conservés. Dates, statuts, progressions et notes aussi.", s.nbSessions, Duree.texte(s.temps)), systemImage: "lock.shield").foregroundStyle(.green)
                        Text(L("import.0_nouveaux_elements_ajoutes_1", "{0} nouveaux éléments ajoutés aux {1} existants. L'application compare le suivi avant et après l'écriture ; au moindre écart, elle n'enregistre rien.", n, m.b.existants.count)).foregroundStyle(.secondary)
                    }
                }
            }.padding(22).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
    }
}

/// Étape 8 : ranger ou activer.
struct FinImport: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject var m: AssistantModel
    var fermer: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(m.b.formationCible != nil ? L("import.mettre_jour_formation", "Mettre à jour la formation") : m.b.mode == .preparer ? L("import.ranger_preparation", "Ranger la préparation") : L("import.ranger_0", "Où ranger « {0} » ?", m.b.titre)).font(.title2.weight(.semibold))
            if m.b.formationCible != nil { choix(L("import.appliquer_mise_jour", "Appliquer la mise à jour"), L("import.nouveaux_elements_rejoignent_formation_vos", "Les nouveaux éléments rejoignent la formation. Vos sessions, dates et notes restent en place. Une sauvegarde est faite juste avant."), "arrow.triangle.2.circlepath") { finir(suivie: true) } }
            else if m.b.mode == .preparer {
                choix(L("import.ranger_bibliotheque", "Ranger dans la bibliothèque"), L("import.structure_documents_prets_vous_creerez", "La structure et les documents sont prêts. Vous créerez la formation quand vous voudrez."), "archivebox") { m.ranger(); app.lieu = .bibliotheque; fermer() }
                choix(L("commun.exporter_structure_json", "Exporter la structure (JSON)…"), L("import.fichier_relisible_par_importer_autre", "Fichier relisible par « Importer un autre format »."), "square.and.arrow.up") { app.exporterStructure(m.b) }
            } else {
                choix(L("import.activer_suivi_maintenant", "Activer le suivi maintenant"), L("import.formation_apparait_tableau_bord_calendrier", "La formation apparaît dans le tableau de bord, le calendrier et les statistiques."), "play.circle") { finir(suivie: true) }
                choix(L("import.ranger_bibliotheque_seulement", "Ranger dans la bibliothèque seulement"), L("import.formation_consultable_sans_compter_votre", "La formation est consultable, sans compter dans votre suivi. Vous pourrez l'activer plus tard."), "books.vertical") { finir(suivie: false) }
            }
            Spacer()
        }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
    }
    private func choix(_ t: String, _ d: String, _ i: String, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            HStack(spacing: 14) { Image(systemName: i).font(.title).foregroundStyle(Color.accent).frame(width: 40); VStack(alignment: .leading, spacing: 3) { Text(t).font(.headline); Text(d).foregroundStyle(.secondary) }; Spacer(); Image(systemName: "chevron.forward").foregroundStyle(.secondary) }
                .padding(16).contentShape(Rectangle()).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain)
    }
    private func finir(suivie: Bool) {
        if m.b.formationCible == nil, app.biblio.formations.contains(where: { $0.titre.normalise == m.b.titre.normalise }), !ImportModel.accepterHomonyme(m.b.titre) { return }
        if m.b.formationCible != nil, !app.sauvegarderAvantMiseAJour() { return }
        do { if let id = try m.terminer(suivie: suivie) { m.oublier(); app.lieu = suivie ? .formation(id) : .bibliotheque; app.ficheCible = id; fermer() } } catch { m.erreur = error.localizedDescription }
    }
}
