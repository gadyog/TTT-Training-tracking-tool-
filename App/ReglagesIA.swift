import SwiftUI
import Coeur

struct ReglagesIA: View {
    @EnvironmentObject private var ia: ServiceIA
    @State private var edition: ProfilIA?
    @State private var diagnostic: DiagnosticMac?

    var body: some View {
        Form {
            Section(L("ia.utilisation", "Utilisation")) {
                ChoixMoteur(titre: L("ia.moteur_par_defaut", "Moteur par défaut"), moteur: Binding(get: { ia.defaut }, set: { ia.choisirDefaut($0) }))
                Text(L("ia.application_fonctionne_entierement_sans_ia", "L'application fonctionne entièrement sans IA. Une IA en ligne ne reçoit un document qu'après votre accord.")).font(.callout).foregroundStyle(.secondary)
            }
            Section(L("ia.connexions_enregistrees", "Connexions enregistrées")) {
                if ia.profils.isEmpty { Text(L("ia.aucune_connexion_ajoutez_fournisseur_moteur", "Aucune connexion. Ajoutez un fournisseur ou un moteur local.")).foregroundStyle(.secondary) }
                ForEach(ia.profils) { p in
                    HStack(spacing: 10) {
                        Image(systemName: p.envoieDehors ? "cloud" : "desktopcomputer").foregroundStyle(Color.accent).help(p.envoieDehors ? L("ia.ligne_2", "En ligne") : L("ia.mac", "Sur ce Mac"))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack { Text(p.nom).fontWeight(.medium); if ia.defaut == .profil(p.id) { Text(L("ia.par_defaut", "Par défaut")).font(.caption).foregroundStyle(Color.accent) } }
                            Text("\(p.description.nom), \(p.modele.isEmpty ? L("ia.aucun_modele_choisi", "aucun modèle choisi") : p.modele)").font(.caption).foregroundStyle(.secondary)
                            Text(p.verifieLe.map { L("ia.testee_0", "Testée le {0}", $0.court) } ?? L("ia.jamais_testee", "Jamais testée")).font(.caption).foregroundStyle(p.verifieLe == nil ? Color.orange : .secondary)
                            Text(ia.usage(p)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(L("commun.modifier", "Modifier…")) { edition = p }
                    }
                }
                Menu(L("ia.ajouter_connexion", "Ajouter une connexion")) {
                    Section(L("ia.api_externe", "API externe")) { ForEach(FournisseurIA.tous.filter { !$0.local }) { f in Button(f.nom) { edition = ProfilIA(fournisseur: f) } } }
                    Section(L("ia.ia_locale_mac", "IA locale du Mac")) { ForEach(FournisseurIA.tous.filter(\.local)) { f in Button(f.nom) { edition = ProfilIA(fournisseur: f) } } }
                }.fixedSize()
            }
            Section(L("ia.utiliser_intelligence_artificielle_locale", "Utiliser l'intelligence artificielle locale")) {
                if let d = diagnostic {
                    LabeledContent(L("ia.mac_2", "Ce Mac"), value: [d.puce, d.memoire, d.systeme].joined(separator: ", "))
                    LabeledContent(L("ia.ia_apple", "IA d'Apple")) { Text(d.apple ?? L("ia.disponible_sans_cle_ni_connexion", "Disponible, sans clé ni connexion")).foregroundStyle(d.apple == nil ? Color.green : .secondary).multilineTextAlignment(.trailing) }
                    ForEach(d.serveurs, id: \.nom) { s in LabeledContent(L("ia.0_logiciel_distinct_apple", "{0} (logiciel distinct d'Apple)", s.nom)) { Text(s.detail).foregroundStyle(s.actif ? Color.green : .secondary) } }
                    Button(L("ia.verifier_nouveau", "Vérifier de nouveau")) { diagnostic = nil }
                } else { HStack { ProgressView().controlSize(.small); Text(L("ia.verification_mac", "Vérification de ce Mac…")) } }
            }
        }
        .formStyle(.grouped)
        .task(id: diagnostic == nil) { if diagnostic == nil { diagnostic = await DiagnosticMac.lire() } }
        .sheet(item: $edition) { p in EditeurProfil(profil: p, connu: ia.profils.contains { $0.id == p.id }).environmentObject(ia).dansLaLangue().tint(.accent) }
    }
}

/// Une connexion : fournisseur, modèle, adresse, clé, limites.
struct EditeurProfil: View {
    @EnvironmentObject private var ia: ServiceIA
    @Environment(\.dismiss) private var fermer
    @State private var p: ProfilIA
    @State private var cle = ""
    @State private var modeles: [ModeleIA] = []
    @State private var tous = false
    @State private var manuel = false
    @State private var message: String?
    @State private var echec = false
    @State private var tache: Task<Void, Never>?
    @State private var suppression = false
    private let connu: Bool
    private let depart: ProfilIA
    init(profil: ProfilIA, connu: Bool) { _p = State(initialValue: profil); _manuel = State(initialValue: !profil.modele.isEmpty); self.connu = connu; depart = profil }

