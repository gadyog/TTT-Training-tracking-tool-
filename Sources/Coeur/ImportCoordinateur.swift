import Foundation

/// Import en cours : tout son état tient dans cette valeur, enregistrée à chaque étape.
/// Après une interruption, on reprend exactement où l'on s'était arrêté.
public struct BrouillonImport: Codable, Identifiable, Sendable {
    public enum Mode: String, Codable, CaseIterable, Sendable {
        case creer, fusionner, preparer
        public var libelle: String { switch self { case .creer: return L("import.creer_formation_2", "Créer une formation"); case .fusionner: return L("import.fusionner_creer_formation", "Fusionner et créer une formation"); case .preparer: return L("import.preparer_documents_uniquement", "Préparer les documents uniquement") } }
        public var explication: String {
            switch self {
            case .creer: return L("import.pdf_analyses_ensemble_originaux_restent", "Les PDF sont analysés ensemble. Les originaux restent dans la bibliothèque, sans fichier fusionné.")
            case .fusionner: return L("import.pdf_reunis_ordre_choisi_seul", "Les PDF sont réunis dans l'ordre choisi en un seul document. Les originaux et le document fusionné sont gardés.")
            case .preparer: return L("import.structure_analysee_rangee_bibliotheque_aucune", "La structure est analysée et rangée dans la bibliothèque. Aucune formation n'est créée pour l'instant.")
            }
        }
    }
    public enum Etape: Int, Codable, CaseIterable, Comparable, Sendable {
        case documents = 1, mode, ia, analyse, apercu, rapport, validation, fin
        public static func < (a: Etape, b: Etape) -> Bool { a.rawValue < b.rawValue }
        public var libelle: String { [L("commun.documents", "Documents"), L("import.mode", "Mode"), L("import.analyse_par", "Analyse par"), L("import.analyse", "Analyse"), L("commun.apercu", "Aperçu"), L("import.modifications", "Modifications"), L("import.validation", "Validation"), L("import.rangement", "Rangement")][rawValue - 1] }
    }
    public enum Moteur: Codable, Hashable, Sendable { case regles, apple, profil(UUID) }
    /// Pages analysées en une fois. Un lot réussi n'est jamais refait à la reprise.
    public struct Lot: Codable, Identifiable, Sendable {
        public var id = UUID()
        public var document: UUID, premiere: Int, derniere: Int
        public var programme: ProgrammeImporte?
        public var suite: Bool
    }

    public var id = UUID()
    public var majLe = Date()
    public var etape: Etape = .documents
    public var mode: Mode = .creer
    /// En mode « préparer », la fusion reste au choix.
    public var fusionnerAussi = false
    public var documents: [UUID] = []
    public var fusion: UUID?
    public var moteur: Moteur = .regles
    public var lots: [Lot] = []
    public var base: ProgrammeImporte?
    public var modifications: [Modification] = []
    /// Mise à jour d'une formation existante plutôt que création.
    public var formationCible: UUID?
    public var reconnus: [UUID: [Origine]] = [:]
    /// Éléments de la formation existante : ils ne peuvent pas être retirés ici.
    public var existants: Set<UUID> = []
    public var prepare = false
    public var nom = ""
    public init(formationCible: UUID? = nil) { self.formationCible = formationCible }

    public var titre: String { resultat?.titre.isEmpty == false ? resultat!.titre : nom.isEmpty ? L("import.import_sans_titre", "Import sans titre") : nom }
    public var veutFusion: Bool { mode == .fusionner || (mode == .preparer && fusionnerAussi) }
    public var resultat: ProgrammeImporte? { base.map { $0.rejouer(modifications).programme } }
    /// Modifications devenues inutiles parce qu'une autre a été refusée.
    public var sansObjet: Set<UUID> { base.map { $0.rejouer(modifications).sansObjet } ?? [] }
    public var enAttente: [Modification] { let s = sansObjet; return modifications.filter { $0.etat == .enAttente && !s.contains($0.id) } }
    public var analyseComplete: Bool { !lots.isEmpty && lots.allSatisfy { $0.programme != nil } }

    // MARK: Documents
    /// Changer la sélection ou son ordre annule l'analyse, qui n'y correspondrait plus.
    public mutating func definir(documents l: [UUID]) {
        guard l != documents else { return }
        documents = l; fusion = nil; oublierAnalyse()
    }
    public mutating func oublierAnalyse() { lots = []; base = nil; modifications = []; reconnus = [:]; existants = []; if etape > .ia { etape = .ia } }

