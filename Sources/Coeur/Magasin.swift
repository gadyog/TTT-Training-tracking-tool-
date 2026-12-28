import Foundation

/// Point d'entrée unique pour lire et modifier les données. Chaque écriture est
/// une transaction SQLite, puis la photographie en mémoire est recalculée.
public final class Magasin {
    public private(set) var biblio = Bibliotheque()
    private let base: BaseSQLite

    public init(chemin: String) throws {
        base = try BaseSQLite(chemin: chemin)
        try migrer()
        try charger()
    }

    public static let versionActuelle = 3
    /// Format d'une base existante, lu sans la modifier ; nil si elle est illisible.
    public static func version(chemin: String) -> Int? { (try? BaseSQLite(chemin: chemin).executer("PRAGMA user_version").first?["user_version"]?.int) ?? nil }

    private func migrer() throws {
        let version = try base.executer("PRAGMA user_version").first?["user_version"]?.int ?? 0
        guard version <= Self.versionActuelle else { throw ErreurBase(message: L("donnees.donnees_viennent_version_plus_recente", "ces données viennent d'une version plus récente de l'application.")) }
        if version < 1 {
            try base.transaction {
                let dates = "debutPrevu REAL, finPrevue REAL, debutReel REAL, finReelle REAL, dureeEstimee REAL NOT NULL, progression REAL NOT NULL, statut TEXT NOT NULL"
                try base.executer("CREATE TABLE formations (id TEXT PRIMARY KEY, titre TEXT NOT NULL, description TEXT NOT NULL, domaine TEXT NOT NULL, niveau TEXT NOT NULL, objectif TEXT NOT NULL, \(dates), archivee INTEGER NOT NULL, creeLe REAL NOT NULL)")
                try base.executer("CREATE TABLE elements (id TEXT PRIMARY KEY, formationId TEXT NOT NULL REFERENCES formations(id) ON DELETE CASCADE, parentId TEXT REFERENCES elements(id) ON DELETE CASCADE, type TEXT NOT NULL, titre TEXT NOT NULL, ordre INTEGER NOT NULL, \(dates), commentaire TEXT NOT NULL)")
                try base.executer("CREATE TABLE sessions (id TEXT PRIMARY KEY, formationId TEXT NOT NULL REFERENCES formations(id) ON DELETE CASCADE, elementId TEXT REFERENCES elements(id) ON DELETE CASCADE, debut REAL NOT NULL, duree REAL NOT NULL CHECK (duree >= 0), note TEXT NOT NULL, planifiee INTEGER NOT NULL)")
                try base.executer("CREATE TABLE tags (id TEXT PRIMARY KEY, nom TEXT NOT NULL UNIQUE, couleur TEXT NOT NULL)")
                try base.executer("CREATE TABLE liens (cible TEXT NOT NULL, tag TEXT NOT NULL REFERENCES tags(id) ON DELETE CASCADE, PRIMARY KEY (cible, tag))")
                try base.executer("CREATE TABLE etat (cle TEXT PRIMARY KEY, valeur TEXT NOT NULL)")
                for s in ["elements(formationId)", "elements(parentId)", "sessions(formationId)", "sessions(elementId)"] {
                    try base.executer("CREATE INDEX i_\(s.filter(\.isLetter)) ON \(s)")
                }
                for t in Tag.predefinis { try ecrire(t) }
                try base.executer("PRAGMA user_version = 1")
            }
        }
        if version < 2 {
            try base.transaction {
                try base.executer("ALTER TABLE elements ADD COLUMN fiche TEXT NOT NULL DEFAULT '{}'")
                try base.executer("PRAGMA user_version = 2")
            }
        }
        if version < 3 {
            try base.transaction {
                try base.executer("ALTER TABLE formations ADD COLUMN suivie INTEGER NOT NULL DEFAULT 1")
                try base.executer("ALTER TABLE elements ADD COLUMN numero TEXT")
                try base.executer("CREATE TABLE documents (id TEXT PRIMARY KEY, nom TEXT NOT NULL, taille INTEGER NOT NULL, controle INTEGER NOT NULL, pages INTEGER NOT NULL, ajouteLe REAL NOT NULL, composition TEXT)")
                try base.executer("CREATE TABLE rattachements (formationId TEXT NOT NULL REFERENCES formations(id) ON DELETE CASCADE, document TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE, ordre INTEGER NOT NULL, PRIMARY KEY (formationId, document))")
                try base.executer("CREATE TABLE pages (document TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE, page INTEGER NOT NULL, lignes TEXT NOT NULL, PRIMARY KEY (document, page))")
                try base.executer("CREATE TABLE sources (elementId TEXT NOT NULL REFERENCES elements(id) ON DELETE CASCADE, document TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE, page INTEGER NOT NULL, texte TEXT NOT NULL, PRIMARY KEY (elementId, document, page))")
                try base.executer("CREATE TABLE historique (id TEXT PRIMARY KEY, formationId TEXT NOT NULL REFERENCES formations(id) ON DELETE CASCADE, date REAL NOT NULL, action TEXT NOT NULL, resume TEXT NOT NULL, contenu TEXT NOT NULL)")
                try base.executer("CREATE TABLE brouillons (id TEXT PRIMARY KEY, etat TEXT NOT NULL, titre TEXT NOT NULL, majLe REAL NOT NULL, contenu TEXT NOT NULL)")
                try base.executer("CREATE TABLE conversations (id TEXT PRIMARY KEY, formationId TEXT NOT NULL REFERENCES formations(id) ON DELETE CASCADE, elementId TEXT REFERENCES elements(id) ON DELETE CASCADE, majLe REAL NOT NULL, messages TEXT NOT NULL)")
                try base.executer("CREATE TABLE usages_ia (id TEXT PRIMARY KEY, date REAL NOT NULL, profil TEXT NOT NULL, modele TEXT NOT NULL, action TEXT NOT NULL, entree INTEGER NOT NULL, sortie INTEGER NOT NULL, cout REAL, reussi INTEGER NOT NULL)")
                try base.executer("CREATE INDEX i_historique ON historique(formationId)")
                try base.executer("PRAGMA user_version = 3")
            }
        }
    }

    /// Contrôle interne de SQLite et des liens entre tables.
    public func controlerIntegrite() throws {
        guard try base.executer("PRAGMA integrity_check").first?["integrity_check"]?.chaine == "ok" else { throw ErreurBase(message: L("donnees.controle_integrite_echoue", "le contrôle d'intégrité a échoué.")) }
        guard try base.executer("PRAGMA foreign_key_check").isEmpty else { throw ErreurBase(message: L("donnees.donnees_liees_manquantes", "des données liées sont manquantes.")) }
    }

