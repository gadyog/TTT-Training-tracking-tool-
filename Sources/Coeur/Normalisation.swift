import Foundation

/// Réunit plusieurs analyses (un document ou un lot par analyse) en une seule structure.
public enum Assemblage {
    public struct Partie: Sendable {
        public var nom: String, programme: ProgrammeImporte
        /// Vrai si la partie prolonge la précédente (lot suivant d'un même document).
        public var suite: Bool
        public init(nom: String, programme: ProgrammeImporte, suite: Bool = false) { self.nom = nom; self.programme = programme; self.suite = suite }
    }

    /// La base contient tout ce qui a été détecté, dans l'ordre ; les regroupements sont des propositions.
    public static func reunir(_ parties: [Partie]) -> (base: ProgrammeImporte, modifications: [Modification]) {
        var base = ProgrammeImporte(), mods: [Modification] = []
        // Les lots d'un même document sont d'abord recollés, sans question : c'est notre découpage, pas celui du document.
        var docs: [Partie] = []
        for p in parties { if p.suite, !docs.isEmpty { recoller(p.programme, a: &docs[docs.count - 1].programme) } else { docs.append(p) } }
        base.titre = docs.first { !$0.programme.titre.isEmpty }?.programme.titre ?? ""
        for d in docs {
            let p = d.programme
            for (k, v) in [(\ProgrammeImporte.description, p.description), (\.domaine, p.domaine), (\.niveau, p.niveau), (\.objectif, p.objectif)] where !v.isEmpty {
                if base[keyPath: k].isEmpty { base[keyPath: k] = v } else if base[keyPath: k] != v { base[keyPath: k] += "\n" + v }
            }
            base.duree += p.duree; base.ignorees += p.ignorees; base.noeuds += p.noeuds
            base.tags += p.tags.filter { !base.tags.contains($0) }
        }
        guard docs.count > 1 else { return (base, mods) }

        // Deux documents qui numérotent chacun leurs chapitres à partir de 1 : un module par document.
        let racines = docs.map(\.programme.noeuds)
        let sansModule = racines.allSatisfy { !$0.isEmpty && !$0.contains { $0.type == .module } }
        var numeros = Set<String>(), repetes = false
        for r in racines { let n = Set(r.filter { $0.type == .chapitre }.compactMap(\.numero)); if !numeros.isDisjoint(with: n) { repetes = true }; numeros.formUnion(n) }
        if sansModule, repetes {
            for (i, d) in docs.enumerated() {
                let duDocument = !d.programme.titre.isEmpty
                var m = NoeudImport(type: .module, titre: duDocument ? d.programme.titre : d.nom)
                m.numero = "\(i + 1)"; m.origines = d.programme.noeuds.first?.origines ?? []; m.original = m.titre
                mods.append(Modification(.rattachement, .encadrer(m, contenu: d.programme.noeuds.map(\.id)), origine: m.origines.first,
                    original: L("analyse.chapitres_0_premier_niveau", "Chapitres de « {0} » au premier niveau", d.nom), propose: m.libelleComplet,
                    justification: L("analyse.chaque_document_numerote_ses_chapitres", "Chaque document numérote ses chapitres à partir de 1. ") + (duDocument ? L("analyse.nom_module_titre_document", "Le nom du module est le titre du document.") : L("analyse.nom_module_celui_fichier_verifier", "Le nom du module est celui du fichier : à vérifier.")), confiance: duDocument ? 0.75 : 0.5))
            }
            return (base, mods)
        }
        // « 2.3 … » en tête d'un document, quand le chapitre 2 est dans un document précédent.
        var avant: [NoeudImport] = []
        for r in racines {
            for n in r where n.type == .sousChapitre || n.type == .lecon {
                guard let c = n.numero?.components(separatedBy: ".").first, n.numero?.contains(".") == true else { continue }
                let l = ProgrammeImporte(noeuds: avant).plat.map(\.noeud).filter { $0.type == .chapitre && $0.numero == c }
                guard l.count == 1, let ch = l.first else { continue }
                mods.append(Modification(.rattachement, .deplacer(n.id, sous: ch.id, position: .max), origine: n.origines.first, original: n.original ?? n.titre, propose: L("commun.sous_0_2", "Sous {0}", ch.libelleComplet),
                    justification: L("analyse.numero_0_correspond_chapitre_1_2", "Le numéro {0} correspond au chapitre {1}, commencé dans un document précédent.", n.numero!, c), confiance: 0.85))
            }
            avant += r
        }
        return (base, mods)
    }

