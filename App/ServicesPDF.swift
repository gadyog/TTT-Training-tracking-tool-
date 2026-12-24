import SwiftUI
import PDFKit
import Coeur

enum ErreurPDF: LocalizedError {
    case motDePasse(String), mauvaisMotDePasse(String), abime(String), assemblageInterdit(String)
    var errorDescription: String? {
        switch self {
        case .motDePasse(let n): return L("pdf.0_protege_par_mot_passe", "« {0} » est protégé par un mot de passe.", n)
        case .mauvaisMotDePasse(let n): return L("pdf.mot_passe_ouvre_0", "Ce mot de passe n'ouvre pas « {0} ».", n)
        case .abime(let n): return L("pdf.0_abime_vrai_pdf_ete", "« {0} » est abîmé ou n'est pas un vrai PDF. Il n'a pas été ajouté.", n)
        case .assemblageInterdit(let n): return L("pdf.auteur_0_interdit_reutiliser_pages", "L'auteur de « {0} » interdit d'en réutiliser les pages. Choisissez le mode « Créer une formation », qui ne fusionne rien.", n)
        }
    }
}

/// Lecture, contrôle, extraction et fusion des PDF, avec PDFKit.
enum ServicePDF {
    static func fichier(_ d: DocumentSource, dans dossier: URL) -> URL { dossier.appendingPathComponent(d.id.uuidString, isDirectory: true).appendingPathComponent(d.nom) }

    static func ouvrir(_ data: Data, nom: String, motDePasse: String?) throws -> PDFDocument {
        guard data.prefix(1024).range(of: Data("%PDF".utf8)) != nil, let doc = PDFDocument(data: data) else { throw ErreurPDF.abime(nom) }
        if doc.isLocked {
            guard let m = motDePasse else { throw ErreurPDF.motDePasse(nom) }
            guard doc.unlock(withPassword: m) else { throw ErreurPDF.mauvaisMotDePasse(nom) }
        }
        guard doc.pageCount > 0, (0..<doc.pageCount).allSatisfy({ doc.page(at: $0) != nil }) else { throw ErreurPDF.abime(nom) }
        return doc
    }

    static func protege(_ u: URL) -> Bool { PDFDocument(url: u)?.isLocked == true }

    /// Lignes d'une page, avec leur retrait réel et leur taille de caractère.
    static func lignes(_ doc: PDFDocument, document: UUID, progres: (Double) -> Void = { _ in }) throws -> [PageTexte] {
        var brutes: [(page: Int, texte: String, x: CGFloat, corps: Double?)] = []
        for i in 0..<doc.pageCount {
            try Task.checkCancellation()
            autoreleasepool {
                guard let p = doc.page(at: i), let s = p.selection(for: p.bounds(for: .mediaBox)) else { return }
                for l in s.selectionsByLine() {
                    guard let t = l.string else { continue }
                    let a = l.attributedString
                    let c = a.flatMap { $0.length > 0 ? ($0.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.pointSize : nil }
                    brutes.append((i + 1, t, l.bounds(for: p).minX, c.map(Double.init)))
                }
            }
            progres(Double(i + 1) / Double(doc.pageCount))
        }
        let marge = brutes.map(\.x).min() ?? 0
        var par: [Int: [LigneSource]] = [:]
        for b in brutes {
            for var l in Lecteurs.texte(b.texte) { l.retrait = Int(((b.x - marge) / 9).rounded()); l.corps = b.corps; l.origine = Origine(document: document, page: b.page); par[b.page, default: []].append(l) }
        }
        return (1...doc.pageCount).map { PageTexte(origine: Origine(document: document, page: $0), lignes: par[$0] ?? []) }
    }

    struct Recu { var document: DocumentSource, pages: [PageTexte], sansTexte: Int }
    /// Contrôle le fichier, le copie dans la bibliothèque et en extrait le texte. L'original n'est jamais modifié.
    static func recevoir(_ u: URL, motDePasse: String?, dossier: URL, progres: (Double) -> Void = { _ in }) throws -> Recu {
        let acces = u.startAccessingSecurityScopedResource(); defer { if acces { u.stopAccessingSecurityScopedResource() } }
        let nom = u.lastPathComponent
        guard u.pathExtension.lowercased() == "pdf" else { throw ErreurImport(L("pdf.0_pdf_word_excel_texte", "« {0} » n'est pas un PDF. Pour Word, Excel ou du texte, utilisez « Importer un autre format ».", nom)) }
        let data = try Data(contentsOf: u), doc = try ouvrir(data, nom: nom, motDePasse: motDePasse)
        let d = DocumentSource(nom: nom, taille: data.count, controle: CRC32.calculer(data), pages: doc.pageCount)
        let pages = try lignes(doc, document: d.id, progres: progres)
        let cible = fichier(d, dans: dossier)
        try FileManager.default.createDirectory(at: cible.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: cible, options: .atomic)
        return Recu(document: d, pages: pages, sansTexte: pages.filter { !$0.texte.contains(where: \.isLetter) }.count)
    }

    /// Réunit les documents dans l'ordre donné, puis relit le résultat pour le contrôler.
    static func fusionner(_ docs: [DocumentSource], nom: String, motsDePasse: [UUID: String], dossier: URL, progres: (Double) -> Void = { _ in }) throws -> DocumentSource {
        let sortie = PDFDocument(), total = max(1, docs.reduce(0) { $0 + $1.pages })
        var troncons: [DocumentSource.Troncon] = []
        for d in docs {
            let s = try ouvrir(try Data(contentsOf: fichier(d, dans: dossier)), nom: d.nom, motDePasse: motsDePasse[d.id])
            guard s.allowsDocumentAssembly || s.permissionsStatus == .owner else { throw ErreurPDF.assemblageInterdit(d.nom) }
            guard s.pageCount == d.pages else { throw ErreurPDF.abime(d.nom) }
            for i in 0..<s.pageCount {
                try Task.checkCancellation()
                try autoreleasepool {
                    guard let p = s.page(at: i)?.copy() as? PDFPage else { throw ErreurPDF.abime(d.nom) }
                    sortie.insert(p, at: sortie.pageCount)
                }
                progres(Double(sortie.pageCount) / Double(total))
            }
            troncons.append(.init(document: d.id, nom: d.nom, pages: d.pages))
        }
        guard let data = sortie.dataRepresentation(), let relu = PDFDocument(data: data), relu.pageCount == total else { throw ErreurImport(L("pdf.document_fusionne_pu_etre_controle", "Le document fusionné n'a pas pu être contrôlé. Les originaux sont intacts.")) }
        let d = DocumentSource(nom: nom + ".pdf", taille: data.count, controle: CRC32.calculer(data), pages: total, composition: troncons)
        let cible = fichier(d, dans: dossier)
        try FileManager.default.createDirectory(at: cible.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: cible, options: .atomic)
        return d
    }
}

/// Demande un mot de passe. Il sert pour cet import et n'est jamais enregistré.
@MainActor
func demanderMotDePasse(_ nom: String, erreur: Bool = false) -> String? {
    guard Lanceur.interactif else { return erreur ? nil : Lanceur.argument("--motdepasse") }
    let a = NSAlert(); a.messageText = L("pdf.0_protege", "« {0} » est protégé", nom)
    a.informativeText = (erreur ? L("pdf.mot_passe_incorrect", "Mot de passe incorrect. ") : "") + L("pdf.saisissez_son_mot_passe_enregistre", "Saisissez son mot de passe. Il n'est pas enregistré ; le texte extrait, lui, est gardé dans vos données pour l'analyse.")
    let c = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24)); a.accessoryView = c
    a.addButton(withTitle: L("pdf.ouvrir", "Ouvrir")); a.addButton(withTitle: L("pdf.ajouter", "Ne pas ajouter")); a.window.initialFirstResponder = c
    return a.runModal() == .alertFirstButtonReturn ? c.stringValue : nil
}