    private func charger() throws { biblio = try lire() }
    private func lire() throws -> Bibliotheque {
        var b = Bibliotheque()
        func statut(_ l: [String: Valeur]) -> Statut { l["statut"]?.chaine.flatMap(Statut.init) ?? .nonCommencee }
        for l in try base.executer("SELECT * FROM formations ORDER BY creeLe") {
            guard let id = l["id"]?.uuid else { continue }
            var f = Formation(titre: l["titre"]?.chaine ?? "")
            f.id = id; f.description = l["description"]?.chaine ?? ""; f.domaine = l["domaine"]?.chaine ?? ""
            f.niveau = l["niveau"]?.chaine ?? ""; f.objectif = l["objectif"]?.chaine ?? ""
            f.debutPrevu = l["debutPrevu"]?.date; f.finPrevue = l["finPrevue"]?.date
            f.debutReel = l["debutReel"]?.date; f.finReelle = l["finReelle"]?.date
            f.dureeEstimee = l["dureeEstimee"]?.double ?? 0; f.progression = l["progression"]?.double ?? 0
            f.statut = statut(l); f.archivee = l["archivee"]?.int == 1; f.suivie = l["suivie"]?.int != 0; f.creeLe = l["creeLe"]?.date ?? Date()
            b.formations.append(f)
        }
        for l in try base.executer("SELECT * FROM elements") {
            guard let id = l["id"]?.uuid, let fid = l["formationId"]?.uuid else { continue }
            var e = Element(formationId: fid, parentId: l["parentId"]?.uuid, type: l["type"]?.chaine.flatMap(TypeElement.init) ?? .lecon, titre: l["titre"]?.chaine ?? "")
            e.id = id; e.ordre = l["ordre"]?.int ?? 0; e.numero = l["numero"]?.chaine
            e.debutPrevu = l["debutPrevu"]?.date; e.finPrevue = l["finPrevue"]?.date
            e.debutReel = l["debutReel"]?.date; e.finReelle = l["finReelle"]?.date
            e.dureeEstimee = l["dureeEstimee"]?.double ?? 0; e.progression = l["progression"]?.double ?? 0
            e.statut = statut(l); e.commentaire = l["commentaire"]?.chaine ?? ""
            if let f = l["fiche"]?.chaine, f != "{}" { e.fiche = try JSONDecoder().decode(Fiche.self, from: Data(f.utf8)) }
            b.elements[id] = e
        }
        for l in try base.executer("SELECT * FROM sessions ORDER BY debut") {
            guard let id = l["id"]?.uuid, let fid = l["formationId"]?.uuid, let debut = l["debut"]?.date else { continue }
            var s = Session(formationId: fid, elementId: l["elementId"]?.uuid, debut: debut, duree: l["duree"]?.double ?? 0, note: l["note"]?.chaine ?? "", planifiee: l["planifiee"]?.int == 1)
            s.id = id; b.sessions.append(s)
        }
        for l in try base.executer("SELECT * FROM tags") {
            guard let id = l["id"]?.uuid else { continue }
            var t = Tag(nom: l["nom"]?.chaine ?? "", couleur: l["couleur"]?.chaine ?? "#888888"); t.id = id; b.tags.append(t)
        }
        b.tags.sort { $0.nom.normalise < $1.nom.normalise }
        for l in try base.executer("SELECT * FROM liens") {
            if let c = l["cible"]?.uuid, let t = l["tag"]?.uuid { b.liens[c, default: []].insert(t) }
        }
        for l in try base.executer("SELECT * FROM documents ORDER BY ajouteLe, nom") {
            guard let id = l["id"]?.uuid else { continue }
            var d = DocumentSource(nom: l["nom"]?.chaine ?? "", taille: l["taille"]?.int ?? 0, controle: UInt32(truncatingIfNeeded: l["controle"]?.int ?? 0), pages: l["pages"]?.int ?? 0)
            d.id = id; d.ajouteLe = l["ajouteLe"]?.date ?? Date()
            if let c = l["composition"]?.chaine { d.composition = try JSONDecoder().decode([DocumentSource.Troncon].self, from: Data(c.utf8)) }
            b.documents.append(d)
        }
        for l in try base.executer("SELECT * FROM rattachements ORDER BY ordre") { if let f = l["formationId"]?.uuid, let d = l["document"]?.uuid { b.rattachements[f, default: []].append(d) } }
        for l in try base.executer("SELECT * FROM sources ORDER BY rowid") {
            if let e = l["elementId"]?.uuid, let d = l["document"]?.uuid { b.sourcesPar[e, default: []].append(SourceElement(elementId: e, origine: Origine(document: d, page: l["page"]?.int ?? 1), texte: l["texte"]?.chaine ?? "")) }
        }
        b.marquage = lireEtat(Marquage.cle, Marquage.self) ?? Marquage()
        b.recalculer()
        return b
    }

    /// Applique une modification : transaction, puis relecture. En cas d'erreur, rien ne change.
    private func modifier(_ bloc: () throws -> Void) throws { try base.transaction(bloc); try charger() }

    /// Les marques des éléments disparus ne sont pas gardées.
    func ecrire(_ m: Marquage) throws {
        var m = m
        m.posees = m.posees.filter { x in UUID(uuidString: x.key).map { biblio.elements[$0] != nil } == true }
        try modifier { try ecrireEtat(Marquage.cle, m) }
    }

