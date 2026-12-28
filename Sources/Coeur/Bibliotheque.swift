import Foundation

/// Chiffres consolidés d'un élément ou d'une formation.
public struct Synthese: Equatable, Sendable {
    public var temps: TimeInterval = 0
    public var tempsDirect: TimeInterval = 0
    public var nbSessions = 0
    public var premiere: Date?
    public var derniere: Date?
    public var estimee: TimeInterval = 0
    public var restante: TimeInterval = 0
    public var progression: Double = 0
    public init() {}
}

/// Photographie en mémoire de toutes les données, avec ses index et ses calculs.
public struct Bibliotheque: Sendable {
    public internal(set) var formations: [Formation] = []
    public internal(set) var elements: [UUID: Element] = [:]
    public internal(set) var sessions: [Session] = []
    public internal(set) var tags: [Tag] = []
    /// Identifiant d'une formation ou d'un élément -> tags.
    public internal(set) var liens: [UUID: Set<UUID>] = [:]

    /// Documents de la bibliothèque, leurs formations, et l'origine de chaque élément.
    public internal(set) var documents: [DocumentSource] = []
    public internal(set) var rattachements: [UUID: [UUID]] = [:]
    var sourcesPar: [UUID: [SourceElement]] = [:]
    var marquage = Marquage()

    private var enfantsPar: [UUID: [Element]] = [:]
    private var syntheses: [UUID: Synthese] = [:]
    private var directes: [UUID: [Session]] = [:]
    public init() {}

    // MARK: Accès
    public func document(_ id: UUID) -> DocumentSource? { documents.first { $0.id == id } }
    public func documents(de formation: UUID) -> [DocumentSource] { (rattachements[formation] ?? []).compactMap(document) }
    public func sources(de element: UUID) -> [SourceElement] { sourcesPar[element] ?? [] }
    /// Formations suivies : celles des tableaux, du calendrier et des sessions.
    public var enSuivi: [Formation] { formations.filter(\.enSuivi) }
    public func formation(_ id: UUID?) -> Formation? { id.flatMap { i in formations.first { $0.id == i } } }
    /// Enfants d'un élément, ou éléments racines d'une formation.
    public func enfants(_ id: UUID) -> [Element] { enfantsPar[id] ?? [] }
    public func synthese(_ id: UUID) -> Synthese { syntheses[id] ?? Synthese() }
    public func descendants(_ id: UUID) -> [Element] { enfants(id).flatMap { [$0] + descendants($0.id) } }
    public func tags(de id: UUID) -> [Tag] { let l = liens[id] ?? []; return tags.filter { l.contains($0.id) } }
    public var realisees: [Session] { sessions.filter { !$0.planifiee } }
    /// Sessions saisies directement ici, de la plus récente à la plus ancienne.
    public func sessionsDirectes(_ id: UUID) -> [Session] { directes[id] ?? [] }
    /// Sessions de l'élément (ou de la formation) et de tout ce qu'il contient.
    public func sessionsTotales(_ id: UUID) -> [Session] {
        ([id] + descendants(id).map(\.id)).flatMap(sessionsDirectes).sorted { $0.debut > $1.debut }
    }
    public func nom(formation: UUID, element: UUID?) -> String {
        element.flatMap { elements[$0]?.titre } ?? self.formation(formation)?.titre ?? L("donnees.element_supprime", "Élément supprimé")
    }
    public func chemin(_ id: UUID) -> [Element] {
        var r: [Element] = [], e = elements[id]
        while let x = e { r.insert(x, at: 0); e = x.parentId.flatMap { elements[$0] } }
        return r
    }

    // MARK: Retards et échéances
    public func enRetard(_ e: Element, le jour: Date = Date()) -> Bool { Self.retard(e.finPrevue, e.statut, jour) }
    public func enRetard(_ f: Formation, le jour: Date = Date()) -> Bool { f.enSuivi && Self.retard(f.finPrevue, f.statut, jour) }
    /// En retard à partir du lendemain de la date prévue.
    static func retard(_ fin: Date?, _ s: Statut, _ jour: Date) -> Bool {
        guard let fin, s != .terminee, s != .abandonnee else { return false }
        return Calendar.francais.startOfDay(for: fin) < Calendar.francais.startOfDay(for: jour)
    }
    /// Une formation archivée, terminée ou abandonnée ne produit plus ni alerte ni échéance.
    var suivies: Set<UUID> {
        Set(formations.filter { $0.enSuivi && $0.statut != .abandonnee && $0.statut != .terminee }.map(\.id))
    }
    public func retards(le jour: Date = Date()) -> [Element] {
        let ok = suivies
        return elements.values.filter { ok.contains($0.formationId) && enRetard($0, le: jour) }.sorted { ($0.finPrevue!, $0.titre) < ($1.finPrevue!, $1.titre) }
    }
    public func echeances(apres jour: Date = Date()) -> [Element] {
        let ok = suivies, debut = Calendar.francais.startOfDay(for: jour)
        return elements.values.filter { e in
            guard let f = e.finPrevue, ok.contains(e.formationId) else { return false }
            return f >= debut && e.statut != .terminee && e.statut != .abandonnee
        }.sorted { ($0.finPrevue!, $0.titre) < ($1.finPrevue!, $1.titre) }
    }

