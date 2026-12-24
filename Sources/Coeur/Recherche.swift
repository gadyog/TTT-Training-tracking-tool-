import Foundation

/// Critères combinables : les statuts s'ajoutent entre eux, tout le reste se cumule.
public struct Criteres: Equatable, Sendable {
    public var texte = "", statuts: Set<Statut> = [], types: Set<TypeElement> = [], tags: Set<UUID> = []
    public var enRetard = false, aReviser = false, prioritaires = false
    public var du: Date?, au: Date?, formation: UUID?
    public init() {}
    public var estVide: Bool { self == Criteres() }
}

public struct Resultat: Identifiable, Hashable, Sendable {
    public var id: UUID, formationId: UUID
    /// nil : le résultat est la formation elle-même.
    public var element: Element?
    public var titre: String, statut: Statut
    /// Passage de note qui explique le résultat quand le titre ne suffit pas.
    public var extrait: String?
}

public extension Bibliotheque {
    private func porte(_ id: UUID, _ nom: String) -> Bool { tags(de: id).contains { $0.nom.normalise == nom.normalise } }
    func aReviser(_ e: Element) -> Bool { !e.fiche.aReviser.isEmpty || porte(e.id, Tag.aRevoir) }

    func rechercher(_ c: Criteres, le jour: Date = Date()) -> [Resultat] {
        let mots = c.texte.normalise.split(separator: " ").map(String.init)
        let cal = Calendar.francais, du = c.du.map(cal.startOfDay), au = c.au.map { cal.startOfDay(for: $0).addingTimeInterval(86400) }
        func dates(_ d: [Date?], _ id: UUID) -> Bool {
            guard du != nil || au != nil else { return true }
            return (d.compactMap { $0 } + sessionsDirectes(id).map(\.debut)).contains { (du == nil || $0 >= du!) && (au == nil || $0 < au!) }
        }
        func texte(_ principal: [String], _ autres: [String]) -> (Bool, String?) {
            guard !mots.isEmpty else { return (true, nil) }
            let p = principal.joined(separator: " ").normalise, a = autres.joined(separator: " ").normalise
            guard mots.allSatisfy({ p.contains($0) || a.contains($0) }) else { return (false, nil) }
            guard let m = mots.first(where: { !p.contains($0) }), let l = autres.first(where: { $0.normalise.contains(m) })?.split(separator: "\n").first(where: { $0.normaliseSous(m) }) else { return (true, nil) }
            return (true, String(l.prefix(160)))
        }
        func tagsOk(_ id: UUID) -> Bool { c.tags.isSubset(of: liens[id] ?? []) }
        var r: [Resultat] = []
        for f in formations where c.formation == nil || f.id == c.formation {
            if c.types.isEmpty, c.statuts.isEmpty || c.statuts.contains(f.statut), !c.enRetard || enRetard(f, le: jour), !c.aReviser || porte(f.id, Tag.aRevoir), !c.prioritaires || porte(f.id, Tag.prioritaire), tagsOk(f.id), dates([f.debutPrevu, f.finPrevue, f.debutReel, f.finReelle], f.id) {
                let (ok, x) = texte([f.titre, f.statut.libelle, "formation"] + tags(de: f.id).map(\.nom), [f.description, f.objectif, f.domaine, f.niveau] + sessionsDirectes(f.id).map(\.note))
                if ok { r.append(Resultat(id: f.id, formationId: f.id, element: nil, titre: f.titre, statut: f.statut, extrait: x)) }
            }
            for e in descendants(f.id) {
                guard c.types.isEmpty || c.types.contains(e.type), c.statuts.isEmpty || c.statuts.contains(e.statut), !c.enRetard || (f.enSuivi && enRetard(e, le: jour)), !c.aReviser || aReviser(e), !c.prioritaires || porte(e.id, Tag.prioritaire), tagsOk(e.id), dates([e.debutPrevu, e.finPrevue, e.debutReel, e.finReelle], e.id) else { continue }
                let (ok, x) = texte([e.titre, e.type.libelle, e.statut.libelle] + tags(de: e.id).map(\.nom), [e.commentaire] + e.fiche.textes + sessionsDirectes(e.id).map(\.note))
                if ok { r.append(Resultat(id: e.id, formationId: f.id, element: e, titre: e.titre, statut: e.statut, extrait: x)) }
            }
        }
        return r
    }

    // MARK: Statistiques sur une période
    struct Bilan: Equatable, Sendable {
        public var temps: TimeInterval = 0, sessions = 0, joursActifs = 0, moyenneParSession: TimeInterval = 0, moyenneParJourActif: TimeInterval = 0
        /// Jours consécutifs travaillés jusqu'à aujourd'hui (ou hier), et record.
        public var serie = 0, record = 0
        /// Du lundi au dimanche.
        public var parJourSemaine = [TimeInterval](repeating: 0, count: 7)
        public var parFormation: [UUID: TimeInterval] = [:], parTag: [UUID: TimeInterval] = [:], parType: [TypeElement: TimeInterval] = [:]
    }
    func bilan(depuis: Date?, formation: UUID? = nil, le jour: Date = Date()) -> Bilan {
        let c = Calendar.francais
        let l = realisees.filter { (depuis == nil || $0.debut >= depuis!) && (formation == nil || $0.formationId == formation) }
        var b = Bilan(), jours = Set<Date>()
        for s in l {
            b.temps += s.duree; b.sessions += 1; jours.insert(c.startOfDay(for: s.debut))
            b.parJourSemaine[(c.component(.weekday, from: s.debut) + 5) % 7] += s.duree
            b.parFormation[s.formationId, default: 0] += s.duree
            let ids = [s.formationId] + (s.elementId.map { chemin($0).map(\.id) } ?? [])
            for t in ids.reduce(into: Set<UUID>(), { $0.formUnion(liens[$1] ?? []) }) { b.parTag[t, default: 0] += s.duree }
            if let e = s.elementId.flatMap({ elements[$0] }) { b.parType[e.type, default: 0] += s.duree }
        }
        b.joursActifs = jours.count
        if b.sessions > 0 { b.moyenneParSession = b.temps / Double(b.sessions); b.moyenneParJourActif = b.temps / Double(jours.count) }
        func veille(_ d: Date) -> Date { c.startOfDay(for: c.date(byAdding: .day, value: -1, to: d)!) }
        var d = c.startOfDay(for: jour)
        if !jours.contains(d) { d = veille(d) }
        while jours.contains(d) { b.serie += 1; d = veille(d) }
        for j in jours where !jours.contains(c.startOfDay(for: c.date(byAdding: .day, value: 1, to: j)!)) {
            var n = 0, x = j
            while jours.contains(x) { n += 1; x = veille(x) }
            b.record = max(b.record, n)
        }
        return b
    }
    /// Sessions réalisées qui recouvrent celle-ci : le même temps risquerait d'être compté deux fois.
    func chevauchements(_ s: Session) -> [Session] {
        guard !s.planifiee else { return [] }
        return realisees.filter { $0.id != s.id && $0.debut < s.debut + s.duree && $0.debut + $0.duree > s.debut }
    }
}
private extension Substring { func normaliseSous(_ m: String) -> Bool { String(self).normalise.contains(m) } }