    // MARK: Écriture brute
    private func ecrire(_ f: Formation) throws {
        try base.remplacer("formations", [("id", .u(f.id)), ("titre", .t(f.titre)), ("description", .t(f.description)), ("domaine", .t(f.domaine)), ("niveau", .t(f.niveau)), ("objectif", .t(f.objectif)), ("debutPrevu", .d(f.debutPrevu)), ("finPrevue", .d(f.finPrevue)), ("debutReel", .d(f.debutReel)), ("finReelle", .d(f.finReelle)), ("dureeEstimee", .reel(f.dureeEstimee)), ("progression", .reel(f.progression)), ("statut", .t(f.statut.rawValue)), ("archivee", .entier(f.archivee ? 1 : 0)), ("suivie", .entier(f.suivie ? 1 : 0)), ("creeLe", .d(f.creeLe))])
    }
    private func ecrire(_ e: Element) throws {
        try base.remplacer("elements", [("id", .u(e.id)), ("formationId", .u(e.formationId)), ("parentId", .u(e.parentId)), ("type", .t(e.type.rawValue)), ("titre", .t(e.titre)), ("numero", e.numero.map(Valeur.t) ?? .nul), ("ordre", .entier(e.ordre)), ("debutPrevu", .d(e.debutPrevu)), ("finPrevue", .d(e.finPrevue)), ("debutReel", .d(e.debutReel)), ("finReelle", .d(e.finReelle)), ("dureeEstimee", .reel(e.dureeEstimee)), ("progression", .reel(e.progression)), ("statut", .t(e.statut.rawValue)), ("commentaire", .t(e.commentaire)), ("fiche", .t(e.fiche.estVide ? "{}" : String(decoding: try JSONEncoder().encode(e.fiche), as: UTF8.self)))])
    }
    private func ecrire(_ s: Session) throws {
        try base.remplacer("sessions", [("id", .u(s.id)), ("formationId", .u(s.formationId)), ("elementId", .u(s.elementId)), ("debut", .d(s.debut)), ("duree", .reel(max(0, s.duree))), ("note", .t(s.note)), ("planifiee", .entier(s.planifiee ? 1 : 0))])
    }
    private func ecrire(_ t: Tag) throws { try base.remplacer("tags", [("id", .u(t.id)), ("nom", .t(t.nom)), ("couleur", .t(t.couleur))]) }
    private func ecrireTags(_ ids: Set<UUID>, sur cible: UUID) throws {
        try base.executer("DELETE FROM liens WHERE cible = ?", [.u(cible)])
        for t in ids { try base.executer("INSERT INTO liens VALUES (?, ?)", [.u(cible), .u(t)]) }
    }

    // MARK: Formations
    public func enregistrer(_ f: Formation, tags: Set<UUID>? = nil) throws {
        var f = f
        let avant = biblio.formation(f.id)?.statut
        try Self.verifier(f.debutPrevu, f.finPrevue, L("donnees.prevu", "prévu")); try Self.verifier(f.debutReel, f.finReelle, L("donnees.reel", "réel"))
        f.finReelle = Self.fin(f.finReelle, avant: avant, apres: f.statut)
        try modifier {
            try ecrire(f)
            if let tags { try ecrireTags(tags, sur: f.id) }
        }
    }
    public func archiver(_ id: UUID, _ oui: Bool) throws {
        guard var f = biblio.formation(id) else { return }
        f.archivee = oui; try modifier { try ecrire(f) }
    }
    public func supprimer(formation id: UUID) throws {
        let cibles = [id] + biblio.descendants(id).map(\.id)
        try modifier {
            for c in cibles { try base.executer("DELETE FROM liens WHERE cible = ?", [.u(c)]) }
            try base.executer("DELETE FROM formations WHERE id = ?", [.u(id)])
        }
    }
    /// Copie le programme et les tags, remis à zéro : ni sessions, ni dates, ni progression.
    @discardableResult
    public func dupliquer(_ id: UUID) throws -> UUID? {
        guard let f = biblio.formation(id) else { return nil }
        var copie = f
        copie.id = UUID(); copie.titre = f.titre + L("donnees.copie", " (copie)"); copie.creeLe = Date(); copie.archivee = false
        copie.statut = .nonCommencee; copie.progression = 0
        copie.debutPrevu = nil; copie.finPrevue = nil; copie.debutReel = nil; copie.finReelle = nil
        var ids = [id: copie.id], marquage = biblio.marquage
        try modifier {
            try ecrire(copie); try ecrireTags(biblio.liens[id] ?? [], sur: copie.id)
            try rattacher(biblio.rattachements[id] ?? [], a: copie.id)
            for e in biblio.descendants(id) {       // parents avant enfants
                var n = Element(formationId: copie.id, parentId: e.parentId.flatMap { ids[$0] }, type: e.type, titre: e.titre)
                n.ordre = e.ordre; n.dureeEstimee = e.dureeEstimee; n.numero = e.numero; ids[e.id] = n.id
                try ecrire(n); try ecrireTags(biblio.liens[e.id] ?? [], sur: n.id)
                for x in biblio.sources(de: e.id) { try ecrireSource(n.id, x.origine, x.texte) }
                marquage.poser(marquage.sur(e.id), sur: n.id)
            }
            try ecrireEtat(Marquage.cle, marquage)
        }
        return copie.id
    }

    // MARK: Éléments
    /// Seul un choix explicite termine un élément : ni une session, ni 100 % de progression, ni la fin
    /// de ses sous-éléments ne le font. `terminerContenu` étend ce choix à tout ce qu'il contient.
    public func enregistrer(_ e: Element, tags: Set<UUID>? = nil, terminerContenu: Bool = false) throws {
        var e = e
        let avant = biblio.elements[e.id]
        try Self.verifier(e.debutPrevu, e.finPrevue, L("donnees.prevu", "prévu")); try Self.verifier(e.debutReel, e.finReelle, L("donnees.reel", "réel"))
        if avant == nil { e.ordre = (biblio.enfants(e.parentId ?? e.formationId).map(\.ordre).max() ?? -1) + 1 }
        e.progression = min(1, max(0, e.progression))
        let statutChoisi = avant != nil && avant!.statut != e.statut
        if biblio.enfants(e.id).isEmpty {
            if !statutChoisi {
                if e.progression > 0, e.statut == .nonCommencee { e.statut = .enCours }
                if e.progression < 1, e.statut == .terminee, avant != nil { e.statut = .enCours }
            }
            if e.statut == .terminee { e.progression = 1 }
            if e.statut == .nonCommencee { e.progression = 0 }
        }
        e.finReelle = Self.fin(e.finReelle, avant: avant?.statut, apres: e.statut)
        try modifier {
            try ecrire(e)
            if let tags { try ecrireTags(tags, sur: e.id) }
            if e.statut == .terminee, terminerContenu {
                for var d in biblio.descendants(e.id) where d.statut != .terminee && d.statut != .abandonnee {
                    d.statut = .terminee; d.finReelle = d.finReelle ?? e.finReelle
                    if biblio.enfants(d.id).isEmpty { d.progression = 1 }
                    try ecrire(d)
                }
            }
            if avant?.statut != e.statut { try propager(depuis: e, rouvert: avant?.statut == .terminee) }
        }
    }

    private static func fin(_ d: Date?, avant: Statut?, apres: Statut) -> Date? {
        if apres == .terminee { return d ?? Date() }
        return avant == .terminee ? nil : d
    }
    private static func verifier(_ a: Date?, _ z: Date?, _ nature: String) throws {
        guard let a, let z, Calendar.francais.startOfDay(for: z) < Calendar.francais.startOfDay(for: a) else { return }
        throw ErreurBase(message: L("donnees.date_fin_0_precede_date", "la date de fin ({0}) précède la date de début.", nature))
    }