    // MARK: Statistiques
    public func temps(depuis: Date? = nil, avant: Date? = nil, formation: UUID? = nil) -> TimeInterval {
        realisees.filter { (depuis == nil || $0.debut >= depuis!) && (avant == nil || $0.debut < avant!) && (formation == nil || $0.formationId == formation) }
            .reduce(0) { $0 + $1.duree }
    }
    public func tempsParJour() -> [Date: TimeInterval] {
        realisees.reduce(into: [:]) { $0[Calendar.francais.startOfDay(for: $1.debut), default: 0] += $1.duree }
    }
    /// Les dernières semaines, y compris celles sans travail.
    public func tempsParSemaine(nombre: Int, jusque: Date = Date()) -> [(semaine: Date, temps: TimeInterval)] {
        let c = Calendar.francais
        let totaux = realisees.reduce(into: [Date: TimeInterval]()) { $0[c.semaine($1.debut), default: 0] += $1.duree }
        return (0..<nombre).reversed().compactMap { i in
            c.date(byAdding: .weekOfYear, value: -i, to: c.semaine(jusque)).map { d in let s = c.semaine(d); return (s, totaux[s] ?? 0) }
        }
    }
    /// Moyenne des formations non archivées ni abandonnées, pondérée par la durée estimée si toutes en ont une.
    public var progressionGlobale: Double {
        let f = formations.filter { $0.enSuivi && $0.statut != .abandonnee }.map { synthese($0.id) }
        return Self.moyenne(f.map { ($0.progression, $0.estimee) })
    }
    /// Temps des sessions dont l'élément, un de ses parents ou la formation porte le tag. Chaque session compte une fois par tag.
    public func temps(tag: UUID) -> TimeInterval {
        realisees.reduce(0) { t, s in
            var ids = [s.formationId]
            if let e = s.elementId { ids += chemin(e).map(\.id) }
            return ids.contains { liens[$0]?.contains(tag) == true } ? t + s.duree : t
        }
    }
    public func cibles(tag: UUID) -> (formations: [Formation], elements: [Element]) {
        (formations.filter { liens[$0.id]?.contains(tag) == true },
         elements.values.filter { liens[$0.id]?.contains(tag) == true }.sorted { $0.titre < $1.titre })
    }

    static func moyenne(_ v: [(valeur: Double, poids: Double)]) -> Double {
        guard !v.isEmpty else { return 0 }
        let pondere = v.allSatisfy { $0.poids > 0 }
        let total = pondere ? v.reduce(0) { $0 + $1.poids } : Double(v.count)
        return v.reduce(0) { $0 + $1.valeur * (pondere ? $1.poids : 1) } / total
    }

    // MARK: Calcul des index, en un seul passage
    mutating func recalculer() {
        directes = Dictionary(grouping: sessions) { $0.elementId ?? $0.formationId }.mapValues { $0.sorted { $0.debut > $1.debut } }
        enfantsPar = Dictionary(grouping: elements.values) { $0.parentId ?? $0.formationId }.mapValues { $0.sorted { ($0.ordre, $0.titre) < ($1.ordre, $1.titre) } }
        syntheses = [:]
        for f in formations { calculer(f.id, propre: f.dureeEstimee, manuel: f.progression, statut: f.statut) }
    }

    @discardableResult
    private mutating func calculer(_ id: UUID, propre: TimeInterval, manuel: Double, statut: Statut) -> Synthese {
        var s = Synthese()
        for x in (directes[id] ?? []) where !x.planifiee {
            s.tempsDirect += x.duree; s.nbSessions += 1
            s.premiere = min(s.premiere ?? x.debut, x.debut); s.derniere = max(s.derniere ?? x.debut, x.debut)
        }
        s.temps = s.tempsDirect
        var parts: [(valeur: Double, poids: Double)] = [], sommeEstimee = 0.0, sommeRestante = 0.0
        let enfants = enfantsPar[id] ?? []
        for e in enfants {
            let c = calculer(e.id, propre: e.dureeEstimee, manuel: e.progression, statut: e.statut)
            s.temps += c.temps; s.nbSessions += c.nbSessions
            if let p = c.premiere { s.premiere = min(s.premiere ?? p, p) }
            if let d = c.derniere { s.derniere = max(s.derniere ?? d, d) }
            guard e.statut != .abandonnee else { continue }
            sommeEstimee += c.estimee; sommeRestante += c.restante
            parts.append((c.progression, c.estimee))
        }
        s.estimee = propre > 0 ? propre : sommeEstimee
        // Avec des sous-éléments, la progression vient toujours d'eux ; sinon elle est saisie.
        s.progression = !parts.isEmpty ? Self.moyenne(parts) : statut == .terminee ? 1 : min(1, max(0, manuel))
        if statut == .terminee || statut == .abandonnee { s.restante = 0 }
        else if propre > 0 { s.restante = parts.isEmpty || sommeEstimee == 0 ? max(0, propre - s.temps) : max(sommeRestante, 0) }
        else { s.restante = sommeRestante }
        syntheses[id] = s
        return s
    }
}