    /// Un lot peut reprendre des parents déjà connus : leurs enfants rejoignent l'original.
    static func recoller(_ p: ProgrammeImporte, a base: inout ProgrammeImporte) {
        func joindre(_ l: [NoeudImport], _ dans: inout [NoeudImport]) {
            for n in l {
                if let i = dans.lastIndex(where: { $0.type == n.type && $0.titre.normalise == n.titre.normalise && !n.type.estActivite && ($0.numero == n.numero || $0.numero == nil || n.numero == nil) }) {
                    dans[i].origines += n.origines.filter { !dans[i].origines.contains($0) }
                    if dans[i].duree == 0 { dans[i].duree = n.duree }
                    joindre(n.enfants, &dans[i].enfants)
                } else if let i = dans.indices.last, n.type.rang > dans[i].type.rang, !dans[i].type.estActivite { joindre([n], &dans[i].enfants) }
                else { dans.append(n) }
            }
        }
        joindre(p.noeuds, &base.noeuds)
        if base.titre.isEmpty { base.titre = p.titre }
        if base.objectif.isEmpty { base.objectif = p.objectif }
        base.ignorees += p.ignorees; if base.duree == 0 { base.duree = p.duree }
        base.tags += p.tags.filter { !base.tags.contains($0) }
    }
}

/// Propose des corrections de forme, sans jamais rien appliquer ni inventer.
public enum Normalisation {
    static let sigles: Set<String> = ["ia", "ai", "poo", "api", "sql", "html", "css", "json", "xml", "rest", "http", "https", "url", "pdf", "pmp", "pmi", "pmbok", "llm", "rag", "nlp", "gpu", "cpu", "aws", "gcp", "ci", "cd", "tp", "td", "qcm", "ui", "ux", "kpi", "roi", "etl", "erp", "crm", "rgpd", "gdpr", "it", "ml", "dl", "cnn", "rnn", "mlops", "devops", "raci", "okr", "sdk", "orm", "crud", "jwt", "tcp", "ip", "dns", "ssh", "csv", "raid"]
    static let propres: [String: String] = ["python": "Python", "java": "Java", "javascript": "JavaScript", "linux": "Linux", "docker": "Docker", "git": "Git", "github": "GitHub", "scrum": "Scrum", "excel": "Excel", "pandas": "pandas", "numpy": "NumPy", "claude": "Claude", "openai": "OpenAI", "azure": "Azure", "google": "Google", "safe": "SAFe", "mlops": "MLOps", "devops": "DevOps"]

    /// Titre écrit tout en majuscules : casse française, sigles connus préservés.
    static func casse(_ t: String) -> String? {
        let lettres = t.filter(\.isLetter)
        guard lettres.count > 4, lettres.allSatisfy(\.isUppercase) else { return nil }
        var debut = true, r = "", mot = ""
        func vider() {
            guard !mot.isEmpty else { return }
            let m = mot.lowercased()
            if let p = propres[m] { r += p } else if sigles.contains(m) { r += mot } else { r += debut ? m.prefix(1).uppercased() + m.dropFirst() : m }
            debut = false; mot = ""
        }
        for c in t { if c.isLetter || c.isNumber { mot.append(c) } else { vider(); r.append(c); if c == ":" { debut = true } } }
        vider()
        return r == t ? nil : r
    }
    static func entier(_ n: String?) -> Int? {
        guard let n else { return nil }
        if let i = Int(n) { return i }
        let v: [Character: Int] = ["i": 1, "v": 5, "x": 10, "l": 50, "c": 100], c = n.lowercased().map { v[$0] }
        guard !c.isEmpty, !c.contains(where: { $0 == nil }) else { return nil }
        let l = c.compactMap { $0 }
        return l.indices.reduce(0) { $0 + (l.indices.contains($1 + 1) && l[$1] < l[$1 + 1] ? -l[$1] : l[$1]) }
    }