    /// Un parent démarre avec ses enfants, et se rouvre si l'un d'eux est rouvert. Il ne se termine jamais seul.
    private func propager(depuis e: Element, rouvert: Bool = false) throws {
        guard e.statut != .nonCommencee && e.statut != .abandonnee || rouvert else { return }
        func change(_ s: Statut) -> Bool { s == .nonCommencee || (s == .terminee && rouvert) }
        var parent = e.parentId
        while let p = parent, var x = biblio.elements[p] {
            if change(x.statut) { x.finReelle = nil; x.statut = .enCours; try ecrire(x) }
            parent = x.parentId
        }
        if var f = biblio.formation(e.formationId), change(f.statut) { f.finReelle = nil; f.statut = .enCours; try ecrire(f) }
    }

    /// Réunit deux éléments : sessions, contenu, tags et notes de `source` rejoignent `cible`, puis `source` disparaît.
    public func fusionner(_ source: UUID, dans cible: UUID) throws {
        guard source != cible, let s = biblio.elements[source], var c = biblio.elements[cible], s.formationId == c.formationId,
              !biblio.descendants(source).contains(where: { $0.id == cible }) else { throw ErreurBase(message: L("donnees.deux_elements_peuvent_etre_fusionnes", "ces deux éléments ne peuvent pas être fusionnés.")) }
        func joindre(_ a: String, _ b: String) -> String { a.isEmpty ? b : b.isEmpty || a == b ? a : a + "\n\n" + b }
        c.commentaire = joindre(c.commentaire, s.commentaire)
        c.fiche.notes = joindre(c.fiche.notes, s.fiche.notes); c.fiche.resume = joindre(c.fiche.resume, s.fiche.resume)
        c.fiche.difficultes = joindre(c.fiche.difficultes, s.fiche.difficultes); c.fiche.aReviser = joindre(c.fiche.aReviser, s.fiche.aReviser)
        c.fiche.references = joindre(c.fiche.references, s.fiche.references)
        c.fiche.liens += s.fiche.liens; c.fiche.pieces += s.fiche.pieces; c.fiche.taches += s.fiche.taches
        if c.dureeEstimee == 0 { c.dureeEstimee = s.dureeEstimee }
        if c.statut == .nonCommencee, s.statut != .nonCommencee { c.statut = s.statut; c.progression = s.progression; c.finReelle = s.finReelle }
        c.debutReel = [c.debutReel, s.debutReel].compactMap { $0 }.min()
        let tags = (biblio.liens[cible] ?? []).union(biblio.liens[source] ?? [])
        var ordre = (biblio.enfants(cible).map(\.ordre).max() ?? -1) + 1
        var marquage = biblio.marquage; marquage.poser(marquage.sur(cible).union(marquage.sur(source)), sur: cible); marquage.poser([], sur: source)
        try modifier {
            try ecrireEtat(Marquage.cle, marquage)
            try ecrire(c); try ecrireTags(tags, sur: cible)
            for x in biblio.sources(de: source) { try ecrireSource(cible, x.origine, x.texte) }
            for var x in biblio.sessionsDirectes(source) { x.elementId = cible; try ecrire(x) }
            for var e in biblio.enfants(source) { e.parentId = cible; e.ordre = ordre; ordre += 1; try ecrire(e) }
            try base.executer("DELETE FROM liens WHERE cible = ?", [.u(source)])
            try base.executer("DELETE FROM elements WHERE id = ?", [.u(source)])
        }
    }

    /// Supprime l'élément, son contenu et leurs sessions.
    public func supprimer(element id: UUID) throws {
        guard biblio.elements[id] != nil else { return }
        let cibles = [id] + biblio.descendants(id).map(\.id)
        try modifier {
            for c in cibles { try base.executer("DELETE FROM liens WHERE cible = ?", [.u(c)]) }
            try base.executer("DELETE FROM elements WHERE id = ?", [.u(id)])
        }
    }

    /// Déplace un élément sous un autre parent (nil : racine), à la position donnée parmi ses futurs frères.
    public func deplacer(_ id: UUID, sous parent: UUID?, position: Int) throws {
        guard var e = biblio.elements[id], parent != id else { return }
        if let parent {
            guard biblio.elements[parent]?.formationId == e.formationId, !biblio.descendants(id).contains(where: { $0.id == parent }) else { return }
        }
        e.parentId = parent
        var freres = biblio.enfants(parent ?? e.formationId).filter { $0.id != id }
        freres.insert(e, at: min(max(0, position), freres.count))
        try modifier {
            for (i, var f) in freres.enumerated() { f.ordre = i; try ecrire(f) }
            try propager(depuis: e)
        }
    }

    // MARK: Sessions
    public func enregistrer(_ s: Session) throws { try enregistrer(sessions: [s]) }
    public func enregistrer(sessions: [Session]) throws {
        for s in sessions {
            if biblio.formation(s.formationId)?.suivie == false { throw ErreurBase(message: L("donnees.formation_seulement_bibliotheque_activez_son", "cette formation est seulement dans la bibliothèque. Activez son suivi avant d'y enregistrer du temps.")) }
            guard s.duree > 0 else { throw ErreurBase(message: L("donnees.duree_session_doit_etre_superieure", "la durée d'une session doit être supérieure à zéro.")) }
            guard !biblio.sessions.contains(where: { $0.id != s.id && $0.elementId == s.elementId && $0.formationId == s.formationId && $0.debut == s.debut && $0.duree == s.duree && $0.planifiee == s.planifiee }) else { throw ErreurBase(message: L("donnees.session_existe_deja_meme_element", "cette session existe déjà (même élément, même heure, même durée).")) }
        }
        try modifier {
            for s in sessions {
                try ecrire(s)
                guard !s.planifiee else { continue }
                // Travailler sur un élément le fait démarrer.
                if let id = s.elementId, var e = biblio.elements[id] {
                    if e.statut == .nonCommencee { e.statut = .enCours; try ecrire(e) }
                    try propager(depuis: e)
                } else if var f = biblio.formation(s.formationId), f.statut == .nonCommencee { f.statut = .enCours; try ecrire(f) }
            }
        }
    }
    public func supprimer(session id: UUID) throws { try modifier { try base.executer("DELETE FROM sessions WHERE id = ?", [.u(id)]) } }
    /// Décale toutes les sessions planifiées à partir d'une date, d'un nombre de jours.
    public func decalerPlanifiees(formation: UUID?, aPartirDe: Date, jours: Int) throws {
        try modifier {
            for var s in biblio.sessions where s.planifiee && s.debut >= aPartirDe && (formation == nil || s.formationId == formation) {
                s.debut = Calendar.francais.date(byAdding: .day, value: jours, to: s.debut) ?? s.debut; try ecrire(s)
            }
        }
    }

