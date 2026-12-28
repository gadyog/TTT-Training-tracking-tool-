import Foundation

/// Dessins proposés pour une marque. Les mêmes que dans la version Linux.
public enum SymboleMarque: String, Codable, CaseIterable, Identifiable, Sendable {
    case drapeau, sensInterdit, etoile, question, alerte, signet, idee, revoir
    public var id: String { rawValue }
}

/// Une marque à poser sur une partie d'une formation. Elle se voit et se cherche, mais ne change ni le statut ni la progression.
public struct Marque: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID().uuidString
    public var nom: String
    public var symbole: SymboleMarque
    public var couleur: String
    public init(nom: String, symbole: SymboleMarque, couleur: String) { self.nom = nom; self.symbole = symbole; self.couleur = couleur }

    public static let maximum = 30, longueur = 40
    /// Toujours là, avec un nom traduit : drapeau jaune et sens interdit.
    public static var deBase: [Marque] {
        var a = Marque(nom: L("marques.important", "Important"), symbole: .drapeau, couleur: "#F2B705"); a.id = "important"
        var b = Marque(nom: L("marques.non_applicable", "Non applicable actuellement"), symbole: .sensInterdit, couleur: "#D92D20"); b.id = "nonApplicable"
        return [a, b]
    }
}

/// Les marques de l'utilisateur, et celles que porte chaque élément.
struct Marquage: Codable, Sendable {
    static let cle = "marques"
    var siennes: [Marque] = []
    /// Identifiant d'un élément -> identifiants de marques.
    var posees: [String: Set<String>] = [:]

    func sur(_ element: UUID) -> Set<String> { posees[element.uuidString] ?? [] }
    mutating func poser(_ m: Set<String>, sur element: UUID) { posees[element.uuidString] = m.isEmpty ? nil : m }
}

extension Bibliotheque {
    /// Les deux marques de base, puis celles de l'utilisateur, dans leur ordre de création.
    public var marques: [Marque] { Marque.deBase + marquage.siennes }
    public var marquesPersonnelles: [Marque] { marquage.siennes }
    public func marques(de element: UUID) -> [Marque] {
        let m = marquage.sur(element)
        return m.isEmpty ? [] : marques.filter { m.contains($0.id) }
    }
    /// Celles que porte au moins un élément de la formation.
    public func marquesPosees(_ formation: UUID) -> [Marque] {
        let m = descendants(formation).reduce(into: Set<String>()) { $0.formUnion(marquage.sur($1.id)) }
        return marques.filter { m.contains($0.id) }
    }
    /// Les éléments qui portent cette marque, avec ceux qui les contiennent.
    public func marques(_ marque: String, dans formation: UUID) -> Set<UUID> {
        descendants(formation).filter { marquage.sur($0.id).contains(marque) }.reduce(into: Set()) { $0.formUnion(chemin($1.id).map(\.id)) }
    }
}

extension Magasin {
    /// Pose la marque, ou la retire si l'élément la porte déjà.
    public func basculer(marque: String, sur element: UUID) throws {
        guard biblio.elements[element] != nil else { throw ErreurBase(message: L("donnees.element_introuvable", "élément introuvable.")) }
        guard biblio.marques.contains(where: { $0.id == marque }) else { throw ErreurBase(message: L("marques.introuvable", "marque introuvable.")) }
        var m = biblio.marquage
        m.poser(m.sur(element).symmetricDifference([marque]), sur: element)
        try ecrire(m)
    }
    /// Ajoute une marque, ou remplace celle qui a le même identifiant.
    public func enregistrer(_ marque: Marque) throws {
        var m = biblio.marquage, x = marque
        x.nom = x.nom.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !x.nom.isEmpty else { throw ErreurBase(message: L("marques.vide", "donnez un nom à la marque.")) }
        guard x.nom.count <= Marque.longueur else { throw ErreurBase(message: L("marques.trop_longue", "le nom d'une marque a 40 caractères au plus.")) }
        guard !biblio.marques.contains(where: { $0.id != x.id && $0.nom.lowercased() == x.nom.lowercased() }) else { throw ErreurBase(message: L("marques.existe", "une autre marque porte déjà ce nom.")) }
        guard !Marque.deBase.contains(where: { $0.id == x.id }) else { throw ErreurBase(message: L("marques.introuvable", "marque introuvable.")) }
        if let i = m.siennes.firstIndex(where: { $0.id == x.id }) { m.siennes[i] = x }
        else {
            guard m.siennes.count < Marque.maximum else { throw ErreurBase(message: L("marques.trop", "vous avez atteint 30 marques. Supprimez-en une avant d'en créer une autre.")) }
            m.siennes.append(x)
        }
        try ecrire(m)
    }
    /// Les parties qui la portaient restent.
    public func supprimer(marque id: String) throws {
        var m = biblio.marquage
        guard m.siennes.contains(where: { $0.id == id }) else { throw ErreurBase(message: L("marques.introuvable", "marque introuvable.")) }
        m.siennes.removeAll { $0.id == id }
        m.posees = m.posees.mapValues { $0.subtracting([id]) }.filter { !$0.value.isEmpty }
        try ecrire(m)
    }
}