    /// `intouchables` : éléments déjà suivis, que l'on ne propose pas de reformuler.
    public static func proposer(_ depart: ProgrammeImporte, sauf intouchables: Set<UUID> = [], tags: Bool = true) -> [Modification] {
        var p = depart, r: [Modification] = []
        func emettre(_ m: Modification) { r.append(m); p.appliquer(m.action) }
        func fixe(_ n: NoeudImport) -> Bool { intouchables.contains(n.id) }

        // 1. Rien d'incertain ne passe sans décision.
        for n in p.plat.map(\.noeud) where n.doute != nil && !fixe(n) {
            emettre(Modification(.incertain, .confirmer(n.id), origine: n.origines.first, original: n.original ?? n.titre, propose: "\(n.type.libelle) : \(n.titre)", justification: n.doute!, confiance: 0.4))
        }
        // 2. Titres.
        for n in p.plat.map(\.noeud) where !fixe(n) {
            var t = n.titre.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " :–—-•\t"))
            var pourquoi = L("analyse.espaces_ponctuation_superflus", "Espaces ou ponctuation superflus"), c = 0.95
            if let x = casse(t) { t = x; pourquoi = L("analyse.titre_tout_majuscules_mis_casse", "Titre tout en majuscules, mis en casse courante. Vérifiez les sigles"); c = 0.8 }
            if t != n.titre, !t.isEmpty { emettre(Modification(.titre, .renommer(n.id, t), origine: n.origines.first, original: n.original ?? n.titre, propose: t, justification: pourquoi + ".", confiance: c)) }
        }
        // 3. « Chapitre 1 », « Module II », « Partie 3 » qui se suivent au premier niveau : même niveau.
        let haut = p.noeuds.filter { !$0.type.estActivite }
        if Set(haut.map(\.type)) == [.module, .chapitre], haut.compactMap({ entier($0.numero) }) == Array(1...haut.count) {
            for n in haut where n.type == .chapitre && !fixe(n) {
                emettre(Modification(.niveau, .typer(n.id, .module), origine: n.origines.first, original: n.original ?? n.titre, propose: L("analyse.module_0", "Module : {0}", n.titre), justification: L("analyse.suivi_modules_parties_continuent_sa", "Il est suivi de modules ou de parties qui continuent sa numérotation (1 à {0}).", haut.count), confiance: 0.75))
            }
        }
        // 4. Doublons structurels.
        var globaux: [String: NoeudImport] = [:]
        func doublons(_ l: [NoeudImport]) {
            var vus: [String: NoeudImport] = [:]
            for n in l {
                let cle = n.type.rawValue + "|" + n.titre.normalise, large = n.type.rang <= 2
                if let d = vus[cle] ?? (large ? globaux[cle] : nil), !fixe(n), !(n.type.estActivite && n.numero != d.numero), n.titre.normalise.count > 2 {
                    emettre(Modification(.doublon, .fusionner(n.id, dans: d.id), origine: n.origines.first, original: n.original ?? n.titre, propose: L("analyse.reuni_0", "Réuni avec « {0} »", d.libelleComplet), justification: L("analyse.meme_titre_meme_niveau_contenu", "Même titre et même niveau. Le contenu et les pages des deux sont gardés."), confiance: 0.8))
                } else { vus[cle] = n; if large { globaux[cle] = n } }
                doublons(n.enfants)
            }
        }
        doublons(p.noeuds)
        // 5. Ruptures de hiérarchie.
        for n in p.noeuds where n.type.rang > 2 && !fixe(n) && ![.projet, .evaluation].contains(n.type) {
            guard let i = p.position(n.id), let c = p.noeuds[..<i].last(where: { $0.type.rang <= 2 }) else { continue }
            var cible = c
            if c.type == .module, let d = c.enfants.last(where: { $0.type == .chapitre }) { cible = d }
            emettre(Modification(.rattachement, .deplacer(n.id, sous: cible.id, position: .max), origine: n.origines.first, original: n.original ?? n.titre, propose: L("commun.sous_0", "Sous « {0} »", cible.libelleComplet), justification: L("analyse.0_sans_chapitre_range_sous", "{0} sans chapitre : rangé sous le chapitre qui le précède.", n.type.libelle), confiance: 0.55))
        }
        func niveaux(_ l: [NoeudImport], _ parent: NoeudImport) {
            for n in l {
                var x = n
                if !n.type.estActivite, !fixe(n), parent.type.rang >= n.type.rang, let t = TypeElement.allCases.first(where: { $0.rang == parent.type.rang + 1 && !$0.estActivite }) {
                    emettre(Modification(.niveau, .typer(n.id, t), origine: n.origines.first, original: "\(n.type.libelle) : \(n.titre)", propose: "\(t.libelle) : \(n.titre)", justification: L("analyse.place_element_type_0", "Il est placé dans un élément de type {0}.", parent.type.libelle.lowercased()), confiance: 0.6))
                    x.type = t
                }
                niveaux(n.enfants, x)
            }
        }
        for n in p.noeuds { niveaux(n.enfants, n) }
        // 6. Numérotation des modules et des chapitres, seulement là où le document numérote.
        func numeroter(_ l: [NoeudImport], _ type: TypeElement) {
            let v = l.filter { $0.type == type }
            guard v.contains(where: { $0.numero != nil }), !v.contains(where: fixe) else { return }
            let ns = v.map { entier($0.numero) }, valides = ns.compactMap { $0 }
            // Une suite croissante sans trou est gardée telle quelle, même si elle ne part pas de 1.
            let suite = valides.count == v.count && zip(valides, valides.dropFirst()).allSatisfy { $1 == $0 + 1 }
            let premier = valides.first ?? 1
            for (i, n) in v.enumerated() {
                let voulu = "\(suite ? valides[i] : premier + i)"
                guard n.numero != voulu else { continue }
                emettre(Modification(.numero, .numeroter(n.id, voulu), origine: n.origines.first, original: n.original ?? n.titre, propose: TypeElement.libelle(type, voulu, n.titre),
                    justification: n.numero == nil ? L("analyse.element_sans_numero_suite_numerotee", "Élément sans numéro dans une suite numérotée.") : suite ? L("analyse.chiffres_arabes_tous_numeros", "Chiffres arabes pour tous les numéros.") : L("analyse.suite_numeros_trou_doublon", "La suite des numéros a un trou ou un doublon."), confiance: suite ? 0.95 : 0.6))
            }
        }
        numeroter(p.noeuds, .module)
        let tousChapitres = p.plat.map(\.noeud).filter { $0.type == .chapitre }, nums = tousChapitres.compactMap { entier($0.numero) }
        if Set(nums).count == nums.count { numeroter(tousChapitres, .chapitre) } else { numeroter(p.noeuds, .chapitre); for m in p.noeuds { numeroter(m.enfants, .chapitre) } }
        // 7. Tags.
        guard tags else { return r }
        if p.tags.isEmpty, intouchables.isEmpty {
            let t = Suggestions.tags(pour: ([p.titre, p.domaine, p.objectif, p.description] + p.noeuds.map(\.titre)).joined(separator: " "))
            if !t.isEmpty { emettre(Modification(.tags, .tags(nil, t), original: L("analyse.formation_sans_tag", "Formation sans tag"), propose: t.map { "#" + $0 }.joined(separator: " "), justification: L("analyse.apres_mots_titre_objectifs_chapitres", "D'après les mots du titre, des objectifs et des chapitres."), confiance: 0.6)) }
        }
        for n in p.plat.map(\.noeud) where n.tags.isEmpty && !fixe(n) && (n.type.rang <= 2 || n.type.estActivite) {
            var t = Suggestions.tags(pour: n.titre)
            if n.type == .exercice { t.append("Exercice") } else if n.type == .projet, !t.contains("Projet") { t.append("Projet") }
            if !t.isEmpty { emettre(Modification(.tags, .tags(n.id, t), origine: n.origines.first, original: n.original ?? n.titre, propose: t.map { "#" + $0 }.joined(separator: " "), justification: n.type.estActivite && t.count == 1 ? L("analyse.apres_type_element", "D'après le type de l'élément.") : L("commun.apres_mots_titre", "D'après les mots du titre."), confiance: 0.6)) }
        }
        return r
    }
}

