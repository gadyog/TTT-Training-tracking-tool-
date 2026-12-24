import Foundation

public enum Duree {
    /// « 4 h 15 », « 45 min », « 2 h ».
    public static func texte(_ secondes: TimeInterval) -> String {
        let minutes = Int((max(0, secondes) / 60).rounded())
        let (h, m) = (minutes / 60, minutes % 60)
        if h == 0 { return "\(m) \(uniteMinutes)" }
        return "\(h) \(uniteHeures)" + (m == 0 ? "" : m < 10 ? " 0\(m)" : " \(m)")
    }
    private static var uniteHeures: String { L("duree.unite_heures", "h") }
    private static var uniteMinutes: String { L("duree.unite_minutes", "min") }
    /// Une durée écrite avec les unités ou les chiffres de la langue choisie se relit comme en français.
    private static func enFrancais(_ s: String) -> String {
        var t = s
        for (u, f) in [(uniteMinutes, "min"), (uniteHeures, "h")] where u != f && !u.isEmpty { t = t.replacingOccurrences(of: u, with: f) }
        return String(t.map { c in c.isASCII ? c : c.wholeNumberValue.map { Character(String($0)) } ?? c })
    }

    public static func horloge(_ secondes: TimeInterval) -> String {
        let s = Int(max(0, secondes))
        func deux(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
        return "\(deux(s / 3600)):\(deux(s / 60 % 60)):\(deux(s % 60))"
    }

    /// Comprend « 1 h 30 », « 1h30 », « 45 min », « 1,5 h », « 1:30 », « 2 jours » non (ambigu), et « 90 » en minutes.
    public static func lire(_ texte: String, nombreSeul uniteParDefaut: TimeInterval? = 60) -> TimeInterval? {
        let t = enFrancais(texte.lowercased()).replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        func n(_ s: String?) -> Double { s.flatMap(Double.init) ?? 0 }
        if let g = t.groupes(#"^(\d+(?:\.\d+)?)\s*(?:heures?|hours?|hrs?|h)\s*(?:(\d{1,2})\s*(?:minutes?|mins?|mn|m)?)?$"#) {
            return n(g[1]) * 3600 + n(g[2]) * 60
        }
        if let g = t.groupes(#"^(\d+(?:\.\d+)?)\s*(?:minutes?|mins?|mn|m|')$"#) { return n(g[1]) * 60 }
        if let g = t.groupes(#"^(\d{1,3}):([0-5]\d)$"#) { return n(g[1]) * 3600 + n(g[2]) * 60 }
        if let u = uniteParDefaut, let g = t.groupes(#"^(\d+(?:\.\d+)?)$"#) { return n(g[1]) * u }
        return nil
    }
}

/// Expressions déjà compilées : un gros document les utilise des milliers de fois.
final class Motifs: @unchecked Sendable {
    static let partage = Motifs()
    private var connus: [String: NSRegularExpression] = [:]
    private let verrou = NSLock()
    func lire(_ m: String) -> NSRegularExpression? {
        verrou.lock(); defer { verrou.unlock() }
        if let r = connus[m] { return r }
        let r = try? NSRegularExpression(pattern: m, options: [.caseInsensitive])
        connus[m] = r; return r
    }
}

extension String {
    /// Groupes capturés par la première correspondance ; nil si aucune.
    func groupes(_ motif: String) -> [String?]? {
        guard let re = Motifs.partage.lire(motif) else { return nil }
        let ns = self as NSString
        guard let m = re.firstMatch(in: self, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
    }
    /// Minuscules sans accents ni ponctuation, pour comparer des titres.
    public var normalise: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
    }
}

public extension Calendar {
    /// Semaine du lundi au dimanche, quelle que soit la langue.
    static let francais: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Langue.courante.locale; c.firstWeekday = 2; c.minimumDaysInFirstWeek = 4
        return c
    }()
    func semaine(_ d: Date) -> Date { dateInterval(of: .weekOfYear, for: d)?.start ?? startOfDay(for: d) }
    func mois(_ d: Date) -> Date { dateInterval(of: .month, for: d)?.start ?? startOfDay(for: d) }
}
