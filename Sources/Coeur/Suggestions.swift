import Foundation

extension ProgrammeImporte {
    var avecPropositions: ProgrammeImporte { var p = self; p.signalerDoublons(); p.proposerTags(); return p }
}

public enum Suggestions {
    private static let mots: [(String, [String])] = [
        ("Python", ["python", "pytest", "fastapi", "pandas"]),
        ("POO", ["poo", "objet", "objets", "classe", "classes", "heritage", "polymorphisme", "encapsulation"]),
        ("IntelligenceArtificielle", ["ia", "ai", "intelligence artificielle", "llm", "llms", "rag", "prompt", "prompts", "agents"]),
        ("MachineLearning", ["machine learning", "apprentissage automatique", "apprentissage supervise", "scikit learn"]),
        ("DeepLearning", ["deep learning", "apprentissage profond", "reseaux de neurones", "transformers"]),
        ("GestionDeProjet", ["gestion de projet", "projet ia", "cadrer", "planification", "business case"]),
        ("Agile", ["agile", "scrum", "sprint", "kanban"]), ("PMP", ["pmp", "pmbok", "pmi"]), ("SAFe", ["safe", "art", "pi planning"]),
        ("Certification", ["certification", "examen blanc"]), ("Révision", ["revision", "revisions", "revoir"]),
    ]
    public static func tags(pour texte: String) -> [String] {
        let t = " " + texte.normalise + " "
        // « art » et « safe » sont aussi des mots courants : on exige le sigle dans le texte d'origine.
        return mots.filter { nom, m in m.contains { t.contains(" \($0) ") } && (nom != "SAFe" || texte.contains("SAFe") || t.contains(" pi planning ")) }.map(\.0)
    }
}

/// Amélioration proposée pour une formation existante. Chacune est appliquée une par une, après accord.
public struct Proposition: Identifiable, Hashable, Sendable {
    public enum Action: Hashable, Sendable { case fusionner(source: UUID, cible: UUID), tagger(UUID, String), changerType(UUID, TypeElement) }
    public var action: Action, titre: String, raison: String
    public var id: Action { action }
}

public extension Bibliotheque {
    func propositions(_ formation: UUID) -> [Proposition] {
        var r: [Proposition] = [], vus: [String: Element] = [:]
        let tous = descendants(formation)
        for e in tous {
            let ou = e.type == .chapitre || e.type == .module ? "" : (e.parentId?.uuidString ?? "")
            let cle = e.type.rawValue + ou + e.titre.normalise
            if let deja = vus[cle] { r.append(Proposition(action: .fusionner(source: e.id, cible: deja.id), titre: L("suggestions.fusionner_deux_0", "Fusionner les deux « {0} »", e.titre), raison: L("suggestions.meme_titre_meme_type_sessions", "Même titre et même type. Les sessions, les notes et le contenu sont réunis."))) }
            else { vus[cle] = e }
        }
        for e in tous {
            guard let p = e.parentId.flatMap({ elements[$0] }), !e.type.estActivite, p.type.rang >= e.type.rang, let t = TypeElement.allCases.first(where: { $0.rang == p.type.rang + 1 && !$0.estActivite }) else { continue }
            r.append(Proposition(action: .changerType(e.id, t), titre: L("suggestions.0_devient_1", "« {0} » devient {1}", e.titre, t.libelle.lowercased()), raison: L("suggestions.range_element_type_0", "Il est rangé dans un élément de type {0}.", p.type.libelle.lowercased())))
        }
        for e in tous where e.type.rang <= 2 {
            let poses = Set(tags(de: e.id).map(\.nom.normalise))
            for t in Suggestions.tags(pour: e.titre) where !poses.contains(t.normalise) { r.append(Proposition(action: .tagger(e.id, t), titre: L("suggestions.ajouter_0_1", "Ajouter #{0} à « {1} »", t, e.titre), raison: L("commun.apres_mots_titre", "D'après les mots du titre."))) }
        }
        return r
    }
}
public extension Magasin {
    func appliquer(_ p: Proposition) throws {
        switch p.action {
        case .fusionner(let s, let c): try fusionner(s, dans: c)
        case .changerType(let id, let t): if var e = biblio.elements[id] { e.type = t; try enregistrer(e) }
        case .tagger(let id, let nom):
            if !biblio.tags.contains(where: { $0.nom.normalise == nom.normalise }) { try enregistrer(Tag(nom: nom, couleur: "#0F8B8D")) }
            if let t = biblio.tags.first(where: { $0.nom.normalise == nom.normalise }) { try definirTags((biblio.liens[id] ?? []).union([t.id]), sur: id) }
        }
    }
}