/// Retrouve dans les documents les éléments nommés par une IA. Ce qui est introuvable reste sans source et signalé.
public enum Rattachement {
    public static func rattacher(_ p: inout ProgrammeImporte, a lignes: [LigneSource]) {
        let norm = lignes.map { " " + $0.texte.normalise + " " }
        let pagesSommaire = Set(lignes.indices.filter { ["sommaire", "table des matieres"].contains(norm[$0].trimmingCharacters(in: .whitespaces)) }.compactMap { lignes[$0].origine })
        let corps = lignes.indices.filter { i in !(lignes[i].origine.map(pagesSommaire.contains) ?? false) && lignes[i].texte.range(of: #"(\.\s?){4,}|…"#, options: .regularExpression) == nil }
        var depuis = 0
        for n in p.plat.map(\.noeud) where n.origines.isEmpty {
            let t = " " + n.titre.normalise + " "
            guard t.count > 2 else { continue }
            let i = corps.first { $0 >= depuis && norm[$0].contains(t) } ?? corps.first { norm[$0].contains(t) } ?? lignes.indices.first { norm[$0].contains(t) }
            if let i {
                p.modifier(n.id) { $0.original = lignes[i].texte; $0.origines = lignes[i].origine.map { [$0] } ?? [] }
                if i >= depuis { depuis = i }
            } else if !(" " + norm.joined().replacingOccurrences(of: "  ", with: " ") + " ").contains(t) {
                p.modifier(n.id) { $0.doute = L("analyse.titre_absent_document_peut_etre", "Titre absent du document : peut-être inventé par l'IA") }
            }
        }
    }
}
