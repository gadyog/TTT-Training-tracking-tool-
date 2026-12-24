import Foundation

/// Format interne, versionné. C'est lui, et non le PDF, qui fait foi.
/// Chaque élément peut contenir modules, chapitres, sous-chapitres, leçons et activités ; `order` donne le rang parmi ses voisins.
public struct SchemaFormation: Codable, Equatable, Sendable {
    public static let version = "1.0"
    public struct Source: Codable, Equatable, Sendable {
        public var documentId: UUID, document: String, page: Int
        /// Page dans le document fusionné, s'il existe.
        public var mergedPage: Int?
    }
    public struct Item: Codable, Equatable, Sendable {
        public var id: UUID, order: Int, title: String
        public var number: String?, originalText: String?, kind: String?
        public var durationMinutes: Double?, tags: [String]?, sources: [Source]?
        public var modules: [Item]?, chapters: [Item]?, subchapters: [Item]?, lessons: [Item]?, exercises: [Item]?
    }
    public struct Contenu: Codable, Equatable, Sendable {
        public var title: String
        public var description: String?, category: String?, level: String?, objectives: String?
        public var durationMinutes: Double?, tags: [String]?
        public var modules: [Item]?, chapters: [Item]?, subchapters: [Item]?, lessons: [Item]?, exercises: [Item]?
        /// Texte des documents non rangé dans la structure : jamais perdu.
        public var unclassified: [Reste]?
    }
    public struct Reste: Codable, Equatable, Sendable { public var text: String, documentId: UUID?, page: Int? }
    public struct Document: Codable, Equatable, Sendable {
        public struct Part: Codable, Equatable, Sendable { public var documentId: UUID, name: String, pages: Int }
        public var id: UUID, name: String, pages: Int, bytes: Int, crc32: UInt32
        /// Présent pour un document fusionné : originaux dans l'ordre, ce qui donne la correspondance des pages.
        public var mergedFrom: [Part]?
    }
    public var schemaVersion = SchemaFormation.version
    public var formation: Contenu
    public var documents: [Document]?

    // MARK: Conversion
    public init(_ p: ProgrammeImporte, documents: [DocumentSource] = []) {
        let noms = Dictionary(documents.map { ($0.id, $0.nom) }, uniquingKeysWith: { a, _ in a }), fusion = documents.first { $0.estFusion }
        func item(_ n: NoeudImport, _ i: Int) -> Item {
            let g = Self.grouper(n.enfants, item)
            return Item(id: n.id, order: i, title: n.titre, number: n.numero, originalText: n.original, kind: n.type.estActivite || n.type == .lecon ? n.type.rawValue : nil,
                durationMinutes: n.duree > 0 ? n.duree / 60 : nil, tags: n.tags.isEmpty ? nil : n.tags,
                sources: n.origines.isEmpty ? nil : n.origines.map { Source(documentId: $0.document, document: noms[$0.document] ?? "", page: $0.page, mergedPage: fusion?.pageFusionnee($0)) },
                modules: g[0], chapters: g[1], subchapters: g[2], lessons: g[3], exercises: g[4])
        }
        func t(_ s: String) -> String? { s.isEmpty ? nil : s }
        let g = Self.grouper(p.noeuds, item)
        formation = Contenu(title: p.titre, description: t(p.description), category: t(p.domaine), level: t(p.niveau), objectives: t(p.objectif), durationMinutes: p.duree > 0 ? p.duree / 60 : nil, tags: p.tags.isEmpty ? nil : p.tags,
            modules: g[0], chapters: g[1], subchapters: g[2], lessons: g[3], exercises: g[4], unclassified: p.ignorees.isEmpty ? nil : p.ignorees.map { Reste(text: $0.texte, documentId: $0.origine?.document, page: $0.origine?.page) })
        self.documents = documents.isEmpty ? nil : documents.map { d in Document(id: d.id, name: d.nom, pages: d.pages, bytes: d.taille, crc32: d.controle, mergedFrom: d.composition?.map { .init(documentId: $0.document, name: $0.nom, pages: $0.pages) }) }
    }
    private static func grouper(_ l: [NoeudImport], _ f: (NoeudImport, Int) -> Item) -> [[Item]?] {
        (1...5).map { r in let v = l.enumerated().filter { $0.element.type.rang == r }.map { f($0.element, $0.offset) }; return v.isEmpty ? nil : v }
    }
    public var programme: ProgrammeImporte {
        func noeuds(_ groupes: [([Item]?, TypeElement)]) -> [NoeudImport] {
            groupes.flatMap { l, t in (l ?? []).map { ($0, t) } }.sorted { $0.0.order < $1.0.order }.map { i, t in
                var n = NoeudImport(type: t == .exercice ? i.kind.flatMap(TypeElement.init) ?? .exercice : t, titre: i.title, duree: (i.durationMinutes ?? 0) * 60)
                n.id = i.id; n.numero = i.number; n.original = i.originalText; n.tags = i.tags ?? []
                n.origines = (i.sources ?? []).map { Origine(document: $0.documentId, page: $0.page) }
                n.enfants = noeuds(Self.groupes(i)); return n
            }
        }
        var p = ProgrammeImporte(titre: formation.title, noeuds: noeuds(Self.groupes(formation)))
        p.description = formation.description ?? ""; p.domaine = formation.category ?? ""; p.niveau = formation.level ?? ""; p.objectif = formation.objectives ?? ""
        p.duree = (formation.durationMinutes ?? 0) * 60; p.tags = formation.tags ?? []
        p.ignorees = (formation.unclassified ?? []).map { r in LigneIgnoree(r.text, r.documentId.flatMap { d in r.page.map { Origine(document: d, page: $0) } }) }
        return p
    }
    static func groupes(_ i: Item) -> [([Item]?, TypeElement)] { [(i.modules, .module), (i.chapters, .chapitre), (i.subchapters, .sousChapitre), (i.lessons, .lecon), (i.exercises, .exercice)] }
    static func groupes(_ f: Contenu) -> [([Item]?, TypeElement)] { [(f.modules, .module), (f.chapters, .chapitre), (f.subchapters, .sousChapitre), (f.lessons, .lecon), (f.exercises, .exercice)] }

