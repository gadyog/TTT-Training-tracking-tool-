import Foundation

public enum Statut: String, Codable, CaseIterable, Identifiable, Sendable {
    case nonCommencee, enCours, enPause, terminee, abandonnee
    public var id: String { rawValue }
    public var libelle: String {
        switch self {
        case .nonCommencee: return L("types.non_commencee", "Non commencée")
        case .enCours: return L("commun.cours", "En cours")
        case .enPause: return L("commun.pause", "En pause")
        case .terminee: return L("types.terminee", "Terminée")
        case .abandonnee: return L("types.abandonnee", "Abandonnée")
        }
    }
}

public enum TypeElement: String, Codable, CaseIterable, Identifiable, Sendable {
    case module, chapitre, sousChapitre, lecon, exercice, travauxPratiques, projet, evaluation
    public var id: String { rawValue }
    public var libelle: String {
        switch self {
        case .module: return L("types.module", "Module")
        case .chapitre: return L("commun.chapitre", "Chapitre")
        case .sousChapitre: return L("types.sous_chapitre", "Sous-chapitre")
        case .lecon: return L("types.lecon", "Leçon")
        case .exercice: return L("types.exercice", "Exercice")
        case .travauxPratiques: return L("types.travaux_pratiques", "Travaux pratiques")
        case .projet: return L("types.projet", "Projet")
        case .evaluation: return L("types.evaluation", "Évaluation")
        }
    }
    /// Rang dans la hiérarchie ; les activités sont toutes au rang le plus bas.
    public var rang: Int {
        switch self {
        case .module: return 1
        case .chapitre: return 2
        case .sousChapitre: return 3
        case .lecon: return 4
        default: return 5
        }
    }
    public var estActivite: Bool { rang == 5 }
    /// « Module 2 : Titre », « 1.3 Titre », ou le titre seul s'il n'y a pas de numéro.
    public static func libelle(_ t: TypeElement, _ numero: String?, _ titre: String) -> String {
        guard let numero, !numero.isEmpty else { return titre }
        return numero.contains(".") ? "\(numero) \(titre)" : "\(t.libelle) \(numero) : \(titre)"
    }
}

public struct Formation: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var titre: String
    public var description = ""
    public var domaine = ""
    public var niveau = ""
    public var objectif = ""
    public var debutPrevu: Date?
    public var finPrevue: Date?
    public var debutReel: Date?
    public var finReelle: Date?
    /// Secondes. Zéro : la durée est la somme des éléments.
    public var dureeEstimee: TimeInterval = 0
    /// Utilisée seulement si la formation n'a aucun élément.
    public var progression: Double = 0
    public var statut: Statut = .nonCommencee
    public var archivee = false
    /// Faux : la formation est seulement rangée dans la bibliothèque, sans suivi pédagogique.
    public var suivie = true
    public var creeLe = Date()
    public init(titre: String) { self.titre = titre }
    /// Suivie et non archivée : elle compte dans les tableaux, le calendrier et les statistiques.
    public var enSuivi: Bool { suivie && !archivee }

    /// Les exports antérieurs à la 1.2 n'ont pas le champ `suivie`.
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id); titre = try c.decode(String.self, forKey: .titre)
        description = try c.decode(String.self, forKey: .description); domaine = try c.decode(String.self, forKey: .domaine)
        niveau = try c.decode(String.self, forKey: .niveau); objectif = try c.decode(String.self, forKey: .objectif)
        debutPrevu = try c.decodeIfPresent(Date.self, forKey: .debutPrevu); finPrevue = try c.decodeIfPresent(Date.self, forKey: .finPrevue)
        debutReel = try c.decodeIfPresent(Date.self, forKey: .debutReel); finReelle = try c.decodeIfPresent(Date.self, forKey: .finReelle)
        dureeEstimee = try c.decode(TimeInterval.self, forKey: .dureeEstimee); progression = try c.decode(Double.self, forKey: .progression)
        statut = try c.decode(Statut.self, forKey: .statut); archivee = try c.decode(Bool.self, forKey: .archivee)
        suivie = try c.decodeIfPresent(Bool.self, forKey: .suivie) ?? true; creeLe = try c.decode(Date.self, forKey: .creeLe)
    }
}

public struct Element: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var formationId: UUID
    public var parentId: UUID?
    public var type: TypeElement
    public var titre: String
    /// Numéro affiché devant le titre ; nil pour les éléments sans numéro.
    public var numero: String?
    public var ordre = 0
    public var debutPrevu: Date?
    public var finPrevue: Date?
    public var debutReel: Date?
    public var finReelle: Date?
    public var dureeEstimee: TimeInterval = 0
    /// De 0 à 1. Ignorée si l'élément a des enfants : elle est alors calculée.
    public var progression: Double = 0
    public var statut: Statut = .nonCommencee
    /// Commentaire sur la progression.
    public var commentaire = ""
    public var fiche = Fiche()
    public init(formationId: UUID, parentId: UUID? = nil, type: TypeElement, titre: String) {
        self.formationId = formationId; self.parentId = parentId; self.type = type; self.titre = titre
    }
    public var libelleComplet: String { TypeElement.libelle(type, numero, titre) }
    /// Tout ce qu'un import n'a pas le droit de changer : l'élément sans sa place, son titre ni sa durée estimée.
    var suivi: Element {
        var e = self
        e.parentId = nil; e.type = .lecon; e.titre = ""; e.numero = nil; e.ordre = 0; e.dureeEstimee = 0
        return e
    }
}