    // MARK: Planification
    /// Décale les dates prévues d'une formation ou d'un élément, avec tout son contenu non terminé.
    public func decaler(_ id: UUID, jours: Int) throws {
        func plus(_ d: Date?) -> Date? { d.flatMap { Calendar.francais.date(byAdding: .day, value: jours, to: $0) } }
        try modifier {
            if var f = biblio.formation(id) { f.debutPrevu = plus(f.debutPrevu); f.finPrevue = plus(f.finPrevue); try ecrire(f) }
            for var e in [biblio.elements[id]].compactMap({ $0 }) + biblio.descendants(id) where e.id == id || (e.statut != .terminee && e.statut != .abandonnee) {
                e.debutPrevu = plus(e.debutPrevu); e.finPrevue = plus(e.finPrevue); try ecrire(e)
            }
        }
    }
    /// Répartit les chapitres (ou le contenu de premier niveau) d'une formation selon un rythme hebdomadaire.
    /// Les éléments terminés ou abandonnés gardent leurs dates. Renvoie ceux qui n'ont pas de durée estimée.
    @discardableResult
    public func planifier(_ id: UUID, debut: Date, heuresParSemaine: Double) throws -> [Element] {
        guard heuresParSemaine > 0, var f = biblio.formation(id) else { return [] }
        let c = Calendar.francais, parJour = heuresParSemaine * 3600 / 7
        var cumul = 0.0, sans: [Element] = [], ecrits: [Element] = []
        func jour(_ secondes: Double) -> Date { c.date(byAdding: .day, value: Int(secondes / parJour), to: c.startOfDay(for: debut))! }
        func poser(_ e: Element) -> (Date, Date)? {
            guard e.statut != .terminee, e.statut != .abandonnee else { return nil }
            var x = e
            let enfants = biblio.enfants(e.id)
            if e.type == .module, !enfants.isEmpty {
                let d = enfants.compactMap(poser)
                guard let a = d.map(\.0).min(), let b = d.map(\.1).max() else { return nil }
                x.debutPrevu = a; x.finPrevue = b; ecrits.append(x); return (a, b)
            }
            let reste = biblio.synthese(e.id).restante
            guard reste > 0 else { sans.append(e); return nil }
            x.debutPrevu = jour(cumul); cumul += reste; x.finPrevue = max(x.debutPrevu!, jour(max(0, cumul - 1)))
            ecrits.append(x); return (x.debutPrevu!, x.finPrevue!)
        }
        let dates = biblio.enfants(id).compactMap(poser)
        guard let a = dates.map(\.0).min(), let b = dates.map(\.1).max() else { return sans }
        f.debutPrevu = a; f.finPrevue = b
        try modifier { try ecrire(f); for e in ecrits { try ecrire(e) } }
        return sans
    }

    // MARK: Tags
    public func enregistrer(_ t: Tag) throws {
        var t = t
        t.nom = Tag.nettoyer(t.nom)
        guard !t.nom.isEmpty else { throw ErreurBase(message: L("donnees.tag_doit_avoir_nom", "un tag doit avoir un nom.")) }
        guard !biblio.tags.contains(where: { $0.id != t.id && $0.nom.normalise == t.nom.normalise }) else { throw ErreurBase(message: L("donnees.tag_0_existe_deja", "le tag #{0} existe déjà.", t.nom)) }
        try modifier { try ecrire(t) }
    }
    public func supprimer(tag id: UUID) throws { try modifier { try base.executer("DELETE FROM tags WHERE id = ?", [.u(id)]) } }
    public func definirTags(_ ids: Set<UUID>, sur cible: UUID) throws { try modifier { try ecrireTags(ids, sur: cible) } }

    // MARK: Recommencer
    public struct Recommencement: Sendable {
        public enum Dates: String, CaseIterable, Sendable { case decaler, garder, effacer }
        /// Dates prévues et sessions planifiées : reportées pour que le plan reparte du jour choisi, laissées, ou retirées.
        public var dates = Dates.decaler
        public var decocherTaches = true
        public var effacerNotes = false
        public init() {}
    }
    /// Vrai si la formation porte une trace de travail à effacer.
    public func aRecommencer(_ id: UUID) -> Bool {
        guard let f = biblio.formation(id) else { return false }
        return f.statut != .nonCommencee || f.progression > 0 || f.debutReel != nil || f.finReelle != nil || biblio.sessions.contains { $0.formationId == id && !$0.planifiee }
            || biblio.descendants(id).contains { $0.statut != .nonCommencee || $0.progression > 0 || $0.debutReel != nil || $0.finReelle != nil || !$0.commentaire.isEmpty }
    }
    /// Remet le suivi à zéro : sessions réalisées, statuts, progressions et dates réelles.
    /// La structure, les documents, les pages sources, les tags, les ressources et les conversations ne changent pas.
    public func recommencer(_ id: UUID, _ o: Recommencement = .init(), leJour: Date = Date()) throws {
        guard var f = biblio.formation(id) else { throw ErreurBase(message: L("donnees.formation_introuvable", "formation introuvable.")) }
        let c = Calendar.francais, contenu = biblio.descendants(id), s = biblio.sessionsTotales(id)
        let premiere = ([f.debutPrevu, f.finPrevue] + contenu.flatMap { [$0.debutPrevu, $0.finPrevue] } + s.filter(\.planifiee).map { $0.debut }).compactMap { $0 }.min()
        let jours = premiere.flatMap { c.dateComponents([.day], from: c.startOfDay(for: $0), to: c.startOfDay(for: leJour)).day } ?? 0
        func date(_ d: Date?) -> Date? {
            switch o.dates {
            case .garder: return d
            case .effacer: return nil
            case .decaler: return d.flatMap { c.date(byAdding: .day, value: jours, to: $0) }
            }
        }
        let faites = s.filter { !$0.planifiee }, temps = faites.reduce(0) { $0 + $1.duree }
        try modifier {
            for var x in s {
                if x.planifiee, let d = date(x.debut) { x.debut = d; try ecrire(x) }
                else { try base.executer("DELETE FROM sessions WHERE id = ?", [.u(x.id)]) }
            }
            for var e in contenu {
                e.statut = .nonCommencee; e.progression = 0; e.debutReel = nil; e.finReelle = nil; e.commentaire = ""
                e.debutPrevu = date(e.debutPrevu); e.finPrevue = date(e.finPrevue)
                if o.decocherTaches { for i in e.fiche.taches.indices { e.fiche.taches[i].faite = false } }
                if o.effacerNotes { e.fiche.notes = ""; e.fiche.resume = ""; e.fiche.difficultes = ""; e.fiche.aReviser = "" }
                try ecrire(e)
            }
            f.statut = .nonCommencee; f.progression = 0; f.debutReel = nil; f.finReelle = nil
            f.debutPrevu = date(f.debutPrevu); f.finPrevue = date(f.finPrevue)
            try ecrire(f)
            if chrono?.formationId == id { try enregistrer(chrono: nil) }
            try oublierLecture(id)
            try ecrire(EntreeHistorique(formationId: id, action: L("donnees.recommencee", "Formation recommencée"), resume: L("donnees.recommencee_resume", "Suivi remis à zéro : {0} sessions et {1} retirés. La structure et les documents n'ont pas changé.", faites.count, Duree.texte(temps))))
        }
    }

