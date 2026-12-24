import Foundation

public extension Bibliotheque {
    /// Structure d'une formation existante, avec ses identifiants : la mise à jour s'appuie sur eux.
    func programme(_ id: UUID) -> ProgrammeImporte? {
        guard let f = formation(id) else { return nil }
        func enfants(_ p: UUID) -> [NoeudImport] {
            self.enfants(p).map { e in
                var n = NoeudImport(type: e.type, titre: e.titre, duree: e.dureeEstimee, enfants: enfants(e.id))
                n.id = e.id; n.numero = e.numero; n.tags = tags(de: e.id).map(\.nom); n.origines = sources(de: e.id).map(\.origine); n.original = sources(de: e.id).first?.texte
                return n
            }
        }
        var p = ProgrammeImporte(titre: f.titre, noeuds: enfants(id))
        p.description = f.description; p.domaine = f.domaine; p.niveau = f.niveau; p.objectif = f.objectif; p.duree = f.dureeEstimee; p.tags = tags(de: id).map(\.nom)
        return p
    }
}

/// Compare de nouveaux documents à une formation existante. Ne propose que des ajouts et des précisions :
/// jamais de suppression, et rien qui touche au suivi.
public struct Comparaison: Sendable {
    public var modifications: [Modification] = []
    /// Éléments déjà présents, reconnus dans les nouveaux documents : on leur ajoute seulement une source.
    public var reconnus: [UUID: [Origine]] = [:]
    public var nouveaux = 0, doublonsProbables = 0

    /// Part de mots communs entre deux titres.
    static func ressemblance(_ a: String, _ b: String) -> Double {
        let vides: Set<String> = ["le", "la", "les", "de", "des", "du", "et", "l", "d", "un", "une", "en", "a", "au", "aux", "the", "of", "and"]
        func mots(_ s: String) -> Set<String> { Set(s.normalise.split(separator: " ").map { let m = String($0); return m.count > 3 && m.hasSuffix("s") ? String(m.dropLast()) : m }).subtracting(vides) }
        let x = mots(a), y = mots(b)
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        return Double(x.intersection(y).count) / Double(x.union(y).count)
    }

    public init(existant: ProgrammeImporte, nouveau: ProgrammeImporte) {
        let tous = existant.plat.map(\.noeud)
        func semblable(_ n: NoeudImport, dans l: [NoeudImport]) -> NoeudImport? {
            let t = n.titre.normalise
            return l.first { $0.type.estActivite == n.type.estActivite && $0.titre.normalise == t }
        }
        func enfants(_ id: UUID?) -> [NoeudImport] { id.map { existant.noeud($0)?.enfants ?? [] } ?? existant.noeuds }
        func voir(_ l: [NoeudImport], sous parent: UUID?) {
            for n in l {
                // Le même élément au même endroit ; à défaut, le seul de ce titre et de ce type dans la formation.
                let ailleurs = tous.filter { $0.type == n.type && $0.titre.normalise == n.titre.normalise }
                if let e = semblable(n, dans: enfants(parent)) ?? (n.type.rang <= 3 && ailleurs.count == 1 ? ailleurs[0] : nil) {
                    reconnus[e.id, default: []] += n.origines
                    if e.duree == 0, n.duree > 0 { modifications.append(Modification(.duree, .duree(e.id, n.duree), origine: n.origines.first, original: L("analyse.0_aucune_duree_estimee", "{0} : aucune durée estimée", e.libelleComplet), propose: Duree.texte(n.duree), justification: L("analyse.duree_indiquee_nouveau_document_temps", "Durée indiquée dans le nouveau document. Le temps déjà passé ne change pas."), confiance: 0.9)) }
                    voir(n.enfants, sous: e.id); continue
                }
                let proche = tous.filter { $0.type.estActivite == n.type.estActivite && abs($0.type.rang - n.type.rang) <= 1 }.map { ($0, Self.ressemblance($0.titre, n.titre)) }.max { $0.1 < $1.1 }
                let nombre = ProgrammeImporte(noeuds: [n]).nombre
                var m = Modification(.ajout, .ajouter(n, sous: parent, position: .max), origine: n.origines.first, original: n.original ?? n.titre,
                    propose: "\(n.type.libelle) : \(n.titre)" + (nombre > 1 ? L("analyse.son_contenu_0", " et son contenu ({0})", nombre - 1) : ""),
                    justification: L("analyse.absent_formation_actuelle", "Absent de la formation actuelle") + (parent.flatMap { existant.noeud($0)?.titre }.map { L("analyse.sera_ajoute_sous_0", ". Il sera ajouté sous « {0} »", $0) } ?? "") + ".", confiance: n.doute == nil ? 0.85 : 0.5)
                nouveaux += 1
                if let (e, r) = proche, r >= 0.5 {
                    doublonsProbables += 1
                    m.nature = .doublon; m.confiance = 1 - r
                    m.justification = L("analyse.ressemble_0_deja_present_acceptez", "Ressemble à « {0} », déjà présent. Acceptez seulement s'il s'agit d'un autre contenu.", e.libelleComplet)
                }
                modifications.append(m)
            }
        }
        voir(nouveau.noeuds, sous: nil)
    }
}
