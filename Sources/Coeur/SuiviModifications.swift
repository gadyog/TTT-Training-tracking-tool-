import Foundation

/// Modification élémentaire d'une structure. Chaque action vise des identifiants stables :
/// on peut donc rejouer la liste après en avoir refusé une.
public enum ActionStructure: Codable, Hashable, Sendable {
    case titreFormation(String)
    case renommer(UUID, String)
    case typer(UUID, TypeElement)
    case numeroter(UUID, String?)
    case deplacer(UUID, sous: UUID?, position: Int)
    case retirer(UUID, garderContenu: Bool)
    case ajouter(NoeudImport, sous: UUID?, position: Int)
    case fusionner(UUID, dans: UUID)
    /// Réunit des éléments voisins sous un nouveau parent.
    case encadrer(NoeudImport, contenu: [UUID])
    /// nil : tags de la formation.
    case tags(UUID?, [String])
    case duree(UUID, TimeInterval)
    /// Garde un élément incertain ; le refus le retire en conservant son texte et son contenu.
    case confirmer(UUID)

    /// Élément concerné, pour le montrer dans l'arborescence.
    public var cible: UUID? {
        switch self {
        case .titreFormation: return nil
        case .renommer(let i, _), .typer(let i, _), .numeroter(let i, _), .deplacer(let i, _, _), .retirer(let i, _), .fusionner(let i, _), .duree(let i, _), .confirmer(let i): return i
        case .ajouter(let n, _, _), .encadrer(let n, _): return n.id
        case .tags(let i, _): return i
        }
    }
}

public struct Modification: Codable, Hashable, Identifiable, Sendable {
    public enum Nature: String, Codable, CaseIterable, Sendable {
        case titre, numero, niveau, rattachement, doublon, tags, duree, ajout, retrait, incertain
        public var libelle: String {
            switch self {
            case .titre: return L("commun.titre", "Titre")
            case .numero: return L("modifications.numerotation", "Numérotation")
            case .niveau: return L("commun.niveau", "Niveau")
            case .rattachement: return L("modifications.rattachement", "Rattachement")
            case .doublon: return L("modifications.doublon", "Doublon")
            case .tags: return L("commun.tags", "Tags")
            case .duree: return L("commun.duree", "Durée")
            case .ajout: return L("modifications.ajout", "Ajout")
            case .retrait: return L("modifications.retrait", "Retrait")
            case .incertain: return L("modifications.element_incertain", "Élément incertain")
            }
        }
    }
    public enum Etat: String, Codable, Sendable { case enAttente, acceptee, refusee }
    public enum Auteur: String, Codable, Sendable {
        case regles, ia, utilisateur
        public var libelle: String { switch self { case .regles: return L("modifications.regle_locale", "Règle locale"); case .ia: return "IA"; case .utilisateur: return L("modifications.vous", "Vous") } }
    }
    public var id = UUID()
    public var nature: Nature
    public var action: ActionStructure
    public var origine: Origine?
    public var original: String
    public var propose: String
    public var justification: String
    /// De 0 à 1 ; nil quand aucune estimation honnête n'existe.
    public var confiance: Double?
    public var etat: Etat = .enAttente
    public var auteur: Auteur = .regles
    public init(_ nature: Nature, _ action: ActionStructure, origine: Origine? = nil, original: String, propose: String, justification: String, confiance: Double? = nil, auteur: Auteur = .regles, etat: Etat = .enAttente) {
        self.nature = nature; self.action = action; self.origine = origine; self.original = original; self.propose = propose
        self.justification = justification; self.confiance = confiance; self.auteur = auteur; self.etat = etat
    }
    /// Contenu proposé modifiable à la main (titre, numéro, tags).
    public var texteModifiable: String? {
        switch action {
        case .titreFormation(let t), .renommer(_, let t): return t
        case .numeroter(_, let n): return n ?? ""
        case .tags(_, let l): return l.joined(separator: ", ")
        case .ajouter(let n, _, _), .encadrer(let n, _): return n.titre
        default: return nil
        }
    }
    /// Remplace le contenu proposé par celui de l'utilisateur, et vaut acceptation.
    public mutating func remplacer(par brut: String) {
        let t = brut.trimmingCharacters(in: .whitespacesAndNewlines)
        switch action {
        case .titreFormation: guard !t.isEmpty else { return }; action = .titreFormation(t)
        case .renommer(let i, _): guard !t.isEmpty else { return }; action = .renommer(i, t)
        case .numeroter(let i, _): action = .numeroter(i, t.isEmpty ? nil : t)
        case .tags(let i, _): action = .tags(i, t.components(separatedBy: CharacterSet(charactersIn: ",;")).map(Tag.nettoyer).filter { !$0.isEmpty })
        case .ajouter(var n, let p, let k): guard !t.isEmpty else { return }; n.titre = t; action = .ajouter(n, sous: p, position: k)
        case .encadrer(var n, let c): guard !t.isEmpty else { return }; n.titre = t; action = .encadrer(n, contenu: c)
        default: return
        }
        propose = t; auteur = .utilisateur; etat = .acceptee
    }
}