    // MARK: Analyse
    /// Découpe chaque document en lots de pages. `capacite` : nombre de caractères acceptés par le moteur.
    public mutating func decouper(_ pages: [[PageTexte]], capacite: Int) {
        lots = []
        for doc in pages {
            var debut = 0, taille = 0, premier = true
            func fermer(_ fin: Int) {
                guard fin > debut else { return }
                lots.append(Lot(document: doc[debut].origine.document, premiere: doc[debut].origine.page, derniere: doc[fin - 1].origine.page, programme: nil, suite: !premier))
                debut = fin; taille = 0; premier = false
            }
            for (i, p) in doc.enumerated() {
                let t = p.lignes.reduce(0) { $0 + $1.texte.count + $1.retrait + 4 }
                if taille > 0, taille + t > capacite { fermer(i) }
                taille += t
            }
            fermer(doc.count)
        }
    }
    /// Derniers titres connus, donnés à l'IA pour qu'elle rattache la suite.
    public func contexte(avant i: Int) -> [String] {
        guard lots.indices.contains(i), lots[i].suite, i > 0, let p = lots[i - 1].programme else { return [] }
        var r: [String] = [], l = p.noeuds
        while let n = l.last { r.append("\(n.type.rawValue) : \(n.titre)"); l = n.enfants }
        return r
    }

    /// Réunit les lots et prépare la liste des modifications à valider.
    public mutating func conclure(noms: [UUID: String], existant: ProgrammeImporte? = nil) {
        let parties = lots.compactMap { l in l.programme.map { Assemblage.Partie(nom: noms[l.document] ?? L("commun.document", "Document"), programme: $0, suite: l.suite) } }
        let (reunie, liaisons) = Assemblage.reunir(parties)
        if let existant {
            // Les noms et numéros déjà suivis servent de référence ; seuls les ajouts sont normalisés.
            let nouveau = reunie.avec(liaisons.filter { if case .deplacer = $0.action { return true }; return false })
            let c = Comparaison(existant: existant, nouveau: nouveau)
            var b = existant; b.ignorees = nouveau.ignorees
            existants = Set(existant.plat.map(\.noeud.id)); reconnus = c.reconnus
            modifications = c.modifications + Normalisation.proposer(b.avec(c.modifications), sauf: existants)
            base = b
        } else {
            modifications = liaisons
            if reunie.titre.isEmpty, let premier = parties.first {
                modifications.append(Modification(.titre, .titreFormation(premier.nom), original: L("import.aucun_titre_formation_reconnu", "Aucun titre de formation reconnu"), propose: premier.nom, justification: L("import.apres_nom_premier_fichier_vous", "D'après le nom du premier fichier. Vous pouvez l'écrire autrement."), confiance: 0.4))
            }
            modifications += Normalisation.proposer(reunie.avec(modifications))
            base = reunie; existants = []; reconnus = [:]
        }
    }

    // MARK: Décisions
    public mutating func decider(_ id: UUID, _ e: Modification.Etat) { if let i = modifications.firstIndex(where: { $0.id == id }) { modifications[i].etat = e } }
    public mutating func toutAccepter() { for m in enAttente { decider(m.id, .acceptee) } }
    public mutating func remplacer(_ id: UUID, par t: String) { if let i = modifications.firstIndex(where: { $0.id == id }) { modifications[i].remplacer(par: t) } }
    /// Correction faite par l'utilisateur dans l'aperçu : elle rejoint le rapport, déjà acceptée, et reste annulable.
    public mutating func corriger(_ a: ActionStructure) throws {
        guard let p = resultat else { return }
        func dire(_ i: UUID?) -> String { i.flatMap { p.noeud($0)?.libelleComplet } ?? L("import.premier_niveau", "premier niveau") }
        func protege(_ i: UUID) throws {
            let l = [i] + (p.noeud(i).map { ProgrammeImporte(noeuds: $0.enfants).plat.map(\.noeud.id) } ?? [])
            if l.contains(where: existants.contains) { throw ErreurImport(L("import.cet_element_appartient_deja_votre", "Cet élément appartient déjà à votre formation. Une mise à jour ne supprime rien ; faites-le depuis la formation si c'est voulu.")) }
        }
        let nature: Modification.Nature, avant: String, apres: String
        switch a {
        case .titreFormation(let t): nature = .titre; avant = p.titre; apres = t
        case .renommer(let i, let t): nature = .titre; avant = dire(i); apres = t
        case .typer(let i, let t): nature = .niveau; avant = "\(p.noeud(i)?.type.libelle ?? "") : \(p.noeud(i)?.titre ?? "")"; apres = t.libelle
        case .numeroter(let i, let n): nature = .numero; avant = dire(i); apres = n ?? L("import.sans_numero", "Sans numéro")
        case .deplacer(let i, let s, _): nature = .rattachement; avant = L("import.0_sous_1", "{0}, sous {1}", dire(i), dire(p.parent(i))); apres = L("commun.sous_0_2", "Sous {0}", dire(s))
        case .retirer(let i, let garder): if garder { if existants.contains(i) { try protege(i) } } else { try protege(i) }; nature = .retrait; avant = dire(i); apres = L("import.retire_son_texte_reste_lignes", "Retiré ; son texte reste dans les lignes laissées de côté")
        case .ajouter(let n, let s, _): nature = .ajout; avant = n.original ?? ""; apres = L("import.0_1_sous_2", "{0} : {1}, sous {2}", n.type.libelle, n.titre, dire(s))
        case .fusionner(let i, let c): try protege(i); nature = .doublon; avant = dire(i); apres = L("import.reuni_0", "Réuni avec {0}", dire(c))
        case .encadrer(let n, _): nature = .rattachement; avant = L("import.elements_voisins", "Éléments voisins"); apres = n.libelleComplet
        case .tags(let i, let t): nature = .tags; avant = (i.map { p.noeud($0)?.tags ?? [] } ?? p.tags).map { "#" + $0 }.joined(separator: " "); apres = t.map { "#" + $0 }.joined(separator: " ")
        case .duree(let i, let d): nature = .duree; avant = dire(i); apres = Duree.texte(d)
        case .confirmer(let i): nature = .incertain; avant = dire(i); apres = L("import.garde", "Gardé")
        }
        modifications.append(Modification(nature, a, origine: a.cible.flatMap { p.noeud($0)?.origines.first }, original: avant, propose: apres, justification: L("import.correction_manuelle", "Correction manuelle."), auteur: .utilisateur, etat: .acceptee))
    }

