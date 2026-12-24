import Foundation

public struct ErreurImport: LocalizedError {
    public let message: String
    public init(_ m: String) { message = m }
    public var errorDescription: String? { message }
}

/// Lecture d'archives ZIP (les fichiers .docx et .xlsx en sont), sans dépendance.
struct ArchiveZip {
    private let d: [UInt8]
    private var entrees: [String: (methode: Int, taille: Int, reelle: Int, position: Int)] = [:]
    /// Garde-fou contre les archives piégées.
    private static let limite = 200_000_000

    init(_ data: Data) throws {
        d = [UInt8](data)
        guard d.count >= 22, let fin = stride(from: d.count - 22, through: max(0, d.count - 65_557), by: -1).first(where: { Self.u32(d, $0) == 0x0605_4b50 })
        else { throw ErreurImport(L("fichiers.fichier_abime_document_office_recent", "Ce fichier est abîmé ou n'est pas un document Office récent (.docx, .xlsx).")) }
        var p = Self.u32(d, fin + 16)
        for _ in 0..<Self.u16(d, fin + 10) {
            guard p + 46 <= d.count, Self.u32(d, p) == 0x0201_4b50 else { break }
            let n = Self.u16(d, p + 28)
            guard p + 46 + n <= d.count else { break }
            let nom = String(decoding: d[(p + 46)..<(p + 46 + n)], as: UTF8.self)
            entrees[nom] = (Self.u16(d, p + 10), Self.u32(d, p + 20), Self.u32(d, p + 24), Self.u32(d, p + 42))
            p += 46 + n + Self.u16(d, p + 30) + Self.u16(d, p + 32)
        }
    }
    private static func u16(_ d: [UInt8], _ i: Int) -> Int { i + 1 < d.count ? Int(d[i]) | Int(d[i + 1]) << 8 : 0 }
    private static func u32(_ d: [UInt8], _ i: Int) -> Int { u16(d, i) | u16(d, i + 2) << 16 }

    func lire(_ nom: String) throws -> Data? {
        guard let e = entrees[nom] else { return nil }
        let debut = e.position + 30 + Self.u16(d, e.position + 26) + Self.u16(d, e.position + 28)
        guard debut + e.taille <= d.count, e.reelle <= Self.limite else { throw ErreurImport(L("fichiers.archive_incomplete_trop_volumineuse", "Archive incomplète ou trop volumineuse.")) }
        let brut = Array(d[debut..<(debut + e.taille)])
        switch e.methode {
        case 0: return Data(brut)
        case 8: return Data(try Inflate.decompresser(brut, limite: Self.limite))
        default: throw ErreurImport(L("fichiers.methode_compression_non_prise_charge", "Méthode de compression non prise en charge."))
        }
    }
}

/// Décompression DEFLATE (RFC 1951).
enum Inflate {
    private struct Huffman {
        var nombres = [Int](repeating: 0, count: 16), symboles: [Int] = []
        init(_ longueurs: [Int]) {
            for l in longueurs { nombres[l] += 1 }
            nombres[0] = 0
            var decalages = [Int](repeating: 0, count: 16)
            for i in 1..<16 { decalages[i] = decalages[i - 1] + nombres[i - 1] }
            symboles = [Int](repeating: 0, count: longueurs.count)
            for (s, l) in longueurs.enumerated() where l > 0 { symboles[decalages[l]] = s; decalages[l] += 1 }
        }
    }
    private static let baseL = [3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258]
    private static let plusL = [0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,3,4,4,4,4,5,5,5,5,0]
    private static let baseD = [1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577]
    private static let plusD = [0,0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12,13,13]

    static func decompresser(_ e: [UInt8], limite: Int) throws -> [UInt8] {
        let abime = ErreurImport(L("fichiers.contenu_compresse_document_abime", "Le contenu compressé du document est abîmé."))
        var sortie: [UInt8] = [], position = 0, tampon = 0, nb = 0
        func bits(_ n: Int) throws -> Int {
            while nb < n {
                guard position < e.count else { throw abime }
                tampon |= Int(e[position]) << nb; position += 1; nb += 8
            }
            let v = tampon & ((1 << n) - 1); tampon >>= n; nb -= n
            return v
        }
        func symbole(_ h: Huffman) throws -> Int {
            var code = 0, premier = 0, index = 0
            for l in 1..<16 {
                code |= try bits(1)
                let n = h.nombres[l]
                if code - n < premier { return h.symboles[index + code - premier] }
                index += n; premier = (premier + n) << 1; code <<= 1
            }
            throw abime
        }
        var dernier = false
        while !dernier {
            dernier = try bits(1) == 1
            var litteraux: Huffman, distances: Huffman
            switch try bits(2) {
            case 0:
                tampon = 0; nb = 0
                guard position + 4 <= e.count else { throw abime }
                let n = Int(e[position]) | Int(e[position + 1]) << 8
                position += 4
                guard position + n <= e.count else { throw abime }
                sortie += e[position..<(position + n)]; position += n
                continue
            case 1:
                litteraux = Huffman((0..<288).map { $0 < 144 ? 8 : $0 < 256 ? 9 : $0 < 280 ? 7 : 8 })
                distances = Huffman([Int](repeating: 5, count: 30))
            case 2:
                let nl = try bits(5) + 257, nd = try bits(5) + 1, nc = try bits(4) + 4
                var l = [Int](repeating: 0, count: 19)
                for i in 0..<nc { l[[16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15][i]] = try bits(3) }
                let h = Huffman(l)
                var t: [Int] = []
                while t.count < nl + nd {
                    let s = try symbole(h)
                    switch s {
                    case 0..<16: t.append(s)
                    case 16:
                        guard let p = t.last else { throw abime }
                        t += [Int](repeating: p, count: 3 + (try bits(2)))
                    case 17: t += [Int](repeating: 0, count: 3 + (try bits(3)))
                    default: t += [Int](repeating: 0, count: 11 + (try bits(7)))
                    }
                }
                guard t.count == nl + nd else { throw abime }
                litteraux = Huffman(Array(t[0..<nl])); distances = Huffman(Array(t[nl...]))
            default: throw abime
            }
            while true {
                let s = try symbole(litteraux)
                if s == 256 { break }
                if s < 256 { sortie.append(UInt8(s)); continue }
                guard s - 257 < 29 else { throw abime }
                let n = baseL[s - 257] + (try bits(plusL[s - 257]))
                let c = try symbole(distances)
                guard c < 30 else { throw abime }
                let r = baseD[c] + (try bits(plusD[c]))
                guard r <= sortie.count, sortie.count + n <= limite else { throw abime }
                for _ in 0..<n { sortie.append(sortie[sortie.count - r]) }
            }
        }
        return sortie
    }
}