    // MARK: Chronomètre
    public var chrono: Chrono? {
        guard let s = try? base.executer("SELECT valeur FROM etat WHERE cle = 'chrono'").first?["valeur"]?.chaine else { return nil }
        return try? JSONDecoder().decode(Chrono.self, from: Data(s.utf8))
    }
    public func enregistrer(chrono: Chrono?) throws {
        guard let chrono else { try base.executer("DELETE FROM etat WHERE cle = 'chrono'"); return }
        let s = String(decoding: try JSONEncoder().encode(chrono), as: UTF8.self)
        try base.executer("INSERT INTO etat VALUES ('chrono', ?) ON CONFLICT(cle) DO UPDATE SET valeur = excluded.valeur", [.t(s)])
    }

    // MARK: Import, export, sauvegarde
    /// Crée les tags manquants et renvoie les identifiants. À appeler dans une transaction.
    private func identifiants(_ noms: [String], _ connus: inout [Tag]) throws -> Set<UUID> {
        var ids = Set<UUID>()
        for nom in noms.map(Tag.nettoyer) where !nom.isEmpty {
            if let t = connus.first(where: { $0.nom.normalise == nom.normalise }) { ids.insert(t.id) }
            else { let t = Tag(nom: nom, couleur: "#0F8B8D"); try ecrire(t); connus.append(t); ids.insert(t.id) }
        }
        return ids
    }
    private func ecrireSource(_ element: UUID, _ o: Origine, _ texte: String) throws {
        try base.executer("INSERT OR IGNORE INTO sources SELECT ?, id, ?, ? FROM documents WHERE id = ?", [.u(element), .entier(o.page), .t(texte), .u(o.document)])
    }
    func remplacerSources(_ element: UUID, par o: Origine, texte: String) throws {
        try modifier { try base.executer("DELETE FROM sources WHERE elementId = ?", [.u(element)]); try ecrireSource(element, o, texte) }
    }
    private func rattacher(_ docs: [UUID], a formation: UUID) throws {
        let debut = biblio.rattachements[formation]?.count ?? 0
        for (i, d) in docs.enumerated() { try base.executer("INSERT OR IGNORE INTO rattachements VALUES (?, ?, ?)", [.u(formation), .u(d), .entier(debut + i)]) }
    }
    private func ecrire(_ h: EntreeHistorique) throws {
        try base.remplacer("historique", [("id", .u(h.id)), ("formationId", .u(h.formationId)), ("date", .d(h.date)), ("action", .t(h.action)), ("resume", .t(h.resume)), ("contenu", .t(try Self.coder(h)))])
    }
    private static func coder<T: Encodable>(_ x: T) throws -> String { String(decoding: try JSONEncoder().encode(x), as: UTF8.self) }

    /// Ajoute une formation à partir de l'arborescence validée par l'utilisateur.
    /// `suivie` à faux la range dans la bibliothèque sans démarrer le suivi.
    @discardableResult
    public func ajouter(_ p: ProgrammeImporte, suivie: Bool = true, documents: [UUID] = [], historique: EntreeHistorique? = nil, brouillon: UUID? = nil) throws -> UUID {
        var f = Formation(titre: p.titre.trimmingCharacters(in: .whitespaces).isEmpty ? L("donnees.formation_importee", "Formation importée") : p.titre)
        f.description = p.description; f.dureeEstimee = p.duree; f.domaine = p.domaine; f.niveau = p.niveau; f.objectif = p.objectif; f.suivie = suivie
        var connus = biblio.tags
        try modifier {
            try ecrire(f); try ecrireTags(try identifiants(p.tags, &connus), sur: f.id); try rattacher(documents, a: f.id)
            func poser(_ noeuds: [NoeudImport], _ parent: UUID?) throws {
                for (i, n) in noeuds.enumerated() {
                    var e = Element(formationId: f.id, parentId: parent, type: n.type, titre: n.titre)
                    e.ordre = i; e.dureeEstimee = n.duree; e.numero = n.numero
                    try ecrire(e); try ecrireTags(try identifiants(n.tags, &connus), sur: e.id)
                    for o in n.origines { try ecrireSource(e.id, o, n.original ?? n.titre) }
                    try poser(n.enfants, e.id)
                }
            }
            try poser(p.noeuds, nil)
            if var h = historique { h.formationId = f.id; try ecrire(h) }
            if let brouillon { try base.executer("DELETE FROM brouillons WHERE id = ?", [.u(brouillon)]) }
        }
        return f.id
    }

