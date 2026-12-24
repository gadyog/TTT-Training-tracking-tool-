import Foundation

/// Élément détecté, modifiable dans la prévisualisation avant l'import.
public struct NoeudImport: Identifiable, Hashable, Codable, Sendable {
    public var id = UUID()
    public var type: TypeElement
    public var titre: String
    public var duree: TimeInterval = 0
    /// Raison du doute ; nil si la détection est sûre ou validée.
    public var doute: String?
    public var tags: [String] = []
    /// Numéro affiché (« 2 », « 1.3 »), distinct du titre.
    public var numero: String?
    /// Ligne du document telle qu'elle est écrite, et pages où l'élément figure.
    public var original: String?
    public var origines: [Origine] = []
    public var enfants: [NoeudImport] = []
    public var libelleComplet: String { TypeElement.libelle(type, numero, titre) }
    public init(type: TypeElement, titre: String, duree: TimeInterval = 0, doute: String? = nil, enfants: [NoeudImport] = []) {
        self.type = type; self.titre = titre; self.duree = duree; self.doute = doute; self.enfants = enfants
    }
    /// Pour OutlineGroup et List(children:).
    public var enfantsOuNil: [NoeudImport]? { enfants.isEmpty ? nil : enfants }
}

/// Ligne non retenue dans la structure, gardée avec sa provenance.
public struct LigneIgnoree: Hashable, Codable, Sendable {
    public var texte: String, origine: Origine?
    public init(_ texte: String, _ origine: Origine? = nil) { self.texte = texte; self.origine = origine }
}

public struct ProgrammeImporte: Equatable, Codable, Sendable {
    public var titre = ""
    public var description = "", domaine = "", niveau = "", objectif = ""
    public var duree: TimeInterval = 0
    /// Tags proposés, que l'utilisateur garde ou retire avant l'import.
    public var tags: [String] = []
    public var noeuds: [NoeudImport] = []
    /// Lignes laissées de côté, pour que rien ne disparaisse en silence.
    public var ignorees: [LigneIgnoree] = []
    public init(titre: String = "", noeuds: [NoeudImport] = []) { self.titre = titre; self.noeuds = noeuds }

    // MARK: Lecture
    public var plat: [(noeud: NoeudImport, niveau: Int)] {
        func voir(_ n: [NoeudImport], _ k: Int) -> [(NoeudImport, Int)] { n.flatMap { [($0, k)] + voir($0.enfants, k + 1) } }
        return voir(noeuds, 0)
    }
    public var nombre: Int { plat.count }
    public var doutes: [NoeudImport] { plat.map(\.noeud).filter { $0.doute != nil } }
    public func noeud(_ id: UUID) -> NoeudImport? { plat.first { $0.noeud.id == id }?.noeud }