public extension ProgrammeImporte {
    func parent(_ id: UUID) -> UUID? { plat.first { $0.noeud.enfants.contains { $0.id == id } }?.noeud.id }
    func position(_ id: UUID) -> Int? { (parent(id).flatMap { noeud($0)?.enfants } ?? noeuds).firstIndex { $0.id == id } }
    func contient(_ id: UUID, sous ancetre: UUID) -> Bool { noeud(ancetre).map { ProgrammeImporte(noeuds: $0.enfants).noeud(id) != nil } ?? false }

    mutating func inserer(_ n: NoeudImport, sous parent: UUID?, position: Int) {
        guard noeud(n.id) == nil else { return }
        if let parent, noeud(parent) != nil { modifier(parent) { $0.enfants.insert(n, at: min(max(0, position), $0.enfants.count)) } }
        else { noeuds.insert(n, at: min(max(0, position), noeuds.count)) }
    }

    /// Applique une action. Une action devenue sans objet (élément retiré entre-temps) est sans effet.
    mutating func appliquer(_ a: ActionStructure) {
        switch a {
        case .titreFormation(let t): titre = t
        case .renommer(let i, let t): modifier(i) { $0.titre = t }
        case .typer(let i, let t): modifier(i) { $0.type = t }
        case .numeroter(let i, let n): modifier(i) { $0.numero = n }
        case .duree(let i, let d): modifier(i) { $0.duree = d }
        case .confirmer(let i): modifier(i) { $0.doute = nil }
        case .tags(let i, let t): if let i { modifier(i) { $0.tags = t } } else { tags = t }
        case .deplacer(let i, let p, let k):
            guard let n = noeud(i), p != i, p == nil || (noeud(p!) != nil && !contient(p!, sous: i)) else { return }
            supprimer(i); inserer(n, sous: p, position: k)
        case .retirer(let i, let garder):
            guard let n = noeud(i) else { return }
            // Le texte retiré rejoint les lignes laissées de côté : il reste consultable.
            for x in [n] + (garder ? [] : ProgrammeImporte(noeuds: n.enfants).plat.map(\.noeud)) { ignorees.append(LigneIgnoree(x.original ?? x.titre, x.origines.first)) }
            supprimer(i, garderEnfants: garder)
        case .ajouter(let n, let p, let k): inserer(n, sous: p, position: k)
        case .fusionner(let s, let c):
            guard s != c, let n = noeud(s), noeud(c) != nil, !contient(c, sous: s) else { return }
            supprimer(s)
            modifier(c) { x in
                x.enfants += n.enfants
                x.origines += n.origines.filter { !x.origines.contains($0) }
                if x.duree == 0 { x.duree = n.duree }
                x.tags += n.tags.filter { !x.tags.contains($0) }
            }
        case .encadrer(var n, let ids):
            let presents = ids.compactMap(noeud), place = presents.first.flatMap { position($0.id) }
            guard let place, let premier = presents.first else { return }
            let p = parent(premier.id)
            for x in presents { supprimer(x.id) }
            n.enfants = presents + n.enfants
            inserer(n, sous: p, position: place)
        }
    }

    /// Structure obtenue en rejouant les modifications. Les refusées sont ignorées,
    /// sauf un élément incertain refusé, qui est retiré.
    func avec(_ modifications: [Modification]) -> ProgrammeImporte {
        var p = self
        for m in modifications {
            if m.etat != .refusee { p.appliquer(m.action) }
            else if case .confirmer(let i) = m.action { p.appliquer(.retirer(i, garderContenu: true)) }
        }
        return p
    }
}