    /// Met à jour la structure d'une formation existante. Les identifiants déjà connus sont conservés.
    /// Seuls le titre, le numéro, le type, la place, les tags et une durée estimée absente peuvent changer.
    /// Tout le reste (sessions, dates, statuts, progressions, notes) est comparé avant et après ; au moindre écart, rien n'est écrit.
    public func mettreAJour(_ id: UUID, avec p: ProgrammeImporte, documents: [UUID] = [], reconnus: [UUID: [Origine]] = [:], historique: EntreeHistorique? = nil, brouillon: UUID? = nil) throws {
        guard var f = biblio.formation(id) else { throw ErreurBase(message: L("donnees.formation_introuvable", "formation introuvable.")) }
        let avant = biblio.descendants(id), anciens = Dictionary(uniqueKeysWithValues: avant.map { ($0.id, $0) })
        let gardes = Set(p.plat.map(\.noeud.id))
        guard gardes.count == p.nombre else { throw ErreurBase(message: L("donnees.element_figure_deux_fois_structure", "un élément figure deux fois dans la structure proposée.")) }
        let perdus = avant.filter { !gardes.contains($0.id) }
        guard perdus.isEmpty else { throw ErreurBase(message: L("donnees.mise_jour_ferait_disparaitre_0", "la mise à jour ferait disparaître « {0} ». Rien n'a été modifié.", perdus[0].titre)) }
        let sessions = biblio.sessions.filter { $0.formationId == id }
        var connus = biblio.tags
        try modifier {
            if !p.titre.isEmpty, p.titre != f.titre { f.titre = p.titre; try ecrire(f) }
            let tagsAvant = Set(biblio.tags(de: id).map(\.nom.normalise))
            if Set(p.tags.map(\.normalise)) != tagsAvant { try ecrireTags(try identifiants(p.tags, &connus), sur: id) }
            try rattacher(documents, a: id)
            func poser(_ noeuds: [NoeudImport], _ parent: UUID?) throws {
                for (i, n) in noeuds.enumerated() {
                    var e = anciens[n.id] ?? Element(formationId: id, type: n.type, titre: n.titre)
                    let connu = anciens[n.id] != nil
                    if !connu {
                        guard biblio.elements[n.id] == nil else { throw ErreurBase(message: L("donnees.0_appartient_deja_autre_formation", "« {0} » appartient déjà à une autre formation.", n.titre)) }
                        e.id = n.id; e.dureeEstimee = n.duree
                    }
                    if e.dureeEstimee == 0 { e.dureeEstimee = n.duree }
                    e.titre = n.titre; e.type = n.type; e.numero = n.numero; e.parentId = parent; e.ordre = i
                    if e != anciens[n.id] { try ecrire(e) }
                    if !connu || Set(n.tags.map(\.normalise)) != Set(biblio.tags(de: n.id).map(\.nom.normalise)) { try ecrireTags(try identifiants(n.tags, &connus), sur: n.id) }
                    for o in n.origines + (reconnus[n.id] ?? []) { try ecrireSource(n.id, o, n.original ?? n.titre) }
                    try poser(n.enfants, n.id)
                }
            }
            try poser(p.noeuds, nil)
            if var h = historique { h.formationId = id; try ecrire(h) }
            if let brouillon { try base.executer("DELETE FROM brouillons WHERE id = ?", [.u(brouillon)]) }
            // Contrôle de non-perte, sur ce qui est réellement écrit.
            let l = try lire()
            guard l.sessions.filter({ $0.formationId == id }) == sessions else { throw ErreurBase(message: L("donnees.controle_securite_sessions_auraient_change", "contrôle de sécurité : les sessions auraient changé. Rien n'a été modifié.")) }
            for a in avant {
                guard let b = l.elements[a.id], b.suivi == a.suivi, a.dureeEstimee == 0 || b.dureeEstimee == a.dureeEstimee else { throw ErreurBase(message: L("donnees.controle_securite_suivi_0_aurait", "contrôle de sécurité : le suivi de « {0} » aurait changé. Rien n'a été modifié.", a.titre)) }
            }
        }
    }

    // MARK: Bibliothèque
    public func activer(_ id: UUID, _ oui: Bool) throws {
        guard var f = biblio.formation(id), f.suivie != oui else { return }
        f.suivie = oui
        try modifier { try ecrire(f); try ecrire(EntreeHistorique(formationId: id, action: oui ? L("donnees.activation_suivi", "Activation du suivi") : L("donnees.retrait_suivi", "Retrait du suivi"), resume: oui ? L("donnees.formation_entre_tableaux_calendrier_statistiques", "La formation entre dans les tableaux, le calendrier et les statistiques.") : L("donnees.formation_reste_bibliotheque_toutes_ses", "La formation reste dans la bibliothèque avec toutes ses données."))) }
    }
    public func enregistrer(document d: DocumentSource, pages: [PageTexte]) throws {
        try modifier {
            try base.remplacer("documents", [("id", .u(d.id)), ("nom", .t(d.nom)), ("taille", .entier(d.taille)), ("controle", .entier(Int(d.controle))), ("pages", .entier(d.pages)), ("ajouteLe", .d(d.ajouteLe)), ("composition", try d.composition.map { .t(try Self.coder($0)) } ?? .nul)])
            for p in pages { try base.executer("INSERT INTO pages VALUES (?, ?, ?) ON CONFLICT(document, page) DO UPDATE SET lignes = excluded.lignes", [.u(d.id), .entier(p.origine.page), .t(try Self.coder(p.lignes))]) }
        }
    }
    public func rattacher(documents: [UUID], a formation: UUID, action: String, resume: String) throws {
        try modifier { try rattacher(documents, a: formation); try ecrire(EntreeHistorique(formationId: formation, action: action, resume: resume)) }
    }
    public func pages(_ document: UUID) throws -> [PageTexte] {
        try base.executer("SELECT page, lignes FROM pages WHERE document = ? ORDER BY page", [.u(document)]).compactMap { l in
            guard let p = l["page"]?.int, let s = l["lignes"]?.chaine else { return nil }
            return PageTexte(origine: Origine(document: document, page: p), lignes: try JSONDecoder().decode([LigneSource].self, from: Data(s.utf8)))
        }
    }
    /// Documents que plus rien n'utilise : ni formation, ni import en cours, ni document fusionné utilisé.
    public func documentsOrphelins() throws -> [DocumentSource] {
        var utiles = Set(biblio.rattachements.values.joined())
        for b in try brouillons() { utiles.formUnion(b.documents); if let f = b.fusion { utiles.insert(f) } }
        for d in biblio.documents where utiles.contains(d.id) { utiles.formUnion((d.composition ?? []).map(\.document)) }
        return biblio.documents.filter { !utiles.contains($0.id) }
    }
    /// Refuse de retirer un document encore utilisé.
    public func oublier(document id: UUID) throws {
        guard try documentsOrphelins().contains(where: { $0.id == id }) else { throw ErreurBase(message: L("donnees.document_encore_utilise", "ce document est encore utilisé.")) }
        try modifier { try base.executer("DELETE FROM documents WHERE id = ?", [.u(id)]) }
    }
    public func historique(_ formation: UUID) throws -> [EntreeHistorique] {
        try base.executer("SELECT contenu FROM historique WHERE formationId = ? ORDER BY date DESC", [.u(formation)]).compactMap { try $0["contenu"]?.chaine.map { try JSONDecoder().decode(EntreeHistorique.self, from: Data($0.utf8)) } }
    }

    // MARK: Imports en cours ou préparés
    public func brouillons() throws -> [BrouillonImport] {
        // Un brouillon illisible (version future) n'empêche pas d'ouvrir les autres.
        try base.executer("SELECT contenu FROM brouillons ORDER BY majLe DESC").compactMap { $0["contenu"]?.chaine.flatMap { try? JSONDecoder().decode(BrouillonImport.self, from: Data($0.utf8)) } }
    }
    public func enregistrer(_ b: BrouillonImport) throws {
        var b = b; b.majLe = Date()
        try base.remplacer("brouillons", [("id", .u(b.id)), ("etat", .t(b.prepare ? "prepare" : "encours")), ("titre", .t(b.titre)), ("majLe", .d(b.majLe)), ("contenu", .t(try Self.coder(b)))])
    }
    public func supprimer(brouillon id: UUID) throws { try base.executer("DELETE FROM brouillons WHERE id = ?", [.u(id)]) }