    private var f: FournisseurIA { p.description }
    private var cleEnregistree: Bool { ia.clesPresentes.contains(p.id) }
    /// Changer de serveur avec une clé enregistrée exige de la saisir de nouveau : elle ne doit pas partir ailleurs par erreur.
    private var cleARessaisir: Bool { cleEnregistree && cle.isEmpty && (p.hote != depart.hote || p.fournisseur != depart.fournisseur) }
    private var visibles: [ModeleIA] { modeles.filter { tous || $0.compatible != false } }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section(L("ia.connexion", "Connexion")) {
                    Picker(L("ia.mode_connexion", "Mode de connexion"), selection: Binding(get: { f.local }, set: { l in if l != f.local, let n = FournisseurIA.tous.first(where: { $0.local == l }) { changer(n) } })) { Text(L("ia.api_externe", "API externe")).tag(false); Text(L("ia.ia_locale_mac", "IA locale du Mac")).tag(true) }.pickerStyle(.segmented)
                    Picker(L("ia.fournisseur", "Fournisseur"), selection: Binding(get: { p.fournisseur }, set: { changer(.trouver($0)) })) { ForEach(FournisseurIA.tous.filter { $0.local == f.local }) { Text($0.nom).tag($0.id) } }
                    if !f.aide.isEmpty { Text(f.aide).font(.caption).foregroundStyle(.secondary) }
                    TextField(L("ia.nom_profil", "Nom du profil"), text: $p.nom)
                    TextField(L("ia.url_serveur", "URL du serveur"), text: $p.adresse, prompt: Text("https://api.exemple.com/v1"))
                    SecureField(f.cleRequise ? L("ia.cle_api", "Clé d'API") : L("ia.cle_api_facultative", "Clé d'API (facultative)"), text: $cle, prompt: Text(cleEnregistree ? L("ia.enregistree_trousseau_saisir_remplacer", "Enregistrée dans le trousseau. Saisir pour remplacer") : L("ia.collez_cle", "Collez la clé")))
                    if cleARessaisir { Text(L("ia.serveur_change_saisissez_nouveau_cle", "Le serveur a changé : saisissez de nouveau la clé.")).font(.caption).foregroundStyle(.orange) }
                }
                Section(L("ia.modele", "Modèle")) {
                    HStack {
                        Button(L("ia.actualiser_modeles", "Actualiser les modèles")) { actualiser() }.disabled(tache != nil || cleARessaisir)
                        if !modeles.isEmpty { Text(L("ia.0_modele_annonces_par_1", "{0} modèle(s) annoncés par {1}", visibles.count, f.nom)).font(.caption).foregroundStyle(.secondary); Toggle(L("ia.tout_afficher", "Tout afficher"), isOn: $tous).controlSize(.small) }
                    }
                    if !visibles.isEmpty, !manuel {
                        Picker(L("ia.modele", "Modèle"), selection: Binding(get: { p.modele }, set: choisir)) {
                            Text(L("ia.choisir", "Choisir…")).tag("")
                            ForEach(visibles) { m in Text(m.nom + (m.distant ? L("ia.execute_internet", " (exécuté sur internet)") : "")).tag(m.id) }
                            if !p.modele.isEmpty, !visibles.contains(where: { $0.id == p.modele }) { Text(L("ia.0_absent_liste", "{0} (absent de la liste)", p.modele)).tag(p.modele) }
                        }
                    } else { TextField(L("ia.nom_modele", "Nom du modèle"), text: $p.modele, prompt: Text(L("ia.tel_qu_indique_par_fournisseur", "Tel qu'indiqué par le fournisseur"))) }
                    Toggle(L("ia.saisir_nom_main", "Saisir le nom à la main"), isOn: $manuel).controlSize(.small)
                    if let m = modeles.first(where: { $0.id == p.modele }), m.compatible == nil { Text(L("ia.fournisseur_precise_usage_modele_test", "Le fournisseur ne précise pas l'usage de ce modèle : le test le confirmera.")).font(.caption).foregroundStyle(.secondary) }
                }
                Section(L("ia.limites_cout", "Limites et coût")) {
                    Stepper(L("ia.demandes_par_jour_0", "Demandes par jour : {0}", p.appelsParJour == 0 ? L("ia.sans_limite", "sans limite") : "\(p.appelsParJour)"), value: $p.appelsParJour, in: 0...1000, step: 10)
                    if !f.local {
                        TextField(L("ia.jetons_par_mois_0_sans", "Jetons par mois (0 : sans limite)"), value: $p.jetonsParMois, format: .number)
                        TextField(L("ia.prix_par_million_jetons_envoyes", "Prix par million de jetons envoyés"), value: $p.prixEntree, format: .number, prompt: Text(L("ia.voir_tarif_fournisseur", "Voir le tarif du fournisseur")))
                        TextField(L("ia.prix_par_million_jetons_recus", "Prix par million de jetons reçus"), value: $p.prixSortie, format: .number, prompt: Text(L("ia.voir_tarif_fournisseur", "Voir le tarif du fournisseur")))
                        TextField(L("ia.budget_par_mois_0_sans", "Budget par mois (0 : sans limite)"), value: $p.budgetParMois, format: .number)
                    }
                    Stepper(L("ia.longueur_maximale_reponse_0_jetons", "Longueur maximale de réponse : {0} jetons", p.sortieMax.formatted()), value: $p.sortieMax, in: 1000...64000, step: 1000)
                    Stepper(L("ia.delai_attente_0", "Délai d'attente : {0} s", Int(p.delai)), value: $p.delai, in: 30...1200, step: 30)
                    TextField(L("ia.parametres_avances_json", "Paramètres avancés (JSON)"), text: $p.parametres, prompt: Text(f.exempleParametres), axis: .vertical).lineLimit(1...4)
                }
            }.formStyle(.grouped)
            if let message { Label(message, systemImage: echec ? "xmark.octagon" : "checkmark.circle").foregroundStyle(echec ? Color.red : .green).font(.callout).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 8).textSelection(.enabled) }
            Divider()
            HStack {
                if connu { Button(L("ia.supprimer_configuration", "Supprimer la configuration"), role: .destructive) { suppression = true } }
                Spacer()
                if tache != nil { ProgressView().controlSize(.small); Button(L("commun.arreter", "Arrêter")) { tache?.cancel() } }
                Button(L("ia.tester_connexion", "Tester la connexion")) { tester() }.disabled(tache != nil || p.modele.isEmpty || cleARessaisir).help(L("ia.envoie_tres_courte_demande_sans", "Envoie une très courte demande, sans aucun document"))
                Button(L("commun.annuler", "Annuler"), role: .cancel) { tache?.cancel(); fermer() }.keyboardShortcut(.cancelAction)
                Button(L("commun.enregistrer", "Enregistrer")) { enregistrer() }.keyboardShortcut(.defaultAction).disabled(tache != nil || cleARessaisir)
            }.padding(14)
        }
        .frame(width: 640, height: 700)
        .confirmationDialog(L("ia.supprimer_connexion", "Supprimer cette connexion ?"), isPresented: $suppression) { Button(L("commun.supprimer_2", "Supprimer"), role: .destructive) { ia.supprimer(p.id); fermer() } } message: { Text(L("ia.sa_cle_aussi_effacee_trousseau", "Sa clé est aussi effacée du trousseau. Vos formations et conversations ne changent pas.")) }
    }

    private func changer(_ n: FournisseurIA) {
        guard n.id != p.fournisseur else { return }
        let garderNom = p.nom != f.nom
        var x = ProfilIA(fournisseur: n); x.id = p.id; if garderNom { x.nom = p.nom }
        p = x; modeles = []; message = nil; manuel = false
    }
    private func choisir(_ id: String) {
        p.modele = id; p.verifieLe = nil
        guard let m = modeles.first(where: { $0.id == id }) else { return }
        p.contexte = m.contexte; p.modeleDistant = m.distant
        if m.prixEntree != nil { p.prixEntree = m.prixEntree; p.prixSortie = m.prixSortie }
        if let s = m.sortieMax { p.sortieMax = min(p.sortieMax, s) }
    }
    private func lancer(_ action: @escaping (ClientIA) async throws -> String) {
        message = nil
        let c = ia.client(p, cle: cle.isEmpty ? nil : cle.trimmingCharacters(in: .whitespacesAndNewlines))
        tache = Task {
            do { message = try await action(c); echec = false }
            catch is CancellationError { message = L("ia.demande_arretee", "Demande arrêtée."); echec = true }
            catch { message = error.localizedDescription; echec = true }
            tache = nil
        }
    }
    private func actualiser() {
        lancer { c in
            let l = try await c.modeles(); modeles = l
            if !l.isEmpty { manuel = false }
            return l.isEmpty ? L("ia.serveur_repond_mais_annonce_aucun", "Le serveur répond, mais n'annonce aucun modèle.") : L("ia.0_modele_recus", "{0} modèle(s) reçus.", l.count)
        }
    }
    private func tester() {
        let modele = p.modele
        lancer { c in let r = try await c.tester(); if p.modele == modele { p.verifieLe = Date() }; return L("ia.0_repond", "{0} répond", modele) + (r.isEmpty ? "." : " : « \(r.prefix(60)) »") }
    }
    private func enregistrer() {
        if p.modele != depart.modele || p.adresse != depart.adresse || !cle.isEmpty, p.verifieLe == depart.verifieLe { p.verifieLe = nil }
        if p.modele.hasSuffix("cloud") { p.modeleDistant = true }
        do {
            try ia.enregistrer(p, cle: cle.isEmpty ? nil : cle.trimmingCharacters(in: .whitespacesAndNewlines))
            if !p.modele.isEmpty, ia.profils.count == 1, ia.defaut == .regles { ia.choisirDefaut(.profil(p.id)) }
            cle = ""; fermer()
        } catch { message = error.localizedDescription; echec = true }
    }
}
