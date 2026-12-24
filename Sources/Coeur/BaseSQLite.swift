import Foundation
#if canImport(SQLite3)
import SQLite3
#else
import CSQLite
#endif

public struct ErreurBase: LocalizedError {
    public let message: String
    public var errorDescription: String? { L("donnees.base_donnees_0", "Base de données : {0}", message) }
}

enum Valeur {
    case nul, texte(String), reel(Double), entier(Int)
    var chaine: String? { if case .texte(let s) = self { return s }; return nil }
    var double: Double? {
        switch self { case .reel(let d): return d; case .entier(let i): return Double(i); default: return nil }
    }
    var int: Int { if case .entier(let i) = self { return i }; return Int(double ?? 0) }
    var uuid: UUID? { chaine.flatMap(UUID.init(uuidString:)) }
    var date: Date? { double.map(Date.init(timeIntervalSince1970:)) }
    static func t(_ s: String) -> Valeur { .texte(s) }
    static func u(_ u: UUID?) -> Valeur { u.map { .texte($0.uuidString) } ?? .nul }
    static func d(_ d: Date?) -> Valeur { d.map { .reel($0.timeIntervalSince1970) } ?? .nul }
}

/// Enveloppe minimale autour de SQLite.
final class BaseSQLite {
    private var db: OpaquePointer?
    private static let transitoire = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(chemin: String) throws {
        guard sqlite3_open(chemin, &db) == SQLITE_OK else {
            let e = erreur(); sqlite3_close(db); db = nil; throw e
        }
        try executer("PRAGMA journal_mode = WAL"); try executer("PRAGMA foreign_keys = ON")
    }
    deinit { sqlite3_close(db) }

    private func erreur() -> ErreurBase {
        ErreurBase(message: db.map { String(cString: sqlite3_errmsg($0)) } ?? L("donnees.ouverture_impossible", "ouverture impossible"))
    }

    @discardableResult
    func executer(_ sql: String, _ valeurs: [Valeur] = []) throws -> [[String: Valeur]] {
        var requete: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &requete, nil) == SQLITE_OK else { throw erreur() }
        defer { sqlite3_finalize(requete) }
        for (i, v) in valeurs.enumerated() {
            let n = Int32(i + 1)
            switch v {
            case .nul: sqlite3_bind_null(requete, n)
            case .texte(let s): sqlite3_bind_text(requete, n, s, -1, Self.transitoire)
            case .reel(let d): sqlite3_bind_double(requete, n, d)
            case .entier(let e): sqlite3_bind_int64(requete, n, Int64(e))
            }
        }
        var lignes: [[String: Valeur]] = []
        while true {
            let code = sqlite3_step(requete)
            if code == SQLITE_DONE { return lignes }
            guard code == SQLITE_ROW else { throw erreur() }
            var ligne: [String: Valeur] = [:]
            for c in 0..<sqlite3_column_count(requete) {
                let nom = String(cString: sqlite3_column_name(requete, c))
                switch sqlite3_column_type(requete, c) {
                case SQLITE_INTEGER: ligne[nom] = .entier(Int(sqlite3_column_int64(requete, c)))
                case SQLITE_FLOAT: ligne[nom] = .reel(sqlite3_column_double(requete, c))
                case SQLITE_TEXT: ligne[nom] = .texte(String(cString: sqlite3_column_text(requete, c)))
                default: ligne[nom] = .nul
                }
            }
            lignes.append(ligne)
        }
    }

    func remplacer(_ table: String, _ champs: [(String, Valeur)]) throws {
        let noms = champs.map(\.0)
        let maj = noms.filter { $0 != "id" }.map { "\($0)=excluded.\($0)" }.joined(separator: ",")
        try executer("INSERT INTO \(table) (\(noms.joined(separator: ","))) VALUES (\(noms.map { _ in "?" }.joined(separator: ","))) ON CONFLICT(id) DO UPDATE SET \(maj)", champs.map(\.1))
    }

    /// Tout ou rien : en cas d'erreur, la base revient à l'état précédent.
    func transaction(_ bloc: () throws -> Void) throws {
        try executer("BEGIN IMMEDIATE")
        do { try bloc(); try executer("COMMIT") } catch { _ = try? executer("ROLLBACK"); throw error }
    }
}