    // MARK: Intelligence artificielle
    public func lireEtat<T: Decodable>(_ cle: String, _ type: T.Type) -> T? {
        guard let s = try? base.executer("SELECT valeur FROM etat WHERE cle = ?", [.t(cle)]).first?["valeur"]?.chaine else { return nil }
        return try? JSONDecoder().decode(T.self, from: Data(s.utf8))
    }
    public func ecrireEtat<T: Encodable>(_ cle: String, _ x: T) throws {
        try base.executer("INSERT INTO etat VALUES (?, ?) ON CONFLICT(cle) DO UPDATE SET valeur = excluded.valeur", [.t(cle), .t(try Self.coder(x))])
    }
    public func conversation(formation: UUID, element: UUID?) throws -> Conversation? {
        let l = try base.executer("SELECT messages FROM conversations WHERE formationId = ? AND elementId IS ? ORDER BY majLe DESC LIMIT 1", [.u(formation), .u(element)])
        return try l.first?["messages"]?.chaine.map { try JSONDecoder().decode(Conversation.self, from: Data($0.utf8)) }
    }
    public func enregistrer(_ c: Conversation) throws {
        try base.remplacer("conversations", [("id", .u(c.id)), ("formationId", .u(c.formationId)), ("elementId", .u(c.elementId)), ("majLe", .d(Date())), ("messages", .t(try Self.coder(c)))])
    }
    public func supprimer(conversation id: UUID) throws { try base.executer("DELETE FROM conversations WHERE id = ?", [.u(id)]) }
    public func noter(_ u: UsageIA) throws {
        try base.remplacer("usages_ia", [("id", .u(u.id)), ("date", .d(u.date)), ("profil", .u(u.profil)), ("modele", .t(u.modele)), ("action", .t(u.action)), ("entree", .entier(u.entree)), ("sortie", .entier(u.sortie)), ("cout", u.cout.map { .reel($0) } ?? .nul), ("reussi", .entier(u.reussi ? 1 : 0))])
    }
    public func usages(depuis: Date) throws -> [UsageIA] {
        try base.executer("SELECT * FROM usages_ia WHERE date >= ? ORDER BY date", [.d(depuis)]).compactMap { l in
            guard let id = l["id"]?.uuid, let p = l["profil"]?.uuid, let d = l["date"]?.date else { return nil }
            var u = UsageIA(profil: p, modele: l["modele"]?.chaine ?? "", action: l["action"]?.chaine ?? "", entree: l["entree"]?.int ?? 0, sortie: l["sortie"]?.int ?? 0, cout: l["cout"]?.double, reussi: l["reussi"]?.int == 1)
            u.id = id; u.date = d; return u
        }
    }

    public func exporter(_ id: UUID) throws -> Data {
        guard let f = biblio.formation(id) else { throw ErreurBase(message: L("donnees.formation_introuvable", "formation introuvable.")) }
        let elements = biblio.descendants(id), ids = Set([id] + elements.map(\.id))
        let liens = biblio.liens.filter { ids.contains($0.key) }
        let utiles = liens.values.reduce(into: Set<UUID>()) { $0.formUnion($1) }
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; e.dateEncodingStrategy = .iso8601
        return try e.encode(FormationExportee(formation: f, elements: elements, sessions: biblio.sessions.filter { $0.formationId == id }, tags: biblio.tags.filter { utiles.contains($0.id) }, liens: Dictionary(uniqueKeysWithValues: liens.map { ($0.key.uuidString, Array($0.value)) })))
    }

    /// Réimporte un export complet, sessions comprises, sous de nouveaux identifiants.
    @discardableResult
    public func reimporter(_ x: FormationExportee) throws -> UUID {
        var ids: [UUID: UUID] = [x.formation.id: UUID()]
        for e in x.elements { ids[e.id] = UUID() }
        var f = x.formation; f.id = ids[f.id]!; f.creeLe = Date()
        try modifier {
            try ecrire(f)
            var tags: [UUID: UUID] = [:]
            for t in x.tags {
                if let deja = biblio.tags.first(where: { $0.nom.normalise == t.nom.normalise }) { tags[t.id] = deja.id }
                else { var n = t; n.id = UUID(); tags[t.id] = n.id; try ecrire(n) }
            }
            for var e in x.elements { e.id = ids[e.id]!; e.formationId = f.id; e.parentId = e.parentId.flatMap { ids[$0] }; try ecrire(e) }
            for var s in x.sessions { s.id = UUID(); s.formationId = f.id; s.elementId = s.elementId.flatMap { ids[$0] }; try ecrire(s) }
            for (c, l) in x.liens { if let c = UUID(uuidString: c).flatMap({ ids[$0] }) { try ecrireTags(Set(l.compactMap { tags[$0] }), sur: c) } }
        }
        return f.id
    }

    /// Journal des sessions pour Excel (séparateur point-virgule).
    public func journalCSV() -> String {
        let d = DateFormatter(); d.locale = Locale(identifier: "en_US_POSIX"); d.dateFormat = "dd/MM/yyyy;HH:mm"
        // Une cellule qui commence par = + - @ serait exécutée comme formule par Excel.
        func c(_ s: String) -> String {
            let sur = "=+-@\t".contains(s.first ?? " ") ? "'" + s : s
            return "\"" + sur.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let lignes = biblio.realisees.map { s in
            "\(d.string(from: s.debut));\(Int((s.duree / 60).rounded()));\(c(biblio.formation(s.formationId)?.titre ?? ""));\(c(s.elementId.map { biblio.chemin($0).map(\.titre).joined(separator: " > ") } ?? ""));\(c(s.note))"
        }
        return "\u{FEFF}" + L("donnees.entete_journal", "Date;Heure;Durée (min);Formation;Élément;Note") + "\n" + lignes.joined(separator: "\n") + "\n"
    }

    public func sauvegarder(vers chemin: String) throws { try base.executer("VACUUM INTO ?", [.t(chemin)]) }
}

public struct FormationExportee: Codable {
    public var format = "learningtrack-1"
    public var formation: Formation
    public var elements: [Element]
    public var sessions: [Session]
    public var tags: [Tag]
    public var liens: [String: [UUID]]
}