    // MARK: Fichier
    public func json() throws -> Data {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try e.encode(self)
    }
    /// Lit, migre si besoin, puis valide. Une structure invalide n'entre jamais dans l'application.
    public static func lire(_ d: Data) throws -> SchemaFormation {
        guard let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { throw ErreurImport(L("commun.fichier_json_mal_forme", "Ce fichier JSON est mal formé.")) }
        let s: SchemaFormation
        if let v = o["schemaVersion"] as? String {
            guard v.components(separatedBy: ".").first == "1" else { throw ErreurImport(L("format.fichier_utilise_format_0_plus", "Ce fichier utilise le format {0}, plus récent que cette version de l'application ({1}).", v, version)) }
            do { s = try JSONDecoder().decode(SchemaFormation.self, from: d) }
            catch let e as DecodingError { throw ErreurImport(L("format.format_0_non_respecte_1", "Format {0} non respecté : {1}", v, Self.expliquer(e))) }
        } else {
            // Formats d'avant le schéma : arborescence libre ou export « learningtrack-1 ».
            switch try LecteurJSON.lire(d) {
            case .programme(let p): s = SchemaFormation(p)
            case .export(let x): s = SchemaFormation(ProgrammeImporte(x))
            }
        }
        let e = ValidateurSchema.controler(s).filter { $0.gravite == .erreur }
        guard e.isEmpty else { throw ErreurImport(L("format.structure_invalide", "Structure invalide : ") + e.prefix(3).map(\.description).joined(separator: " ; ")) }
        return s
    }
    private static func expliquer(_ e: DecodingError) -> String {
        func ou(_ c: DecodingError.Context) -> String { c.codingPath.map(\.stringValue).joined(separator: ".") }
        switch e {
        case .keyNotFound(let k, let c): return L("format.champ_0_manquant_1", "champ « {0} » manquant dans « {1} »", k.stringValue, ou(c))
        case .typeMismatch(_, let c), .valueNotFound(_, let c): return L("format.valeur_inattendue_0", "valeur inattendue dans « {0} »", ou(c))
        case .dataCorrupted(let c): return L("format.valeur_illisible_0", "valeur illisible dans « {0} »", ou(c))
        @unknown default: return L("format.contenu_illisible", "contenu illisible")
        }
    }
}