/// Affiche un PDF, se place à une page et surligne une ligne.
struct VuePDF: NSViewRepresentable {
    var url: URL, page: Int, texte: String?
    func makeNSView(context: Context) -> PDFView { let v = PDFView(); v.autoScales = true; v.displayMode = .singlePageContinuous; v.backgroundColor = .windowBackgroundColor; return v }
    func updateNSView(_ v: PDFView, context: Context) {
        let c = context.coordinator
        if c.url != url { v.document = PDFDocument(url: url); c.url = url; c.vu = nil }
        let vise = "\(page)|\(texte ?? "")"
        guard c.vu != vise, let d = v.document, !d.isLocked, let p = d.page(at: min(max(1, page), d.pageCount) - 1) else { return }
        c.vu = vise
        // La vue doit avoir sa taille avant de se déplacer.
        DispatchQueue.main.async {
            v.highlightedSelections = nil
            if let texte, let s = p.string as NSString?, case let r = s.range(of: String(texte.prefix(80)), options: [.caseInsensitive, .diacriticInsensitive]), r.location != NSNotFound, let sel = p.selection(for: r) {
                sel.color = NSColor.systemYellow.withAlphaComponent(0.5); v.highlightedSelections = [sel]; v.go(to: sel)
            } else { v.go(to: p) }
        }
    }
    func makeCoordinator() -> Coordinateur { Coordinateur() }
    final class Coordinateur { var url: URL?, vu: String? }
}

/// Un document de la bibliothèque, avec son sélecteur de page.
struct Visionneuse: View {
    @EnvironmentObject private var modele: AppModel
    var origine: Origine
    var texte: String?
    var body: some View {
        if let d = modele.biblio.document(origine.document) {
            let u = modele.fichier(d)
            if FileManager.default.fileExists(atPath: u.path) {
                VStack(spacing: 0) {
                    HStack { Label(d.nom, systemImage: d.estFusion ? "doc.on.doc" : "doc.richtext").lineLimit(1); Spacer(); Text(L("pdf.page_0_1", "page {0} sur {1}", origine.page, d.pages)).foregroundStyle(.secondary) }.font(.callout).padding(8)
                    Divider()
                    VuePDF(url: u, page: origine.page, texte: texte)
                }
            } else { ContentUnavailableView(L("pdf.fichier_absent", "Fichier absent"), systemImage: "doc.questionmark", description: Text(L("pdf.0_plus_dossier_donnees_structure", "« {0} » n'est plus dans le dossier des données. La structure et le texte extrait sont intacts.", d.nom))) }
        } else { ContentUnavailableView(L("pdf.document_introuvable", "Document introuvable"), systemImage: "doc.questionmark") }
    }
}