    // MARK: Corrections
    /// Donne accès à la fratrie qui contient `id`, avec sa position.
    @discardableResult
    static func fratrie<R>(_ l: inout [NoeudImport], _ id: UUID, _ f: (inout [NoeudImport], Int) -> R) -> R? {
        if let i = l.firstIndex(where: { $0.id == id }) { return f(&l, i) }
        for i in l.indices { if let r = fratrie(&l[i].enfants, id, f) { return r } }
        return nil
    }
    public mutating func modifier(_ id: UUID, _ f: (inout NoeudImport) -> Void) { Self.fratrie(&noeuds, id) { l, i in f(&l[i]) } }
    public mutating func valider(_ id: UUID) { modifier(id) { $0.doute = nil } }
    public mutating func toutValider() { for d in doutes { valider(d.id) } }
    /// Retire l'élément. Ses enfants remontent d'un niveau si `garderEnfants`.
    public mutating func supprimer(_ id: UUID, garderEnfants: Bool = false) {
        Self.fratrie(&noeuds, id) { l, i in let n = l.remove(at: i); if garderEnfants { l.insert(contentsOf: n.enfants, at: i) } }
    }
    public mutating func monter(_ id: UUID) { Self.fratrie(&noeuds, id) { l, i in if i > 0 { l.swapAt(i, i - 1) } } }
    public mutating func descendre(_ id: UUID) { Self.fratrie(&noeuds, id) { l, i in if i + 1 < l.count { l.swapAt(i, i + 1) } } }
    /// Devient le dernier enfant de l'élément qui le précède.
    public mutating func imbriquer(_ id: UUID) {
        Self.fratrie(&noeuds, id) { l, i in guard i > 0 else { return }; let n = l.remove(at: i); l[i - 1].enfants.append(n) }
    }
    /// Sort de son parent et se place juste après lui.
    public mutating func desimbriquer(_ id: UUID) {
        func f(_ l: inout [NoeudImport]) -> Bool {
            for i in l.indices {
                if let j = l[i].enfants.firstIndex(where: { $0.id == id }) { let n = l[i].enfants.remove(at: j); l.insert(n, at: i + 1); return true }
                if f(&l[i].enfants) { return true }
            }
            return false
        }
        _ = f(&noeuds)
    }
    /// Fusionne avec l'élément qui précède au même niveau : titres réunis, durées additionnées, enfants regroupés.
    public mutating func fusionnerAvecPrecedent(_ id: UUID) {
        Self.fratrie(&noeuds, id) { l, i in
            guard i > 0 else { return }
            let n = l.remove(at: i)
            if l[i - 1].titre.normalise != n.titre.normalise { l[i - 1].titre += " / " + n.titre }
            l[i - 1].duree += n.duree; l[i - 1].enfants += n.enfants
        }
    }
    /// Glisser-déposer : place l'élément à la fin des enfants de `cible`.
    public mutating func deplacer(_ id: UUID, dans cible: UUID) {
        guard id != cible, let n = noeud(id), !ProgrammeImporte(noeuds: n.enfants).plat.contains(where: { $0.noeud.id == cible }), noeud(cible) != nil else { return }
        supprimer(id); modifier(cible) { $0.enfants.append(n) }
    }
    public mutating func ajouter(_ n: NoeudImport, apres id: UUID?) {
        if let id, Self.fratrie(&noeuds, id, { l, i in l.insert(n, at: i + 1) }) != nil { return }
        noeuds.append(n)
    }
    /// Reprend une ligne laissée de côté.
    public mutating func reprendre(ligne i: Int, apres id: UUID?) {
        guard ignorees.indices.contains(i) else { return }
        let l = ignorees.remove(at: i)
        var n = NoeudImport(type: id.flatMap { noeud($0)?.type } ?? .lecon, titre: l.texte)
        n.original = l.texte; n.origines = l.origine.map { [$0] } ?? []
        ajouter(n, apres: id)
    }

    // MARK: Propositions
    /// Signale les doublons probables : même titre et même type sous le même parent, ou deux chapitres du même nom.
    public mutating func signalerDoublons() {
        var chapitres = Set<String>()
        func voir(_ l: inout [NoeudImport]) {
            var vus = Set<String>()
            for i in l.indices {
                let cle = l[i].type.rawValue + l[i].titre.normalise
                let double = !vus.insert(cle).inserted || (l[i].type == .chapitre && !chapitres.insert(cle).inserted)
                if double, l[i].doute == nil { l[i].doute = L("analyse.doublon_possible_titre_existe_deja", "Doublon possible : ce titre existe déjà") }
                voir(&l[i].enfants)
            }
        }
        voir(&noeuds)
    }
    /// Propose des tags d'après les mots du programme. Rien n'est appliqué sans validation.
    public mutating func proposerTags() {
        if tags.isEmpty { tags = Suggestions.tags(pour: ([titre, domaine, objectif, description] + noeuds.map(\.titre)).joined(separator: " ")) }
        func voir(_ l: inout [NoeudImport]) {
            for i in l.indices {
                if l[i].tags.isEmpty, l[i].type.rang <= 2 || l[i].type.estActivite {
                    l[i].tags = Suggestions.tags(pour: l[i].titre) + (l[i].type == .exercice ? ["Exercice"] : l[i].type == .projet ? ["Projet"] : [])
                    l[i].tags = Array(NSOrderedSet(array: l[i].tags)) as? [String] ?? []
                }
                voir(&l[i].enfants)
            }
        }
        voir(&noeuds)
    }
    public mutating func retirerTags() {
        tags = []
        func voir(_ l: inout [NoeudImport]) { for i in l.indices { l[i].tags = []; voir(&l[i].enfants) } }
        voir(&noeuds)
    }
}