    // MARK: Validation finale
    /// Raisons qui empêchent d'enregistrer. Vide : tout est en ordre.
    public func blocages(_ docs: [DocumentSource]) -> [String] {
        guard let p = resultat else { return [L("import.analyse_terminee_2", "L'analyse n'est pas terminée.")] }
        var r: [String] = []
        let n = enAttente.count
        if n > 0 { r.append(n > 1 ? L("import.0_modifications_sans_decision", "{0} modifications sans décision.", n) : L("import.1_modification_sans_decision", "1 modification sans décision.")) }
        if p.nombre == 0 { r.append(L("import.aucun_chapitre_structure", "Aucun chapitre dans la structure.")) }
        r += ValidateurSchema.controler(schema(docs)).filter { $0.gravite == .erreur }.map(\.description)
        return r
    }
    public func schema(_ docs: [DocumentSource]) -> SchemaFormation {
        let ids = documents + [fusion].compactMap { $0 }
        // Une mise à jour cite aussi les documents déjà rattachés à la formation.
        let cites = Set((resultat?.plat ?? []).flatMap { $0.noeud.origines.map(\.document) })
        return SchemaFormation(resultat ?? ProgrammeImporte(), documents: docs.filter { ids.contains($0.id) || cites.contains($0.id) })
    }
}

public extension ProgrammeImporte {
    /// Comme `avec`, en signalant les modifications qui n'ont plus d'objet.
    func rejouer(_ l: [Modification]) -> (programme: ProgrammeImporte, sansObjet: Set<UUID>) {
        var p = self, vides = Set<UUID>(), connus = Set(plat.map(\.noeud.id))
        for m in l {
            switch m.action {
            case .titreFormation, .tags(nil, _): break
            case .ajouter(let n, let s, _): if let s, !connus.contains(s) { vides.insert(m.id); continue }; if m.etat != .refusee { connus.formUnion(ProgrammeImporte(noeuds: [n]).plat.map(\.noeud.id)) }
            case .encadrer(let n, let c): if !c.contains(where: connus.contains) { vides.insert(m.id); continue }; if m.etat != .refusee { connus.insert(n.id) }
            case .deplacer(let i, let s, _): if !connus.contains(i) || (s != nil && !connus.contains(s!)) { vides.insert(m.id); continue }
            case .fusionner(let i, let c): if !connus.contains(i) || !connus.contains(c) { vides.insert(m.id); continue }; if m.etat != .refusee { connus.remove(i) }
            default: if let c = m.action.cible, !connus.contains(c) { vides.insert(m.id); continue }
            }
            if m.etat != .refusee { p.appliquer(m.action) } else if case .confirmer(let i) = m.action { p.appliquer(.retirer(i, garderContenu: true)); connus.remove(i) }
            if case .retirer = m.action, m.etat != .refusee { connus = Set(p.plat.map(\.noeud.id)) }
        }
        return (p, vides)
    }
}

public extension Magasin {
    /// Dernière étape : crée la formation, met à jour l'existante, ou range la préparation. Renvoie la formation concernée.
    @discardableResult
    func terminer(_ b: BrouillonImport, suivie: Bool) throws -> UUID? {
        let bloc = b.blocages(biblio.documents)
        guard bloc.isEmpty, let p = b.resultat else { throw ErreurBase(message: bloc.joined(separator: " ")) }
        let docs = b.documents + [b.fusion].compactMap { $0 }
        let acceptees = b.modifications.filter { $0.etat == .acceptee }.count, refusees = b.modifications.filter { $0.etat == .refusee }.count
        let h = EntreeHistorique(formationId: b.formationCible ?? UUID(), action: b.formationCible == nil ? L("import.import", "Import") : L("import.mise_jour", "Mise à jour"),
            resume: L("import.0_document_1_elements_2", "{0} document(s), {1} éléments, {2} modifications acceptées, {3} refusées.", b.documents.count, p.nombre, acceptees, refusees), modifications: b.modifications, avant: b.base)
        if let cible = b.formationCible {
            try mettreAJour(cible, avec: p, documents: docs, reconnus: b.reconnus, historique: h, brouillon: b.id)
            return cible
        }
        return try ajouter(p, suivie: suivie, documents: docs, historique: h, brouillon: b.id)
    }
}