public enum ValidateurSchema {
    public enum Gravite: String, Sendable { case erreur, avertissement }
    public struct Probleme: Identifiable, Hashable, Sendable {
        public var gravite: Gravite, chemin: String, message: String
        public var id: String { chemin + message }
        public var description: String { chemin + " : " + message }
    }
    public static func controler(_ s: SchemaFormation) -> [Probleme] {
        var r: [Probleme] = [], ids = Set<UUID>()
        func e(_ c: String, _ m: String) { r.append(Probleme(gravite: .erreur, chemin: c, message: m)) }
        func a(_ c: String, _ m: String) { r.append(Probleme(gravite: .avertissement, chemin: c, message: m)) }
        if s.schemaVersion.components(separatedBy: ".").first != "1" { e("schemaVersion", L("format.version_0_inconnue", "version « {0} » inconnue", s.schemaVersion)) }
        if s.formation.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { e("formation", L("format.titre_manquant", "titre manquant")) }
        let docs = Dictionary((s.documents ?? []).map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x })
        if docs.count != (s.documents ?? []).count { e("documents", L("format.identifiant_repete", "identifiant répété")) }
        for d in s.documents ?? [] {
            if d.pages < 1 { e(d.name, L("format.nombre_pages_incorrect", "nombre de pages incorrect")) }
            if let m = d.mergedFrom, m.reduce(0, { $0 + $1.pages }) != d.pages { e(d.name, L("format.correspondance_pages_couvre_tout_document", "la correspondance des pages ne couvre pas tout le document fusionné")) }
        }
        func voir(_ i: SchemaFormation.Item, _ t: TypeElement, _ rangParent: Int, _ k: Int) {
            let nom = "« \(i.title.isEmpty ? i.id.uuidString : i.title) »"
            if k > 20 { e(nom, L("format.plus_20_niveaux_imbriques", "plus de 20 niveaux imbriqués")); return }
            if i.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { e(nom, L("format.titre_manquant", "titre manquant")) }
            if !ids.insert(i.id).inserted { e(nom, L("format.identifiant_utilise_deux_fois", "identifiant utilisé deux fois")) }
            if let d = i.durationMinutes, !d.isFinite || d < 0 { e(nom, L("format.duree_incorrecte", "durée incorrecte")) }
            if let g = i.kind, TypeElement(rawValue: g) == nil { e(nom, L("format.nature_0_inconnue", "nature « {0} » inconnue", g)) }
            if t.rang <= rangParent, !t.estActivite, t != .lecon { a(nom, L("format.0_place_element_niveau_egal", "{0} placé dans un élément de niveau égal ou inférieur", t.libelle.lowercased())) }
            for x in i.sources ?? [] {
                guard let d = docs[x.documentId] else { if s.documents != nil { e(nom, L("format.source_introuvable_0", "source introuvable : {0}", x.document)) }; continue }
                if x.page < 1 || x.page > d.pages { e(nom, L("format.page_0_existe_1", "la page {0} n'existe pas dans {1}", x.page, d.name)) }
            }
            for (l, u) in SchemaFormation.groupes(i) { for x in l ?? [] { voir(x, u, t.rang, k + 1) } }
        }
        for (l, u) in SchemaFormation.groupes(s.formation) { for x in l ?? [] { voir(x, u, 0, 1) } }
        if ids.isEmpty { a("formation", L("format.aucun_chapitre", "aucun chapitre")) }
        return r
    }
}

public extension ProgrammeImporte {
    /// Structure d'un export complet de l'application, sans les données de suivi.
    init(_ x: FormationExportee) {
        let par = Dictionary(grouping: x.elements) { $0.parentId ?? x.formation.id }
        func enfants(_ id: UUID) -> [NoeudImport] {
            (par[id] ?? []).sorted { $0.ordre < $1.ordre }.map { e in var n = NoeudImport(type: e.type, titre: e.titre, duree: e.dureeEstimee, enfants: enfants(e.id)); n.numero = e.numero; return n }
        }
        self.init(titre: x.formation.titre, noeuds: enfants(x.formation.id))
        description = x.formation.description; domaine = x.formation.domaine; niveau = x.formation.niveau; objectif = x.formation.objectif; duree = x.formation.dureeEstimee
    }
}