/// Espace personnel d'un élément : notes en Markdown, liens, pièces jointes et tâches.
public struct Fiche: Codable, Hashable, Sendable {
    public struct Lien: Codable, Hashable, Identifiable, Sendable {
        public var id = UUID()
        public var titre: String, adresse: String
        public init(titre: String, adresse: String) { self.titre = titre; self.adresse = adresse }
    }
    /// Le fichier est copié dans le dossier de l'application, sous `Pieces/<id>/<nom>`.
    public struct Piece: Codable, Hashable, Identifiable, Sendable {
        public var id = UUID()
        public var nom: String, taille: Int
        public init(nom: String, taille: Int) { self.nom = nom; self.taille = taille }
    }
    public struct Tache: Codable, Hashable, Identifiable, Sendable {
        public var id = UUID()
        public var texte: String, faite = false
        public init(texte: String) { self.texte = texte }
    }
    public var notes = "", resume = "", difficultes = "", aReviser = "", references = ""
    public var liens: [Lien] = [], pieces: [Piece] = [], taches: [Tache] = []
    public init() {}
    /// Tolère les champs absents, pour relire les données d'autres versions.
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func t(_ k: CodingKeys) throws -> String { try c.decodeIfPresent(String.self, forKey: k) ?? "" }
        notes = try t(.notes); resume = try t(.resume); difficultes = try t(.difficultes); aReviser = try t(.aReviser); references = try t(.references)
        liens = try c.decodeIfPresent([Lien].self, forKey: .liens) ?? []
        pieces = try c.decodeIfPresent([Piece].self, forKey: .pieces) ?? []
        taches = try c.decodeIfPresent([Tache].self, forKey: .taches) ?? []
    }
    public var textes: [String] { [notes, resume, difficultes, aReviser, references] + liens.flatMap { [$0.titre, $0.adresse] } + pieces.map(\.nom) + taches.map(\.texte) }
    public var estVide: Bool { self == Fiche() }
}

/// Une session appartient à un seul élément (ou directement à la formation) :
/// c'est ce qui rend le double comptage impossible.
public struct Session: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var formationId: UUID
    public var elementId: UUID?
    public var debut: Date
    public var duree: TimeInterval
    public var note = ""
    /// Une session planifiée n'entre dans aucun total tant qu'elle n'est pas réalisée.
    public var planifiee = false
    public init(formationId: UUID, elementId: UUID?, debut: Date, duree: TimeInterval, note: String = "", planifiee: Bool = false) {
        self.formationId = formationId; self.elementId = elementId; self.debut = debut
        self.duree = duree; self.note = note; self.planifiee = planifiee
    }
}

public struct Tag: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var nom: String
    public var couleur: String
    public init(nom: String, couleur: String) { self.nom = nom; self.couleur = couleur }

    public static let predefinis: [Tag] = [
        ("Python", "#3776AB"), ("POO", "#8E44AD"), ("IntelligenceArtificielle", "#D6336C"),
        ("MachineLearning", "#0B7285"), ("DeepLearning", "#5F3DC4"), ("GestionDeProjet", "#2B8A3E"),
        ("Agile", "#1098AD"), ("PMP", "#364FC7"), ("SAFe", "#1971C2"), ("Exercice", "#E8590C"),
        ("Projet", "#5C940D"), ("Révision", "#F08C00"), ("Certification", "#A61E4D"),
        ("Prioritaire", "#E03131"), ("Difficile", "#C2255C"), ("ÀRevoir", "#E67700"),
    ].map { Tag(nom: $0.0, couleur: $0.1) }

    /// Nettoie un nom : « # mon tag » devient « monTag » : un tag n'a ni dièse ni espace.
    public static let aRevoir = "ÀRevoir", prioritaire = "Prioritaire"
    public static func nettoyer(_ brut: String) -> String {
        let mots = brut.replacingOccurrences(of: "#", with: "").split(whereSeparator: { $0.isWhitespace })
        guard let premier = mots.first else { return "" }
        return String(premier) + mots.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
    }
}

/// Chronomètre : un seul à la fois, persistant, avec pause.
public struct Chrono: Codable, Equatable, Sendable {
    public var formationId: UUID
    public var elementId: UUID?
    public var debut: Date
    public var accumule: TimeInterval = 0
    public var reprisA: Date?
    /// Dernier signe de vie, pour ne pas compter le temps après un arrêt brutal.
    public var vuA: Date

    public init(formationId: UUID, elementId: UUID?, maintenant: Date = Date()) {
        self.formationId = formationId; self.elementId = elementId
        debut = maintenant; reprisA = maintenant; vuA = maintenant
    }
    public var enMarche: Bool { reprisA != nil }
    public func duree(a maintenant: Date = Date()) -> TimeInterval {
        accumule + (reprisA.map { max(0, maintenant.timeIntervalSince($0)) } ?? 0)
    }
    public mutating func pause(a maintenant: Date = Date()) {
        accumule = duree(a: maintenant); reprisA = nil; vuA = maintenant
    }
    public mutating func reprendre(a maintenant: Date = Date()) {
        guard reprisA == nil else { return }
        reprisA = maintenant; vuA = maintenant
    }
    /// Après un arrêt brutal : on s'arrête au dernier signe de vie.
    public mutating func recuperer() { if enMarche { pause(a: vuA) } }
}
